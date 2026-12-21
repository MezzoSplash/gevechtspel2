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
def amb_foundry_bed() -> list[float]:
    """A factory hall at rest: mains hum (50 Hz and its harmonics, slowly beating), a low rumble and far
    machinery. Every slow swell runs whole cycles over the 40 s loop."""
    secs = 40.0
    rng = random.Random(548)
    def make(total, n):
        a = b = 0.0
        out = []
        for i in range(total):
            t = (i % n) / SR
            sw = 1.0 + 0.15 * math.sin(2 * math.pi * 2 * t / secs) + 0.08 * math.sin(2 * math.pi * 5 * t / secs + 0.7)
            hum = (math.sin(2 * math.pi * 50 * t) + 0.55 * math.sin(2 * math.pi * 100 * t + 0.4)
                   + 0.3 * math.sin(2 * math.pi * 150 * t + 1.1) * (0.7 + 0.3 * math.sin(2 * math.pi * 3 * t / secs))
                   + 0.12 * math.sin(2 * math.pi * 200 * t + 2.0))
            w = rng.uniform(-1, 1)
            a += (w - a) * 0.02   # rumble
            b += (w - b) * 0.12   # far machinery
            out.append(0.16 * hum * sw + 2.2 * a + 0.25 * b * sw)
        return out
    return loop(secs, 2.0, make)

def amb_foundry_steam() -> list[float]:
    """A leaking steam valve: a bright hiss that flutters and sputters, 6 s."""
    secs = 6.0
    rng = random.Random(5481)
    def make(total, n):
        x = white(rng, total)
        hi = [x[i] - lp for i, lp in enumerate(lowpass(x, 0.25))]
        body = bandpass(x, 3200, 1.2)
        out = []
        for i in range(total):
            t = (i % n) / SR
            fl = 0.75 + 0.15 * math.sin(2 * math.pi * 3 * t / secs) + 0.1 * math.sin(2 * math.pi * 17 * t / secs + 1.0)
            out.append((0.6 * hi[i] + 1.4 * body[i]) * fl)
        return out
    return loop(secs, 0.5, make)

def amb_foundry_press() -> list[float]:
    """A drop press: thud, clank and a hiss of air every 1.5 s; four strokes in the 6 s loop."""
    secs, beat = 6.0, 1.5
    rng = random.Random(5482)
    clank = strike(rng, 0.5, [(410, 0.08, 1.0), (980, 0.05, 0.6), (1730, 0.03, 0.4)], 0.6)
    def make(total, n):
        hiss_src = white(rng, total)
        hiss = [hiss_src[i] - v for i, v in enumerate(lowpass(hiss_src, 0.3))]
        out = [0.0] * total
        for i in range(total):
            t = (i % n) / SR
            k = (t + 1.2) % beat  # the loop seam falls in the quiet tail of a stroke
            thud = math.sin(2 * math.pi * 55 * k) * math.exp(-k / 0.07) * (1 if k < 0.5 else 0)
            air = hiss[i] * (math.exp(-(k - 0.55) / 0.12) if k >= 0.55 else 0) * 0.5
            c = clank[int(k * SR)] * 0.5 if int(k * SR) < len(clank) else 0.0
            pump = 0.06 * math.sin(2 * math.pi * 120 * t) + 0.03 * math.sin(2 * math.pi * 240 * t + 0.5)
            out[i] = thud + c + air + pump
        return out
    return loop(secs, 0.05, make)

def amb_foundry_fan() -> list[float]:
    """A big exhaust fan: low air whoosh pulsed by the blades (12 Hz) over a 95 Hz motor hum, 6 s."""
    secs = 6.0
    rng = random.Random(5483)
    def make(total, n):
        air = lowpass(lowpass(white(rng, total), 0.06), 0.3)
        out = []
        for i in range(total):
            t = (i % n) / SR
            blade = 0.7 + 0.3 * math.sin(2 * math.pi * 12 * t)
            out.append(3.0 * air[i] * blade + 0.1 * math.sin(2 * math.pi * 95 * t) + 0.04 * math.sin(2 * math.pi * 190 * t))
        return out
    return loop(secs, 0.3, make)

def amb_foundry_lamp() -> list[float]:
    """Sodium lamps buzzing: a clipped 100 Hz hum with a faint crackle, 4 s."""
    secs = 4.0
    rng = random.Random(5484)
    def make(total, n):
        out = []
        for i in range(total):
            t = (i % n) / SR
            s = math.sin(2 * math.pi * 100 * t)
            buzz = max(-0.6, min(0.6, 1.8 * s)) + 0.25 * math.sin(2 * math.pi * 300 * t)
            crackle = rng.uniform(-1, 1) * 0.6 if rng.random() < 0.0008 else 0.0
            out.append(buzz * (0.85 + 0.15 * math.sin(2 * math.pi * 3 * t / secs)) + crackle)
        return out
    return loop(secs, 0.2, make)

def amb_foundry_creak() -> list[float]:
    """Metal ticking as it cools, then a slow groan of a girder: 2.5 s."""
    rng = random.Random(5485)
    n = int(2.5 * SR)
    out = [0.0] * n
    for k in range(5):
        at = int((0.05 + 0.18 * k + rng.uniform(0, 0.06)) * SR)
        tk = strike(rng, 0.08, [(2400 + rng.uniform(-300, 300), 0.012, 1.0), (5100, 0.006, 0.4)], 0.2)
        for i, v in enumerate(tk):
            if at + i < n:
                out[at + i] += v * 0.4
    src = white(rng, n)
    for i in range(int(1.0 * SR), n):
        t = (i - SR) / SR
        f = 140 + 60 * t
        e = math.sin(math.pi * min(t / 1.4, 1.0)) ** 2
        out[i] += 0.5 * e * math.sin(2 * math.pi * f * t + 3 * math.sin(2 * math.pi * 7 * t)) * (0.8 + 0.2 * src[i])
    fade = int(0.05 * SR)
    for i in range(fade):
        out[n - 1 - i] *= i / fade
    return one_shot(out)

def amb_foundry_chain() -> list[float]:
    """A hanging chain swinging: a run of small metal clinks that slows down, 1.8 s."""
    rng = random.Random(5486)
    n = int(1.8 * SR)
    out = [0.0] * n
    t = 0.02
    gap = 0.045
    while t < 1.5:
        at = int(t * SR)
        f = rng.uniform(1800, 3400)
        ck = strike(rng, 0.12, [(f, 0.02, 1.0), (f * 2.76, 0.01, 0.5), (f * 0.53, 0.03, 0.3)], 0.3)
        amp = rng.uniform(0.3, 0.8) * (1 - t / 1.7)
        for i, v in enumerate(ck):
            if at + i < n:
                out[at + i] += v * amp
        t += gap * rng.uniform(0.6, 1.6)
        gap *= 1.08
    return one_shot(out)

def amb_foundry_clang() -> list[float]:
    """Far off, something heavy and metal is dropped: inharmonic ring, dulled by distance, 3 s."""
    rng = random.Random(5487)
    s = strike(rng, 3.0, [(118, 1.1, 1.0), (302, 0.8, 0.7), (517, 0.6, 0.5), (781, 0.4, 0.35), (1210, 0.25, 0.2)], 0.4)
    return one_shot(lowpass(lowpass(s, 0.3), 0.5))


FOUNDRY = {
    "amb_foundry_bed": amb_foundry_bed,
    "amb_foundry_steam": amb_foundry_steam,
    "amb_foundry_press": amb_foundry_press,
    "amb_foundry_fan": amb_foundry_fan,
    "amb_foundry_lamp": amb_foundry_lamp,
    "amb_foundry_creak": amb_foundry_creak,
    "amb_foundry_chain": amb_foundry_chain,
    "amb_foundry_clang": amb_foundry_clang,
}

# --- Quay (#549) ---
def amb_quay_bed() -> list[float]:
    """Harbour water and sea wind: slow wave surges (six in the 40 s loop) under a gusty wind."""
    secs = 40.0
    rng = random.Random(549)
    def make(total, n):
        a = b = c = 0.0
        out = []
        for i in range(total):
            t = (i % n) / SR
            surge = 0.55 + 0.45 * math.sin(2 * math.pi * 6 * t / secs) ** 2
            surge *= 0.85 + 0.15 * math.sin(2 * math.pi * 11 * t / secs + 0.8)
            gust = 0.6 + 0.25 * math.sin(2 * math.pi * 3 * t / secs + 0.3) + 0.15 * math.sin(2 * math.pi * 7 * t / secs + 2.1)
            w = rng.uniform(-1, 1)
            a += (w - a) * (0.03 + 0.04 * surge)  # the wash: opens up as a wave breaks
            b += (w - b) * 0.15
            c += (b - c) * 0.35                    # the wind
            out.append(1.5 * a * surge + 0.6 * c * gust)
        return out
    return loop(secs, 2.0, make)


def amb_quay_rope() -> list[float]:
    """A mooring line taking strain: a dry stick-slip creak, two pulls, 2.4 s (plays now and then)."""
    rng = random.Random(5491)
    n = int(2.4 * SR)
    out = [0.0] * n
    for start, dur, f0 in ((0.1, 0.8, 38.0), (1.15, 1.0, 30.0)):
        t = 0.0
        while t < dur:
            at = int((start + t) * SR)
            e = math.sin(math.pi * t / dur)
            for k in range(int(0.012 * SR)):
                if at + k < n:
                    out[at + k] += e * math.exp(-k / (0.002 * SR)) * rng.uniform(-1, 1)
            t += 1.0 / (f0 * (0.8 + 0.4 * rng.random()))
    body = bandpass(out, 420, 3.0)
    body2 = bandpass(out, 960, 4.0)
    out = [2.5 * x + 1.5 * y for x, y in zip(body, body2)]
    return one_shot(out)


def amb_quay_crane() -> list[float]:
    """The gantry overhead: an electric hum and a slow groan of steel as it sways, 8 s."""
    secs = 8.0
    rng = random.Random(5492)
    def make(total, n):
        src = white(rng, total)
        groan = bandpass(src, 180, 8.0)
        out = []
        for i in range(total):
            t = (i % n) / SR
            sway = max(0.0, math.sin(2 * math.pi * 2 * t / secs)) ** 3
            hum = 0.25 * math.sin(2 * math.pi * 60 * t) + 0.12 * math.sin(2 * math.pi * 120 * t + 0.6)
            out.append(hum + 6.0 * groan[i] * sway)
        return out
    return loop(secs, 0.3, make)


def amb_quay_lap() -> list[float]:
    """Water slapping against the piles under a jetty: small sloshes, about two a second, 6 s."""
    secs = 6.0
    rng = random.Random(5493)
    def make(total, n):
        hits = []
        t = 0.05
        while t < secs:
            hits.append((t, rng.uniform(0.4, 1.0), rng.uniform(250, 600)))
            t += rng.uniform(0.25, 0.7)
        out = [0.0] * total
        src = white(rng, int(0.4 * SR))
        for at_s, amp, f in hits:
            burst = bandpass([src[k] * math.exp(-k / (0.06 * SR)) for k in range(len(src))], f, 2.0)
            at = int(at_s * SR)
            for k, v in enumerate(burst):
                out[(at + k) % n] += v * amp * 3.0
        wash = lowpass(white(rng, total), 0.02)
        return [out[i % n] + 1.2 * wash[i] for i in range(total)]
    return loop(secs, 0.2, make)


def amb_quay_flag() -> list[float]:
    """A pennant snapping in the wind: cloth flutter that rises and falls with the gusts, 5 s."""
    secs = 5.0
    rng = random.Random(5494)
    def make(total, n):
        src = white(rng, total)
        cloth = [src[i] - v for i, v in enumerate(lowpass(src, 0.4))]
        out = []
        ph = 0.0
        for i in range(total):
            t = (i % n) / SR
            gust = 0.55 + 0.45 * math.sin(2 * math.pi * 2 * t / secs) ** 2
            ph += 2 * math.pi * (7 + 6 * gust) / SR
            flap = max(0.0, math.sin(ph)) ** 6
            out.append(cloth[i] * (0.15 + flap) * gust)
        return out
    return loop(secs, 0.3, make)


def amb_quay_gull() -> list[float]:
    """A herring gull: three falling 'kee-ow' calls, 2.2 s."""
    rng = random.Random(5495)
    n = int(2.2 * SR)
    out = [0.0] * n
    for start, dur in ((0.05, 0.42), (0.62, 0.38), (1.15, 0.55)):
        ph = 0.0
        for k in range(int(dur * SR)):
            t = k / SR
            x = t / dur
            f = 1900 - 700 * x + 250 * math.sin(math.pi * x)
            ph += 2 * math.pi * f / SR
            e = math.sin(math.pi * min(x * 1.4, 1.0)) ** 1.5
            s = math.sin(ph) + 0.4 * math.sin(2 * ph) + 0.15 * math.sin(3 * ph)
            out[int(start * SR) + k] += e * s * (0.9 + 0.1 * rng.uniform(-1, 1))
    return one_shot(lowpass(out, 0.6))


def amb_quay_foghorn() -> list[float]:
    """A ship's foghorn across the water: a deep reedy blast, softened by distance, 4 s."""
    n = int(4.0 * SR)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / SR
        e = min(t / 0.25, 1.0) * (1.0 if t < 2.6 else math.exp(-(t - 2.6) / 0.35))
        ph += 2 * math.pi * (98 + 0.6 * math.sin(2 * math.pi * 4.5 * t)) / SR
        s = sum(math.sin(k * ph) / k ** 0.8 for k in range(1, 9))
        out.append(e * s)
    return one_shot(lowpass(lowpass(out, 0.15), 0.4))


def amb_quay_ship() -> list[float]:
    """A distant ship's diesel passing: a low thrum that swells and fades, 7 s."""
    rng = random.Random(5497)
    n = int(7.0 * SR)
    rum = lowpass(white(rng, n), 0.01)
    out = []
    for i in range(n):
        t = i / SR
        e = math.sin(math.pi * t / 7.0) ** 2
        thrum = (0.6 + 0.4 * math.sin(2 * math.pi * 7.5 * t)) * (math.sin(2 * math.pi * 45 * t) + 0.5 * math.sin(2 * math.pi * 90 * t + 0.3))
        out.append(e * (0.5 * thrum + 3.0 * rum[i]))
    return one_shot(out)


QUAY = {
    "amb_quay_bed": amb_quay_bed,
    "amb_quay_rope": amb_quay_rope,
    "amb_quay_crane": amb_quay_crane,
    "amb_quay_lap": amb_quay_lap,
    "amb_quay_flag": amb_quay_flag,
    "amb_quay_gull": amb_quay_gull,
    "amb_quay_foghorn": amb_quay_foghorn,
    "amb_quay_ship": amb_quay_ship,
}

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
def amb_skyline_bed() -> list[float]:
    """High-rise wind: hard, gusty and roaring, with a faint howl in the strong gusts, 40 s."""
    secs = 40.0
    rng = random.Random(551)
    def make(total, n):
        src = white(rng, total)
        howl = bandpass(src, 520, 6.0)
        a = b = 0.0
        out = []
        for i in range(total):
            t = (i % n) / SR
            g = (0.55 + 0.3 * math.sin(2 * math.pi * 4 * t / secs) + 0.2 * math.sin(2 * math.pi * 9 * t / secs + 0.9)
                 + 0.1 * math.sin(2 * math.pi * 17 * t / secs + 2.3))
            g = max(g, 0.15)
            w = src[i]
            a += (w - a) * 0.03
            b += (w - b) * (0.1 + 0.12 * g)
            out.append((1.5 * a + 0.8 * b) * g + 1.2 * howl[i] * max(0.0, g - 0.8))
        return out
    return loop(secs, 2.0, make)


def amb_skyline_antenna() -> list[float]:
    """A transmitter mast: a thin electric hum with a high whine on top, 4 s."""
    secs = 4.0
    def make(total, n):
        out = []
        for i in range(total):
            t = (i % n) / SR
            out.append(0.5 * math.sin(2 * math.pi * 150 * t) + 0.25 * math.sin(2 * math.pi * 300 * t + 0.4)
                       + 0.06 * math.sin(2 * math.pi * 3000 * t) * (0.7 + 0.3 * math.sin(2 * math.pi * 2 * t / secs)))
        return out
    return loop(secs, 0.2, make)


def amb_skyline_rattle() -> list[float]:
    """A loose panel in a gust: a quick metallic rattle that dies down, 1.6 s (plays now and then)."""
    rng = random.Random(5512)
    n = int(1.6 * SR)
    out = [0.0] * n
    t = 0.02
    while t < 1.2:
        hit = strike(rng, 0.09, [(rng.uniform(600, 900), 0.02, 1.0), (rng.uniform(1700, 2300), 0.012, 0.6)], 0.5)
        amp = (1.0 - t / 1.3) * rng.uniform(0.6, 1.0)
        at = int(t * SR)
        for k, v in enumerate(hit):
            if at + k < n:
                out[at + k] += v * amp
        t += rng.uniform(0.03, 0.07)
    return one_shot(out)


def amb_skyline_whistle() -> list[float]:
    """Wind singing in guy wires: two narrow whistles that drift in pitch and swell, 8 s."""
    secs = 8.0
    rng = random.Random(5513)
    def make(total, n):
        src = white(rng, total)
        hi = bandpass(src, 1450, 30.0)
        lo = bandpass(src, 980, 25.0)
        out = []
        for i in range(total):
            t = (i % n) / SR
            s1 = 0.5 + 0.5 * math.sin(2 * math.pi * 2 * t / secs) ** 2
            s2 = 0.5 + 0.5 * math.sin(2 * math.pi * 3 * t / secs + 1.0) ** 2
            out.append(hi[i] * s1 + lo[i] * s2 + 0.05 * src[i])
        return out
    return loop(secs, 0.4, make)


def amb_skyline_lift() -> list[float]:
    """A lift motor room: motor whine, gear hum and a relay clack as the car starts, 8 s."""
    secs = 8.0
    rng = random.Random(5514)
    clack = strike(rng, 0.2, [(900, 0.02, 1.0), (2200, 0.01, 0.5)], 0.8)
    def make(total, n):
        out = [0.0] * total
        for i in range(total):
            t = (i % n) / SR
            run = 0.5 + 0.5 * math.sin(2 * math.pi * t / secs) ** 2
            out[i] = (0.3 * math.sin(2 * math.pi * 100 * t) + 0.2 * math.sin(2 * math.pi * 400 * t * 1.0) * run
                      + 0.1 * math.sin(2 * math.pi * 1200 * t) * run)
        for at_s in (0.6, 4.6):
            at = int(at_s * SR)
            for k, v in enumerate(clack):
                out[(at + k) % n] += 0.6 * v
        return out
    return loop(secs, 0.1, make)


def amb_skyline_heli() -> list[float]:
    """A helicopter crossing far off: blade thump with turbine whine, swelling and fading, 9 s."""
    rng = random.Random(5515)
    n = int(9.0 * SR)
    src = white(rng, n)
    thump_src = lowpass(src, 0.05)
    out = []
    for i in range(n):
        t = i / SR
        e = math.sin(math.pi * t / 9.0) ** 2
        blade = max(0.0, math.sin(2 * math.pi * 11 * t)) ** 8
        out.append(e * (4.0 * thump_src[i] * (0.2 + blade) + 0.04 * math.sin(2 * math.pi * 1800 * t)))
    return one_shot(lowpass(out, 0.3))


def amb_skyline_plane() -> list[float]:
    """An airliner high overhead: a broad jet roar that rises and dies away, 10 s."""
    rng = random.Random(5516)
    n = int(10.0 * SR)
    a = lowpass(white(rng, n), 0.04)
    b = lowpass(white(rng, n), 0.15)
    out = []
    for i in range(n):
        t = i / SR
        e = math.sin(math.pi * min(t / 10.0, 1.0)) ** 2.5
        out.append(e * (2.0 * a[i] + 0.4 * b[i] * e))
    return one_shot(out)


def amb_skyline_siren() -> list[float]:
    """An ambulance far below: a fast yelp siren between the towers, 5 s."""
    n = int(5.0 * SR)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / SR
        f = 900 + 500 * abs(((t * 3.2) % 2.0) - 1.0)
        ph += 2 * math.pi * f / SR
        e = math.sin(math.pi * t / 5.0) ** 1.5
        out.append(e * (math.sin(ph) + 0.25 * math.sin(2 * ph)))
    return one_shot(lowpass(out, 0.2))


SKYLINE = {
    "amb_skyline_bed": amb_skyline_bed,
    "amb_skyline_antenna": amb_skyline_antenna,
    "amb_skyline_rattle": amb_skyline_rattle,
    "amb_skyline_whistle": amb_skyline_whistle,
    "amb_skyline_lift": amb_skyline_lift,
    "amb_skyline_heli": amb_skyline_heli,
    "amb_skyline_plane": amb_skyline_plane,
    "amb_skyline_siren": amb_skyline_siren,
}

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
