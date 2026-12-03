#!/usr/bin/env python3
# Writes Kit/Sources/Ink/Resources/Sounds/timer-done.wav: python3 -I scripts/timer-chime.py <output.wav>
"""Two light taps of a bar spoon on a glass: the 跟着调 timer running out."""
import math, struct, sys, wave
RATE = 22050
LENGTH = 0.95
F0 = 1568.0  # G6
PARTIALS = [(1.0, 1.0, 0.32), (2.32, 0.30, 0.11), (4.08, 0.12, 0.045), (6.1, 0.05, 0.025)]
TAPS = [(0.0, 1.0), (0.17, 0.72)]
n = int(RATE * LENGTH)
samples = [0.0] * n
for start, gain in TAPS:
    offset = int(start * RATE)
    for i in range(n - offset):
        t = i / RATE
        attack = min(1.0, t / 0.003)
        v = sum(a * math.exp(-t / tau) * math.sin(2 * math.pi * F0 * ratio * t) for ratio, a, tau in PARTIALS)
        samples[offset + i] += gain * attack * v
fade = int(0.06 * RATE)
for i in range(fade):
    samples[n - fade + i] *= 1 - i / fade
peak = max(abs(s) for s in samples)
scale = 0.55 / peak
with wave.open(sys.argv[1], "wb") as out:
    out.setnchannels(1); out.setsampwidth(2); out.setframerate(RATE)
    out.writeframes(b"".join(struct.pack("<h", int(s * scale * 32767)) for s in samples))
