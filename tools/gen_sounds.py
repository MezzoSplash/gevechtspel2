#!/usr/bin/env python3
"""Generate placeholder gun / hit WAVs and the ambience loops. Deterministic, no extra deps.

Usage: python3 tools/gen_sounds.py [name ...]
With names (file names without .wav, e.g. `amb_air_bed`) only those are written, so making a new
ambience loop never rewrites the older sounds."""

from __future__ import annotations

import math
import os
import random
import struct
import sys
import wave

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")


def write_wav(path: str, samples: list[float]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = b"".join(
            struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767.0)) for s in samples
        )
        w.writeframes(frames)


def env(t: float, attack: float, decay: float) -> float:
    if t < 0:
        return 0.0
    if t < attack:
        return t / attack if attack > 0 else 1.0
    return math.exp(-(t - attack) / decay)


def rifle_fire(rng: random.Random) -> list[float]:
    n = int(0.13 * SR)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        noise = rng.uniform(-1.0, 1.0)
        # crude highpass
        hp = noise if i == 0 else noise - rng.uniform(-0.2, 0.2)
        shot = hp * env(t, 0.001, 0.028) * 0.45
        click = math.sin(2 * math.pi * 2100 * t) * env(t, 0.0004, 0.008) * 0.35
        thump = math.sin(2 * math.pi * 92 * t) * env(t, 0.001, 0.05) * 0.7
        body = math.sin(2 * math.pi * 180 * t) * env(t, 0.001, 0.035) * 0.35
        out[i] = shot + click + thump + body
    peak = max(abs(s) for s in out) or 1.0
    return [s / peak * 0.9 for s in out]


def pistol_fire(rng: random.Random) -> list[float]:
    n = int(0.08 * SR)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        noise = rng.uniform(-1.0, 1.0)
        hp = noise if i == 0 else noise - rng.uniform(-0.15, 0.15)
        shot = hp * env(t, 0.0006, 0.016) * 0.38
        click = math.sin(2 * math.pi * 2800 * t) * env(t, 0.0003, 0.005) * 0.5
        snap = math.sin(2 * math.pi * 520 * t) * env(t, 0.0005, 0.012) * 0.35
        body = math.sin(2 * math.pi * 210 * t) * env(t, 0.0008, 0.022) * 0.25
        out[i] = shot + click + snap + body
    peak = max(abs(s) for s in out) or 1.0
    return [s / peak * 0.88 for s in out]


def shotgun_fire(rng: random.Random) -> list[float]:
    n = int(0.18 * SR)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        noise = rng.uniform(-1.0, 1.0)
        hp = noise if i == 0 else noise - rng.uniform(-0.25, 0.25)
        blast = hp * env(t, 0.002, 0.045) * 0.55
        boom = math.sin(2 * math.pi * 68 * t) * env(t, 0.002, 0.07) * 0.95
        crack = math.sin(2 * math.pi * 1400 * t) * env(t, 0.001, 0.014) * 0.4
        rattle = math.sin(2 * math.pi * 240 * t) * env(t, 0.003, 0.025) * 0.3
        out[i] = blast + boom + crack + rattle
    peak = max(abs(s) for s in out) or 1.0
    return [s / peak * 0.92 for s in out]


def tick(freq: float, decay: float, amp: float) -> list[float]:
    n = int((decay * 6 + 0.02) * SR)
    out = []
    for i in range(n):
        t = i / SR
        s = math.sin(2 * math.pi * freq * t) * math.exp(-t / decay) * amp
        s += (0.15 * amp) * math.sin(2 * math.pi * freq * 2.2 * t) * math.exp(-t / (decay * 0.6))
        out.append(s)
    return out


def kill_sound() -> list[float]:
    n = int(0.22 * SR)
    out = []
    for i in range(n):
        t = i / SR
        a = math.sin(2 * math.pi * 140 * t) * math.exp(-t / 0.06)
        b = math.sin(2 * math.pi * 90 * t) * math.exp(-t / 0.09)
        c = math.sin(2 * math.pi * 420 * t) * math.exp(-t / 0.03) * 0.4
        out.append((a + b + c) * 0.85)
    return out


def hurt_self() -> list[float]:
    """Low thud + flesh, not the high tick used for hitting enemies."""
    n = int(0.18 * SR)
    rng = random.Random(11)
    out = []
    for i in range(n):
        t = i / SR
        noise = rng.uniform(-1.0, 1.0)
        flesh = noise * math.exp(-t / 0.035) * 0.35
        thump = math.sin(2 * math.pi * 72 * t) * math.exp(-t / 0.055) * 0.9
        body = math.sin(2 * math.pi * 165 * t) * math.exp(-t / 0.04) * 0.45
        slap = math.sin(2 * math.pi * 340 * t) * math.exp(-t / 0.018) * 0.25
        out.append(flesh + thump + body + slap)
    peak = max(abs(s) for s in out) or 1.0
    return [s / peak * 0.88 for s in out]


def whoosh() -> list[float]:
    """Short rising air rush for the surf-exit carry. Local pawn only."""
    n = int(0.22 * SR)
    rng = random.Random(23)
    out = []
    for i in range(n):
        t = i / SR
        env_amp = math.sin(math.pi * min(t / 0.22, 1.0)) ** 1.15
        noise = rng.uniform(-1.0, 1.0)
        freq = 160.0 + 820.0 * (t / 0.22)
        tone = math.sin(2 * math.pi * freq * t)
        out.append((noise * 0.55 + tone * 0.4) * env_amp)
    peak = max(abs(s) for s in out) or 1.0
    return [s / peak * 0.75 for s in out]


def empty_click() -> list[float]:
    n = int(0.06 * SR)
    out = []
    for i in range(n):
        t = i / SR
        s = math.sin(2 * math.pi * 1600 * t) * math.exp(-t / 0.012)
        s += math.sin(2 * math.pi * 400 * t) * math.exp(-t / 0.02) * 0.4
        out.append(s * 0.5)
    return out


def wind_loop() -> list[float]:
    """Seamless air rush for the speed FX wind. Local pawn only, played as a forward loop."""
    n = int(2.0 * SR)
    rng = random.Random(97)
    # Low-passed noise: two one-pole filters in series, so it hisses instead of crackling.
    out = []
    a = 0.0
    b = 0.0
    for i in range(n):
        a += (rng.uniform(-1.0, 1.0) - a) * 0.18
        b += (a - b) * 0.25
        # A 1 Hz swell: exactly two cycles over the loop, so the loop point stays seamless.
        t = i / SR
        out.append(b * (1.0 + 0.2 * math.sin(2 * math.pi * 1.0 * t)))
    # Cross-fade the tail over the head and drop the tail, so start and end match.
    fade = int(0.15 * SR)
    for i in range(fade):
        k = i / fade
        out[i] = out[i] * k + out[n - fade + i] * (1.0 - k)
    out = out[: n - fade]
    peak = max(abs(s) for s in out) or 1.0
    return [s / peak * 0.8 for s in out]


# --- Ambience (#546): seamless beds for MapAmbience, written into assets/sounds/ambience/ ---
AMB_OUT = os.path.join(OUT, "ambience")
AMB_MEAN_DB = -18.0 # every ambience file sits at this mean; the in-game level is the player's volume_db


def level_to(samples: list[float], mean_db: float) -> list[float]:
    """Scales to a mean (RMS) level in dBFS, the number the AmbienceDefs budget counts with."""
    rms = math.sqrt(sum(s * s for s in samples) / max(len(samples), 1)) or 1.0
    k = 10.0 ** (mean_db / 20.0) / rms
    return [s * k for s in samples]


def seamless(raw: list[float], n: int, fade: int) -> list[float]:
    """`raw` holds n + fade samples: the tail is cross-faded (equal power) over the head, so sample
    n - 1 runs on into sample 0 when the loop wraps."""
    out = raw[:n]
    for i in range(fade):
        k = i / fade
        out[i] = raw[i] * math.sin(0.5 * math.pi * k) + raw[n + i] * math.cos(0.5 * math.pi * k)
    return out


def amb_air_bed() -> list[float]:
    """Open air: soft low wind with slow gusts. The default bed of every map until it gets its own."""
    secs = 40.0
    n = int(secs * SR)
    fade = int(2.0 * SR)
    rng = random.Random(546)
    a = b = c = 0.0
    raw = []
    for i in range(n + fade):
        t = (i % n) / SR
        # Gusts: whole cycles over the loop (3, 5 and 7 in 40 s), so the swell wraps with the noise.
        g = 0.62 + 0.22 * math.sin(2 * math.pi * 3 * t / secs) + 0.12 * math.sin(2 * math.pi * 5 * t / secs + 1.3) \
            + 0.06 * math.sin(2 * math.pi * 7 * t / secs + 0.4)
        w = rng.uniform(-1.0, 1.0)
        a += (w - a) * 0.035 # rumble
        b += (w - b) * (0.08 + 0.05 * g) # the wind body; opens up a little in a gust
        c += (b - c) * 0.5
        raw.append((1.6 * a + 0.9 * c) * g)
    return level_to(seamless(raw, n, fade), AMB_MEAN_DB)


# A small toolkit for the map sections below: filters, a seamless loop maker and a struck-metal voice.


def lowpass(x: list[float], a: float) -> list[float]:
    """One-pole low-pass, a in (0, 1]: smaller is darker."""
    out = []
    y = 0.0
    for s in x:
        y += (s - y) * a
        out.append(y)
    return out


def bandpass(x: list[float], freq: float, q: float) -> list[float]:
    """RBJ band-pass (0 dB at the centre): a resonance, a whistle or a body."""
    w = 2 * math.pi * freq / SR
    alpha = math.sin(w) / (2 * q)
    a0 = 1 + alpha
    b0, b2 = alpha / a0, -alpha / a0
    a1, a2 = -2 * math.cos(w) / a0, (1 - alpha) / a0
    out = []
    x1 = x2 = y1 = y2 = 0.0
    for s in x:
        y = b0 * s + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, s
        y2, y1 = y1, y
        out.append(y)
    return out


def white(rng: random.Random, n: int) -> list[float]:
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def loop(secs: float, fade_s: float, make) -> list[float]:
    """A seamless loop at AMB_MEAN_DB: make(n_total, n) returns n + fade samples, of which sample n
    lines up with sample 0 (periodic parts should run whole cycles over n)."""
    n = int(secs * SR)
    fade = int(fade_s * SR)
    return capped(level_to(seamless(make(n + fade, n), n, fade), AMB_MEAN_DB))


def capped(samples: list[float], peak_db: float = -1.0) -> list[float]:
    """A punchy sound (a press, a chain) peaks far over its mean: rather a little under AMB_MEAN_DB than
    clipped. Scales down only when the peak would pass peak_db."""
    peak = max(abs(s) for s in samples) or 1.0
    k = min(1.0, 10.0 ** (peak_db / 20.0) / peak)
    return [s * k for s in samples]


def strike(rng: random.Random, secs: float, partials: list[tuple[float, float, float]], click: float = 0.3) -> list[float]:
    """Struck metal: (freq, decay_s, amp) partials plus a short noise click, peak 0.9."""
    n = int(secs * SR)
    out = [0.0] * n
    for f, decay, amp in partials:
        ph = rng.uniform(0, 2 * math.pi)
        for i in range(n):
            t = i / SR
            out[i] += amp * math.sin(2 * math.pi * f * t + ph) * math.exp(-t / decay)
    for i in range(min(n, int(0.01 * SR))):
        out[i] += click * rng.uniform(-1, 1) * (1 - i / (0.01 * SR))
    peak = max(abs(s) for s in out) or 1.0
    fade = int(0.05 * SR)
    for i in range(fade):
        out[n - 1 - i] *= i / fade
    return [s / peak * 0.9 for s in out]


def one_shot(samples: list[float]) -> list[float]:
    """A one-shot at AMB_MEAN_DB (or just under it when its peak would clip), like the loops."""
    return capped(level_to(samples, AMB_MEAN_DB))


# One section per map (#548-#552), each with its own dict, so the map issues never touch the same lines.

# --- Foundry (#548) ---
FOUNDRY: dict = {}

# --- Quay (#549) ---
QUAY: dict = {}

# --- Rooftops (#550) ---
ROOFTOPS: dict = {}

# --- Skyline (#551) ---
SKYLINE: dict = {}

# --- Townhouses (#552) ---
def _chirp(rng: random.Random, out: list[float], at: int, n: int, f0: float, f1: float, dur: float, amp: float) -> None:
    ph = 0.0
    for k in range(int(dur * SR)):
        x = k / (dur * SR)
        ph += 2 * math.pi * (f0 + (f1 - f0) * x) / SR
        out[(at + k) % n] += amp * math.sin(math.pi * x) ** 2 * math.sin(ph)


def amb_townhouses_bed() -> list[float]:
    """A quiet street on a canal: soft wind, a far-off road and songbirds now and then, 40 s."""
    secs = 40.0
    rng = random.Random(552)
    def make(total, n):
        birds = [0.0] * n
        t = 0.8
        while t < secs - 1.0:
            # a short phrase: three to six chirps, each its own pitch sweep
            f = rng.uniform(2800, 4600)
            at = t
            for _ in range(rng.randint(3, 6)):
                d = rng.uniform(0.04, 0.11)
                _chirp(rng, birds, int(at * SR), n, f, f * rng.uniform(0.75, 1.3), d, rng.uniform(0.04, 0.09))
                at += d + rng.uniform(0.03, 0.09)
            t = at + rng.uniform(1.5, 5.0)
        a = b = 0.0
        out = []
        for i in range(total):
            tt = (i % n) / SR
            g = 0.55 + 0.25 * math.sin(2 * math.pi * 3 * tt / secs + 0.6) + 0.15 * math.sin(2 * math.pi * 7 * tt / secs)
            w = rng.uniform(-1, 1)
            a += (w - a) * 0.02   # the far road
            b += (w - b) * 0.1    # leaves and wind
            out.append(1.5 * a + 0.25 * b * g + birds[i % n])
        return out
    return loop(secs, 2.0, make)


def amb_townhouses_radio() -> list[float]:
    """A radio behind a window: a tinny little tune with a bass line, muffled by the glass, 8 s."""
    secs = 8.0
    rng = random.Random(5521)
    def make(total, n):
        notes = [523.3, 659.3, 784.0, 659.3, 587.3, 698.5, 880.0, 698.5]  # two bars, a quarter note each
        bass = [130.8, 130.8, 174.6, 174.6]
        out = []
        for i in range(total):
            t = (i % n) / SR
            q = int(t / 1.0) % 8
            k = t % 1.0
            mel = math.sin(2 * math.pi * notes[q] * t) * math.exp(-k / 0.35)
            mel += 0.3 * math.sin(2 * math.pi * notes[q] * 2 * t) * math.exp(-k / 0.2)
            bs = 0.6 * math.sin(2 * math.pi * bass[int(t / 2.0) % 4] * t) * (0.6 + 0.4 * math.exp(-(t % 0.5) / 0.15))
            out.append(mel + bs + 0.08 * rng.uniform(-1, 1))
        band = bandpass(out, 900, 0.7)
        return [2.0 * v for v in band]
    return loop(secs, 0.05, make)


def amb_townhouses_dog() -> list[float]:
    """A dog in a back garden: two barks and a short huff, 2.2 s (plays now and then)."""
    rng = random.Random(5522)
    n = int(2.2 * SR)
    out = [0.0] * n
    for start, dur, f0 in ((0.05, 0.18, 420), (0.42, 0.2, 400), (1.3, 0.12, 360)):
        src = white(rng, int(dur * SR))
        ph = 0.0
        for k in range(int(dur * SR)):
            x = k / (dur * SR)
            ph += 2 * math.pi * f0 * (1.0 + 0.4 * math.sin(math.pi * x)) / SR
            e = min(x / 0.08, 1.0) * (1 - x) ** 1.5
            out[int(start * SR) + k] += e * (math.tanh(2.0 * math.sin(ph)) + 0.4 * src[k])
    f1 = bandpass(out, 700, 1.5)
    f2 = bandpass(out, 1600, 2.0)
    return one_shot([1.5 * a + 0.8 * b for a, b in zip(f1, f2)])


def amb_townhouses_crane() -> list[float]:
    """A building crane in the wind: the cable humming and a slow creak of the jib, 8 s."""
    secs = 8.0
    rng = random.Random(5523)
    def make(total, n):
        src = white(rng, total)
        cable = bandpass(src, 310, 20.0)
        creak_src = bandpass(src, 220, 10.0)
        out = []
        for i in range(total):
            t = (i % n) / SR
            sway = max(0.0, math.sin(2 * math.pi * t / secs)) ** 4
            gust = 0.6 + 0.4 * math.sin(2 * math.pi * 2 * t / secs + 0.4) ** 2
            out.append(2.0 * cable[i] * gust + 5.0 * creak_src[i] * sway * (0.6 + 0.4 * math.sin(2 * math.pi * 9 * t)))
        return out
    return loop(secs, 0.4, make)


def amb_townhouses_bell() -> list[float]:
    """A bicycle bell: two quick rings, 1.4 s."""
    rng = random.Random(5524)
    n = int(1.4 * SR)
    out = [0.0] * n
    for start in (0.02, 0.2):
        ring = strike(rng, 1.1, [(2350, 0.35, 1.0), (2410, 0.3, 0.8), (5600, 0.1, 0.3)], 0.2)
        for k, v in enumerate(ring):
            if int(start * SR) + k < n:
                out[int(start * SR) + k] += v
    return one_shot(out)


def amb_townhouses_door() -> list[float]:
    """A front door slammed down the street: a thud and the letterbox rattling, 1.2 s."""
    rng = random.Random(5525)
    n = int(1.2 * SR)
    src = white(rng, n)
    out = []
    for i in range(n):
        t = i / SR
        thud = math.sin(2 * math.pi * 75 * t) * math.exp(-t / 0.08) + 0.4 * src[i] * math.exp(-t / 0.02)
        rattle = 0.25 * src[i] * math.exp(-(t - 0.05) / 0.12) * max(0.0, math.sin(2 * math.pi * 31 * t)) if t > 0.05 else 0.0
        out.append(thud + rattle)
    return one_shot(lowpass(out, 0.3))


def amb_townhouses_mower() -> list[float]:
    """A moped (or a mower) a few streets away: a buzzing two-stroke that comes and goes, 6 s."""
    n = int(6.0 * SR)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / SR
        f = 85 + 20 * math.sin(2 * math.pi * 0.3 * t)
        ph += 2 * math.pi * f / SR
        e = math.sin(math.pi * t / 6.0) ** 2
        s = math.tanh(3.0 * math.sin(ph)) + 0.3 * math.sin(3 * ph)
        out.append(e * s)
    return one_shot(lowpass(lowpass(out, 0.2), 0.5))


def amb_townhouses_chime() -> list[float]:
    """A wind chime on a balcony: a few tuned tubes touched by a breeze, 3 s."""
    rng = random.Random(5527)
    n = int(3.0 * SR)
    out = [0.0] * n
    tubes = [1046.5, 1174.7, 1396.9, 1568.0, 1760.0]
    t = 0.02
    while t < 1.8:
        f = rng.choice(tubes)
        ring = strike(rng, 1.2, [(f, 0.5, 1.0), (f * 2.76, 0.15, 0.35)], 0.05)
        at = int(t * SR)
        amp = rng.uniform(0.4, 1.0)
        for k, v in enumerate(ring):
            if at + k < n:
                out[at + k] += v * amp
        t += rng.uniform(0.12, 0.4)
    fade = int(0.1 * SR)
    for i in range(fade):
        out[n - 1 - i] *= i / fade
    return one_shot(out)


TOWNHOUSES = {
    "amb_townhouses_bed": amb_townhouses_bed,
    "amb_townhouses_radio": amb_townhouses_radio,
    "amb_townhouses_dog": amb_townhouses_dog,
    "amb_townhouses_crane": amb_townhouses_crane,
    "amb_townhouses_bell": amb_townhouses_bell,
    "amb_townhouses_door": amb_townhouses_door,
    "amb_townhouses_mower": amb_townhouses_mower,
    "amb_townhouses_chime": amb_townhouses_chime,
}

# --- end of the map sections ---

AMBIENCE = {
    "amb_air_bed": amb_air_bed,
    **FOUNDRY,
    **QUAY,
    **ROOFTOPS,
    **SKYLINE,
    **TOWNHOUSES,
}


def main() -> None:
    only = set(sys.argv[1:])
    if only:
        for name in sorted(only):
            if name not in AMBIENCE:
                sys.exit("unknown sound: %s (known: %s)" % (name, ", ".join(sorted(AMBIENCE))))
            write_wav(os.path.join(AMB_OUT, name + ".wav"), AMBIENCE[name]())
        print("wrote", ", ".join(sorted(only)))
        return
    os.makedirs(OUT, exist_ok=True)
    write_wav(os.path.join(OUT, "rifle_fire.wav"), rifle_fire(random.Random(7)))
    write_wav(os.path.join(OUT, "pistol_fire.wav"), pistol_fire(random.Random(13)))
    write_wav(os.path.join(OUT, "shotgun_fire.wav"), shotgun_fire(random.Random(19)))
    write_wav(os.path.join(OUT, "hit.wav"), tick(1900, 0.018, 0.55))
    write_wav(os.path.join(OUT, "headshot.wav"), tick(2650, 0.022, 0.65))
    write_wav(os.path.join(OUT, "kill.wav"), kill_sound())
    write_wav(os.path.join(OUT, "empty.wav"), empty_click())
    write_wav(os.path.join(OUT, "hurt.wav"), hurt_self())
    write_wav(os.path.join(OUT, "whoosh.wav"), whoosh())
    write_wav(os.path.join(OUT, "wind_loop.wav"), wind_loop())
    for name, make in AMBIENCE.items():
        write_wav(os.path.join(AMB_OUT, name + ".wav"), make())
    print("wrote sounds to", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
