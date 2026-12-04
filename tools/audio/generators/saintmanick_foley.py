"""Saint Manick SFX, approaches C and D (staging only).

C  `_fol`: real CC0 foley recordings (impacts, punches, thwacks, voice grunts; tools/audio/samples/foley)
           layered with a synthesized sub. Names end in _fol.
D  `_ai`:  Stable Audio Open foley, generated locally (tools/audio/samples/ai_foley, seed 11), trimmed to
           the onset and tail. Names end in _ai. Every seed of every prompt also renders as ai_<prompt>_<seed>
           so the raw material can be auditioned.
"""
import glob
import os
import numpy as np
from functools import lru_cache
from audiolib import *
import audiolib as A

_HERE = os.path.dirname(os.path.abspath(__file__))
_FOLEY = os.path.join(_HERE, "..", "samples", "foley")
_KENNEY = os.path.join(_HERE, "..", "samples", "kenney")
_AI = os.path.join(_HERE, "..", "samples", "ai_foley")


def _env(t, tau):
    return np.exp(-t / tau)


@lru_cache(maxsize=None)
def _load(path):
    return A.decode_audio(path, channels=1)[:, 0]


def S(name, start=0.0, dur=None, gain=1.0, pitch=1.0, hp_hz=None, fade=0.012, folder=None):
    x = _load(os.path.join(folder or _FOLEY, name))
    i0 = int(start * SR)
    i1 = len(x) if dur is None else min(len(x), i0 + int(dur * SR))
    y = x[i0:i1].copy()
    if pitch != 1.0:
        n = int(len(y) / pitch)
        y = np.interp(np.linspace(0, len(y) - 1, n), np.arange(len(y)), y)
    if hp_hz:
        y = hp(y, hp_hz)
    f = min(len(y), int(fade * SR))
    if f:
        y[-f:] *= np.linspace(1, 0, f)
    return gain * y


def mix(*layers):
    L = [(l if isinstance(l, tuple) else (l, 0.0)) for l in layers]
    buf = np.zeros(max(int(a * SR) + len(s) for s, a in L))
    for s, a in L:
        place(buf, a, s)
    return buf


def sub(d, f0, f1, tau, g=1.0):
    t = tt(d)
    return g * np.sin(sweep(f0, f1, d, t_frac=0.4)) * _env(t, tau)


# ------------------------------------------------------------------ C: real CC0 foley
def hit_light():
    return mix(S("qubodupPunch02.ogg", 0, 0.28, 1.0), S("thwack-03.wav", 0, 0.16, 0.7), sub(0.12, 200, 75, 0.03, 0.5))


def hit_heavy():
    return mix(S("qubodupImpactMeat01.ogg", 0, 0.4, 1.0), S("qubodupPunch04.ogg", 0, 0.4, 0.8, pitch=0.8),
               S("qubodupImpactStone.ogg", 0, 0.3, 0.4, pitch=0.8), sub(0.32, 120, 36, 0.1, 1.0))


def land():
    return mix(S("thwack-05.wav", 0, 0.3, 1.0, pitch=0.8), sub(0.22, 95, 40, 0.07, 0.8))


def shield_break():
    return mix(S("glass_003.ogg", gain=1.0, pitch=0.85, folder=_KENNEY), S("qubodupImpactMetal.ogg", 0, 0.4, 0.8, pitch=1.2),
               (S("glass_003.ogg", gain=0.6, pitch=0.6, folder=_KENNEY), 0.07), sub(0.25, 160, 50, 0.07, 0.5))


def death_nick():
    return mix(S("grunt_2.wav", 0, 1.6, 1.0, pitch=0.85), (S("qubodupImpactMeat02.ogg", 0, 0.4, 0.8, pitch=0.8), 0.0),
               sub(0.9, 80, 28, 0.35, 0.8))


def enemy_death():
    return mix(S("death_5.ogg", 0, 0.9, 1.0, pitch=0.9), S("thwack-07.wav", 0, 0.3, 0.6), sub(0.25, 140, 45, 0.07, 0.6))


def nick_hurt():
    return mix(S("grunt_3.wav", 0, 0.7, 1.0), S("thwack-02.wav", 0, 0.2, 0.5), sub(0.15, 150, 60, 0.04, 0.3))


def boss_bar_appear():
    return mix(S("qubodupImpactMetal.ogg", 0, 0.5, 1.0, pitch=0.55), (S("qubodupImpactStone.ogg", 0, 0.5, 0.8, pitch=0.6), 0.02),
               sub(0.8, 70, 32, 0.3, 1.0))


_FOL = {"hit_light": hit_light, "hit_heavy": hit_heavy, "land": land, "shield_break": shield_break,
        "death_nick": death_nick, "enemy_death": enemy_death, "nick_hurt": nick_hurt, "boss_bar_appear": boss_bar_appear}


# ------------------------------------------------------------------ D: AI foley
def _ai(path, max_s=1.6, thresh_db=-35.0, tail_db=-48.0):
    x = _load(path)
    pk = np.abs(x).max()
    on = int(np.argmax(np.abs(x) > pk * 10 ** (thresh_db / 20)))
    y = x[max(0, on - int(0.004 * SR)):].copy()
    env = np.convolve(np.abs(y), np.ones(int(0.02 * SR)) / int(0.02 * SR), "same")
    idx = np.where(env > pk * 10 ** (tail_db / 20))[0]
    end = int(min(idx[-1] + 0.03 * SR, max_s * SR, len(y))) if len(idx) else len(y)
    y = y[:end]
    f = min(len(y), int(0.03 * SR))
    y[-f:] *= np.linspace(1, 0, f)
    return y


_AIMAP = {"hit_light": "punch_leather", "hit_heavy": "body_slam", "land": "boot_land", "dash": "sword_whoosh",
          "jump": "cloth_whoosh", "shield_break": "glass_shatter", "boss_bar_appear": "door_slam", "enemy_death": "elec_zap",
          "chain_rattle": "chain_rattle", "steam_hiss": "steam_hiss", "anvil_strike": "anvil_strike", "piston_thump": "piston_thump"}


_MAXS = {"hit_light": 0.35, "hit_heavy": 0.6, "land": 0.5, "dash": 0.5, "jump": 0.45, "shield_break": 1.0,
         "boss_bar_appear": 1.4, "enemy_death": 0.8, "chain_rattle": 1.2, "steam_hiss": 1.0, "anvil_strike": 1.2,
         "piston_thump": 0.8}


def _mk(path, max_s=1.6):
    return lambda: _ai(path, max_s=max_s, tail_db=-40.0)


SFX = {n + "_fol": f for n, f in _FOL.items()}
for game, prompt in _AIMAP.items():
    p = os.path.join(_AI, f"{prompt}_11.flac")
    if os.path.exists(p):
        SFX[game + "_ai"] = _mk(p, _MAXS.get(game, 1.0))
for p in sorted(glob.glob(os.path.join(_AI, "*.flac"))):
    SFX["ai_" + os.path.basename(p)[:-5]] = _mk(p)
SFX_LEVEL = {}
