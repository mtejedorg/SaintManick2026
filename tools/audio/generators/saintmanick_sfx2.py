"""Saint Manick SFX, approach A: reworked synthesis. Every hit is a stack of layers the way a sound
designer builds one: noise transient, tuned sine body with pitch drop, inharmonic metal ring, sub,
saturation, and a short gated tail. Names end in _syn2 (staging only).
"""
import numpy as np
from audiolib import *
import audiolib as A


def _env(t, tau):
    return np.exp(-t / tau)


def _sat(y, drive):
    return np.tanh(y * drive) / np.tanh(drive)


def _impact(d, f0, f1, body_tau, click=0.8, click_hz=(2500, 9000), click_tau=0.006, ring=None, ring_g=0.3,
            crunch=0.0, crunch_hz=(300, 5000), crunch_tau=0.04, drive=2.0, sub_g=0.0, seed=0, tail_g=0.0):
    t = tt(d)
    y = np.sin(sweep(f0, f1, d, t_frac=0.25)) * _env(t, body_tau)
    if sub_g:
        y += sub_g * np.sin(sweep(f1 * 1.6, f1, d, t_frac=0.5)) * _env(t, body_tau * 1.6)
    y += click * bp(noise(len(t), seed + 1), *click_hz) * _env(t, click_tau)
    if crunch:
        y += crunch * bp(noise(len(t), seed + 2), *crunch_hz) * _env(t, crunch_tau)
    if ring:
        y += ring_g * modal(d, [(ring * r, tau, a) for r, tau, a in ((1.0, 0.07, 0.6), (2.76, 0.05, 0.45), (5.40, 0.03, 0.3), (8.93, 0.02, 0.2))], seed=seed + 3)
    if tail_g:                                   # gated tail: noise that stops abruptly
        g = np.where(t < d * 0.7, 1.0, 0.0) * _env(t, d * 0.3)
        y += tail_g * lp(noise(len(t), seed + 4), 2500) * g
    return _sat(y, drive)


def hit_light():
    return _impact(0.16, 340, 95, 0.035, click=0.9, ring=520, ring_g=0.35, crunch=0.5, drive=2.4, seed=100)


def hit_heavy():
    return _impact(0.34, 170, 36, 0.11, click=1.0, ring=210, ring_g=0.5, crunch=0.9, crunch_tau=0.07,
                   drive=3.2, sub_g=0.8, seed=110, tail_g=0.25)


def combo_tick():
    t = tt(0.07)
    y = np.sin(2 * np.pi * 2093 * t) * _env(t, 0.012) + 0.5 * np.sin(2 * np.pi * 3136 * t) * _env(t, 0.009)
    return y + 0.4 * hp(noise(len(t), 120), 6000) * _env(t, 0.002)


def dash():
    d = 0.24; t = tt(d); n = noise(len(t), 130)
    u = np.clip(t / d, 0, 1)
    sweepf = bp(n, 500, 3000) * np.sin(np.pi * u ** 0.5) ** 2
    hi = bp(n, 3000, 9000) * np.sin(np.pi * u ** 1.5) ** 2
    body = np.sin(sweep(900, 260, d)) * _env(t, 0.08) * 0.35
    return 0.9 * sweepf + 0.7 * hi + body


def jump():
    d = 0.22; t = tt(d)
    body = np.sin(sweep(180, 560, d, t_frac=0.8)) * _env(t, 0.12) * attack(t, 0.004)
    ov = 0.3 * np.sin(sweep(360, 1120, d, t_frac=0.8)) * _env(t, 0.08)
    air = bp(noise(len(t), 140), 2500, 8000) * _env(t, 0.04) * 0.4
    return _sat(body + ov + air, 1.4)


def land():
    return _impact(0.26, 120, 40, 0.07, click=0.4, click_hz=(800, 4000), crunch=0.9, crunch_hz=(150, 1200),
                   crunch_tau=0.05, drive=2.2, sub_g=0.5, seed=150)


def shield_break():
    d = 0.7; t = tt(d)
    glass = modal(d, [(f, tau, a) for f, tau, a in ((1900, 0.2, 0.5), (2870, 0.16, 0.45), (4310, 0.12, 0.4),
                                                    (5800, 0.09, 0.3), (7700, 0.06, 0.2))], seed=160)
    shards = hp(noise(len(t), 161), 3500) * _env(t, 0.09)
    boom = _impact(0.3, 200, 55, 0.08, click=0.7, crunch=0.5, drive=2.6, seed=162)
    buf = mix_(glass * 0.7 + 0.6 * shards, boom * 0.9)
    return buf


def mix_(a, b):
    n = max(len(a), len(b)); o = np.zeros(n)
    o[:len(a)] += a; o[:len(b)] += b
    return o


def death_nick():
    d = 1.4; t = tt(d)
    body = lp(saw(sweep(300, 34, d, t_frac=0.9), 12), 1400) * _env(t, 0.6) * attack(t, 0.01)
    sub = np.sin(sweep(95, 28, d, t_frac=0.8)) * _env(t, 0.5)
    breath = lp(noise(len(t), 170), 800) * _env(t, 0.3)
    hit = _impact(0.3, 180, 45, 0.1, click=0.6, crunch=0.6, drive=2.5, seed=171)
    return mix_(_sat(0.7 * body + 0.7 * sub + 0.3 * breath, 1.8), hit)


def enemy_death():
    d = 0.4; t = tt(d)
    zap = lp(_sat(np.sin(sweep(1100, 70, d, t_frac=0.75)), 4.0), 3500) * _env(t, 0.13)
    crush = bp(noise(len(t), 180), 600, 5000) * _env(t, 0.07) * (1 + 0.6 * np.sin(2 * np.pi * 60 * t))
    pop = _impact(0.16, 200, 60, 0.04, click=0.8, crunch=0.4, drive=2.4, seed=181)
    return mix_(0.8 * zap + 0.7 * crush, pop)


def boss_bar_appear():
    d = 0.9; t = tt(d)
    t6 = tt(0.6)
    rise = lp(saw(sweep(70, 340, 0.6, t_frac=1.0), 10), 1800) * np.clip(t6 / 0.6, 0, 1) ** 1.6
    rise = np.concatenate([rise, np.zeros(len(t) - len(rise))])[:len(t)]
    rumble = lp(noise(len(t), 190), 180) * np.clip(t / 0.6, 0, 1)
    slam = _impact(0.5, 120, 34, 0.18, click=0.8, ring=140, ring_g=0.8, crunch=0.7, drive=3.0, sub_g=0.8, seed=191, tail_g=0.3)
    buf = np.zeros(len(t))
    buf += 0.5 * rise + 0.5 * rumble
    place(buf, 0.4, slam)
    return buf


def _bleep(f, d, g=1.0):
    t = tt(d)
    y = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) + 0.12 * np.sin(2 * np.pi * 3 * f * t)) * _env(t, d * 0.35)
    return g * _sat(y, 1.5) * attack(t, 0.002)


def ui_confirm():
    buf = np.zeros(int(0.3 * SR))
    place(buf, 0.0, _bleep(784, 0.12)); place(buf, 0.07, _bleep(1175, 0.2))
    return buf


def ui_cancel():
    buf = np.zeros(int(0.3 * SR))
    place(buf, 0.0, _bleep(494, 0.12)); place(buf, 0.07, _bleep(330, 0.2))
    return buf


_FN = {"hit_light": hit_light, "hit_heavy": hit_heavy, "combo_tick": combo_tick, "dash": dash, "jump": jump,
       "land": land, "shield_break": shield_break, "death_nick": death_nick, "enemy_death": enemy_death,
       "boss_bar_appear": boss_bar_appear, "ui_confirm": ui_confirm, "ui_cancel": ui_cancel}
SFX = {n + "_syn2": f for n, f in _FN.items()}
SFX_LEVEL = {"combo_tick_syn2": -21.0, "ui_confirm_syn2": -18.0, "ui_cancel_syn2": -18.0}
