#!/usr/bin/env python3
"""Killstreak sounds (#617-#620). Own work, CC0, no samples: python3 tools/gen_streak_sfx.py

  shield_up.wav     Crystal Shield on: four glass tones that climb into a chord
  shield_crack.wav  a shard comes off: a short glassy tick
  shield_break.wav  it breaks: a hard crack and a shower of glass
  meteor_launch.wav Meteor off the ground: a thump and a rush of air that climbs
  gravity_pull.wav  Gravity Bomb down and pulling: a hum that climbs and throbs faster until the blast (2 s)
  meteor_fall.wav   Meteor on its way down: a whistle and a roar that swell until it lands (0.55 s)
  blackout.wav      Blackout: a hum that sinks away, with a crackle of static on top

Deterministic (fixed seeds), mono 44.1 kHz 16-bit, stdlib only. The helpers are gen_unknown_sfx's.
"""

import math
import random

from gen_unknown_sfx import SR, TAU, fade, highpass, lowpass, noise_burst, normalize, put, room, sine_burst, write_wav


def glass(freq: float, length: float, decay: float, amp: float) -> list[float]:
    """A struck bit of glass: a tone with the crooked overtones of a bar."""
    y = [0.0] * int(length * SR)
    for ratio, share, short in ((1.0, 1.0, 1.0), (2.76, 0.5, 0.55), (5.4, 0.28, 0.3)):
        put(y, 0.0, sine_burst(freq * ratio, length, decay * short, amp * share))
    return y


def shield_up() -> list[float]:
    y = [0.0] * int(0.9 * SR)
    for i, f in enumerate((784.0, 988.0, 1175.0, 1568.0)):
        put(y, 0.07 * i, glass(f, 0.7, 0.20, 0.6))
    put(y, 0.0, noise_burst(random.Random(6171), 0.35, 0.10, 0.12, hp=4000.0))
    return room(fade(y, 2.0, 80.0))


def shield_crack() -> list[float]:
    rng = random.Random(6172)
    y = noise_burst(rng, 0.09, 0.008, 0.7, hp=2500.0)
    put(y, 0.0, glass(2350.0, 0.16, 0.030, 0.8))
    put(y, 0.022, glass(3100.0, 0.12, 0.022, 0.5))
    return fade(y, 0.5, 30.0)


def shield_break() -> list[float]:
    rng = random.Random(6173)
    y = [0.0] * int(1.0 * SR)
    put(y, 0.0, noise_burst(rng, 0.25, 0.035, 1.0, hp=900.0))
    put(y, 0.0, sine_burst(210.0, 0.18, 0.040, 0.9, drop_to=80.0))
    for _ in range(26): # the shower: thinner and softer as it goes
        t = 0.02 + rng.random() ** 1.8 * 0.6
        put(y, t, glass(rng.uniform(1500.0, 4300.0), 0.2, rng.uniform(0.02, 0.06), 0.42 * (1.0 - t)))
    return room(fade(y, 0.5, 120.0), ((0.030, 0.18), (0.075, 0.08)))


def blackout() -> list[float]:
    rng = random.Random(6181)
    length = 1.1
    out = []
    phase = 0.0
    for i in range(int(length * SR)):
        t = i / SR
        phase += TAU * (46.0 + 300.0 * math.exp(-t / 0.28)) / SR
        hum = math.sin(phase) + 0.45 * math.sin(2.0 * phase) + 0.25 * math.sin(3.0 * phase)
        out.append(hum * 0.6 * math.exp(-t / 0.55))
    static = highpass(lowpass([rng.uniform(-1.0, 1.0) for _ in out], 6000.0), 1200.0)
    gate = 0.0
    for i in range(len(out)): # the crackle drops in and out every 18 ms
        if i % int(0.018 * SR) == 0:
            gate = rng.choice((0.0, 0.0, 0.5, 1.0))
        out[i] += static[i] * gate * 0.55 * max(1.0 - i / SR / 0.8, 0.0)
    return fade(out, 3.0, 150.0)


def meteor_launch() -> list[float]:
    rng = random.Random(6191)
    n = int(1.0 * SR)
    air = lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 2600.0)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        phase += TAU * (90.0 + 520.0 * min(t / 0.45, 1.0) ** 1.5) / SR
        env = min(t / 0.03, 1.0) * math.exp(-max(t - 0.25, 0.0) / 0.22)
        out.append((air[i] * 1.5 + 0.28 * math.sin(phase) + 0.12 * math.sin(2.01 * phase)) * env)
    put(out, 0.0, sine_burst(120.0, 0.3, 0.07, 1.1, drop_to=42.0))
    put(out, 0.0, noise_burst(rng, 0.2, 0.03, 0.7, hp=700.0))
    return room(fade(out, 1.0, 120.0))


def meteor_fall() -> list[float]:
    rng = random.Random(6192)
    n = int(0.62 * SR)
    air = lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 1500.0)
    out = []
    phase = 0.0
    for i in range(n):
        x = min(i / SR / 0.55, 1.0)
        phase += TAU * (1500.0 - 1050.0 * x * x) / SR
        env = 0.15 + 0.85 * x * x
        flutter = 0.75 + 0.25 * math.sin(TAU * 31.0 * i / SR)
        out.append((air[i] * 1.9 * flutter + 0.30 * math.sin(phase) + 0.10 * math.sin(2.0 * phase)) * env)
    return fade(out, 6.0, 60.0)


def gravity_pull() -> list[float]:
    rng = random.Random(6201)
    length = 2.05
    n = int(length * SR)
    air = lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 900.0)
    out = []
    phase = 0.0
    beat = 0.0
    for i in range(n):
        x = i / n
        phase += TAU * (48.0 + 150.0 * x ** 2.2) / SR
        beat += TAU * (4.0 + 15.0 * x * x) / SR # it throbs faster as the blast comes closer
        tone = math.sin(phase) + 0.5 * math.sin(2.0 * phase) + 0.3 * math.sin(3.02 * phase) + 0.12 * math.sin(8.0 * phase)
        out.append((tone * 0.5 + air[i] * 2.0) * (0.35 + 0.65 * x) * (0.7 + 0.3 * math.sin(beat)))
    put(out, 0.0, sine_burst(150.0, 0.2, 0.05, 1.0, drop_to=60.0))
    put(out, 0.0, glass(1250.0, 0.25, 0.05, 0.35))
    return fade(out, 1.0, 40.0)


FILES = {
    "shield_up.wav": (shield_up, -6.0),
    "shield_crack.wav": (shield_crack, -6.0),
    "shield_break.wav": (shield_break, -3.0),
    "blackout.wav": (blackout, -5.0),
    "meteor_launch.wav": (meteor_launch, -4.0),
    "meteor_fall.wav": (meteor_fall, -4.0),
    "gravity_pull.wav": (gravity_pull, -4.0),
}


def main() -> None:
    for name, (fn, peak_db) in FILES.items():
        x = normalize(fn(), peak_db)
        write_wav(name, x)
        print("%-18s %.2f s  peak %.1f dB" % (name, len(x) / SR, peak_db))


if __name__ == "__main__":
    main()
