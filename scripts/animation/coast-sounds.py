#!/usr/bin/env python3
"""Original short Foley for the interactive counter. No samples or external assets."""
import math
import random
import struct
import subprocess
from pathlib import Path

RATE = 48000
OUT = Path(__file__).resolve().parents[2] / 'Kit/Sources/Ink/Resources/Sounds/Coast'


class Sound:
    def __init__(self, seconds, seed):
        self.samples = [0.0] * round(seconds * RATE)
        self.rng = random.Random(seed)

    def ring(self, when, frequency, decay, level, *, rise=0.001, bend=0):
        """Damped impact with an optional change in resonant frequency."""
        start = round(when * RATE)
        for i in range(min(len(self.samples) - start, round(8 * decay * RATE))):
            t = i / RATE
            gain = (1 - math.exp(-t / rise)) * math.exp(-t / decay)
            phase = frequency * t + bend * (t - decay * (1 - math.exp(-t / decay)))
            self.samples[start + i] += level * gain * math.sin(2 * math.pi * phase)

    def export(self, name, peak_db):
        gain = 10 ** (peak_db / 20) / max(map(abs, self.samples))
        pcm = b''.join(struct.pack('<h', round(x * 32767 * gain)) for x in self.samples)
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-f', 's16le', '-ar', str(RATE), '-ac', '1',
                        '-i', '-', '-c:a', 'aac', '-b:a', '112k', str(OUT / (name + '.m4a'))],
                       input=pcm, check=True)


def droplet():
    s = Sound(0.204, 12)
    # An imploding bubble chirps up. Two high modes of the glass linger in the tail.
    s.ring(0, 380, 0.009, 0.68, bend=170)
    s.ring(0.002, 890, 0.012, 0.5, bend=590)
    s.ring(0.006, 2190, 0.004, 0.14)
    s.ring(0.003, 1550, 0.029, 0.047)
    s.ring(0.013, 3027, 0.022, 0.032)
    s.export('drop', -18)


def wood():
    s = Sound(0.29, 85)
    for f, d, amp in [(173, 0.024, 0.61), (432, 0.015, 0.47), (827, 0.014, 0.39), (1860, 0.035, 0.08)]:
        s.ring(0, f, d, amp)
    # Individual grains give way to a broad wooden thud.
    for _ in range(136):
        t = 0.004 + s.rng.random() ** 1.7 * 0.135
        s.ring(t, s.rng.uniform(1060, 6500), s.rng.uniform(0.0004, 0.0027),
               s.rng.uniform(0.03, 0.16) * math.exp(-t * 12), rise=0.00008)
    s.export('crush', -16)


def sugar():
    s = Sound(0.45, 41)
    for _ in range(1020):
        t = s.rng.uniform(0, 0.377)
        level = min(1, t / 0.075, (0.377 - t) / 0.16)
        s.ring(t, s.rng.uniform(1600, 7900), s.rng.uniform(0.00022, 0.0015),
               s.rng.uniform(0.04, 0.36) * level, rise=0.00009)
    s.ring(0.31, 1613, 0.033, 0.064)
    s.export('sprinkle', -23)


def toast():
    s = Sound(1.59, 78)
    # Two glasses, a fifth apart, with small inharmonic beats in the rim.
    for t, base, level in [(0, 784, 1), (0.165, 1174, 0.63)]:
        s.ring(t, 325, 0.027, 0.27 * level)
        for f, d, a in [(1, 0.173, 0.54), (1.0048, 0.187, 0.48), (2.707, 0.077, 0.34), (4.851, 0.044, 0.15)]:
            s.ring(t, base * f, d, a * level, rise=0.002)
            s.ring(t + 0.038, base * f, d * 1.36, a * level * 0.11, rise=0.012)
    s.export('finish', -20)


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    droplet()
    wood()
    sugar()
    toast()
