#!/usr/bin/env python3
"""Synthesises all of Banners of Eldmoor's music and sound effects from scratch.

Everything here is original: notes are written out below and every instrument is
built from sine waves and noise, so the output has no third-party licence.

Needs python3 + numpy, and ffmpeg (with libvorbis) on PATH to write .ogg files.
Run from the repo root:  python3 tools/audio/make_audio.py
Writes assets/audio/music/*.ogg and assets/audio/sfx/*.ogg
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 44100
RNG = np.random.default_rng(1977)
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_MUSIC = os.path.join(ROOT, "assets", "audio", "music")
OUT_SFX = os.path.join(ROOT, "assets", "audio", "sfx")


# ---------------------------------------------------------------- helpers

def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12.0)


NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def n(name):
    """'D4', 'F#3', 'Bb2' -> midi number."""
    base = NOTE[name[0]]
    rest = name[1:]
    while rest and rest[0] in "#b":
        base += 1 if rest[0] == "#" else -1
        rest = rest[1:]
    return base + 12 * (int(rest) + 1)


def tvec(dur):
    return np.arange(int(dur * SR)) / SR


def env_adsr(length, a, d, s, r, sr=SR):
    """ADSR envelope over `length` samples; r is the release at the end."""
    a_n, d_n, r_n = int(a * sr), int(d * sr), int(r * sr)
    e = np.full(length, s, dtype=np.float64)
    a_n = min(a_n, length)
    e[:a_n] = np.linspace(0, 1, a_n, endpoint=False) if a_n else e[:a_n]
    d_end = min(length, a_n + d_n)
    if d_end > a_n:
        e[a_n:d_end] = np.linspace(1, s, d_end - a_n, endpoint=False)
    if r_n and length > r_n:
        e[-r_n:] *= np.linspace(1, 0, r_n)
    return e


def fft_filter(x, lo=None, hi=None, slope=1.0):
    """Gentle band-pass by FFT. lo/hi in Hz; slope sets roll-off order."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if hi:
        g /= np.sqrt(1 + (f / hi) ** (4 * slope))
    if lo:
        g /= np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (4 * slope))
    return np.fft.irfft(spec * g, len(x))


def convolve(x, ir):
    size = len(x) + len(ir) - 1
    nfft = 1 << (size - 1).bit_length()
    return np.fft.irfft(np.fft.rfft(x, nfft) * np.fft.rfft(ir, nfft), nfft)[:size]


def make_ir(seconds, decay, bright=6000, seed=0):
    rng = np.random.default_rng(seed)
    t = tvec(seconds)
    ir = rng.standard_normal(len(t)) * np.exp(-t / decay)
    ir = fft_filter(ir, lo=180, hi=bright)
    ir[: int(0.012 * SR)] *= np.linspace(0, 1, int(0.012 * SR))
    return ir / np.sqrt(np.sum(ir ** 2))


def reverb_stereo(x, wet, seconds=2.4, decay=0.55, bright=6000):
    l = convolve(x, make_ir(seconds, decay, bright, 11))
    r = convolve(x, make_ir(seconds, decay, bright, 23))
    return np.stack([l, r]) * wet


def pan(x, p):
    """p from -1 (left) to 1 (right), equal power."""
    a = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)])


def add_at(buf, sig, start):
    """Add mono or stereo `sig` into stereo `buf` at sample `start`, wrapping round
    the end so music loops seamlessly."""
    if sig.ndim == 1:
        sig = np.stack([sig, sig])
    L = buf.shape[1]
    s = start % L
    end = s + sig.shape[1]
    if end <= L:
        buf[:, s:end] += sig
    else:
        first = L - s
        buf[:, s:] += sig[:, :first]
        rest = sig[:, first:]
        while rest.shape[1] > 0:
            k = min(L, rest.shape[1])
            buf[:, :k] += rest[:, :k]
            rest = rest[:, k:]


def wrap_add(buf, sig):
    """Fold a long tail (e.g. reverb) back onto the start of a loop."""
    add_at(buf, sig, 0)


# ---------------------------------------------------------------- instruments

def pluck(freq, dur, bright=1.0, vel=1.0):
    """Lute / harp style plucked string: decaying harmonics, highs fade first."""
    t = tvec(dur)
    out = np.zeros_like(t)
    for h in range(1, 16):
        f = freq * h * (1 + 0.0004 * h * h)
        if f > SR / 2.2:
            break
        amp = (1.0 / h ** 1.1) * (np.sin(np.pi * h * 0.18) ** 2 + 0.08)
        dec = 1.4 / (1 + 0.55 * h * (1.3 - 0.3 * bright))
        out += amp * np.exp(-t / dec) * np.sin(2 * np.pi * f * t + RNG.uniform(0, 6.28))
    out *= env_adsr(len(t), 0.002, 0.0, 1.0, 0.05)
    return out * vel * 0.35


def flute(freq, dur, vel=1.0):
    """Wooden flute / recorder: sine-ish with breath and delayed vibrato."""
    t = tvec(dur + 0.15)
    vib = 0.006 * np.minimum(t / 0.5, 1.0) * np.sin(2 * np.pi * 5.2 * t)
    ph = 2 * np.pi * freq * np.cumsum(1 + vib) / SR
    tone = np.sin(ph) + 0.22 * np.sin(2 * ph) + 0.08 * np.sin(3 * ph)
    breath = fft_filter(RNG.standard_normal(len(t)), lo=freq * 1.5, hi=freq * 5) * 0.05
    e = env_adsr(len(t), 0.06, 0.1, 0.85, 0.18)
    return (tone + breath) * e * vel * 0.25


def saw_add(freq, t, nh, tilt=1.0, detune=0.0):
    out = np.zeros_like(t)
    for h in range(1, nh + 1):
        f = freq * h * (1 + detune)
        if f > SR / 2.3:
            break
        out += np.sin(2 * np.pi * f * t + h * 0.7) / h ** tilt
    return out


def pad(freqs, dur, vel=1.0, bright=6):
    """Soft string section: detuned saws, slow swell."""
    t = tvec(dur + 0.8)
    out = np.zeros_like(t)
    for f in freqs:
        for d in (-0.003, 0.0, 0.0035):
            out += saw_add(f, t, bright, tilt=1.6, detune=d)
    e = env_adsr(len(t), 0.7, 0.3, 0.8, 0.8)
    trem = 1 + 0.05 * np.sin(2 * np.pi * 0.25 * t)
    return out * e * trem * vel * 0.05 / max(1, len(freqs)) ** 0.5


def brass(freq, dur, vel=1.0, bright=1.0):
    """Horn: harmonics bloom in as the note swells."""
    t = tvec(dur + 0.2)
    swell = np.minimum(t / 0.08, 1.0) * (0.85 + 0.15 * np.minimum(t / 0.4, 1))
    vib = 0.004 * np.minimum(t / 0.6, 1) * np.sin(2 * np.pi * 5.0 * t)
    ph = 2 * np.pi * freq * np.cumsum(1 + vib) / SR
    out = np.zeros_like(t)
    for h in range(1, 14):
        if freq * h > SR / 2.3:
            break
        w = np.exp(-(h - 1) / (1.2 + 3.5 * bright * swell))
        out += w * np.sin(h * ph) / h ** 0.6
    e = env_adsr(len(t), 0.04, 0.15, 0.8, 0.2)
    return out * e * vel * 0.18


def low_strings(freq, dur, vel=1.0):
    """Short, bowed low strings for battle ostinati."""
    t = tvec(dur + 0.06)
    out = saw_add(freq, t, 18, tilt=1.15) + 0.6 * saw_add(freq, t, 18, tilt=1.15, detune=0.004)
    scrape = fft_filter(RNG.standard_normal(len(t)), lo=1500, hi=5000) * np.exp(-t / 0.03) * 0.3
    e = env_adsr(len(t), 0.012, 0.08, 0.6, 0.06)
    return (out + scrape) * e * vel * 0.12


def drum(freq, dur, vel=1.0, noise=0.4, drop=2.0, decay=0.35, nlo=80, nhi=1200):
    """Frame drum / taiko: pitch-dropping sine + filtered noise thump."""
    t = tvec(dur)
    f = freq * (1 + drop * np.exp(-t / 0.025))
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay)
    nz = fft_filter(RNG.standard_normal(len(t)), lo=nlo, hi=nhi) * np.exp(-t / (decay * 0.25))
    return (body + noise * nz) * vel


def snare(dur=0.3, vel=1.0):
    t = tvec(dur)
    nz = fft_filter(RNG.standard_normal(len(t)), lo=900, hi=7000) * np.exp(-t / 0.07)
    body = np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.04)
    return (0.6 * nz + 0.5 * body) * vel


def cymbal(dur=2.0, vel=1.0):
    t = tvec(dur)
    nz = fft_filter(RNG.standard_normal(len(t)), lo=3500, hi=14000) * np.exp(-t / 0.6)
    return nz * vel * 0.4


def metal_hit(dur=0.6, vel=1.0, base=None):
    """Sword clash: inharmonic ringing partials + bright transient."""
    t = tvec(dur)
    base = base or RNG.uniform(1700, 2300)
    out = np.zeros_like(t)
    for ratio, a, d in ((1.0, 1.0, 0.25), (1.58, 0.7, 0.18), (2.37, 0.6, 0.14),
                        (3.11, 0.4, 0.1), (4.04, 0.3, 0.07), (5.6, 0.2, 0.05)):
        f = base * ratio * RNG.uniform(0.99, 1.01)
        out += a * np.sin(2 * np.pi * f * t + RNG.uniform(0, 6)) * np.exp(-t / d)
    hit = fft_filter(RNG.standard_normal(len(t)), lo=2000, hi=12000) * np.exp(-t / 0.012)
    return (0.5 * out + 0.9 * hit) * vel * 0.5


def coin(vel=1.0):
    t = tvec(0.35)
    f = RNG.uniform(3800, 5200)
    out = np.zeros_like(t)
    for ratio, a, d in ((1.0, 1.0, 0.12), (1.41, 0.6, 0.09), (2.3, 0.4, 0.06), (0.52, 0.3, 0.05)):
        out += a * np.sin(2 * np.pi * f * ratio * t) * np.exp(-t / d)
    tick = fft_filter(RNG.standard_normal(len(t)), lo=4000, hi=12000) * np.exp(-t / 0.004)
    return (0.35 * out + 0.4 * tick) * vel


def knock(freq=180, vel=1.0):
    """Hammer on timber."""
    t = tvec(0.35)
    body = np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.05) + 0.6 * np.sin(2 * np.pi * freq * 2.7 * t) * np.exp(-t / 0.03)
    nz = fft_filter(RNG.standard_normal(len(t)), lo=300, hi=4000) * np.exp(-t / 0.015)
    return (0.8 * body + 0.7 * nz) * vel


def footstep(vel=1.0):
    t = tvec(0.25)
    nz = fft_filter(RNG.standard_normal(len(t)), lo=60, hi=900) * np.exp(-t / 0.04)
    crunch = fft_filter(RNG.standard_normal(len(t)), lo=1500, hi=5000) * np.exp(-t / 0.02) * 0.25
    return (nz + crunch) * vel


# ---------------------------------------------------------------- output

def master(buf, peak=0.85):
    buf = buf - buf.mean(axis=1, keepdims=True)
    buf = np.tanh(buf / np.max(np.abs(buf)) * 1.2) / np.tanh(1.2)  # gentle glue
    return buf * peak


def write_ogg(path, buf, quality=3, mono=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if buf.ndim == 1:
        buf = np.stack([buf, buf])
    data = (np.clip(buf.T, -1, 1) * 32767).astype("<i2")
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        wav_path = tmp.name
    with wave.open(wav_path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path]
    if mono:
        cmd += ["-ac", "1"]
    cmd += ["-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1", path]
    subprocess.run(cmd, check=True)
    os.unlink(wav_path)
    print("  %-28s %6.1f s  %5d KB" % (os.path.relpath(path, ROOT), buf.shape[1] / SR, os.path.getsize(path) // 1024))


# ---------------------------------------------------------------- music: the realm (map theme)

def realm_theme():
    """'The Realm of Eldmoor' - calm D dorian travelling theme, 80 bpm, 16 bars."""
    bpm = 80
    beat = 60 / bpm
    bars = 16
    L = int(bars * 4 * beat * SR)
    dry = np.zeros((2, L))
    verb_send = np.zeros(L)

    chords = [  # one chord per bar: (bass root, chord tones)
        ("D2", ["D3", "A3", "F4"]), ("C2", ["C3", "G3", "E4"]), ("D2", ["D3", "A3", "F4"]), ("A1", ["A2", "E3", "C4"]),
        ("F2", ["F3", "C4", "A4"]), ("C2", ["C3", "G3", "E4"]), ("G1", ["G2", "D3", "B3"]), ("A1", ["A2", "E3", "C#4"]),
        ("D2", ["D3", "A3", "F4"]), ("Bb1", ["Bb2", "F3", "D4"]), ("F2", ["F3", "C4", "A4"]), ("C2", ["C3", "G3", "E4"]),
        ("G1", ["G2", "D3", "Bb3"]), ("D2", ["D3", "A3", "F4"]), ("G1", ["G2", "D3", "B3"]), ("A1", ["A2", "E3", "C#4"]),
    ]
    # Melody: (bar, beat-in-bar, length in beats, note). Rests are gaps.
    mel = [
        (0, 0, 1, "A4"), (0, 1, 1, "D5"), (0, 2, 1.5, "E5"), (0, 3.5, 0.5, "F5"),
        (1, 0, 1.5, "E5"), (1, 1.5, 0.5, "D5"), (1, 2, 2, "C5"),
        (2, 0, 1, "D5"), (2, 1, 0.5, "E5"), (2, 1.5, 0.5, "F5"), (2, 2, 1, "G5"), (2, 3, 1, "F5"),
        (3, 0, 3, "E5"), (3, 3, 1, "C5"),
        (4, 0, 1, "A4"), (4, 1, 1, "C5"), (4, 2, 1.5, "F5"), (4, 3.5, 0.5, "E5"),
        (5, 0, 1, "D5"), (5, 1, 1, "E5"), (5, 2, 2, "G5"),
        (6, 0, 1.5, "B4"), (6, 1.5, 0.5, "C5"), (6, 2, 1, "D5"), (6, 3, 1, "B4"),
        (7, 0, 4, "A4"),
        (8, 0, 1, "F5"), (8, 1, 1, "E5"), (8, 2, 1, "D5"), (8, 3, 1, "A5"),
        (9, 0, 2, "F5"), (9, 2, 1, "D5"), (9, 3, 1, "Bb4"),
        (10, 0, 1, "C5"), (10, 1, 1, "A4"), (10, 2, 1.5, "F5"), (10, 3.5, 0.5, "G5"),
        (11, 0, 3, "E5"), (11, 3, 1, "G4"),
        (12, 0, 1, "Bb4"), (12, 1, 1, "D5"), (12, 2, 1.5, "G5"), (12, 3.5, 0.5, "F5"),
        (13, 0, 1, "E5"), (13, 1, 1, "D5"), (13, 2, 2, "A4"),
        (14, 0, 1, "B4"), (14, 1, 1, "D5"), (14, 2, 1, "G5"), (14, 3, 1, "E5"),
        (15, 0, 3, "C#5"), (15, 3, 1, "E5"),
    ]
    pos = lambda bar, b: int((bar * 4 + b) * beat * SR)

    for bar, (root, tones) in enumerate(chords):
        # Pad under every bar, slightly overlapping the next.
        p = pad([hz(n(x)) for x in tones], 4 * beat + 0.3, vel=0.9)
        add_at(dry, pan(p, -0.15), pos(bar, 0))
        verb_send_add(verb_send, p * 0.8, pos(bar, 0))
        # Bass: root on 1, fifth-ish answer on 3.
        b = pluck(hz(n(root)), 2.6, bright=0.6, vel=0.9)
        add_at(dry, b, pos(bar, 0))
        b2 = pluck(hz(n(root) + 12), 1.6, bright=0.5, vel=0.5)
        add_at(dry, b2, pos(bar, 2))
        # Lute arpeggio in eighths (skip the first bar of each half for breathing room).
        arp = [tones[0], tones[1], tones[2], tones[1], tones[2], tones[1], tones[0], tones[1]]
        for i, note in enumerate(arp):
            if bar in (0, 8) and i < 2:
                continue
            v = 0.55 if i % 2 == 0 else 0.4
            s = pluck(hz(n(note) + 12), 1.4, bright=1.0, vel=v * RNG.uniform(0.9, 1.05))
            add_at(dry, pan(s, 0.35), pos(bar, i * 0.5) + int(RNG.uniform(0, 0.006) * SR))
            verb_send_add(verb_send, s * 0.5, pos(bar, i * 0.5))
        # Frame drum: soft heartbeat, busier in the second half.
        add_at(dry, pan(drum(70, 0.8, vel=0.32, noise=0.25, decay=0.3), -0.1), pos(bar, 0))
        add_at(dry, pan(drum(90, 0.5, vel=0.16, noise=0.4, decay=0.15), 0.1), pos(bar, 2))
        if bar >= 8:
            for b8 in (1.5, 3.5):
                add_at(dry, pan(drum(150, 0.25, vel=0.12, noise=0.8, decay=0.06, nlo=400, nhi=3000), 0.2), pos(bar, b8))
    for bar, bt, ln, note in mel:
        f = flute(hz(n(note)), ln * beat * 0.95, vel=0.85)
        add_at(dry, pan(f, 0.05), pos(bar, bt))
        verb_send_add(verb_send, f, pos(bar, bt))

    wet = reverb_stereo(verb_send, 0.35, seconds=3.0, decay=0.7, bright=5000)
    wrap_add(dry, wet)
    return master(dry, 0.8)


def verb_send_add(send, sig, start):
    L = len(send)
    s = start % L
    end = s + len(sig)
    if end <= L:
        send[s:end] += sig
    else:
        send[s:] += sig[: L - s]
        send[: end - L] += sig[L - s:]


# ---------------------------------------------------------------- music: battle

def battle_theme():
    """'Steel and Banners' - driving D minor battle theme, 132 bpm, 24 bars."""
    bpm = 132
    beat = 60 / bpm
    bars = 24
    L = int(bars * 4 * beat * SR)
    dry = np.zeros((2, L))
    send = np.zeros(L)
    pos = lambda bar, b: int((bar * 4 + b) * beat * SR)

    roots = ["D2", "D2", "Bb1", "C2", "D2", "D2", "G1", "A1",
             "D2", "D2", "Bb1", "C2", "G1", "Bb1", "A1", "A1",
             "D2", "F2", "C2", "G1", "Bb1", "C2", "A1", "A1"]
    # Galloping ostinato: eighth + two sixteenths pattern on low strings.
    gallop = [(0, 0.5, 1.0), (0.5, 0.25, 0.7), (0.75, 0.25, 0.7)]
    for bar, r in enumerate(roots):
        rm = n(r) + 12
        for b in range(4):
            for off, ln, v in gallop:
                note = rm + (7 if (b == 3 and off == 0) else 0)
                s = low_strings(hz(note), ln * beat * 0.9, vel=v * (1.1 if off == 0 else 1))
                add_at(dry, pan(s, -0.3), pos(bar, b + off))
                verb_send_add(send, s * 0.3, pos(bar, b + off))
        # Deep bass note
        bs = low_strings(hz(n(r)), 4 * beat * 0.95, vel=0.7)
        add_at(dry, bs, pos(bar, 0))
        # War drums
        add_at(dry, drum(55, 1.2, vel=1.0, noise=0.5, decay=0.45), pos(bar, 0))
        add_at(dry, drum(55, 1.0, vel=0.7, noise=0.5, decay=0.4), pos(bar, 1.5))
        add_at(dry, drum(65, 1.0, vel=0.85, noise=0.5, decay=0.4), pos(bar, 2))
        add_at(dry, pan(snare(vel=0.45), 0.2), pos(bar, 1))
        add_at(dry, pan(snare(vel=0.5), 0.2), pos(bar, 3))
        if bar % 4 == 3:
            for i, b in enumerate((3, 3.25, 3.5, 3.75)):
                add_at(dry, pan(drum(90 + 15 * i, 0.4, vel=0.5, noise=0.6, decay=0.15), -0.2 + 0.15 * i), pos(bar, b))
        if bar % 8 == 0:
            c = cymbal(2.5, vel=0.7)
            add_at(dry, pan(c, 0.4), pos(bar, 0))
    # Horn melody from bar 4 onwards (bars 0-3 are the drum & strings intro).
    mel = [
        (4, 0, 1.5, "D4"), (4, 1.5, 0.5, "F4"), (4, 2, 2, "A4"),
        (5, 0, 1, "G4"), (5, 1, 1, "F4"), (5, 2, 2, "E4"),
        (6, 0, 1.5, "D4"), (6, 1.5, 0.5, "E4"), (6, 2, 1, "F4"), (6, 3, 1, "G4"),
        (7, 0, 4, "A4"),
        (8, 0, 1.5, "A4"), (8, 1.5, 0.5, "C5"), (8, 2, 2, "D5"),
        (9, 0, 1, "C5"), (9, 1, 1, "A4"), (9, 2, 2, "F4"),
        (10, 0, 1.5, "F4"), (10, 1.5, 0.5, "G4"), (10, 2, 2, "Bb4"),
        (11, 0, 1, "A4"), (11, 1, 1, "G4"), (11, 2, 2, "E4"),
        (12, 0, 2, "D4"), (12, 2, 2, "G4"),
        (13, 0, 2, "F4"), (13, 2, 2, "Bb4"),
        (14, 0, 3, "A4"), (14, 3, 1, "C#5"),
        (15, 0, 4, "E5"),
        (16, 0, 1.5, "D5"), (16, 1.5, 0.5, "C5"), (16, 2, 1, "A4"), (16, 3, 1, "D5"),
        (17, 0, 2, "C5"), (17, 2, 2, "A4"),
        (18, 0, 1.5, "G4"), (18, 1.5, 0.5, "A4"), (18, 2, 2, "C5"),
        (19, 0, 2, "Bb4"), (19, 2, 2, "D5"),
        (20, 0, 1.5, "D5"), (20, 1.5, 0.5, "C5"), (20, 2, 2, "Bb4"),
        (21, 0, 1, "A4"), (21, 1, 1, "G4"), (21, 2, 2, "E4"),
        (22, 0, 4, "A4"),
        (23, 0, 2, "C#5"), (23, 2, 2, "E5"),
    ]
    for bar, bt, ln, note in mel:
        f = hz(n(note))
        h1 = brass(f, ln * beat * 0.95, vel=0.9, bright=1.1)
        h2 = brass(f / 2, ln * beat * 0.95, vel=0.55, bright=0.8)
        add_at(dry, pan(h1, 0.25), pos(bar, bt))
        add_at(dry, pan(h2, -0.1), pos(bar, bt))
        verb_send_add(send, h1 + h2, pos(bar, bt))
    # Sustained strings above in the second half for lift.
    upper = {16: ["D4", "F4", "A4"], 17: ["F4", "A4", "C5"], 18: ["E4", "G4", "C5"], 19: ["D4", "G4", "Bb4"],
             20: ["D4", "F4", "Bb4"], 21: ["E4", "G4", "C5"], 22: ["E4", "A4", "C#5"], 23: ["E4", "A4", "C#5"]}
    for bar, tones in upper.items():
        p = pad([hz(n(x)) for x in tones], 4 * beat, vel=1.1, bright=8)
        add_at(dry, pan(p, 0.0), pos(bar, 0))
        verb_send_add(send, p, pos(bar, 0))
    wet = reverb_stereo(send, 0.3, seconds=2.2, decay=0.45, bright=6500)
    wrap_add(dry, wet)
    return master(dry, 0.85)


# ---------------------------------------------------------------- sound effects

def mix(length, parts):
    buf = np.zeros((2, int(length * SR)))
    for sig, at in parts:
        s = int(at * SR)
        if sig.ndim == 1:
            sig = np.stack([sig, sig])
        k = min(sig.shape[1], buf.shape[1] - s)
        if k > 0:
            buf[:, s:s + k] += sig[:, :k]
    return buf


def finish(buf, peak=0.9, verb=0.0, fade=0.03):
    if verb:
        send = buf.mean(axis=0)
        wet = reverb_stereo(send, verb, seconds=1.6, decay=0.35)
        out = np.zeros((2, max(buf.shape[1], wet.shape[1])))
        out[:, :buf.shape[1]] += buf
        out[:, :wet.shape[1]] += wet
        buf = out
        # trim trailing silence
        level = np.abs(buf).max(axis=0)
        last = np.nonzero(level > 1e-3 * level.max())[0][-1]
        buf = buf[:, :last + 1]
    f = int(fade * SR)
    buf[:, -f:] *= np.linspace(1, 0, f)
    buf -= buf.mean(axis=1, keepdims=True)
    return buf / np.max(np.abs(buf)) * peak


def sfx_click():
    t = tvec(0.07)
    body = np.sin(2 * np.pi * 1250 * t) * np.exp(-t / 0.008) + 0.5 * np.sin(2 * np.pi * 620 * t) * np.exp(-t / 0.012)
    nz = fft_filter(RNG.standard_normal(len(t)), lo=1500, hi=8000) * np.exp(-t / 0.003)
    return finish(np.stack([body + 0.6 * nz] * 2), peak=0.55, fade=0.01)


def sfx_coins(count=7, length=0.9):
    parts = []
    t = 0.0
    for i in range(count):
        parts.append((pan(coin(vel=RNG.uniform(0.5, 1.0)), RNG.uniform(-0.5, 0.5)), t))
        t += RNG.uniform(0.03, 0.11)
    return finish(mix(length, parts), peak=0.75, verb=0.15)


def sfx_hire():
    # Coins into the war chest, then a drum hit and a short rising horn: "to arms".
    parts = [(pan(coin(vel=0.7), -0.3), 0.0), (pan(coin(vel=0.6), 0.3), 0.06), (pan(coin(vel=0.5), 0.0), 0.13)]
    parts.append((drum(80, 0.6, vel=0.7, decay=0.25), 0.22))
    parts.append((brass(hz(n("A3")), 0.18, vel=0.8), 0.24))
    parts.append((brass(hz(n("D4")), 0.55, vel=0.9), 0.44))
    return finish(mix(1.3, parts), peak=0.85, verb=0.25)


def sfx_build():
    parts = []
    for i, at in enumerate((0.0, 0.32, 0.64)):
        parts.append((pan(knock(170 + 25 * i, vel=1.0 - 0.1 * i), -0.2 + 0.2 * i), at))
    # a stone settling
    t = tvec(0.6)
    rumble = fft_filter(RNG.standard_normal(len(t)), lo=40, hi=400) * env_adsr(len(t), 0.05, 0.1, 0.6, 0.35) * 0.5
    parts.append((rumble, 0.95))
    return finish(mix(1.7, parts), peak=0.85, verb=0.2)


def sfx_march():
    parts = []
    beat = 0.32
    for i in range(6):
        for k in range(3):  # a few soldiers, slightly out of step
            parts.append((pan(footstep(vel=RNG.uniform(0.4, 0.8)), RNG.uniform(-0.6, 0.6)), i * beat + RNG.uniform(0, 0.03)))
        if i % 2 == 0:
            parts.append((pan(snare(vel=0.35), 0.1), i * beat))
    parts.append((drum(70, 0.6, vel=0.6, decay=0.25), 0.0))
    return finish(mix(6 * beat + 0.4, parts), peak=0.8, verb=0.12)


def sfx_clash():
    parts = []
    t = 0.0
    for i in range(3):
        parts.append((pan(metal_hit(vel=RNG.uniform(0.7, 1.0)), RNG.uniform(-0.6, 0.6)), t))
        t += RNG.uniform(0.09, 0.2)
    # shields and bodies
    parts.append((drum(110, 0.4, vel=0.5, noise=0.9, decay=0.08, nlo=150, nhi=2500), 0.04))
    # roar of the melee
    tt = tvec(0.9)
    roar = fft_filter(RNG.standard_normal(len(tt)), lo=250, hi=1600) * env_adsr(len(tt), 0.05, 0.2, 0.5, 0.5)
    roar *= 1 + 0.3 * np.sin(2 * np.pi * 7 * tt)
    parts.append((roar * 0.18, 0.0))
    return finish(mix(1.0, parts), peak=0.85, verb=0.18)


def fanfare(notes, peak=0.9, tail_drum=True):
    parts = []
    for at, ln, name, v in notes:
        f = hz(n(name))
        parts.append((pan(brass(f, ln, vel=v, bright=1.2), 0.2), at))
        parts.append((pan(brass(f / 2, ln, vel=v * 0.6), -0.2), at))
    end = max(a + l for a, l, _, _ in notes)
    if tail_drum:
        for i in range(10):  # timpani roll into the last chord
            parts.append((drum(73, 0.5, vel=0.25 + 0.05 * i, decay=0.2), notes[-1][0] - 0.5 + i * 0.05))
        parts.append((drum(73, 1.5, vel=1.0, decay=0.6), notes[-1][0]))
        parts.append((pan(cymbal(2.0, vel=0.8), 0.3), notes[-1][0]))
    return finish(mix(end + 0.6, parts), peak=peak, verb=0.35, fade=0.2)


def sfx_victory():
    return fanfare([
        (0.0, 0.16, "A4", 0.8), (0.18, 0.16, "A4", 0.8), (0.36, 0.3, "D5", 0.95),
        (0.7, 0.16, "C#5", 0.8), (0.88, 0.16, "D5", 0.85), (1.06, 0.28, "E5", 0.9),
        (1.4, 1.6, "F#5", 1.0), (1.4, 1.6, "A4", 0.7), (1.4, 1.6, "D5", 0.8),
    ])


def sfx_defeat():
    notes = [(0.0, 0.8, "A4", 0.8), (0.8, 0.8, "F4", 0.75), (1.6, 0.8, "D4", 0.7), (2.4, 2.0, "C#4", 0.7)]
    parts = []
    for at, ln, name, v in notes:
        f = hz(n(name))
        parts.append((pan(brass(f, ln, vel=v, bright=0.5), 0.1), at))
        parts.append((pan(brass(f / 2, ln, vel=v * 0.7, bright=0.4), -0.1), at))
    parts.append((pad([hz(n("D3")), hz(n("A3"))], 2.4, vel=1.0), 2.4))
    for at in (0.0, 1.6, 2.4):
        parts.append((drum(55, 1.2, vel=0.7, decay=0.5), at))
    return finish(mix(5.0, parts), peak=0.85, verb=0.4, fade=0.4)


def sfx_turn():
    # A distant horn call: a new season begins.
    parts = [(pan(brass(hz(n("D4")), 0.35, vel=0.8, bright=0.7), 0), 0.0),
             (pan(brass(hz(n("A4")), 1.1, vel=0.9, bright=0.8), 0), 0.4)]
    return finish(mix(1.8, parts), peak=0.7, verb=0.5, fade=0.3)


def sfx_select():
    t = tvec(0.25)
    s = pluck(hz(n("A5")), 0.25, vel=1.0) + 0.6 * pluck(hz(n("E6")), 0.25, vel=1.0)
    return finish(np.stack([s, s]), peak=0.5, fade=0.05)


def sfx_error():
    t = tvec(0.25)
    s = drum(120, 0.25, vel=1.0, noise=0.3, drop=0.5, decay=0.08)
    s2 = np.concatenate([np.zeros(int(0.09 * SR)), drum(100, 0.16, vel=0.9, noise=0.3, drop=0.5, decay=0.08)])
    m = np.zeros(max(len(s), len(s2)))
    m[:len(s)] += s
    m[:len(s2)] += s2
    return finish(np.stack([m, m]), peak=0.6, fade=0.02)


def main():
    which = sys.argv[1:] or ["music", "sfx"]
    if "music" in which:
        print("music:")
        write_ogg(os.path.join(OUT_MUSIC, "realm_theme.ogg"), realm_theme(), quality=2)
        write_ogg(os.path.join(OUT_MUSIC, "battle_theme.ogg"), battle_theme(), quality=2)
    if "sfx" in which:
        print("sfx:")
        for name, fn in (("click", sfx_click), ("select", sfx_select), ("coins", sfx_coins), ("hire", sfx_hire),
                         ("build", sfx_build), ("march", sfx_march), ("clash", sfx_clash), ("victory", sfx_victory),
                         ("defeat", sfx_defeat), ("turn", sfx_turn), ("error", sfx_error)):
            write_ogg(os.path.join(OUT_SFX, name + ".ogg"), fn(), quality=3)


if __name__ == "__main__":
    main()
