"""Shared measurements. Loudness is K-weighted (ITU-R BS.1770 curve) over the loudest 100 ms, because these sounds are
far shorter than the 400 ms block of the standard."""
import numpy as np

RATE = 48000
WINDOW = int(.1 * RATE)


def biquad(f, b, a):
    z = np.exp(-2j * np.pi * f / RATE)
    return (b[0] + b[1] * z + b[2] * z * z) / (1 + a[0] * z + a[1] * z * z)


def k_weight(x):
    size = 1 << (len(x) + WINDOW).bit_length()
    f = np.fft.rfftfreq(size, 1 / RATE)
    shelf = biquad(f, (1.53512485958697, -2.69169618940638, 1.19839281085285), (-1.69065929318241, .73248077421585))
    high = biquad(f, (1, -2, 1), (-1.99004745483398, .99007225036621))
    return np.fft.irfft(np.fft.rfft(x, size) * shelf * high, size)


def loudness(x):
    e = np.concatenate(([0], np.cumsum(k_weight(np.asarray(x, float)) ** 2)))
    return -.691 + 10 * np.log10((e[WINDOW:] - e[:-WINDOW]).max() / WINDOW + 1e-12)


def peak_db(x):
    """Peak at 4x oversampling, so peaks between samples count too."""
    n = len(x) + 256
    spec = np.fft.rfft(x, n)
    return 20 * np.log10(np.abs(np.fft.irfft(spec, n * 4)).max() * 4 + 1e-12)


def onset_ms(x):
    """First moment within 20 dB of the peak."""
    return np.argmax(np.abs(x) > np.abs(x).max() * .1) / RATE * 1000


def envelope(x, ms=4):
    n = int(ms * RATE / 1000)
    return np.sqrt(np.convolve(np.asarray(x, float) ** 2, np.ones(n) / n, mode='same'))


def decay_ms(x, drop=20):
    """Time from the loudest moment until the sound stays `drop` dB below it."""
    e = envelope(x)
    top = int(e.argmax())
    above = np.nonzero(e > e[top] * 10 ** (-drop / 20))[0]
    return (above[-1] - top) / RATE * 1000


def centroid(x):
    p = np.abs(np.fft.rfft(x)) ** 2
    return float((p * np.fft.rfftfreq(len(x), 1 / RATE)).sum() / p.sum())


def share(x, low, high):
    """Part of the energy between two frequencies."""
    p = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    return float(p[(f >= low) & (f < high)].sum() / p.sum())


def contacts(x, floor_db=-18, apart_ms=30):
    """Times of separate hits: the short-time energy climbs above everything in the 25 ms before it. Looking back that
    far keeps two modes beating against each other from counting as a hit."""
    step = RATE // 1000
    e = 20 * np.log10(envelope(x, 3)[::step] + 1e-6)
    hits = []
    for i in range(len(e)):
        before = e[max(0, i - 25):max(0, i - 4)].max(initial=-120)
        if e[i] > max(before + 2, e.max() + floor_db) and (not hits or i - hits[-1] > apart_ms):
            hits.append(i)
    return hits
