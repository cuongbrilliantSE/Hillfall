#!/usr/bin/env python3
"""Tổng hợp mọi tiếng trong game vào assets/sounds. Chạy lại luôn ra đúng các file cũ.

Dùng: python3 tools/make_sounds.py
"""
import wave
from pathlib import Path

import numpy as np

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "sounds"
ONCE_PEAK = 10 ** (-3 / 20)
LOOP_PEAK = 10 ** (-6 / 20)


def span(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(seconds, low, high, seed, tilt=0.0, soft=0.35):
    """Tạp âm trong dải low–high Hz. Dựng từ các sóng khớp đúng độ dài nên đầu đuôi nối liền. tilt âm là trầm hơn."""
    count = int(seconds * RATE)
    rng = np.random.default_rng(seed)
    freqs = np.fft.rfftfreq(count, 1 / RATE)
    safe = np.maximum(freqs, 1.0)
    octaves_out = np.maximum(np.log2(low / safe), np.log2(safe / high))
    gain = np.exp(-np.maximum(octaves_out, 0) ** 2 / (2 * soft ** 2)) * (safe / low) ** tilt
    gain[0] = 0
    wave_ = np.fft.irfft(gain * np.exp(2j * np.pi * rng.random(len(freqs))), count)
    return wave_ / np.abs(wave_).max()


def fade(t, attack, decay):
    return np.minimum(t / attack, 1.0) * np.exp(-t / decay)


def modes(t, parts):
    """Vật rắn bị gõ: mỗi mục (tần số, độ to, thời gian tắt)."""
    return sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / d) for f, a, d in parts)


def sweep(t, freqs):
    """Sóng sin có tần số đổi theo thời gian."""
    return np.sin(2 * np.pi * np.cumsum(freqs) / RATE)


def at(length, pieces):
    """Đặt các đoạn tiếng vào những thời điểm khác nhau."""
    out = np.zeros(int(length * RATE))
    for start, piece in pieces:
        i = int(start * RATE)
        n = min(len(piece), len(out) - i)
        out[i:i + n] += piece[:n]
    return out


def horn(seconds, pitch, bright=1.0):
    t = span(seconds)
    wobble = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * t)
    body = sum(np.sin(2 * np.pi * np.cumsum(pitch * k * wobble) / RATE) * bright ** k / k ** 1.25 for k in range(1, 9))
    return body * np.minimum(t / 0.07, 1) * np.minimum((seconds - t) / 0.25, 1).clip(0)


def knock(seed, pitch, seconds=0.5):
    t = span(seconds)
    rng = np.random.default_rng(seed)
    parts = [(pitch * r * rng.uniform(0.96, 1.04), a, d) for r, a, d in
             [(1, 1, 0.07), (1.83, 0.7, 0.05), (2.71, 0.5, 0.035), (4.2, 0.35, 0.02), (6.1, 0.2, 0.012)]]
    return modes(t, parts) + noise(seconds, 900, 5000, seed) * np.exp(-t / 0.012) * 0.8


def drum(pitch, power=1.0):
    t = span(1.1)
    skin = sweep(t, pitch * (1 + 0.7 * np.exp(-t / 0.03))) * np.exp(-t / 0.28)
    return power * (skin + 0.35 * modes(t, [(pitch * 1.6, 1, 0.13), (pitch * 2.3, 0.6, 0.08)])
                    + noise(1.1, 200, 1800, 71) * np.exp(-t / 0.018) * 0.5)


def creak():
    # Gỗ nghiến: chuỗi xung thưa rồi dày, vang qua thân gỗ; cuối cùng là tiếng tay đòn vút lên.
    t = span(1.35)
    rate = 24 + 60 * (t / 1.2).clip(0, 1) ** 2
    pulses = np.diff(np.floor(np.cumsum(rate) / RATE), prepend=0)
    pulses *= np.random.default_rng(3).uniform(0.5, 1.0, len(t))
    body = modes(span(0.12), [(310, 1, 0.02), (540, 0.8, 0.016), (870, 0.6, 0.012), (1430, 0.35, 0.007)])
    groan = np.convolve(pulses, body)[:len(t)]
    rush = noise(1.35, 150, 900, 5) * np.exp(-((t - 1.05) / 0.16) ** 2)
    return groan * np.minimum(t / 0.1, 1) * np.exp(-((t - 0.6) / 0.6) ** 4) + 1.5 * rush + at(1.35, [(1.1, 0.9 * knock(8, 130, 0.25))])


def twang():
    t = span(0.9)
    pitch = 150 * (1 + 0.25 * np.exp(-t / 0.04))
    string = sum(sweep(t, pitch * k) * np.exp(-t * (3 + 2.2 * k)) / k for k in range(1, 9))
    return string + 0.8 * at(0.9, [(0, knock(11, 240))])


def whoosh():
    t = span(2.0)
    return noise(2.0, 260, 1100, 21, -0.4) * (0.75 + 0.25 * np.sin(2 * np.pi * 3 * t))


def thud():
    t = span(1.5)
    boom = sweep(t, 38 + 62 * np.exp(-t / 0.06)) * fade(t, 0.004, 0.3)
    dirt = noise(1.5, 120, 900, 31, -0.6) * fade(t, 0.003, 0.17)
    patter = noise(1.5, 700, 3500, 32) * np.exp(-((t - 0.55) / 0.3) ** 2) * (np.random.default_rng(33).random(len(t)) ** 8)
    return 1.2 * boom + 1.4 * dirt + 0.35 * patter


def crack():
    rng = np.random.default_rng(41)
    hits = [(0.0, 1.2 * knock(42, 170))]
    hits += [(0.03 + 0.55 * rng.random() ** 1.6, rng.uniform(0.25, 0.7) * knock(50 + i, rng.uniform(220, 620))) for i in range(13)]
    t = span(1.2)
    return at(1.2, hits) + noise(1.2, 400, 4500, 43) * fade(t, 0.002, 0.07) * 0.9


def slide():
    t = span(3.0)
    grains = noise(3.0, 500, 2600, 52) * (0.5 + 0.5 * noise(3.0, 4, 14, 53)).clip(0) ** 2
    return noise(3.0, 60, 320, 51, -0.5) * (0.8 + 0.2 * np.sin(2 * np.pi * t / 1.5)) + 0.45 * grains


def fall():
    parts = [(0.0, 0.5 * knock(61, 210)), (0.18, 0.5 * knock(62, 260)), (0.42, 1.1 * knock(63, 120)), (0.5, 0.8 * knock(64, 190)),
             (0.68, 0.5 * knock(65, 330)), (0.86, 0.3 * knock(66, 280))]
    t = span(1.5)
    low = sweep(t, 45 + 40 * np.exp(-((t - 0.42).clip(0)) / 0.05)) * np.exp(-(t - 0.42).clip(0) / 0.2) * (t > 0.42)
    return at(1.5, parts) + low


def puff():
    t = span(1.1)
    return noise(1.1, 180, 1500, 81, -0.7) * fade(t, 0.03, 0.26) + 0.5 * sweep(t, 90 + 40 * np.exp(-t / 0.05)) * fade(t, 0.004, 0.08)


def wind():
    t = span(5.0)
    gust = 0.7 + 0.2 * np.sin(2 * np.pi * t / 5) + 0.1 * np.sin(2 * np.pi * 2 * t / 5 + 1)
    return noise(5.0, 110, 480, 91, -0.5) * gust + 0.12 * noise(5.0, 700, 1300, 92) * gust ** 3


def haul():
    # Bánh gỗ lăn: ầm ì trầm và tiếng lộc cộc đều, sáu nhịp trong hai giây để nối liền.
    bed = noise(2.0, 55, 260, 95, -0.4) * 0.6
    rng = np.random.default_rng(96)
    out = bed.copy()
    for i in range(6):
        piece = knock(100 + i, rng.uniform(120, 200), 0.3) * rng.uniform(0.3, 0.6)
        where = (int(i / 6 * len(out)) + np.arange(len(piece))) % len(out)
        out[where] += piece
    return out


def click():
    return knock(121, 720, 0.12) * np.exp(-span(0.12) / 0.03)


def turn():
    return at(0.9, [(0, horn(0.35, 196, 0.8)), (0.3, 1.1 * horn(0.6, 261.6, 0.8))])


def alarm():
    # Chuông gióng gấp.
    def bell(power):
        t = span(0.9)
        return power * modes(t, [(520, 0.7, 0.5), (1043, 1, 0.35), (1251, 0.6, 0.28), (1562, 0.5, 0.2), (2090, 0.4, 0.14), (3130, 0.2, 0.06)])
    return at(1.5, [(0, bell(1)), (0.26, bell(0.85)), (0.52, bell(1))]) * np.minimum((1.5 - span(1.5)) / 0.3, 1)


def drums():
    beats = [(0, 84, 1), (0.42, 84, 0.7), (0.63, 108, 0.55), (0.84, 84, 1), (1.26, 108, 0.6), (1.68, 84, 1.1)]
    return at(2.8, [(start, drum(pitch, power)) for start, pitch, power in beats])


def crumble():
    rng = np.random.default_rng(131)
    t = span(2.4)
    stones = [(1.9 * rng.random() ** 1.3, rng.uniform(0.15, 0.6) * knock(140 + i, rng.uniform(90, 300))) for i in range(26)]
    return at(2.4, stones) + 1.3 * noise(2.4, 45, 420, 132, -0.5) * fade(t, 0.05, 0.75)


def win():
    notes = [(0, 196, 0.35), (0.3, 261.6, 0.35), (0.6, 329.6, 0.35), (0.9, 392, 1.7)]
    lead = at(2.9, [(start, horn(length, pitch, 0.85)) for start, pitch, length in notes])
    under = at(2.9, [(0.9, 0.6 * horn(1.7, 261.6, 0.8)), (0.9, 0.5 * horn(1.7, 196, 0.8)), (0.0, 0.6 * drum(70)), (0.9, 0.9 * drum(62))])
    return lead + under


def lose():
    notes = [(0, 220, 0.6), (0.55, 196, 0.6), (1.1, 146.8, 1.6)]
    return at(2.9, [(start, horn(length, pitch, 0.7)) for start, pitch, length in notes] + [(1.1, 0.8 * drum(52))])


LOOPS = {"whoosh": whoosh, "slide": slide, "wind": wind, "haul": haul}
ONCE = {"creak": creak, "twang": twang, "thud": thud, "crack": crack, "fall": fall, "puff": puff, "click": click, "turn": turn,
        "alarm": alarm, "drums": drums, "crumble": crumble, "win": win, "lose": lose}


def save(name, samples, peak, loops):
    if not loops:
        # Hai đầu về 0 để không có tiếng lách tách.
        edge = np.minimum(np.arange(len(samples)) / 40, 1) * np.minimum(np.arange(len(samples))[::-1] / 900, 1)
        samples = samples * edge
    samples = samples / np.abs(samples).max() * peak
    with wave.open(str(OUT / f"{name}.wav"), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes((samples * 32767).round().astype("<i2").tobytes())


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make in ONCE.items():
        save(name, make(), ONCE_PEAK, False)
    for name, make in LOOPS.items():
        save(name, make(), LOOP_PEAK, True)
