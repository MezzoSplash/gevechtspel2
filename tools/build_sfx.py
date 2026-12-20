#!/usr/bin/env python3
"""Build game SFX from CC0 sources (see CREDITS.md). Mono 44.1 kHz 16-bit WAV: trimmed, faded, normalized.

Usage: python3 tools/build_sfx.py <src_dir>
<src_dir> holds the unpacked downloads:
  Prepared SFX Library/          The Free Firearm Sound Library (OpenGameArt, CC0)
  kenney_impact/Audio/           Kenney Impact Sounds (CC0)
  kenney_scifi/Audio/            Kenney Sci-fi Sounds (CC0)
  kenney_ui/Audio/               Kenney Interface Sounds (CC0)
  tts/                           raw Piper TTS takes, voice en_US-ljspeech-high (LJ Speech, public domain):
                                   echo "Friendly radar online." | piper -m en_US-ljspeech-high.onnx -f tts/friendly_radar_online.wav
                                   echo "Enemy radar online." | piper -m en_US-ljspeech-high.onnx -f tts/enemy_radar_online.wav
                                   echo "RCXplodie ready for deployment." | piper -m en_US-ljspeech-high.onnx -f tts/rcxd_ready_for_deployment.wav
                                   echo "Enemy RCXplodie inbound." | piper -m en_US-ljspeech-high.onnx -f tts/enemy_rcxd_inbound.wav
                                   echo "Friendly RCXplodie deployed." | piper -m en_US-ljspeech-high.onnx -f tts/friendly_rcxd_deployed.wav
Needs ffmpeg and numpy. Writes into assets/sounds/.
"""
import os
import subprocess
import sys
import wave

import numpy as np

SR = 44100
SRC = sys.argv[1] if len(sys.argv) > 1 else "."
FF = os.path.join(SRC, "Prepared SFX Library") + "/"
K = SRC + "/"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds") + "/"

def load(path, hp=40, extra=""):
    af = f"highpass=f={hp}" if hp else "anull"
    if extra:
        af += "," + extra
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-af", af, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)

def onset(x, near=None):
    e = np.convolve(np.abs(x), np.ones(64) / 64, mode="same")
    thr = e.max() * 0.25
    idx = np.argmax(e > thr)
    # walk back to where the transient starts rising
    lo = max(idx - int(0.02 * SR), 0)
    small = np.where(e[lo:idx] < thr * 0.08)[0]
    return lo + (small[-1] if len(small) else 0)

def shape(x, length, hold=0.35, floor_db=-60.0, pre=0.003):
    n = int(length * SR)
    y = x[:n].copy()
    if len(y) < n:
        y = np.pad(y, (0, n - len(y)))
    t = np.arange(n) / n
    fade = np.ones(n)
    k = t > hold
    fade[k] = 10 ** ((floor_db / 20.0) * ((t[k] - hold) / (1 - hold)) ** 1.3)
    a = int(pre * SR)
    fade[:a] *= np.linspace(0, 1, a) if a else 1
    return y * fade

def norm(y, peak_db=-1.0):
    return y / max(np.abs(y).max(), 1e-9) * 10 ** (peak_db / 20.0)

def filt(y, af):
    """Run a float signal through an ffmpeg filter chain."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-af", af,
                          "-f", "f32le", "-"], input=y.astype(np.float32).tobytes(), capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)[:len(y)]

ONLY = set(filter(None, os.environ.get("SFX_ONLY", "").split(",")))  # e.g. SFX_ONLY=smg_fire.wav,knife_hit.wav


def write(name, y):
    if ONLY and name not in ONLY:
        return
    y = np.clip(y, -1, 1)
    with wave.open(OUT + name, "w") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((y * 32767).astype("<i2").tobytes())
    print(f"{name:22s} {len(y)/SR:.2f}s {os.path.getsize(OUT+name)}B")


def rc_boom():
    # Heavier than grenade_boom, and still a blast on small speakers: the body sits around
    # 60–180 Hz instead of a subsonic sine. Distortion on the sub throws harmonics upward.
    # The tail is still going at one second, which is how long the driver's camera holds.
    dur = 1.75
    n = int(dur * SR)
    t = np.arange(n) / SR
    rng = np.random.default_rng(41)
    attack = np.minimum(t / 0.0022, 1.0)
    # Lands near 70 Hz so the tail is still a boom, not a subsonic rumble.
    freq = 70.0 + 90.0 * np.exp(-t / 0.20)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    sub = np.tanh(2.6 * np.sin(phase)) * attack * np.exp(-t / 0.46)
    # Overtones of that sub, highpassed, so a small speaker still hears the size.
    speaker = filt(np.tanh(4.2 * np.sin(phase)) * attack * np.exp(-t / 0.34), "highpass=f=110,lowpass=f=520")
    punch_f = 120.0 + 60.0 * np.exp(-t / 0.10)
    punch_p = 2 * np.pi * np.cumsum(punch_f) / SR
    punch = np.tanh(2.4 * np.sin(punch_p)) * attack * np.exp(-t / 0.26)
    crunch_f = 240.0 + 260.0 * np.exp(-t / 0.04)
    crunch_p = 2 * np.pi * np.cumsum(crunch_f) / SR
    crunch = np.tanh(3.0 * np.sin(crunch_p)) * attack * np.exp(-t / 0.05)
    crunch_n = filt(rng.standard_normal(n) * attack * np.exp(-t / 0.09), "highpass=f=180,lowpass=f=1100")
    crack = filt(rng.standard_normal(n) * np.exp(-t / 0.008) * np.minimum(t / 0.0005, 1.0),
                 "highpass=f=1200,lowpass=f=7500")
    late = np.clip((t - 0.05) / 0.02, 0, 1) * np.exp(-np.maximum(t - 0.05, 0) / 0.30)
    grit = filt(rng.standard_normal(n) * late, "highpass=f=300,lowpass=f=3400")
    y = (0.72 * norm(sub, 0) + 0.70 * norm(speaker, 0) + 0.64 * norm(punch, 0)
         + 0.42 * norm(crunch, 0) + 0.40 * norm(crunch_n, 0) + 0.36 * norm(crack, 0)
         + 0.16 * norm(grit, 0))
    y = np.tanh(1.35 * y) / np.tanh(1.35)
    write("rcxd_boom.wav", norm(shape(y, dur, hold=0.50, floor_db=-48, pre=0.001), -1.0))


def rc_drive():
    # Seamless 0.5 s loop. 100 Hz lands on an integer sample period (441 samples), and 0.5 s is
    # exactly 50 of those, so every harmonic loops. Two gear meshes (6 and 11 teeth) beat once
    # per revolution. Noise grit is crossfaded over one revolution so the join does not click.
    f0 = 100.0
    cyc = SR // int(f0)
    n = cyc * 50
    total = n + cyc
    t = np.arange(total) / SR
    ph = 2 * np.pi * f0 * t

    def partials(mult, weights):
        z = np.zeros(total)
        for k, w in weights:
            z += (w / k) * np.sin(mult * k * ph)
        return np.tanh(1.7 * z)

    motor = partials(1, ((1, 1.0), (2, 0.28), (3, 0.62), (5, 0.30), (7, 0.14)))
    motor *= 0.80 + 0.20 * (0.5 + 0.5 * np.sin(ph))
    # A little periodic FM keeps the mesh from sounding like a static synth tone.
    gear = np.tanh(1.9 * (
        np.sin(6 * ph + 0.22 * np.sin(ph))
        + 0.55 * np.sin(12 * ph + 0.22 * np.sin(ph))
        + 0.32 * np.sin(18 * ph)
        + 0.18 * np.sin(24 * ph)))
    pinion = np.tanh(1.6 * (
        np.sin(11 * ph) + 0.45 * np.sin(22 * ph) + 0.22 * np.sin(33 * ph)))
    chip = np.exp(14.0 * (np.cos(ph) - 1.0))
    gear = gear * (0.72 + 0.28 * chip)
    ring = np.sin(19 * ph) * (0.35 + 0.65 * np.maximum(gear, 0.0))
    rng = np.random.default_rng(17)
    grit = filt(rng.standard_normal(total), "highpass=f=1600,lowpass=f=6500")
    grit *= 0.30 + 0.70 * (0.5 + 0.5 * gear)
    y = (0.34 * norm(motor, 0) + 0.70 * norm(gear, 0) + 0.46 * norm(pinion, 0)
         + 0.22 * norm(ring, 0) + 0.14 * norm(grit, 0))
    w = 0.5 - 0.5 * np.cos(np.pi * np.linspace(0.0, 1.0, cyc))
    out = y[:n].copy()
    out[:cyc] = y[:cyc] * w + y[n:n + cyc] * (1.0 - w)
    out -= out.mean()
    out = norm(out, -3.0)
    # The wrap has to be no steeper than a tooth edge already in the loop. A broken crossfade
    # jumps harder than anything inside the clip.
    jump = abs(float(out[0] - out[-1]))
    steps = np.abs(np.diff(out))
    print(f"  drive loop jump {jump:.5f}  median step {float(np.median(steps)):.5f}  max {float(steps.max()):.5f}")
    if jump > float(steps.max()) * 1.25:
        raise SystemExit("rcxd_drive.wav loop clicks")
    write("rcxd_drive.wav", out)


def rc_sounds():
    rc_boom()
    rc_drive()


def whizz():
    # Own synthesis (CC0), #528 point 6: a bullet passing the head. Noise through a resonator whose pitch falls
    # from high to low as the round goes by (Doppler), a faint whistle on the same curve and a soft snap at the
    # pass. Numpy only. Levelled to -22 dB mean: the impact sounds' loudness, under the radar lines (-20.6 dB).
    rng = np.random.default_rng(29)
    n = int(0.30 * SR)
    t = np.arange(n) / SR
    t0 = 0.075  # the moment it passes
    f = 1000 + 3600 / (1 + np.exp((t - t0) / 0.012))
    noise = rng.standard_normal(n)
    y = np.zeros(n)
    y1 = y2 = 0.0
    r = 0.985
    for i in range(n):  # two-pole resonator, its centre follows f
        c = 2 * r * np.cos(2 * np.pi * f[i] / SR)
        y0 = noise[i] * (1 - r) + c * y1 - r * r * y2
        y[i] = y0
        y2, y1 = y1, y0
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR)
    env = np.where(t < t0, (t / t0) ** 2.2, np.exp(-(t - t0) / 0.05))
    snap = np.zeros(n)
    k = int(t0 * SR)
    snap[k:k + 90] = rng.standard_normal(90) * np.exp(-np.arange(90) / 18)
    y = norm((norm(y, 0) + 0.18 * tone) * env + 0.5 * snap, -1.0)
    a = int(0.002 * SR)
    y[:a] *= np.linspace(0, 1, a)
    y[-a:] *= np.linspace(1, 0, a)
    y *= 10 ** ((-22.0 - 20 * np.log10(np.sqrt(np.mean(y ** 2)))) / 20)
    write("whizz.wav", y)


# These are synthesized here. A partial run must not load the Kenney tree or rewrite the radar lines.
if ONLY and ONLY <= {"rcxd_boom.wav", "rcxd_drive.wav", "whizz.wav"}:
    if ONLY & {"rcxd_boom.wav", "rcxd_drive.wav"}:
        rc_sounds()
    whizz()
    raise SystemExit(0)


def gun(src, name, length, hold, drive, peak_db=-1.0):
    x = load(FF + src)
    s = max(onset(x) - int(0.003 * SR), 0)
    y = norm(shape(x[s:], length, hold), 0.0)
    y = np.tanh(drive * y) / np.tanh(drive)  # soft saturation: denser crack, same peak
    write(name, norm(y, peak_db))

gun("AR-15/D_32P.wav", "rifle_fire.wav", 0.55, 0.30, 3.0)
gun("Walther PPQ/X_39P.wav", "pistol_fire.wav", 0.50, 0.30, 2.0)

def shotgun():
    # Nova blast with a bass shelf, plus a synthesized sub thump, a short noise crack on the transient and a bit of
    # Kenney low-frequency rumble for the tail, then saturated together.
    length = 1.0
    x = load(FF + "Nova/O_21P.wav", hp=30, extra="bass=g=6:f=120:w=0.8")
    s = max(onset(x) - int(0.003 * SR), 0)
    body = norm(shape(x[s:], length, 0.30), 0.0)
    n = len(body)
    t = np.arange(n) / SR
    freq = 55.0 + 45.0 * np.exp(-t / 0.05)
    sub = np.sin(2 * np.pi * np.cumsum(freq) / SR) * np.exp(-t / 0.08) * np.minimum(t / 0.002, 1.0)
    rng = np.random.default_rng(7)
    crack = filt(rng.standard_normal(n) * np.exp(-t / 0.0025), "highpass=f=1800")
    rumble = load(K + "kenney_scifi/Audio/lowFrequency_explosion_000.ogg", hp=25)
    rumble = norm(shape(rumble, length, 0.15, pre=0.0), 0.0)[:n]
    y = body + 0.30 * sub + 0.50 * norm(crack, 0.0) + 0.15 * rumble
    y = norm(y, 0.0)
    y = np.tanh(3.0 * y) / np.tanh(3.0)
    write("shotgun_fire.wav", norm(y, -1.0))

shotgun()
gun("Tikka/W_29P.wav", "sniper_fire.wav", 1.40, 0.30, 2.5)

for i in range(5):
    x = load(K + f"kenney_impact/Audio/footstep_concrete_00{i}.ogg", hp=60)
    write("step.wav" if i == 0 else f"step_{i}.wav", norm(shape(x, len(x) / SR, 0.7, pre=0.0), -3.0))

x = load(K + "kenney_impact/Audio/impactPunch_medium_000.ogg")
write("hurt.wav", norm(shape(x, 0.40, 0.5, pre=0.0), -2.0))

crunch = load(K + "kenney_scifi/Audio/explosionCrunch_001.ogg", hp=30)
low = load(K + "kenney_scifi/Audio/lowFrequency_explosion_000.ogg", hp=25)
n = int(2.0 * SR)
mix = np.zeros(n)
mix[:min(n, len(crunch))] += norm(crunch, 0)[:n]
mix[:min(n, len(low))] += norm(low, 0)[:n] * 0.8
write("grenade_boom.wav", norm(shape(mix, 2.0, 0.35, pre=0.0), -1.0))

# Melee swing: own synthesis (CC0), band-passed noise sweeping up then down.
rng = np.random.default_rng(11)
n = int(0.26 * SR)
t = np.arange(n) / n
noise = rng.standard_normal(n)
swing = np.zeros(n)
for lo, hi, w in ((300, 900, 0.6), (900, 2400, 1.0), (2400, 5000, 0.35)):
    band = filt(noise, f"highpass=f={lo},lowpass=f={hi}")
    swing += band * w * np.sin(np.pi * np.clip((t - 0.05 * (lo / 900)) / 0.9, 0, 1)) ** 2
write("melee_swing.wav", norm(swing * (0.25 + 0.75 * t ** 0.5) * (1 - t) ** 0.6, -4.0))

punch = load(K + "kenney_impact/Audio/impactPunch_heavy_001.ogg")
clank = load(K + "kenney_impact/Audio/impactPlate_light_002.ogg", hp=200)
n = int(0.40 * SR)
hit = np.zeros(n)
hit[:min(n, len(punch))] += norm(punch, 0)[:n]
hit[:min(n, len(clank))] += norm(clank, 0)[:n] * 0.35
hit = np.tanh(2.0 * norm(hit, 0)) / np.tanh(2.0)
write("melee_hit.wav", norm(shape(hit, 0.40, 0.4, pre=0.0), -1.0))

def radio(src, name, peak_db=-1.5, mean_db=None):
    if ONLY and name not in ONLY:
        return
    # Radio announcer: band-limited voice, saturation, a squelch burst before and a short tail after.
    v = load(K + "tts/" + src, hp=0, extra="highpass=f=320,lowpass=f=3300,highpass=f=320,lowpass=f=3300")
    v = norm(v, 0.0)
    v = np.tanh(3.0 * v) / np.tanh(3.0)
    pre, post = int(0.10 * SR), int(0.12 * SR)
    total = pre + len(v) + post
    y = np.zeros(total)
    y[pre:pre + len(v)] += v
    rng = np.random.default_rng(3)
    hiss = filt(rng.standard_normal(total), "highpass=f=900,lowpass=f=4500")
    hiss = norm(hiss, 0.0)
    env = np.full(total, 0.035)
    sq = int(0.06 * SR)
    env[:sq] = 0.30 * np.linspace(1, 0.4, sq)
    env[total - post:total - post + sq] = 0.22 * np.linspace(1, 0.2, sq)
    env[total - post + sq:] = 0.0
    y += hiss * env
    y = norm(shape(y, total / SR, 0.92, pre=0.002), peak_db)
    if mean_db is not None:
        # Level by loudness (RMS, as ffmpeg volumedetect's mean_volume), not by peak: takes differ in shape.
        y *= 10 ** ((mean_db - 20 * np.log10(np.sqrt(np.mean(y ** 2)))) / 20)
    write(name, y)

radio("friendly_radar_online.wav", "radar_friendly.wav")
radio("enemy_radar_online.wav", "radar_enemy.wav")
# The RCXplodie lines sit at the loudness of the shipped radar_friendly / radar_enemy clips (-20.6 dB mean).
radio("rcxd_ready_for_deployment.wav", "rcxd_ready.wav", mean_db=-20.6)
if os.path.exists(K + "tts/enemy_rcxd_inbound.wav"):
    radio("enemy_rcxd_inbound.wav", "rcxd_enemy.wav", mean_db=-20.6)
    radio("friendly_rcxd_deployed.wav", "rcxd_friendly.wav", mean_db=-20.6)

def trickshot():
    # Trickshot sting: Kenney Interface rising sweep, then the two-tone chime plus an octave-up copy for sparkle.
    sweep = load(K + "kenney_ui/Audio/maximize_005.ogg", hp=120)
    chime = load(K + "kenney_ui/Audio/confirmation_002.ogg", hp=120)
    sparkle = load(K + "kenney_ui/Audio/confirmation_002.ogg", hp=400, extra=f"asetrate={SR*2},aresample={SR}")
    total = int(0.68 * SR)
    y = np.zeros(total)
    def put(x, at, gain):
        a = int(at * SR)
        n = min(len(x), total - a)
        y[a:a + n] += x[:n] * gain
    put(norm(sweep, 0.0), 0.0, 0.55)
    put(norm(chime, 0.0), 0.07, 1.0)
    put(norm(sparkle, 0.0), 0.07, 0.35)
    y = np.tanh(1.6 * y) / np.tanh(1.6)
    write("trickshot.wav", norm(shape(y, total / SR, 0.7, pre=0.002), -2.0))

if os.path.isdir(K + "kenney_ui/Audio"):
    trickshot()


# --- v0.2.18: SMG, revolver, throwing knife ---------------------------------------------------------------
gun("PPSh/P_22P.wav", "smg_fire.wav", 0.32, 0.22, 2.6, peak_db=-2.0)
gun("Ruger Single Six/S_11P.wav", "revolver_fire.wav", 1.10, 0.30, 2.8)


def knife_throw():
    # Own synthesis (CC0): a short, high whoosh with a little flutter (the blade spinning).
    rng = np.random.default_rng(23)
    n = int(0.22 * SR)
    t = np.arange(n) / n
    noise = rng.standard_normal(n)
    y = np.zeros(n)
    for lo, hi, w in ((700, 1800, 0.7), (1800, 4200, 1.0), (4200, 8000, 0.4)):
        y += filt(noise, f"highpass=f={lo},lowpass=f={hi}") * w
    flutter = 0.65 + 0.35 * np.sin(2 * np.pi * 38 * t * 0.22 * (1 + t))
    env = np.sin(np.pi * np.clip(t / 0.85, 0, 1)) ** 1.5
    write("knife_throw.wav", norm(y * env * flutter, -5.0))


def knife_hit():
    # Kenney Impact: a light metal clink on top of a short wood thud (the blade sticking in).
    clink = load(K + "kenney_impact/Audio/impactMetal_light_002.ogg", hp=300)
    thud = load(K + "kenney_impact/Audio/impactWood_light_001.ogg", hp=80)
    n = int(0.35 * SR)
    y = np.zeros(n)
    y[:min(n, len(thud))] += norm(thud, 0)[:n]
    y[:min(n, len(clink))] += norm(clink, 0)[:n] * 0.6
    write("knife_hit.wav", norm(shape(y, 0.35, 0.35, pre=0.0), -2.0))


knife_throw()
knife_hit()
rc_sounds()
whizz()
