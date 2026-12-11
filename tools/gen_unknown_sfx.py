#!/usr/bin/env python3
"""Synthesize the eight sounds that had no recorded origin (#135). Own work, CC0, no samples.

  lmg_fire.wav        zwaar machinegeweer-schot (diepe klap, korte staart)
  slug_fire.wav       slug-shot: enorme dreun met een lange, lage staart
  reload.wav          magazijn eruit, erin, grendel heen en weer
  radar_standby.wav   radar-sweep en twee ping-tonen ("UAV staat klaar")
  round_starting.wav  drie stijgende piepen plus een riser, vlak voor de ronde begint
  land.wav            landing: lage dreun met grit
  slide.wav           slide: schrapend geluid met een korte piep
  round_start.wav     korte muziekstoot bij de start van de ronde

Deterministic (fixed seeds), mono 44.1 kHz 16-bit, stdlib only. `python3 tools/gen_unknown_sfx.py`
schrijft ze naar assets/sounds/ en print duur en piekniveau per bestand.

Waarom gegenereerd: van deze acht bestanden was de herkomst niet vastgelegd (ffmpeg-conversie zonder
bron of script), dus ze konden niet mee een commerciële build in. Zie ASSETS.md en CREDITS.md.
"""

from __future__ import annotations

import math
import os
import random
import struct
import wave

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")
TAU = 2.0 * math.pi


# --- helpers ---------------------------------------------------------------------------------------


def lowpass(samples: list[float], cutoff: float) -> list[float]:
    a = 1.0 - math.exp(-TAU * cutoff / SR)
    out = []
    s = 0.0
    for v in samples:
        s += (v - s) * a
        out.append(s)
    return out


def highpass(samples: list[float], cutoff: float) -> list[float]:
    low = lowpass(samples, cutoff)
    return [v - l for v, l in zip(samples, low)]


def room(samples: list[float], taps=((0.045, 0.22), (0.11, 0.12), (0.19, 0.06))) -> list[float]:
    """Cheap room: a few delayed, damped copies. Gives a shot or a click a place to happen."""
    out = list(samples)
    for delay, gain in taps:
        d = int(delay * SR)
        out.extend([0.0] * d)
        for i, v in enumerate(samples):
            out[i + d] += v * gain
    return out


def fade(samples: list[float], ms_in: float = 2.0, ms_out: float = 8.0) -> list[float]:
    n = len(samples)
    a = max(1, int(ms_in * SR / 1000.0))
    b = max(1, int(ms_out * SR / 1000.0))
    out = list(samples)
    for i in range(min(a, n)):
        out[i] *= i / a
    for i in range(min(b, n)):
        out[n - 1 - i] *= i / b
    return out


def normalize(samples: list[float], peak_db: float = -1.0) -> list[float]:
    peak = max(abs(s) for s in samples) or 1.0
    target = 10.0 ** (peak_db / 20.0)
    return [s / peak * target for s in samples]


def write_wav(name: str, samples: list[float]) -> None:
    path = os.path.join(OUT, name)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767.0)) for s in samples))


def put(buf: list[float], at: float, samples: list[float], gain: float = 1.0) -> None:
    start = int(at * SR)
    need = start + len(samples)
    if need > len(buf):
        buf.extend([0.0] * (need - len(buf)))
    for i, v in enumerate(samples):
        buf[start + i] += v * gain


def seconds(n: float) -> float:
    return n


def sine_burst(freq: float, length: float, decay: float, amp: float = 1.0,
               drop_to: float | None = None, attack: float = 0.001) -> list[float]:
    """Sine with an exponential decay; `drop_to` bends the pitch down over the burst (a thump)."""
    n = int(length * SR)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = freq if drop_to is None else drop_to + (freq - drop_to) * math.exp(-t / max(decay * 0.8, 1e-4))
        phase += TAU * f / SR
        a = (t / attack) if t < attack else 1.0
        out.append(math.sin(phase) * math.exp(-t / decay) * amp * a)
    return out


def noise_burst(rng: random.Random, length: float, decay: float, amp: float = 1.0,
                cutoff: float | None = None, hp: float | None = None) -> list[float]:
    n = int(length * SR)
    out = [rng.uniform(-1.0, 1.0) * math.exp(-(i / SR) / decay) * amp for i in range(n)]
    if cutoff is not None:
        out = lowpass(out, cutoff)
    if hp is not None:
        out = highpass(out, hp)
    return out


def click(freq: float, length: float = 0.03, decay: float = 0.004, amp: float = 0.5) -> list[float]:
    """A hard, short tick: metal on metal."""
    n = int(length * SR)
    out = []
    for i in range(n):
        t = i / SR
        s = math.sin(TAU * freq * t) + 0.5 * math.sin(TAU * freq * 2.7 * t) + 0.25 * math.sin(TAU * freq * 5.1 * t)
        out.append(s * math.exp(-t / decay) * amp)
    return out


def scrape(rng: random.Random, length: float, gain: float = 1.0, wobble: float = 0.0) -> list[float]:
    """Band-limited noise with an amplitude wobble, the sound of a magazine sliding in a well."""
    n = int(length * SR)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    band = lowpass(highpass(raw, 600.0), 3200.0)
    out = []
    for i, v in enumerate(band):
        t = i / SR
        k = math.sin(math.pi * min(t / length, 1.0)) ** 0.6
        mod = 1.0 + wobble * math.sin(TAU * 26.0 * t) * math.sin(TAU * 7.0 * t)
        out.append(v * k * mod * gain)
    return out


# --- de acht geluiden ------------------------------------------------------------------------------


def lmg_fire() -> list[float]:
    rng = random.Random(101)
    n = int(0.50 * SR)
    y = [0.0] * n
    put(y, 0.0, noise_burst(rng, 0.10, 0.010, 0.55, hp=900.0))          # crack
    put(y, 0.0, noise_burst(rng, 0.06, 0.006, 0.45, hp=1500.0))         # sharp edge
    put(y, 0.0, sine_burst(700.0, 0.06, 0.014, 0.22))                   # mid snap
    put(y, 0.0, sine_burst(96.0, 0.40, 0.085, 1.0, drop_to=46.0))       # boom
    put(y, 0.0, sine_burst(190.0, 0.18, 0.045, 0.42))                   # body
    put(y, 0.0, click(1700.0, 0.04, 0.010, 0.30))                       # mechanism
    tail = noise_burst(rng, 0.34, 0.16, 0.22, cutoff=850.0)
    put(y, 0.02, tail)                                                   # low tail
    return normalize(room(fade(y, 2.0, 25.0)), -1.0)


def slug_fire() -> list[float]:
    rng = random.Random(202)
    n = int(0.90 * SR)
    y = [0.0] * n
    put(y, 0.0, noise_burst(rng, 0.18, 0.016, 0.6, hp=650.0))            # blast
    put(y, 0.0, sine_burst(72.0, 0.80, 0.20, 1.0, drop_to=34.0))         # sub boom
    put(y, 0.0, sine_burst(150.0, 0.30, 0.07, 0.5))                      # body
    put(y, 0.0, click(900.0, 0.05, 0.012, 0.25))
    rumble = noise_burst(rng, 0.75, 0.35, 0.28, cutoff=420.0)            # long low rumble
    put(y, 0.03, rumble)
    put(y, 0.11, rumble[: int(0.5 * SR)], 0.35)                          # reflection off the far wall
    put(y, 0.21, rumble[: int(0.4 * SR)], 0.18)
    return normalize(room(fade(y, 2.0, 40.0)), -1.2)


def reload() -> list[float]:
    rng = random.Random(303)
    y: list[float] = []
    put(y, 0.06, click(2600.0, 0.03, 0.006, 0.55))                       # mag release
    put(y, 0.06, sine_burst(240.0, 0.06, 0.020, 0.25))
    put(y, 0.14, scrape(rng, 0.26, 0.45, wobble=0.45))                   # magazine slides out
    put(y, 0.20, click(1500.0, 0.02, 0.005, 0.20), 0.6)
    put(y, 0.55, sine_burst(140.0, 0.12, 0.035, 0.55))                   # magazine seats
    put(y, 0.55, click(1050.0, 0.05, 0.014, 0.6))
    put(y, 0.56, click(2800.0, 0.02, 0.005, 0.35))
    put(y, 0.70, click(1900.0, 0.02, 0.006, 0.30))                       # palm tap
    put(y, 0.86, scrape(rng, 0.14, 0.35, wobble=0.2))                    # bolt back
    put(y, 1.00, click(2100.0, 0.04, 0.010, 0.55))
    put(y, 1.06, scrape(rng, 0.10, 0.30, wobble=0.15))                   # bolt forward
    put(y, 1.16, sine_burst(180.0, 0.10, 0.030, 0.50))                   # clack
    put(y, 1.16, click(1300.0, 0.05, 0.012, 0.65))
    put(y, 1.32, click(2400.0, 0.02, 0.004, 0.22))                       # settle
    return normalize(room(fade(y, 2.0, 30.0), ((0.05, 0.16), (0.12, 0.08))), -1.5)


def radar_standby() -> list[float]:
    n = int(1.45 * SR)
    y = [0.0] * n
    # A short upward sweep, like the radar dish waking up.
    sweep = []
    phase = 0.0
    for i in range(int(0.34 * SR)):
        t = i / SR
        f = 320.0 + 780.0 * (t / 0.34) ** 1.4
        phase += TAU * f / SR
        sweep.append(math.sin(phase) * math.sin(math.pi * min(t / 0.34, 1.0)) ** 0.8 * 0.5)
    put(y, 0.05, sweep)
    # Two pings, the second a little lower: the standby tone.
    for at, freq in ((0.50, 1480.0), (0.92, 1120.0)):
        ping = sine_burst(freq, 0.42, 0.09, 0.7)
        put(y, at, ping)
        put(y, at, sine_burst(freq * 2.0, 0.30, 0.06, 0.18))
        put(y, at + 0.011, sine_burst(freq * 1.5, 0.26, 0.05, 0.10))
    hum = sine_burst(96.0, 1.40, 0.60, 0.10)
    put(y, 0.0, hum)
    return normalize(room(fade(y, 3.0, 60.0), ((0.07, 0.18), (0.15, 0.10), (0.26, 0.05))), -3.0)


def round_starting() -> list[float]:
    rng = random.Random(404)
    n = int(1.60 * SR)
    y = [0.0] * n
    for i, freq in enumerate((660.0, 880.0, 1320.0)):
        at = 0.06 + i * 0.26
        beep = sine_burst(freq, 0.20, 0.10, 0.45, attack=0.004)
        put(y, at, beep)
        put(y, at, sine_burst(freq * 2.0, 0.16, 0.06, 0.12))
    riser = noise_burst(rng, 1.05, 0.55, 0.30, hp=500.0)
    riser = [v * (i / len(riser)) ** 1.5 for i, v in enumerate(riser)]     # swells into the last beep
    put(y, 0.20, riser)
    put(y, 1.10, sine_burst(90.0, 0.45, 0.12, 0.55, drop_to=50.0))         # "ready" thump
    return normalize(room(fade(y, 3.0, 50.0)), -2.0)


def land() -> list[float]:
    rng = random.Random(505)
    n = int(0.18 * SR)
    y = [0.0] * n
    put(y, 0.0, sine_burst(88.0, 0.16, 0.040, 1.0, drop_to=48.0))       # body hits the floor
    put(y, 0.0, sine_burst(430.0, 0.10, 0.028, 0.40))                   # mid thump, audible on small speakers
    put(y, 0.0, sine_burst(980.0, 0.06, 0.014, 0.22))                   # gear rattle
    put(y, 0.0, noise_burst(rng, 0.09, 0.014, 0.45, cutoff=2500.0))     # grit
    put(y, 0.0, click(620.0, 0.03, 0.007, 0.18))
    return normalize(room(fade(y, 1.0, 18.0), ((0.035, 0.12),)), -1.5)


def slide() -> list[float]:
    rng = random.Random(606)
    length = 0.55
    n = int(length * SR)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    band = lowpass(highpass(raw, 420.0), 2600.0)
    out = []
    for i, v in enumerate(band):
        t = i / SR
        # Attack fast, decay slow; the grit pulses as the surface changes under the shoes.
        env = (t / 0.04) if t < 0.04 else math.exp(-(t - 0.04) / 0.30)
        grit = 0.6 + 0.4 * abs(math.sin(TAU * 17.0 * t + 0.8 * math.sin(TAU * 3.0 * t)))
        out.append(v * env * grit)
    # A short friction squeak right at the start, gone before the scrape settles.
    squeak = sine_burst(1150.0, 0.14, 0.045, 0.10)
    put(out, 0.01, squeak)
    return normalize(room(fade(out, 4.0, 40.0), ((0.06, 0.10),)), -2.5)


def round_start() -> list[float]:
    n = int(2.60 * SR)
    y = [0.0] * n
    # Three drum hits, each heavier than the last, then one big downbeat with a low chord.
    for i, (at, gain) in enumerate(((0.02, 0.5), (0.42, 0.7), (0.82, 0.9))):
        put(y, at, sine_burst(62.0, 0.40, 0.14, gain, drop_to=44.0))
        put(y, at, noise_burst(random.Random(700 + i), 0.20, 0.03, 0.25 * gain, cutoff=1800.0))
    chord_at = 1.18
    chord = [0.0] * int(1.30 * SR)
    for freq, amp in ((110.0, 0.55), (164.8, 0.40), (220.0, 0.36), (329.6, 0.24), (440.0, 0.12), (659.3, 0.07)):
        put(chord, 0.0, sine_burst(freq, 1.28, 0.55, amp, attack=0.04))
    put(y, chord_at, chord)
    put(y, chord_at, sine_burst(55.0, 1.10, 0.35, 0.32, drop_to=40.0))
    put(y, chord_at, noise_burst(random.Random(808), 0.30, 0.05, 0.35, cutoff=2200.0))
    return normalize(room(fade(y, 4.0, 120.0), ((0.09, 0.14), (0.21, 0.07))), -1.5)


## length in s and peak in dBFS, matched to the files they replace so the mix stays the same
FILES = {
    "lmg_fire.wav": (lmg_fire, 0.52, -1.1),
    "slug_fire.wav": (slug_fire, 0.95, -1.0),
    "reload.wav": (reload, 1.95, -0.9),
    "radar_standby.wav": (radar_standby, 1.45, -5.1),
    "round_starting.wav": (round_starting, 1.60, -4.4),
    "land.wav": (land, 0.18, -6.7),
    "slide.wav": (slide, 0.55, -8.7),
    "round_start.wav": (round_start, 2.60, -6.9),
}


def trim(samples: list[float], length: float) -> list[float]:
    """Cut the room tail at the length the game expects, with a short fade so it never clicks."""
    n = int(length * SR)
    if len(samples) <= n:
        return samples
    out = samples[:n]
    b = min(int(0.03 * SR), n)
    for i in range(b):
        out[n - 1 - i] *= i / b
    return out


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for name, (fn, length, peak_db) in FILES.items():
        samples = normalize(trim(fn(), length), peak_db)
        write_wav(name, samples)
        peak = max(abs(s) for s in samples)
        rms = math.sqrt(sum(s * s for s in samples) / len(samples))
        print("%-22s %5.2f s  peak %5.1f dB  rms %5.1f dB" % (
            name, len(samples) / SR,
            20.0 * math.log10(peak + 1e-9), 20.0 * math.log10(rms + 1e-9)))
    print("wrote", len(FILES), "sounds to", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
