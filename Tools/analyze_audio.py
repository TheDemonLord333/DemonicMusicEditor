#!/usr/bin/env python3
"""Misst Dauer und Grundfrequenz von WAV/AIFF-Dateien (z. B. Exporte der App).

Gleiches Verfahren wie in DemonicMusicEditorTests/TestAudio.swift:
unnormierte Autokorrelation über 0,5 s aus der Dateimitte, Suchbereich 50–2000 Hz,
parabolische Interpolation. Toleranz der Abnahme: ±2 % für Dauer und Frequenz.

Aufruf: python3 Tools/analyze_audio.py datei.wav [weitere Dateien …]
Benötigt nur die Python-Standardbibliothek (wave/aifc) bzw. numpy, falls vorhanden.
"""
import struct
import sys
import wave


def read_wav(path):
    with wave.open(path, "rb") as w:
        rate, ch, width, n = w.getframerate(), w.getnchannels(), w.getsampwidth(), w.getnframes()
        raw = w.readframes(n)
    if width != 2:
        raise SystemExit(f"{path}: nur 16-Bit-PCM wird unterstützt")
    data = struct.unpack("<%dh" % (len(raw) // 2), raw)
    return [s / 32768 for s in data[::ch]], rate


def dominant_frequency(samples, rate):
    window = min(len(samples) // 2, int(rate * 0.5))
    start = (len(samples) - window) // 2
    x = samples[start:start + window]
    min_lag, max_lag = max(2, int(rate / 2000)), min(window // 2, int(rate / 50))
    try:
        import numpy as np
        a = np.asarray(x, dtype=np.float64)
        acf = [float(np.dot(a[: window - l], a[l:])) for l in range(max_lag + 2)]
    except ImportError:
        acf = [sum(x[i] * x[i + l] for i in range(window - l)) for l in range(max_lag + 2)]
    lag = min_lag
    while lag < max_lag and acf[lag] > 0:
        lag += 1
    best = max(range(lag, max_lag + 1), key=lambda l: acf[l])
    y0, y1, y2 = acf[best - 1], acf[best], acf[best + 1]
    d = y0 - 2 * y1 + y2
    delta = 0.5 * (y0 - y2) / d if d else 0
    return rate / (best + delta)


if __name__ == "__main__":
    for path in sys.argv[1:]:
        s, r = read_wav(path)
        print(f"{path}: Dauer {len(s) / r:.3f} s, Grundfrequenz {dominant_frequency(s, r):.2f} Hz")
