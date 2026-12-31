"""Generates every sound in assets/audio, so the game ships no third-party audio.

Run from the project root: python3 tool/make_audio.py
"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
OUT = Path("assets/audio")
random.seed(7)


def save(name, samples):
    peak = max(1.0, max(abs(s) for s in samples))
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", int(s / peak * 30000)) for s in samples))


def sweep(start, stop, length, volume=0.5, decay=6.0, harmonics=(1.0,)):
    out, phase = [], 0.0
    n = int(length * RATE)
    for i in range(n):
        t = i / n
        phase += 2 * math.pi * (start * (stop / start) ** t) / RATE
        tone = sum(a * math.sin(phase * (k + 1)) for k, a in enumerate(harmonics))
        out.append(tone * volume * math.exp(-decay * t) * min(1.0, i / 60))
    return out


def noise(length, volume=0.5, decay=6.0, smooth=0.3):
    out, last = [], 0.0
    n = int(length * RATE)
    for i in range(n):
        last += smooth * (random.uniform(-1, 1) - last)
        out.append(last * volume * math.exp(-decay * i / n))
    return out


def mix(*tracks):
    out = [0.0] * max(len(t) for t in tracks)
    for track in tracks:
        for i, s in enumerate(track):
            out[i] += s
    return out


def notes(freqs, step, length, **kw):
    out = [0.0] * int((step * (len(freqs) - 1) + length) * RATE)
    for k, f in enumerate(freqs):
        at = int(k * step * RATE)
        for i, s in enumerate(sweep(f, f, length, **kw)):
            if at + i < len(out):
                out[at + i] += s
    return out


def music():
    """A 16 second loop: soft pads under a slow arpeggio. Notes wrap round the seam."""
    total = 16 * RATE
    out = [0.0] * total
    chords = [
        (110.00, 220.00, 261.63, 329.63),
        (87.31, 220.00, 261.63, 349.23),
        (130.81, 196.00, 261.63, 329.63),
        (98.00, 196.00, 246.94, 293.66),
    ]
    for c, chord in enumerate(chords):
        start = c * 4 * RATE
        n = int(4.6 * RATE)
        for i in range(n):
            t = i / RATE
            env = min(1, t / 0.8) * min(1, (4.6 - t) / 0.8)
            s = sum(math.sin(2 * math.pi * f * t + k) for k, f in enumerate(chord))
            out[(start + i) % total] += 0.05 * env * s
        for step in range(8):
            f = chord[1 + step % 3] * (2 if step % 4 != 3 else 4)
            at = start + int(step * 0.5 * RATE)
            for i, s in enumerate(sweep(f, f, 0.9, 0.09, 5, (1, 0.25))):
                out[(at + i) % total] += s
    return out


save("shoot", mix(sweep(1100, 420, 0.11, 0.4, 5), noise(0.05, 0.2, 8, 0.8)))
save("explode", mix(sweep(170, 45, 0.5, 0.7, 5), noise(0.5, 1.1, 6, 0.25)))
save("miss", mix(sweep(240, 70, 0.45, 0.6, 4, (1, 0.4)), noise(0.3, 0.4, 7, 0.1)))
save("wrong", sweep(150, 130, 0.1, 0.4, 4, (1, 0.5, 0.3)))
save("power", notes([523.25, 659.25, 783.99, 1046.5], 0.07, 0.35, volume=0.35, decay=5, harmonics=(1, 0.3)))
save("win", notes([523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5], 0.13, 0.6, volume=0.35, decay=5, harmonics=(1, 0.3)))
save("lose", notes([392, 329.63, 261.63, 196], 0.17, 0.6, volume=0.35, decay=5, harmonics=(1, 0.3)))
save("music", music())
