"""Saint Manick audio generators: slice SFX and music loops (audiogen).

Run through the CLI, which puts the shared library on the path (<audiogen> is the audiogen
skill's folder; the skill names it when loaded):
  python <audiogen>/scripts/audiogen.py render --config tools/audio/audio.json

Tone (owner choice 2026-11-19): neon-noir synthwave plus industrial percussion. This is a
recommendation, not a spec: see tools/audio/STYLE.md.
File names equal the existing slice clips (AudioManager plays them by name).
Ambience clips are not rendered here: the CLI has no ambience kind and no mastering target.
"""
import numpy as np
from functools import lru_cache
from audiolib import *          # tt, bp, lp, hp, noise, modal, place, Bus, circ_reverb, ...
import audiolib as A


# ================================================================== SFX
def _env(t, tau):
    return np.exp(-t / tau)


def hit_light():
    d = 0.12; t = tt(d)
    crack = bp(noise(len(t), 1), 1500, 6000) * _env(t, 0.018)
    thump = np.sin(sweep(260, 90, d, t_frac=0.3)) * _env(t, 0.03)
    return 0.8 * crack + 0.9 * thump


def hit_heavy():
    d = 0.22; t = tt(d)
    thump = np.sin(sweep(150, 40, d, t_frac=0.5)) * _env(t, 0.07)
    crunch = lp(noise(len(t), 2), 4000) * _env(t, 0.04)
    metal = modal(d, [(310, 0.05, 0.35), (857, 0.03, 0.25), (1650, 0.02, 0.2)], seed=3)
    return 1.0 * thump + 0.8 * crunch + metal


def combo_tick():
    return modal(0.06, [(1760, 0.012, 1.0), (2637, 0.008, 0.6)], seed=4)


def dash():
    d = 0.18; t = tt(d); n = noise(len(t), 5)
    rise = np.sin(np.pi * np.clip(t / d, 0, 1) ** 0.6)
    late = np.sin(np.pi * np.clip(t / d, 0, 1) ** 1.6)
    return bp(n, 600, 2500) * rise + 0.8 * bp(n, 2500, 8000) * late


def jump():
    d = 0.14; t = tt(d)
    body = np.sin(sweep(200, 520, d)) * _env(t, 0.1) * attack(t, 0.004)
    air = bp(noise(len(t), 6), 2000, 6000) * _env(t, 0.03)
    return 0.8 * body + 0.2 * air


def land():
    d = 0.20; t = tt(d)
    thump = np.sin(sweep(110, 48, d, t_frac=0.6)) * _env(t, 0.06)
    dust = lp(noise(len(t), 7), 900) * _env(t, 0.04)
    return thump + 0.7 * dust


def shield_break():
    d = 0.5; t = tt(d)
    glass = modal(d, [(2100, 0.18, 0.5), (3300, 0.14, 0.4), (4700, 0.10, 0.35), (6100, 0.07, 0.25)], seed=8)
    shards = hp(noise(len(t), 9), 3000) * _env(t, 0.08)
    fall = saw(sweep(800, 120, d, t_frac=0.7), 6) * _env(t, 0.15)
    return glass + 0.6 * shards + 0.25 * fall


def death_nick():
    d = 1.2; t = tt(d)
    body = lp(saw(sweep(330, 38, d, t_frac=0.9), 10), 1200) * _env(t, 0.55) * attack(t, 0.01)
    breath = lp(noise(len(t), 10), 600) * _env(t, 0.3)
    sub = np.sin(sweep(90, 30, d, t_frac=0.8)) * _env(t, 0.4)
    return 0.7 * body + 0.3 * breath + 0.6 * sub


def enemy_death():
    d = 0.28; t = tt(d)
    zap = lp(np.tanh(3 * np.sin(sweep(900, 90, d, t_frac=0.8))), 3000) * _env(t, 0.1)
    burst = bp(noise(len(t), 11), 800, 4000) * _env(t, 0.05)
    return zap + 0.5 * burst


def boss_bar_appear():
    d = 0.6; t = tt(d)
    rise = lp(saw(sweep(80, 320, d, t_frac=0.85), 8), 1500) * np.clip(t / d, 0, 1) ** 1.5
    rumble = lp(noise(len(t), 12), 200) * np.clip(t / d, 0, 1)
    buf = 0.6 * rise + 0.5 * rumble
    clang = modal(0.25, [(220, 0.12, 0.7), (607, 0.09, 0.5), (1188, 0.06, 0.35), (1958, 0.04, 0.25)], seed=13)
    return place(buf, 0.35, clang)


def _blips(freqs, gap):
    d = gap * (len(freqs) - 1) + 0.1
    buf = np.zeros(int(d * SR))
    for i, f in enumerate(freqs):
        place(buf, i * gap, modal(0.1, [(f, 0.05, 1.0), (f * 2.01, 0.025, 0.3)], seed=20 + i))
    return buf


def ui_confirm():
    return _blips([660, 990], 0.07)


def ui_cancel():
    return _blips([520, 390], 0.07)


SFX = {
    "hit_light": hit_light, "hit_heavy": hit_heavy, "combo_tick": combo_tick, "dash": dash,
    "jump": jump, "land": land, "shield_break": shield_break, "death_nick": death_nick,
    "enemy_death": enemy_death, "boss_bar_appear": boss_bar_appear,
    "ui_confirm": ui_confirm, "ui_cancel": ui_cancel,
}
SFX_LEVEL = {"combo_tick": -21.0, "ui_confirm": -18.0, "ui_cancel": -18.0}


# ================================================================== music instruments
@lru_cache(maxsize=None)
def _kick(d=0.32, f0=130, f1=44, click=0.5):
    t = tt(d)
    body = np.sin(sweep(f0, f1, d, t_frac=0.35)) * _env(t, 0.13)
    return body + click * hp(noise(len(t), 30), 2500) * _env(t, 0.004)


@lru_cache(maxsize=None)
def _snare(d=0.25):
    t = tt(d)
    return 0.7 * bp(noise(len(t), 31), 1500, 7000) * _env(t, 0.07) + 0.5 * np.sin(2 * np.pi * 190 * t) * _env(t, 0.05)


@lru_cache(maxsize=None)
def _hat(open_=False):
    d = 0.18 if open_ else 0.05
    t = tt(d)
    return hp(noise(len(t), 32 + int(open_)), 7000) * _env(t, 0.09 if open_ else 0.015)


@lru_cache(maxsize=None)
def _clang(f0, d=0.7):
    r = (1.0, 2.76, 5.40, 8.93)
    return modal(d, [(f0 * r[0], 0.25, 0.6), (f0 * r[1], 0.16, 0.5), (f0 * r[2], 0.1, 0.35), (f0 * r[3], 0.06, 0.25)], seed=33)


def _bass(m, d, drive=1.0, cutoff=700):
    t = tt(d)
    ph = 2 * np.pi * mtof(m) * t
    y = lp(saw(ph, 8), cutoff) + 0.8 * np.sin(ph)
    y = y * _env(t, d * 0.8) * attack(t, 0.003)
    if drive > 1:
        y = np.tanh(y * drive) / np.tanh(drive)
    return tail(y, 0.01)


def _lead(m, d, cutoff=4000):
    t = tt(d)
    ph = 2 * np.pi * mtof(m) * t + 0.02 * np.sin(2 * np.pi * 5.5 * t)
    y = lp(saw(ph, 10), cutoff) * _env(t, d * 0.9) * attack(t, 0.004)
    return tail(y, 0.01)


def _pad(midis, d):
    t = tt(d)
    y = np.zeros_like(t)
    for m in midis:
        for cents in (-7, 0, 7):
            y += saw(2 * np.pi * mtof(m + cents / 100) * t, 6)
    y = lp(y, 1600) * np.minimum(1, t / 0.5) * np.minimum(1, (d - t) / 0.4)
    return y / (3 * len(midis))


def _tones(root, quality):
    return [root, root + (3 if quality == "m" else 4), root + 7]


def _track(L, bpm, cfg):
    """One circular loop. cfg keys: chords [(root_midi, 'm'|'M')] (one per 2 bars), kick/snare/hat/bass
    (16-char step strings, 'x' hit, 'X' accent/octave), lead (16 digit/dot string: chord-tone index, 3=octave),
    clang (steps of a bar where a metal hit lands), drive, pad_gain, lead_gain, lead_from_bar, wet, kick_f."""
    step = beat_s(bpm) / 4
    bar = bar_s(bpm)
    bars = round(L / SR / bar)
    bus = Bus(L)
    for b in range(bars):
        chord = cfg["chords"][(b // 2) % len(cfg["chords"])]
        root, q = chord
        tones = _tones(root, q)
        t0 = b * bar
        if b % 2 == 0:
            bus.add(_pad([m + 12 for m in tones], 2 * bar + 0.4), t0, pan=0.0, gain=cfg.get("pad_gain", 0.2))
        fill = (b == bars - 1)
        for s in range(16):
            ts = t0 + s * step
            if cfg["kick"][s] != ".":
                bus.add(_kick(f0=cfg.get("kick_f", 130)), ts, gain=cfg.get("kick_gain", 1.0))
            if cfg["snare"][s] != ".":
                bus.add(_snare(), ts, gain=0.55)
            elif fill and s >= 12:
                bus.add(_snare(), ts, gain=0.4)
            h = cfg["hat"][s]
            if h != ".":
                bus.add(_hat(h == "O"), ts, pan=0.3 if s % 2 else -0.3, gain=0.16 if h != "O" else 0.22)
            bt = cfg["bass"][s]
            if bt != ".":
                bus.add(_bass(root - 24 + (12 if bt == "X" else 0), step * 1.8, cfg.get("drive", 1.0)), ts, gain=cfg.get("bass_gain", 0.5))
            if s in cfg.get("clang", ()):
                bus.add(_clang(cfg.get("clang_f", 180)), ts, pan=0.2, gain=0.22)
            if b >= cfg.get("lead_from_bar", 0) and cfg.get("lead") and cfg["lead"][s] != ".":
                idx = int(cfg["lead"][s])
                m = tones[idx] + 24 if idx < 3 else tones[0] + 36
                bus.add(_lead(m, step * 1.6), ts, pan=-0.2 if s % 4 < 2 else 0.2, gain=cfg.get("lead_gain", 0.2))
    mix = bus.buf
    mix = circ_reverb(mix, wet=cfg.get("wet", 0.18))
    mix = np.stack([circ_filter(mix[c], peaking_sos(2500, -4.0, 0.8)) for c in range(2)])
    return mix


def zone_industrial(L):
    return _track(L, 128, dict(
        chords=[(45, "m"), (41, "M"), (38, "m"), (40, "M")],       # Am F Dm E
        kick="x...x...x...x...", snare="....x.......x...", hat="..x...x...x...O.",
        bass="x..xx..xX..xx.x.", drive=3.0, clang=(4, 10), clang_f=170, pad_gain=0.14,
        lead="", wet=0.14))


def zone_neon_market(L):
    return _track(L, 128, dict(
        chords=[(57, "m"), (53, "M"), (48, "M"), (55, "M")],       # Am F C G
        kick="x...x...x...x...", snare="....x.......x...", hat="x.xxx.xxx.xxx.xO",
        bass="x.x.x.xXx.x.x.xX", drive=1.4, pad_gain=0.2,
        lead="0.1.2.1.0.1.2.3.", lead_gain=0.22, lead_from_bar=2, wet=0.2))


def zone_corporate(L):
    return _track(L, 128, dict(
        chords=[(50, "m"), (46, "M"), (53, "M"), (48, "M")],       # Dm Bb F C
        kick="x.......x.......", snare="........x.......", hat="..x...x...x...x.",
        bass="x.......x.......", drive=1.1, pad_gain=0.3,
        lead="0...1...2...1...", lead_gain=0.18, lead_from_bar=0, wet=0.28, kick_f=110, kick_gain=0.5, bass_gain=0.3))


def boss_headliner(L):
    return _track(L, 160, dict(
        chords=[(40, "m"), (41, "M"), (40, "m"), (38, "M")],       # Em F Em D (phrygian push)
        kick="x..xx.x.x..xx.x.", snare="....x.......x..x", hat="xxxxxxxxxxxxxxxx",
        bass="xxXxxxXxxxXxxxXx", drive=4.0, clang=(0, 8), clang_f=150, pad_gain=0.16,
        lead="0.2.3.2.0.2.4.2.".replace("4", "3"), lead_gain=0.24, lead_from_bar=0, wet=0.12, kick_f=150))


LOOPS = {
    "zone_industrial": {"bpm": 128, "bars": 8, "render": zone_industrial},
    "zone_neon_market": {"bpm": 128, "bars": 8, "render": zone_neon_market},
    "zone_corporate": {"bpm": 128, "bars": 8, "render": zone_corporate},
    "boss_headliner": {"bpm": 160, "bars": 8, "render": boss_headliner},
}
