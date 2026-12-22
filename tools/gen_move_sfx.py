#!/usr/bin/env python3
"""Movement sounds (#594). Own work, CC0, no samples: python3 tools/gen_move_sfx.py

  move_jump.wav      push-off: a soft low thump and a bit of cloth
  move_walljump.wav  a kick off the wall: harder thump, shoe scuff, then air
  move_dive.wav      a body through the air: a swell of air with cloth flutter, no scrape
  wallrun_loop.wav   four quick soft steps along a wall, loops for as long as the run lasts
  slide_loop.wav     cloth and soles over stone, loops; the game sets volume and pitch by speed

Deterministic (fixed seeds), mono 44.1 kHz 16-bit, stdlib only. The helpers are gen_unknown_sfx's.
"""

import math
import random

from gen_unknown_sfx import SR, TAU, fade, highpass, lowpass, noise_burst, normalize, put, room, sine_burst, write_wav


def band(rng: random.Random, length: float, low: float, high: float) -> list[float]:
    raw = [rng.uniform(-1.0, 1.0) for _ in range(int(length * SR))]
    return lowpass(lowpass(highpass(raw, low), high), high * 1.6)


def seamless(x: list[float], length: float) -> list[float]:
    """Folds the tail past `length` over the start (equal power), so the end runs into the beginning."""
    n = int(length * SR)
    over = len(x) - n
    out = x[:n]
    for i in range(over):
        k = i / over
        out[i] = x[i] * math.sin(k * math.pi / 2) + x[n + i] * math.cos(k * math.pi / 2)
    return out


def jump() -> list[float]:
    rng = random.Random(5941)
    y = [0.0] * int(0.18 * SR)
    put(y, 0.0, sine_burst(120.0, 0.12, 0.030, 0.8, drop_to=70.0, attack=0.004))
    put(y, 0.0, noise_burst(rng, 0.05, 0.010, 0.35, cutoff=1800.0))
    cloth = band(rng, 0.16, 700.0, 2600.0)
    put(y, 0.01, [v * math.sin(math.pi * i / len(cloth)) ** 2 * 0.55 for i, v in enumerate(cloth)])
    return fade(y, 2.0, 25.0)


def walljump() -> list[float]:
    rng = random.Random(5942)
    y = [0.0] * int(0.30 * SR)
    put(y, 0.0, sine_burst(170.0, 0.14, 0.032, 1.0, drop_to=62.0))
    put(y, 0.0, sine_burst(520.0, 0.06, 0.014, 0.35))
    put(y, 0.004, noise_burst(rng, 0.10, 0.022, 0.8, cutoff=2600.0, hp=300.0))
    air = band(rng, 0.24, 500.0, 2200.0)
    put(y, 0.05, [v * math.sin(math.pi * (i / len(air)) ** 0.7) ** 2 * 0.6 for i, v in enumerate(air)])
    return room(fade(y, 1.0, 40.0), ((0.030, 0.12),))


def dive() -> list[float]:
    rng = random.Random(5943)
    length = 0.46
    low = band(rng, length, 180.0, 700.0)
    mid = band(rng, length, 600.0, 2400.0)
    out = []
    for i in range(int(length * SR)):
        t = i / SR
        env = math.sin(math.pi * (t / length) ** 0.55) ** 1.6
        sweep = math.sin(math.pi * (t / length) ** 0.7)
        flutter = 0.78 + 0.22 * math.sin(TAU * (21.0 - 12.0 * t) * t)
        out.append((low[i] * 1.3 + mid[i] * sweep) * env * flutter)
    return fade(out, 6.0, 60.0)


def wallrun_loop() -> list[float]:
    rng = random.Random(5944)
    length = 0.84
    y = [v * 0.10 for v in band(rng, length + 0.12, 400.0, 1800.0)] # the sleeve along the wall
    y = seamless(y, length)
    for k in range(4):
        f = 1.0 + 0.06 * (-1) ** k + rng.uniform(-0.03, 0.03)
        step: list[float] = []
        put(step, 0.0, sine_burst(150.0 * f, 0.09, 0.020, 0.7, drop_to=80.0, attack=0.002))
        put(step, 0.0, noise_burst(rng, 0.07, 0.014, 0.6, cutoff=1900.0 * f, hp=250.0))
        put(step, 0.018, noise_burst(rng, 0.06, 0.018, 0.22, cutoff=3000.0, hp=700.0))
        put(y, 0.02 + k * length / 4.0, fade(step, 0.5, 15.0))
    return y[:int(length * SR)]


def slide_loop() -> list[float]:
    rng = random.Random(5945)
    length = 1.5
    low = seamless(band(rng, length + 0.25, 160.0, 620.0), length)
    mid = seamless(band(rng, length + 0.25, 520.0, 2300.0), length)
    # Grit: slow random swells between whole-loop sines, so nothing beats like a motor.
    waves = [(rng.randint(4, 23), rng.uniform(0.0, TAU), rng.uniform(0.05, 0.12)) for _ in range(7)]
    out = []
    for i in range(len(mid)):
        t = i / SR / length
        grit = 0.75 + sum(a * math.sin(TAU * f * t + ph) for f, ph, a in waves)
        out.append((low[i] * 1.2 + mid[i]) * grit)
    return out


FILES = {
    "move_jump.wav": (jump, -8.0),
    "move_walljump.wav": (walljump, -6.0),
    "move_dive.wav": (dive, -8.0),
    "wallrun_loop.wav": (wallrun_loop, -8.0),
    "slide_loop.wav": (slide_loop, -9.0),
}


def main() -> None:
    for name, (fn, peak_db) in FILES.items():
        x = normalize(fn(), peak_db)
        write_wav(name, x)
        rms = math.sqrt(sum(v * v for v in x) / len(x))
        print("%-20s %.2f s  peak %.1f dB  rms %.1f dB" % (name, len(x) / SR, peak_db, 20.0 * math.log10(rms)))


if __name__ == "__main__":
    main()
