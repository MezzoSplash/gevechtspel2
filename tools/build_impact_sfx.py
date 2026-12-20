#!/usr/bin/env python3
"""Bullet impact sounds per surface (#528 point 3), from Kenney Impact Sounds (CC0, see CREDITS.md).

Usage: python3 tools/build_impact_sfx.py <src_dir>
<src_dir> holds the unpacked download kenney_impact/Audio/ (https://kenney.nl/assets/impact-sounds).
Needs ffmpeg and numpy. Writes impact_{stone,metal,wood}_{0,1,2}.wav (mono 44.1 kHz 16-bit) into
assets/sounds/. Kept apart from build_sfx.py so it runs without the firearm library.
"""
import os
import subprocess
import sys
import wave

import numpy as np

SR = 44100
SRC = os.path.join(sys.argv[1] if len(sys.argv) > 1 else ".", "kenney_impact", "Audio")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")

# surface: (Kenney files, high-pass Hz, length s, peak dBFS)
SETS = {
    "stone": (["impactMining_001", "impactMining_002", "impactMining_003"], 400, 0.22, -3.0),
    "metal": (["impactMetal_light_000", "impactMetal_light_001", "impactMetal_light_002"], 300, 0.26, -3.0),
    "wood": (["impactPlank_medium_000", "impactPlank_medium_001", "impactPlank_medium_002"], 120, 0.20, -3.0),
}


def load(path, hp):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-af", f"highpass=f={hp}", "-ac", "1", "-ar", str(SR),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)


def cut(x, length):
    # Start 2 ms before the first sample above 5 % of the peak, then a fade-out over the last 60 %.
    start = max(int(np.argmax(np.abs(x) > np.abs(x).max() * 0.05)) - int(0.002 * SR), 0)
    n = int(length * SR)
    y = np.zeros(n)
    seg = x[start:start + n]
    y[:len(seg)] = seg
    fade = int(n * 0.6)
    y[n - fade:] *= np.linspace(1.0, 0.0, fade) ** 2
    y[:32] *= np.linspace(0.0, 1.0, 32)
    return y


def write(name, y, peak_db):
    y = y / max(np.abs(y).max(), 1e-9) * 10 ** (peak_db / 20.0)
    with wave.open(os.path.join(OUT, name), "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(y, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{name:20s} {len(y) / SR:.2f}s")


for surface, (files, hp, length, peak) in SETS.items():
    for i, f in enumerate(files):
        write(f"impact_{surface}_{i}.wav", cut(load(os.path.join(SRC, f + ".ogg"), hp), length), peak)
