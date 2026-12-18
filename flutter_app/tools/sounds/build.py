#!/usr/bin/env python3
"""Builds assets/sounds/<cue>.wav from a palette module.

  python3 tools/sounds/build.py                                           # light_palette, the app's set
  python3 tools/sounds/build.py --profile bulle --out /tmp/bulle          # its other voice, elsewhere
  python3 tools/sounds/build.py round_palette --out tools/sounds/aside/round     # the previous set, where it is kept
  python3 tools/sounds/build.py bubble_palette --out tools/sounds/aside/bubble   # app 2.0.0's
  python3 tools/sounds/build.py cute_palette --out tools/sounds/aside/cute       # the first

Without --out the files go to the app's assets, whatever the palette.

Each cue is trimmed of its leading silence, cut to its length with a
fade-out, brought to its level and written as 16-bit mono 44.1 kHz wav. The
level is a peak (PEAK_DB), or, for a palette that gives LOUD_DB, what the
ear gets (loudness below). Needs numpy only."""
import argparse
import sys
import wave
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
APP = HERE.parent.parent
OUT = APP / "assets" / "sounds"
SR = 44100
MAX_MS = {"tracker_open": 520, "tracker_close": 520, "tracker_create": 650}
PEAK_DB = {"press": -10.0, "drag_hover": -10.0, "select": -6.0, "step_next": -6.0, "step_prev": -6.0}
LEVEL_DB = -2.0  # the whole set, under the per-cue peaks (a profile may set its own)

sys.path.insert(0, str(HERE))
import importlib  # noqa: E402

ARGS = argparse.ArgumentParser(description=__doc__.split("\n")[0])
ARGS.add_argument("palette", nargs="?", default="light_palette")
ARGS.add_argument("--profile", help="a form of the palette (its PROFILES); default: the palette's own")
ARGS.add_argument("--out", type=Path, default=OUT, help="where the wavs go (default: the app's assets)")
A = ARGS.parse_args()
PALETTE = importlib.import_module(A.palette)
OUT = A.out
if hasattr(PALETTE, "PROFILES"):
    PROFILE = A.profile or PALETTE.DEFAULT
    if PROFILE not in PALETTE.PROFILES:
        sys.exit(f"build: {A.palette} has no profile '{PROFILE}' ({', '.join(PALETTE.PROFILES)})")
    PALETTE.use(PROFILE)
    LEVEL_DB = PALETTE.PROFILES[PROFILE]["level_db"]
elif A.profile:
    sys.exit(f"build: {A.palette} has no profiles")


LOUD_DB = getattr(PALETTE, "LOUD_DB", None)  # the palette sets its cues by loudness, not by peak
MAX_MS = getattr(PALETTE, "MAX_MS", MAX_MS)


def loudness(x: np.ndarray) -> float:
    """What the ear gets of a short cue, in dB under full scale: A-weighted,
    the loudest 50 ms. (A peak says little: at equal peaks a sine near 1 kHz
    is heard far louder than a click or than a low note; and the broadcast
    measure, LUFS, needs 400 ms, longer than most cues.)"""
    n = len(x) + SR // 20
    f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1e-9)
    f2 = f * f
    a = (12194.0 ** 2 * f2 * f2) / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194.0 ** 2)) * 10 ** (2.0 / 20)
    heard = np.fft.irfft(np.fft.rfft(x, n) * a, n)
    window = np.ones(SR // 20) / (SR // 20)
    return float(10 * np.log10(np.max(np.convolve(heard ** 2, window, "valid")) + 1e-12))


def shape(x: np.ndarray, cue: str) -> np.ndarray:
    # Leading silence off (−50 dBFS), 2 ms of grace before the first sound.
    peak = float(np.max(np.abs(x))) or 1.0
    loud = np.flatnonzero(np.abs(x) > peak * 10 ** (-50 / 20))
    start = max(0, loud[0] - int(SR * 0.002)) if len(loud) else 0
    x = x[start:]
    n = min(len(x), int(SR * MAX_MS.get(cue, 400) / 1000))
    x = x[:n].copy()
    fade = min(n, int(SR * 0.02))
    x[n - fade:] *= np.linspace(1, 0, fade, dtype=np.float32)
    if LOUD_DB is None:
        x *= 10 ** ((PEAK_DB.get(cue, -3.0) + LEVEL_DB) / 20) / (float(np.max(np.abs(x))) or 1.0)
        return x
    # A slow swell is still above -50 dB where it was trimmed: 2 ms bring it in from zero.
    rise = min(n, int(SR * 0.002))
    x[:rise] *= (0.5 - 0.5 * np.cos(np.pi * np.arange(rise) / rise)).astype(np.float32)
    x *= 10 ** ((LOUD_DB[cue] + LEVEL_DB - loudness(x)) / 20)
    if float(np.max(np.abs(x))) > 10 ** (-3 / 20):
        sys.exit(f"build: {cue} peaks above -3 dBFS at its level; lower LOUD_DB or change the cue")
    return x


def write(cue: str, x: np.ndarray):
    OUT.mkdir(parents=True, exist_ok=True)
    pcm = np.round(np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(str(OUT / f"{cue}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm)
    print(f"{cue}.wav  {len(x) * 1000 // SR} ms")


if __name__ == "__main__":
    for cue, x in PALETTE.render().items():
        write(cue, shape(x.astype(np.float32), cue))
