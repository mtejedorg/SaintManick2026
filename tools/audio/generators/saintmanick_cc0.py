"""Saint Manick SFX, approach B: CC0 samples (Kenney, tools/audio/samples/kenney) layered with a
synthesized sub body, trimmed, pitched and enveloped here. Names end in _cc0 (staging only).
Sources and licences: tools/audio/samples/kenney/SOURCES.txt.
"""
import os
import numpy as np
from functools import lru_cache
from audiolib import *
import audiolib as A

_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "samples", "kenney")


def _env(t, tau):
    return np.exp(-t / tau)


@lru_cache(maxsize=None)
def _load(name):
    return A.decode_audio(os.path.join(_DIR, name), channels=1)[:, 0]


def S(name, start=0.0, dur=None, gain=1.0, pitch=1.0, hp_hz=None, fade=0.01):
    """a slice of a sample: start/dur in seconds of the source, pitch as a speed ratio."""
    x = _load(name)
    i0 = int(start * SR)
    i1 = len(x) if dur is None else min(len(x), i0 + int(dur * SR))
    y = x[i0:i1]
    if pitch != 1.0:
        n = int(len(y) / pitch)
        y = np.interp(np.linspace(0, len(y) - 1, n), np.arange(len(y)), y)
    if hp_hz:
        y = hp(y, hp_hz)
    f = min(len(y), int(fade * SR))
    if f:
        y = y.copy(); y[-f:] *= np.linspace(1, 0, f)
    return gain * y


def mix(*layers):
    """layers: (signal, start_s) or signal. Sum into one buffer."""
    L = []
    for l in layers:
        s, at = l if isinstance(l, tuple) else (l, 0.0)
        L.append((s, at))
    n = max(int(a * SR) + len(s) for s, a in L)
    buf = np.zeros(n)
    for s, a in L:
        place(buf, a, s)
    return buf


def sub(d, f0, f1, tau, g=1.0):
    t = tt(d)
    return g * np.sin(sweep(f0, f1, d, t_frac=0.4)) * _env(t, tau)


def hit_light():
    return mix(S("knifeSlice2.ogg", 0.0, 0.2, 1.0, hp_hz=200), sub(0.12, 220, 80, 0.03, 0.7),
               S("metalClick.ogg", 0.0, 0.1, 0.35, pitch=1.3))


def hit_heavy():
    return mix(S("chop.ogg", 0.0, 0.24, 1.0), sub(0.3, 130, 36, 0.09, 1.1),
               S("metalClick.ogg", 0.0, 0.35, 0.6, pitch=0.7), S("metalPot1.ogg", 0.0, 0.3, 0.25, pitch=0.8))


def combo_tick():
    return mix(S("tick_001.ogg", gain=1.0, pitch=1.4), (S("bong_001.ogg", 0, 0.1, 0.4, pitch=2.0), 0.005))


def dash():
    return mix(S("phaserUp3.mp3", 0.0, 0.22, 0.8, pitch=1.2), S("knifeSlice.ogg", 0.0, 0.2, 0.5, pitch=1.4, hp_hz=800))


def jump():
    return mix(S("phaseJump1.mp3", 0.0, 0.16, 0.9, pitch=1.2), sub(0.12, 160, 300, 0.05, 0.3))


def land():
    return mix(S("footstep08.ogg", 0.0, 0.22, 1.0, pitch=0.85), sub(0.2, 100, 40, 0.06, 0.9))


def shield_break():
    return mix(S("glass_003.ogg", gain=1.0, pitch=0.8), (S("glitch_002.ogg", gain=0.8), 0.0),
               S("metalClick.ogg", 0.0, 0.4, 0.5, pitch=1.6), (S("glass_003.ogg", gain=0.6, pitch=0.55), 0.08))


def death_nick():
    return mix(S("lowDown.mp3", 0.0, 0.7, 1.0, pitch=0.8),
               S("phaserDown2.mp3", 0.0, 0.26, 0.6, pitch=0.7), sub(0.9, 80, 28, 0.35, 0.9))


def enemy_death():
    return mix(S("zapThreeToneDown.mp3", 0.0, 0.4, 0.9, pitch=1.15), S("zap1.mp3", 0.0, 0.25, 0.5, pitch=1.3),
               sub(0.2, 150, 50, 0.06, 0.5))


def boss_bar_appear():
    return mix(S("powerUp5.mp3", 0.0, 0.37, 0.8, pitch=0.6), (S("metalPot1.ogg", 0.0, 0.7, 0.8, pitch=0.7), 0.35),
               sub(0.7, 60, 90, 0.4, 0.5))


def ui_confirm():
    return S("confirmation_002.ogg", 0.0, 0.32, 1.0)


def ui_cancel():
    return S("error_003.ogg", 0.0, 0.3, 1.0)


_FN = {"hit_light": hit_light, "hit_heavy": hit_heavy, "combo_tick": combo_tick, "dash": dash, "jump": jump,
       "land": land, "shield_break": shield_break, "death_nick": death_nick, "enemy_death": enemy_death,
       "boss_bar_appear": boss_bar_appear, "ui_confirm": ui_confirm, "ui_cancel": ui_cancel}
SFX = {n + "_cc0": f for n, f in _FN.items()}
SFX_LEVEL = {"combo_tick_cc0": -21.0, "ui_confirm_cc0": -18.0, "ui_cancel_cc0": -18.0}
