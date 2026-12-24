#!/usr/bin/env python3
"""Hit sounds and the empty gun (#628). Own work, CC0, no samples: python3 tools/gen_hit_sfx.py

  hit_body_0..3.wav    a round in a body: a hard smack over a short, low knock
  hit_head_0..1.wav    a headshot: a crack and two high crystal tones that ring on
  hit_armor_0..1.wav   the armour takes it: a dry tick on a plate, without the low end
  hit_kill.wav         a kill, on top of the hit: a drop with a snap
  hit_kill_head.wav    the same drop for a headshot kill, with the crystal breaking over it
  melee_hit_0..1.wav   the gun butt or the hands land: blunt
  knife_flesh_0..1.wav the shank or the throwing knife lands: a slice and a thump
  knife_stick.wav      the throwing knife in a wall
  last_<type>.wav      the last round has left: the bolt or slide stays open, the cylinder turns, the belt ends.
                       It starts LAST_AT after the shot, or the shot itself would hide it.
  dry_<type>.wav       the trigger on an empty gun
  mag_low.wav          a hollow tick under the last few rounds

A hit sound has to start at once (no silence in front, tools/check_hit_sfx measures it) and to come
through your own SMG and LMG, so the weight sits around 1.5-4 kHz, where the ear is sharp.
Deterministic (fixed seeds), mono 44.1 kHz 16-bit, stdlib only. The helpers are gen_unknown_sfx's.
"""

import math
import random

from gen_streak_sfx import glass
from gen_unknown_sfx import SR, fade, lowpass, noise_burst, normalize, put, sine_burst, write_wav

HIT_DB = -3.0
MECH_DB = -6.0
LAST_AT = 0.055 # s


def drive(samples: list[float], amount: float) -> list[float]:
    """Soft clipping: short sounds get louder and rounder without a higher peak."""
    return [math.tanh(v * amount) for v in samples]


def hit_body(i: int) -> list[float]:
    rng = random.Random(7000 + i)
    tone = (1.0, 0.92, 1.07, 0.97)[i]
    y = [0.0] * int(0.13 * SR)
    put(y, 0.0, noise_burst(rng, 0.05, 0.0070, 2.2, cutoff=6500.0, hp=1500.0))
    put(y, 0.0, sine_burst(2300.0 * tone, 0.06, 0.012, 1.0, drop_to=1350.0 * tone, attack=0.0002))
    put(y, 0.0, sine_burst(1000.0 * tone, 0.07, 0.014, 0.8, drop_to=560.0 * tone, attack=0.0004))
    put(y, 0.0, sine_burst(230.0 * tone, 0.12, 0.024, 0.42, drop_to=105.0 * tone, attack=0.0008))
    put(y, 0.011 + 0.002 * i, noise_burst(rng, 0.03, 0.006, 0.35, cutoff=4200.0, hp=900.0))
    return fade(drive(y, 1.5), 0.1, 30.0)


def hit_head(i: int) -> list[float]:
    rng = random.Random(7010 + i)
    tone = (1.0, 1.06)[i]
    y = [0.0] * int(0.24 * SR)
    put(y, 0.0, noise_burst(rng, 0.04, 0.0035, 1.1, hp=3200.0))
    put(y, 0.0, sine_burst(3150.0 * tone, 0.22, 0.040, 0.80, attack=0.0002))
    put(y, 0.0, sine_burst(4720.0 * tone, 0.18, 0.026, 0.50, attack=0.0002))
    put(y, 0.014, sine_burst(6300.0 * tone, 0.10, 0.016, 0.22, attack=0.0002))
    put(y, 0.0, sine_burst(260.0, 0.08, 0.018, 0.35, drop_to=130.0, attack=0.0005))
    return fade(drive(y, 1.2), 0.1, 50.0)


def hit_armor(i: int) -> list[float]:
    rng = random.Random(7020 + i)
    tone = (1.0, 0.93)[i]
    y = [0.0] * int(0.11 * SR)
    put(y, 0.0, noise_burst(rng, 0.03, 0.0025, 0.9, cutoff=7000.0, hp=1800.0))
    for freq, decay, amp in ((1480.0, 0.024, 0.9), (2210.0, 0.018, 0.65), (3390.0, 0.011, 0.35)):
        put(y, 0.0, sine_burst(freq * tone, 0.10, decay, amp, attack=0.0002))
    put(y, 0.018, sine_burst(1910.0 * tone, 0.06, 0.009, 0.35, attack=0.0002)) # the plate rattles once
    return fade(drive(y, 1.3), 0.1, 30.0)


def kill_drop(rng: random.Random) -> list[float]:
    y = [0.0] * int(0.42 * SR)
    put(y, 0.0, noise_burst(rng, 0.08, 0.010, 0.9, cutoff=5000.0, hp=700.0))
    put(y, 0.0, sine_burst(880.0, 0.20, 0.040, 0.75, drop_to=260.0, attack=0.0005))
    put(y, 0.0, sine_burst(170.0, 0.38, 0.095, 1.05, drop_to=52.0, attack=0.0008))
    put(y, 0.070, sine_burst(1150.0, 0.16, 0.030, 0.55, drop_to=620.0, attack=0.0005)) # the second, lower knock
    put(y, 0.070, noise_burst(rng, 0.05, 0.008, 0.45, cutoff=4500.0, hp=900.0))
    return y


def hit_kill() -> list[float]:
    return fade(drive(kill_drop(random.Random(7030)), 1.6), 0.1, 90.0)


def hit_kill_head() -> list[float]:
    rng = random.Random(7031)
    y = drive(kill_drop(rng), 1.5)
    put(y, 0.0, noise_burst(rng, 0.10, 0.014, 0.55, hp=3000.0))
    for t, freq in ((0.030, 2620.0), (0.062, 3490.0), (0.100, 2090.0), (0.128, 3110.0), (0.170, 2350.0)):
        put(y, t, glass(freq * rng.uniform(0.98, 1.02), 0.16, 0.030, 0.42 * (1.0 - t * 2.5)))
    return fade(y, 0.1, 90.0)


def melee_hit(i: int) -> list[float]:
    rng = random.Random(7040 + i)
    tone = (1.0, 0.9)[i]
    y = [0.0] * int(0.26 * SR)
    put(y, 0.0, noise_burst(rng, 0.10, 0.014, 1.6, cutoff=2600.0, hp=300.0))
    put(y, 0.0, sine_burst(165.0 * tone, 0.24, 0.055, 1.2, drop_to=62.0, attack=0.0008))
    put(y, 0.0, sine_burst(480.0 * tone, 0.08, 0.018, 0.6, drop_to=240.0, attack=0.0005))
    put(y, 0.022, noise_burst(rng, 0.07, 0.013, 0.6, cutoff=3800.0, hp=700.0))
    return fade(drive(y, 1.6), 0.1, 70.0)


def knife_flesh(i: int) -> list[float]:
    rng = random.Random(7050 + i)
    tone = (1.0, 1.08)[i]
    y = [0.0] * int(0.26 * SR)
    put(y, 0.0, noise_burst(rng, 0.05, 0.006, 1.2, hp=2500.0))
    slice_ = noise_burst(rng, 0.09, 0.05, 1.0, cutoff=7500.0, hp=2600.0)
    put(y, 0.006, [v * math.sin(math.pi * k / len(slice_)) for k, v in enumerate(slice_)], 0.8)
    put(y, 0.0, sine_burst(3900.0 * tone, 0.07, 0.016, 0.22, attack=0.0002)) # the blade
    put(y, 0.012, sine_burst(190.0 * tone, 0.20, 0.045, 1.0, drop_to=75.0, attack=0.001))
    put(y, 0.012, noise_burst(rng, 0.08, 0.018, 0.9, cutoff=1500.0, hp=250.0))
    return fade(drive(y, 1.4), 0.1, 60.0)


def knife_stick() -> list[float]:
    rng = random.Random(7060)
    y = [0.0] * int(0.36 * SR)
    put(y, 0.0, noise_burst(rng, 0.05, 0.007, 1.2, cutoff=6000.0, hp=900.0))
    put(y, 0.0, sine_burst(340.0, 0.10, 0.022, 0.9, drop_to=170.0, attack=0.0005))
    for i in range(int(0.33 * SR)): # the blade quivers
        t = i / SR
        ring = math.sin(2.0 * math.pi * 1830.0 * t) + 0.5 * math.sin(2.0 * math.pi * 3020.0 * t)
        y[i] += ring * 0.30 * math.exp(-t / 0.07) * (0.6 + 0.4 * math.sin(2.0 * math.pi * 34.0 * t))
    return fade(drive(y, 1.2), 0.1, 90.0)


# --- the empty gun ---------------------------------------------------------------------------------


def clack(rng: random.Random, freq: float, weight: float, ring: float) -> list[float]:
    """Two bits of metal meeting: `freq` sets the size, `weight` the low knock, `ring` the tail (s)."""
    y = [0.0] * int((0.05 + ring * 4.0) * SR)
    put(y, 0.0, noise_burst(rng, 0.03, 0.0030, 1.0, cutoff=8000.0, hp=freq * 0.6))
    for ratio, amp, short in ((1.0, 0.8, 1.0), (1.53, 0.5, 0.7), (2.71, 0.3, 0.45)):
        put(y, 0.0, sine_burst(freq * ratio, ring * 4.0, ring * short, amp, attack=0.0002))
    put(y, 0.0, sine_burst(freq * 0.16, 0.05, 0.012, weight, attack=0.0005))
    return y


def parts(seed: int, *steps: tuple[float, float, float, float, float]) -> list[float]:
    """A row of clacks: (at s, freq, weight, ring, gain) each."""
    rng = random.Random(seed)
    y: list[float] = [0.0] * int(0.05 * SR)
    for at, freq, weight, ring, gain in steps:
        put(y, at, clack(rng, freq, weight, ring), gain)
    return fade(drive(y, 1.2), 0.1, 25.0)


def last(seed: int, *steps: tuple[float, float, float, float, float]) -> list[float]:
    return [0.0] * int(LAST_AT * SR) + parts(seed, *steps)


FILES = {
    "hit_body_0.wav": (lambda: hit_body(0), HIT_DB),
    "hit_body_1.wav": (lambda: hit_body(1), HIT_DB),
    "hit_body_2.wav": (lambda: hit_body(2), HIT_DB),
    "hit_body_3.wav": (lambda: hit_body(3), HIT_DB),
    "hit_head_0.wav": (lambda: hit_head(0), HIT_DB),
    "hit_head_1.wav": (lambda: hit_head(1), HIT_DB),
    "hit_armor_0.wav": (lambda: hit_armor(0), HIT_DB),
    "hit_armor_1.wav": (lambda: hit_armor(1), HIT_DB),
    "hit_kill.wav": (hit_kill, HIT_DB),
    "hit_kill_head.wav": (hit_kill_head, HIT_DB),
    "melee_hit_0.wav": (lambda: melee_hit(0), HIT_DB),
    "melee_hit_1.wav": (lambda: melee_hit(1), HIT_DB),
    "knife_flesh_0.wav": (lambda: knife_flesh(0), HIT_DB),
    "knife_flesh_1.wav": (lambda: knife_flesh(1), HIT_DB),
    "knife_stick.wav": (knife_stick, HIT_DB),
    # The slide slams back and stays there: one bright clack, the catch right behind it.
    "last_pistol.wav": (lambda: last(7101, (0.0, 1900.0, 0.5, 0.012, 1.0), (0.028, 2700.0, 0.2, 0.010, 0.6)), MECH_DB),
    "last_rifle.wav": (lambda: last(7102, (0.0, 1250.0, 0.9, 0.016, 1.0), (0.036, 1800.0, 0.4, 0.014, 0.7)), MECH_DB),
    # Later than the others: the PPSh rings on longer.
    "last_smg.wav": (lambda: last(7103, (0.030, 2650.0, 0.3, 0.013, 1.0), (0.058, 1900.0, 0.4, 0.015, 0.9)), MECH_DB),
    # The end of the belt runs through and the links fall out.
    "last_lmg.wav": (lambda: last(7104, (0.0, 780.0, 1.2, 0.020, 1.0), (0.055, 2300.0, 0.1, 0.010, 0.45),
        (0.088, 2650.0, 0.1, 0.010, 0.38), (0.130, 2150.0, 0.1, 0.012, 0.30), (0.185, 2480.0, 0.1, 0.012, 0.20)), MECH_DB),
    "last_sniper.wav": (lambda: last(7105, (0.0, 980.0, 1.0, 0.022, 1.0), (0.060, 1500.0, 0.5, 0.030, 0.75)), MECH_DB),
    # The cylinder turns on to a spent chamber: two small clicks, no slam.
    "last_revolver.wav": (lambda: last(7106, (0.030, 2400.0, 0.2, 0.008, 0.7), (0.085, 1700.0, 0.4, 0.012, 1.0)), MECH_DB),
    "last_shotgun.wav": (lambda: last(7107, (0.0, 820.0, 1.3, 0.018, 1.0), (0.070, 1050.0, 1.0, 0.016, 0.9)), MECH_DB),
    "dry_pistol.wav": (lambda: parts(7111, (0.0, 2500.0, 0.3, 0.007, 1.0), (0.016, 3300.0, 0.0, 0.005, 0.35)), MECH_DB),
    "dry_rifle.wav": (lambda: parts(7112, (0.0, 1700.0, 0.5, 0.009, 1.0), (0.021, 2600.0, 0.0, 0.012, 0.30)), MECH_DB),
    "dry_smg.wav": (lambda: parts(7113, (0.0, 2100.0, 0.3, 0.006, 1.0), (0.013, 2900.0, 0.0, 0.006, 0.45)), MECH_DB),
    "dry_lmg.wav": (lambda: parts(7114, (0.0, 1050.0, 1.0, 0.013, 1.0), (0.026, 1900.0, 0.1, 0.010, 0.35)), MECH_DB),
    "dry_sniper.wav": (lambda: parts(7115, (0.0, 1900.0, 0.4, 0.018, 1.0), (0.010, 3700.0, 0.0, 0.012, 0.25)), MECH_DB),
    "dry_revolver.wav": (lambda: parts(7116, (0.0, 2900.0, 0.1, 0.006, 0.5), (0.034, 1500.0, 0.7, 0.010, 1.0)), MECH_DB),
    "dry_shotgun.wav": (lambda: parts(7117, (0.0, 1150.0, 1.0, 0.012, 1.0), (0.019, 2200.0, 0.0, 0.007, 0.30)), MECH_DB),
    "mag_low.wav": (lambda: fade(lowpass(parts(7120, (0.0, 1150.0, 0.8, 0.010, 1.0)), 3000.0), 0.1, 15.0), MECH_DB),
}


def main() -> None:
    for name, (fn, peak_db) in FILES.items():
        x = normalize(fn(), peak_db)
        write_wav(name, x)
        print("%-20s %.2f s  peak %.1f dB" % (name, len(x) / SR, peak_db))


if __name__ == "__main__":
    main()
