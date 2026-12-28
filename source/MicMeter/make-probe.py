#!/usr/bin/env python3
"""Generate two original, short diagnostic tones for the microphone meter."""
from pathlib import Path
import math
import struct
import wave

RATE = 44100
destination = Path(__file__).resolve().parent / "麦克风自检.app/Contents/Resources/probe.wav"
destination.parent.mkdir(parents=True, exist_ok=True)

samples = bytearray()
for frame in range(RATE * 6):
    signal = 0.0
    for start, frequency in ((1.35, 920), (3.9, 1460)):
        time = frame / RATE - start
        if 0 < time < 0.85:
            ramp = min(1, time * 25, (0.85 - time) * 25)
            signal = 0.10 * math.sin(2 * math.pi * frequency * time) * ramp
    samples.extend(struct.pack("<h", round(signal * 32767)))

with wave.open(str(destination), "wb") as wav:
    wav.setparams((1, 2, RATE, 0, "NONE", ""))
    wav.writeframes(samples)
