"""Saint Manick - Turbo-Kid / Le Matos style techno loops (retro-future synth techno).

Four-on-the-floor kick, gated clap, offbeat open hat, rolling 16th bass, sidechain pump on every
synth, detuned supersaw arpeggio through a dotted-8th ping-pong delay. Generator contract: LOOPS only.
New names (they do not replace the first-pass loops), staged for review.
"""
import numpy as np
from functools import lru_cache
from audiolib import *
import audiolib as A


def _env(t, tau):
    return np.exp(-t / tau)


@lru_cache(maxsize=None)
def _kick(d=0.30, f0=170, f1=46):
    t = tt(d)
    body = np.sin(sweep(f0, f1, d, t_frac=0.22)) * _env(t, 0.11)
    body = np.tanh(body * 1.8) / np.tanh(1.8)
    click = hp(noise(len(t), 40), 3000) * _env(t, 0.003) * 0.4
    return tail(body + click, 0.01)


@lru_cache(maxsize=None)
def _clap():
    d = 0.35
    t = tt(d)
    n = bp(noise(len(t), 41), 900, 3600)
    y = np.zeros_like(t)
    for off, g in ((0.0, 0.8), (0.011, 0.7), (0.022, 0.8)):          # 3 flam bursts
        i = int(off * SR)
        y[i:] += g * n[: len(t) - i] * _env(t[: len(t) - i], 0.006)
    y += 0.9 * n * _env(t, 0.075) * (t > 0.03)                       # body
    gate = np.where(t < 0.2, 1.0, np.clip(1 - (t - 0.2) / 0.01, 0, 1))  # gated-reverb cut
    tailn = lp(noise(len(t), 42), 3000) * _env(t, 0.09) * 0.5 * (t > 0.03)
    return tail((y + tailn) * gate, 0.01)


@lru_cache(maxsize=None)
def _hat(open_=False):
    d = 0.22 if open_ else 0.045
    t = tt(d)
    return hp(noise(len(t), 43 + int(open_)), 7500) * _env(t, 0.08 if open_ else 0.012)


@lru_cache(maxsize=None)
def _bass(m, d, cutoff=520, drive=2.2):
    t = tt(d)
    f = mtof(m)
    y = saw(2 * np.pi * f * t, 14) + 0.6 * np.sign(np.sin(2 * np.pi * f * 0.5 * t))
    k = np.exp(-t / 0.07)                                             # filter pluck
    y = lp(y, cutoff * 2.2) * k + lp(y, cutoff) * (1 - k)
    y = np.tanh(y * drive) / np.tanh(drive) * attack(t, 0.002) * _env(t, d * 1.2)
    return tail(y, 0.008)


@lru_cache(maxsize=None)
def _supersaw(m, d, cutoff=3800, detune=(-14, -8, -3, 0, 3, 8, 14), kdecay=0.0):
    t = tt(d)
    y = np.zeros_like(t)
    for i, c in enumerate(detune):
        y += saw(2 * np.pi * mtof(m + c / 100) * t + i * 0.9, 9)
    y /= len(detune)
    y = lp(y, cutoff)
    env = attack(t, 0.004) * (_env(t, kdecay) if kdecay else 1.0)
    return tail(y * env, 0.012)


def _pad(midis, d):
    t = tt(d)
    y = np.zeros_like(t)
    for m in midis:
        for c in (-10, 0, 10):
            y += saw(2 * np.pi * mtof(m + c / 100) * t, 7)
    y = lp(y, 1400) * np.minimum(1, t / 0.6) * np.minimum(1, (d - t) / 0.5)
    return y / (3 * len(midis))


@lru_cache(maxsize=None)
def _reese(m, d, cutoff=420):
    """dark growling bass: two detuned saws, low-passed, saturated."""
    t = tt(d)
    y = saw(2 * np.pi * mtof(m - 0.12) * t, 12) + saw(2 * np.pi * mtof(m + 0.12) * t + 1.3, 12)
    y = lp(y, cutoff) * attack(t, 0.004) * np.exp(-t / (d * 1.4))
    return tail(np.tanh(y * 1.6) / np.tanh(1.6), 0.01)


@lru_cache(maxsize=None)
def _clank(f0, d=0.55, seed=50):
    """struck steel: inharmonic ring plus a bright strike."""
    r = (1.0, 2.32, 4.18, 6.71, 9.4)
    y = modal(d, [(f0 * r[i], 0.18 / (1 + i * 0.7), 0.6 / (1 + i * 0.5)) for i in range(5)], seed=seed)
    t = tt(d)
    y += 0.7 * hp(noise(len(t), seed + 1), 2500) * np.exp(-t / 0.006)
    return tail(np.tanh(y * 1.4), 0.01)


@lru_cache(maxsize=None)
def _steam(d=0.45):
    t = tt(d)
    y = bp(noise(len(t), 60), 3500, 11000) * np.minimum(1, t / 0.03) * np.exp(-t / 0.16)
    return tail(y, 0.02)


@lru_cache(maxsize=None)
def _chain(d=0.3):
    t = tt(d)
    y = np.zeros_like(t)
    for i, off in enumerate((0, 0.045, 0.1, 0.15, 0.2)):
        c = modal(0.08, [(1900 + i * 230, 0.012, 0.6), (3100 + i * 170, 0.008, 0.4)], seed=70 + i)
        place(y, off, c * (0.9 - 0.12 * i))
    return y


def _machine_bed(L, bpm, gain):
    """low industrial pulse: filtered noise gated to the 16ths, wraps cleanly."""
    step = int(round(beat_s(bpm) / 4 * SR))
    n = noise(L, 61)
    n = lp(hp(n, 90), 700)
    pos = np.arange(L) % step
    gate = np.exp(-pos / (step * 0.45))
    return gain * n * gate


def _sidechain(L, kick_times, depth, rel=0.16):
    """circular pump curve: dips to 1-depth at each kick, recovers over rel seconds."""
    g = np.ones(L)
    t = np.arange(L) / SR
    for k in kick_times:
        dt = (t - k) % (L / SR)
        g = np.minimum(g, 1 - depth * np.exp(-dt / rel) * (1 - np.exp(-dt / 0.004)) ** 0 * (dt < 1.0))
    return g


def _pingpong(buf, delay_s, fb=0.42, taps=5, lp_hz=3200):
    """circular dotted-8th ping-pong: echoes wrap onto the loop start."""
    n = int(round(delay_s * SR))
    out = np.zeros_like(buf)
    for k in range(1, taps + 1):
        src = lp(buf[0] if k % 2 else buf[1], lp_hz)
        side = 1 if k % 2 else 0
        out[side] += np.roll(src, n * k) * (fb ** k)
    return out


def _tones(root, q):
    return [root, root + (3 if q == "m" else 4), root + 7]


def _techno(L, bpm, cfg):
    step = beat_s(bpm) / 4
    bar = bar_s(bpm)
    bars = round(L / SR / bar)
    drums, syn = Bus(L), Bus(L)
    kicks = []
    for b in range(bars):
        root, q = cfg["chords"][(b // 2) % len(cfg["chords"])]
        tones = _tones(root, q)
        t0 = b * bar
        last = b == bars - 1
        if b % 2 == 0:
            syn.add(_pad([m + 12 for m in tones], 2 * bar + 0.5), t0, gain=cfg.get("pad_gain", 0.25))
        for s in range(16):
            ts = t0 + s * step
            if s % 4 == 0 and not (cfg.get("break_bar") == b and s >= 4):
                drums.add(_kick(f0=cfg.get("kick_f", 170)), ts, gain=1.0)
                kicks.append(ts)
            if s in (4, 12) and b >= cfg.get("clap_from", 0):
                drums.add(_clap(), ts, pan=0.05, gain=0.55)
            if last and s >= 12 and s % 2 == 0:
                drums.add(_clap(), ts, gain=0.35)
            if s % 4 == 2:
                drums.add(_hat(True), ts, pan=0.25, gain=0.17)
            elif cfg.get("closed_hats", True) and s % 2 == 1:
                drums.add(_hat(False), ts, pan=-0.3, gain=0.09)
            bt = cfg["bass"][s]
            if bt != ".":
                oct_up = 12 if bt == "X" else 0
                syn.add(_bass(root - 24 + oct_up, step * 0.95, cfg.get("cutoff", 520)), ts, gain=cfg.get("bass_gain", 0.55))
            if cfg.get("reese") and bt != ".":
                syn.add(_reese(root - 12 - (12 if bt == "X" else 0), step * 0.95, cfg.get("reese_cut", 420)), ts, gain=cfg["reese"])
            ind = cfg.get("ind")
            if ind:
                if s in ind.get("clank", ()) and (b % 2 == 0 or s in ind.get("clank_always", ())):
                    syn_or_drum = drums
                    syn_or_drum.add(_clank(ind.get("clank_f", 210) * (1.0 if (b // 2) % 2 == 0 else 1.19), seed=50 + s), ts,
                                    pan=-0.4 if s % 8 else 0.4, gain=ind.get("clank_gain", 0.4))
                if s == ind.get("steam", -1) and b % 2 == 1:
                    drums.add(_steam(), ts, pan=0.5, gain=ind.get("steam_gain", 0.25))
                if s == ind.get("chain", -1) and b % 4 == 3:
                    drums.add(_chain(), ts, pan=-0.5, gain=0.3)
            if b >= cfg.get("arp_from", 0) and cfg["arp"][s] != ".":
                idx = int(cfg["arp"][s])
                m = tones[idx % 3] + 12 * (cfg.get("arp_oct", 2) + idx // 3)
                syn.add(_supersaw(m, step * 1.5, cfg.get("arp_cut", 3800), kdecay=0.16), ts,
                        pan=-0.35 if s % 2 else 0.35, gain=cfg.get("arp_gain", 0.22))
            if b >= cfg.get("lead_from", 99) and cfg.get("lead") and cfg["lead"][s] != ".":
                idx = int(cfg["lead"][s])
                m = tones[idx % 3] + 12 * (cfg.get("lead_oct", 3) + idx // 3)
                syn.add(_supersaw(m, step * 3.2, cfg.get("lead_cut", 5200)), ts, gain=cfg.get("lead_gain", 0.2))
    syn.buf *= _sidechain(L, kicks, cfg.get("pump", 0.7))[None, :]
    if cfg.get("ind"):
        bed = _machine_bed(L, bpm, cfg["ind"].get("bed", 0.12))
        drums.buf += np.stack([bed, np.roll(bed, 37)])
    syn.buf += cfg.get("delay", 0.5) * _pingpong(syn.buf * cfg.get("send", 0.5), step * 3, lp_hz=cfg.get("delay_lp", 3200))
    syn.buf = circ_reverb(syn.buf, wet=cfg.get("wet", 0.22), ir_s=1.4, tau=0.4)
    mix = syn.buf + drums.buf
    return np.stack([circ_filter(mix[c], peaking_sos(300, -2.0, 0.7)) for c in range(2)])


def zone_turbo_drive(L):
    # Am F C G, steady rolling bass, arp from bar 1, lead joins at bar 4
    return _techno(L, 128, dict(
        chords=[(45, "m"), (41, "M"), (48, "M"), (43, "M")],
        bass="xxXxxxXxxxXxxxXx", arp="0.1.2.1.0.1.2.4.", arp_from=1,
        lead="2...4...5...4.2.", lead_from=4, break_bar=3, pump=0.72, wet=0.22))


def zone_turbo_neon(L):
    # Dm Bb F C, syncopated bass, busy arp from the start, no lead: the cruise track
    return _techno(L, 128, dict(
        chords=[(50, "m"), (46, "M"), (53, "M"), (48, "M")],
        bass="x.xXx.xxx.xXx.xx", arp="01210121012301.2", arp_from=0,
        pump=0.65, pad_gain=0.3, wet=0.26, cutoff=600))


def boss_turbo_overdrive(L):
    # 160 BPM, Em F Em D, punishing octave bass, lead from the first bar
    return _techno(L, 160, dict(
        chords=[(40, "m"), (41, "M"), (40, "m"), (38, "M")],
        bass="xXxXxXxXxXxXxXxX", arp="0.2.1.2.0.2.4.2.", arp_from=0, arp_gain=0.2,
        lead="3...4...5...4...", lead_from=0, lead_gain=0.22, clap_from=0, closed_hats=True,
        kick_f=190, pump=0.8, cutoff=700, wet=0.14, delay=0.4))


# ---- darker, bass-led, industrial versions: _mid keeps some Le Matos shine, _dark goes all in
_IND_MID = dict(clank=(6, 14), clank_f=190, clank_gain=0.3, steam=10, steam_gain=0.18, chain=12, bed=0.07)
_IND_DARK = dict(clank=(2, 6, 10, 14), clank_always=(6, 14), clank_f=150, clank_gain=0.42, steam=10, steam_gain=0.26,
                 chain=12, bed=0.13)


def drive_mid(L):
    return _techno(L, 128, dict(
        chords=[(45, "m"), (46, "M"), (45, "m"), (43, "M")], bass="xxXxxxXxxxXxxxXx", bass_gain=0.62, reese=0.32,
        arp="0.1.2.1.0.1.2.4.", arp_from=2, arp_oct=1, arp_cut=2800, arp_gain=0.16,
        lead="2...4...5...4.2.", lead_from=6, lead_oct=2, lead_cut=3600, lead_gain=0.12, break_bar=3,
        pump=0.78, pad_gain=0.18, wet=0.2, delay_lp=2200, delay=0.4, ind=_IND_MID))


def drive_dark(L):
    return _techno(L, 128, dict(
        chords=[(45, "m"), (46, "M"), (45, "m"), (43, "M")], bass="xxXxxxXxxxXxxxXx", bass_gain=0.7, reese=0.5,
        reese_cut=520, cutoff=620, arp="0...1...0...2...", arp_from=4, arp_oct=1, arp_cut=1800, arp_gain=0.12,
        lead="", pump=0.82, pad_gain=0.14, wet=0.24, delay_lp=1500, delay=0.35, closed_hats=False, ind=_IND_DARK))


def neon_mid(L):
    return _techno(L, 128, dict(
        chords=[(50, "m"), (51, "M"), (50, "m"), (48, "M")], bass="x.xXx.xxx.xXx.xx", bass_gain=0.62, reese=0.3,
        arp="01210121012301.2", arp_from=0, arp_oct=1, arp_cut=2600, arp_gain=0.16, pump=0.74,
        pad_gain=0.2, wet=0.22, delay_lp=2200, delay=0.4, cutoff=600, ind=_IND_MID))


def neon_dark(L):
    return _techno(L, 128, dict(
        chords=[(50, "m"), (51, "M"), (50, "m"), (48, "M")], bass="x.xXx.xxx.xXx.xx", bass_gain=0.7, reese=0.5,
        reese_cut=500, cutoff=600, arp="0.1.0.2.0.1.0.2.", arp_from=2, arp_oct=1, arp_cut=1700, arp_gain=0.12,
        pump=0.8, pad_gain=0.14, wet=0.26, delay_lp=1500, delay=0.35, closed_hats=False, ind=_IND_DARK))


def overdrive_mid(L):
    return _techno(L, 160, dict(
        chords=[(40, "m"), (41, "M"), (40, "m"), (38, "M")], bass="xXxXxXxXxXxXxXxX", bass_gain=0.62, reese=0.34,
        arp="0.2.1.2.0.2.4.2.", arp_from=0, arp_oct=1, arp_cut=3000, arp_gain=0.14,
        lead="3...4...5...4...", lead_oct=2, lead_cut=3800, lead_gain=0.14, kick_f=190, pump=0.82, cutoff=700,
        wet=0.14, delay=0.3, delay_lp=2000, ind=dict(_IND_MID, clank_gain=0.34)))


def overdrive_dark(L):
    return _techno(L, 160, dict(
        chords=[(40, "m"), (41, "M"), (40, "m"), (38, "M")], bass="xXxXxXxXxXxXxXxX", bass_gain=0.7, reese=0.52,
        reese_cut=560, cutoff=700, arp="0...0...1...0...", arp_from=2, arp_oct=1, arp_cut=1800, arp_gain=0.12,
        lead="", kick_f=190, pump=0.86, wet=0.14, delay=0.25, delay_lp=1500, closed_hats=False,
        ind=dict(_IND_DARK, clank_f=130, clank_gain=0.46, bed=0.15)))


# ---- _blend: halfway between the first pass (bright) and _mid (dark, industrial)
_IND_BLEND = dict(clank=(6, 14), clank_f=200, clank_gain=0.2, steam=10, steam_gain=0.12, chain=12, bed=0.04)


def drive_blend(L):
    return _techno(L, 128, dict(
        chords=[(45, "m"), (41, "M"), (45, "m"), (43, "M")], bass="xxXxxxXxxxXxxxXx", bass_gain=0.58, reese=0.2,
        arp="0.1.2.1.0.1.2.4.", arp_from=1, arp_oct=2, arp_cut=3300, arp_gain=0.19,
        lead="2...4...5...4.2.", lead_from=4, lead_oct=3, lead_cut=4400, lead_gain=0.16, break_bar=3,
        pump=0.75, pad_gain=0.22, wet=0.22, delay_lp=2700, delay=0.45, ind=_IND_BLEND))


def neon_blend(L):
    return _techno(L, 128, dict(
        chords=[(50, "m"), (46, "M"), (50, "m"), (48, "M")], bass="x.xXx.xxx.xXx.xx", bass_gain=0.58, reese=0.2,
        arp="01210121012301.2", arp_from=0, arp_oct=2, arp_cut=3200, arp_gain=0.19, pump=0.7,
        pad_gain=0.26, wet=0.24, delay_lp=2700, delay=0.45, cutoff=600, ind=_IND_BLEND))


def overdrive_blend(L):
    return _techno(L, 160, dict(
        chords=[(40, "m"), (41, "M"), (40, "m"), (38, "M")], bass="xXxXxXxXxXxXxXxX", bass_gain=0.6, reese=0.2,
        arp="0.2.1.2.0.2.4.2.", arp_from=0, arp_oct=2, arp_cut=3400, arp_gain=0.17,
        lead="3...4...5...4...", lead_oct=3, lead_cut=4400, lead_gain=0.18, kick_f=190, pump=0.82, cutoff=700,
        wet=0.14, delay=0.35, delay_lp=2700, ind=dict(_IND_BLEND, clank_gain=0.24)))


LOOPS = {
    "zone_turbo_drive_blend": {"bpm": 128, "bars": 8, "render": drive_blend},
    "zone_turbo_neon_blend": {"bpm": 128, "bars": 8, "render": neon_blend},
    "boss_turbo_overdrive_blend": {"bpm": 160, "bars": 8, "render": overdrive_blend},
    "zone_turbo_drive_mid": {"bpm": 128, "bars": 8, "render": drive_mid},
    "zone_turbo_drive_dark": {"bpm": 128, "bars": 8, "render": drive_dark},
    "zone_turbo_neon_mid": {"bpm": 128, "bars": 8, "render": neon_mid},
    "zone_turbo_neon_dark": {"bpm": 128, "bars": 8, "render": neon_dark},
    "boss_turbo_overdrive_mid": {"bpm": 160, "bars": 8, "render": overdrive_mid},
    "boss_turbo_overdrive_dark": {"bpm": 160, "bars": 8, "render": overdrive_dark},
    "zone_turbo_drive": {"bpm": 128, "bars": 8, "render": zone_turbo_drive},
    "zone_turbo_neon": {"bpm": 128, "bars": 8, "render": zone_turbo_neon},
    "boss_turbo_overdrive": {"bpm": 160, "bars": 8, "render": boss_turbo_overdrive},
}
