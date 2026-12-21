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
def amb_rooftops_bed() -> list[float]:
    """The city six floors down: a dull traffic murmur with slow swells of passing cars, 40 s."""
    secs = 40.0
    rng = random.Random(550)
    def make(total, n):
        a = b = 0.0
        out = []
        for i in range(total):
            t = (i % n) / SR
            cars = (0.6 + 0.2 * math.sin(2 * math.pi * 4 * t / secs) + 0.12 * math.sin(2 * math.pi * 9 * t / secs + 1.7)
                    + 0.08 * math.sin(2 * math.pi * 13 * t / secs + 0.2))
            w = rng.uniform(-1, 1)
            a += (w - a) * 0.025   # the low roar of the street
            b += (w - b) * 0.09    # tyres and engines, a little brighter
            out.append(1.8 * a * cars + 0.35 * b * cars ** 2)
        return out
    return loop(secs, 2.0, make)


def amb_rooftops_ac() -> list[float]:
    """A rooftop AC unit: fan whir with a blade beat over a compressor hum, 4 s."""
    secs = 4.0
    rng = random.Random(5501)
    def make(total, n):
        air = lowpass(lowpass(white(rng, total), 0.12), 0.4)
        out = []
        for i in range(total):
            t = (i % n) / SR
            blade = 0.8 + 0.2 * math.sin(2 * math.pi * 23 * t)
            comp = 0.18 * math.sin(2 * math.pi * 50 * t) + 0.1 * math.sin(2 * math.pi * 100 * t + 0.2) + 0.05 * math.sin(2 * math.pi * 250 * t)
            out.append(2.0 * air[i] * blade + comp)
        return out
    return loop(secs, 0.25, make)


def amb_rooftops_flag() -> list[float]:
    """A flagpole: cloth flapping and the halyard clip tapping the hollow pole now and then, 6 s."""
    secs = 6.0
    rng = random.Random(5502)
    tink = strike(rng, 0.4, [(1320, 0.08, 1.0), (3150, 0.04, 0.5), (720, 0.12, 0.4)], 0.2)
    def make(total, n):
        src = white(rng, total)
        cloth = [src[i] - v for i, v in enumerate(lowpass(src, 0.35))]
        out = [0.0] * total
        ph = 0.0
        for i in range(total):
            t = (i % n) / SR
            gust = 0.5 + 0.5 * math.sin(2 * math.pi * 2 * t / secs + 0.5) ** 2
            ph += 2 * math.pi * (6 + 5 * gust) / SR
            out[i] = cloth[i] * (0.12 + max(0.0, math.sin(ph)) ** 6) * gust * 0.8
        for at_s in (0.4, 1.1, 3.3, 3.8, 4.9):
            at = int(at_s * SR)
            for k, v in enumerate(tink):
                out[(at + k) % n] += 0.35 * v
        return out
    return loop(secs, 0.2, make)


def amb_rooftops_sign() -> list[float]:
    """A neon sign's transformer: a steady 100 Hz buzz with an uneven crackle, 4 s."""
    secs = 4.0
    rng = random.Random(5503)
    def make(total, n):
        out = []
        for i in range(total):
            t = (i % n) / SR
            s = math.sin(2 * math.pi * 100 * t)
            buzz = 0.6 * math.tanh(3 * s) + 0.2 * math.sin(2 * math.pi * 200 * t) + 0.12 * math.sin(2 * math.pi * 500 * t + 0.3)
            crackle = rng.uniform(-1, 1) if rng.random() < 0.002 else 0.0
            out.append(buzz * (0.9 + 0.1 * math.sin(2 * math.pi * t / secs)) + crackle * 0.7)
        return out
    return loop(secs, 0.2, make)


def amb_rooftops_drip() -> list[float]:
    """A drainpipe dripping into a puddle: uneven plinks with a small hollow ring, 7 s."""
    secs = 7.0
    rng = random.Random(5504)
    def make(total, n):
        out = [0.0] * total
        t = 0.1
        while t < secs:
            f = rng.uniform(900, 1500)
            at = int(t * SR)
            amp = rng.uniform(0.6, 1.0)
            for k in range(int(0.15 * SR)):
                x = k / SR
                out[(at + k) % n] += amp * math.sin(2 * math.pi * (f + 900 * x / 0.15) * x) * math.exp(-x / 0.025)
            t += rng.uniform(0.45, 1.3)
        hiss = lowpass(white(rng, total), 0.08)
        return [out[i % n] + 0.25 * hiss[i] for i in range(total)]
    return loop(secs, 0.1, make)


def amb_rooftops_siren() -> list[float]:
    """A police siren a few blocks away: a slow two-tone wail, dulled by the buildings, 6 s."""
    n = int(6.0 * SR)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / SR
        f = 700 + 450 * (0.5 + 0.5 * math.sin(2 * math.pi * 0.45 * t - math.pi / 2))
        ph += 2 * math.pi * f / SR
        e = math.sin(math.pi * t / 6.0) ** 1.5
        out.append(e * (math.sin(ph) + 0.3 * math.sin(2 * ph) + 0.1 * math.sin(3 * ph)))
    return one_shot(lowpass(out, 0.25))


def amb_rooftops_horn() -> list[float]:
    """A car horn down in the street: two short honks, 1.3 s."""
    n = int(1.3 * SR)
    out = [0.0] * n
    for start, dur in ((0.05, 0.22), (0.4, 0.55)):
        for k in range(int(dur * SR)):
            t = k / SR
            e = min(t / 0.01, 1.0) * min((dur - t) / 0.02, 1.0)
            s = math.tanh(2.5 * (math.sin(2 * math.pi * 420 * t) + math.sin(2 * math.pi * 500 * t)))
            out[int(start * SR) + k] += e * s
    return one_shot(lowpass(out, 0.3))


def amb_rooftops_pigeons() -> list[float]:
    """Pigeons on a ledge: a few soft coos and a burst of wing claps, 2.5 s."""
    rng = random.Random(5507)
    n = int(2.5 * SR)
    out = [0.0] * n
    for start in (0.05, 0.6):
        for k in range(int(0.45 * SR)):
            t = k / SR
            x = t / 0.45
            f = 330 + 90 * math.sin(math.pi * x) - 60 * x
            e = math.sin(math.pi * x) ** 2 * (0.7 + 0.3 * math.sin(2 * math.pi * 22 * t))
            out[int(start * SR) + k] += e * math.sin(2 * math.pi * f * t) * 0.8
    src = white(rng, n)
    for c in range(9):
        at = int((1.3 + c * 0.085 + rng.uniform(0, 0.02)) * SR)
        for k in range(int(0.04 * SR)):
            if at + k < n:
                out[at + k] += src[at + k] * math.exp(-k / (0.008 * SR)) * 0.9
    return one_shot(out)


ROOFTOPS = {
    "amb_rooftops_bed": amb_rooftops_bed,
    "amb_rooftops_ac": amb_rooftops_ac,
    "amb_rooftops_flag": amb_rooftops_flag,
    "amb_rooftops_sign": amb_rooftops_sign,
    "amb_rooftops_drip": amb_rooftops_drip,
    "amb_rooftops_siren": amb_rooftops_siren,
    "amb_rooftops_horn": amb_rooftops_horn,
    "amb_rooftops_pigeons": amb_rooftops_pigeons,
}

# --- Skyline (#551) ---
SKYLINE: dict = {}

# --- Townhouses (#552) ---
TOWNHOUSES: dict = {}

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
