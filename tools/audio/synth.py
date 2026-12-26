"""Makes every sound of the app from scratch: felt-bottomed wooden pieces on a wooden board, and small wooden bars.

python synth.py [output folder]      (needs numpy; ffmpeg for the sounds longer than a second)

A struck piece of wood is a sum of damped sine waves ("modes"). Each hit pushes a short, soft force pulse into those
modes, adds a little filtered noise for the contact itself, and the mix goes through a very small room.
"""
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

from measure import RATE, loudness, peak_db

OUT = Path(__file__).resolve().parents[2] / 'apps/mobile/assets/sound'
CEILING_DB = -2.0
MOVE_LOUDNESS = -19.5                               # everything else is set relative to a normal move

# (frequency Hz, level, decay time in seconds to 1/e)
BOARD = [(236, .20, .024), (352, .34, .022), (518, .46, .019), (742, .40, .015)]
PIECE = [(1010, .74, .0135), (1480, .62, .0105), (2120, .42, .0078), (2980, .26, .0056), (4150, .12, .0038)]

NOTE = {'A4': 440.00, 'B4': 493.88, 'C5': 523.25, 'C#5': 554.37, 'E5': 659.26, 'A5': 880.00, 'C#6': 1108.73,
        'E6': 1318.51}


def seconds(n):
    return np.arange(int(n * RATE)) / RATE


def convolve(a, b):
    n = len(a) + len(b) - 1
    size = 1 << (n - 1).bit_length()
    return np.fft.irfft(np.fft.rfft(a, size) * np.fft.rfft(b, size), size)[:n]


def band(x, low, high):
    """Gentle band limit without ringing (Gaussian-like slopes)."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    gain = np.exp(-(f / high) ** 2) * (1 - np.exp(-(f / low) ** 2))
    return np.fft.irfft(np.fft.rfft(x) * gain, len(x))


def ring(modes, contact, length):
    """Modes excited by a smooth force pulse `contact` seconds long. Softer felt = longer pulse = fewer highs."""
    t = seconds(length)
    body = sum(a * np.exp(-t / d) * np.sin(2 * np.pi * f * t) for f, a, d in modes)
    p = np.sin(np.pi * np.linspace(0, 1, max(3, int(contact * RATE)))) ** 2
    return convolve(body, p / p.sum())


def noise(rng, length, low, high, attack, decay):
    t = seconds(length)
    x = band(rng.standard_normal(len(t)), low, high) * (1 - np.exp(-t / attack)) * np.exp(-t / decay)
    return x / np.abs(x).max()


def scaled(modes, pitch=1.0, damp=1.0, level=1.0):
    return [(f * pitch, a * level, d * damp) for f, a, d in modes]


def knock(rng, pitch=1.0, contact=.0007, damp=1.0, board=1.0, piece=1.0, felt=.16, settle=.13, gap=.027):
    """One piece set down: main contact, then the tiny second contact as its base settles flat."""
    def hit(level, tilt):
        def wobble(modes):
            return [(f * rng.uniform(.985, 1.015), a * rng.uniform(.88, 1.12), d) for f, a, d in modes]
        modes = wobble(scaled(BOARD, pitch ** .5, damp, board)) + wobble(scaled(PIECE, pitch * tilt, damp, piece))
        x = ring(modes, contact, .16)
        x[:int(.03 * RATE)] += felt * noise(rng, .03, 350, 2600, .0006, .0042)
        return x * level
    return mix((0, hit(1, 1)), (gap, hit(settle, 1.06)))


def bar(note, contact=.0012, length=.9, decay=.17, level=1.0):
    """A small tuned rosewood-like bar: partials near 1 : 4 : 9.6, the upper ones dying almost at once."""
    f = NOTE[note] if isinstance(note, str) else note
    d = decay * (440 / f) ** .5
    modes = [(f, 1, d), (f * 2.003, .10, d * .5), (f * 3.98, .34, d * .22), (f * 9.6, .07, d * .07)]
    x = ring(modes, contact, length)
    mallet = ring(scaled(BOARD, 1.25, .5, .45) + scaled(PIECE, .95, .6, .55), contact * .7, .08)
    return level * mix((0, x), (0, mallet))


def mix(*parts):
    """parts are (start in seconds, samples)."""
    out = np.zeros(max(int(s * RATE) + len(x) for s, x in parts))
    for s, x in parts:
        i = int(s * RATE)
        out[i:i + len(x)] += x
    return out


def room(x, size=.045, wet=.10):
    """A few early reflections and a short dark tail: a table in a small furnished room."""
    rng = np.random.default_rng(7)
    t = seconds(size * 5)
    tail = band(rng.standard_normal(len(t)), 250, 3000) * np.exp(-t / size) * (1 - np.exp(-t / .006))
    tail /= np.sqrt((tail ** 2).sum())
    for ms, g in ((3.1, .55), (5.3, -.38), (8.7, .30), (13.1, -.20)):
        tail[int(ms * RATE / 1000)] += g
    out = convolve(x, tail * wet)
    out[:len(x)] += x
    return out


def no_rumble(x, corner=150):
    """Takes away what a phone speaker cannot play and what a one-sided push leaves behind."""
    f = np.fft.rfftfreq(2 * len(x), 1 / RATE)
    gain = 1 / (1 + (corner / np.maximum(f, 1e-3)) ** 4) ** .5
    return np.fft.irfft(np.fft.rfft(x, 2 * len(x)) * gain, 2 * len(x))[:len(x)]


def finish(x, length, target, fade=None):
    """Cut to length, fade the end out, remove rumble, and bring it to its loudness below a fixed ceiling."""
    x = no_rumble(x)[:int(length * RATE)]
    x = np.pad(x, (0, int(length * RATE) - len(x)))
    n = int((fade or length * .35) * RATE)
    x[-n:] *= .5 + .5 * np.cos(np.linspace(0, np.pi, n))
    x[:24] *= np.linspace(0, 1, 24)
    x = x * 10 ** ((target - loudness(x)) / 20)
    return x * min(1, 10 ** ((CEILING_DB - peak_db(x)) / 20))


def build():
    """name -> samples."""
    r = np.random.default_rng
    s = {}

    def add(name, length, level, *parts, wet=.10):
        s[name] = finish(room(mix(*parts), wet=wet), length, MOVE_LOUDNESS + level)

    add('move_1', .14, 0, (0, knock(r(11))))
    add('move_2', .14, 0, (0, knock(r(12), pitch=.945, contact=.0008, gap=.031, settle=.10)))
    add('move_3', .14, 0, (0, knock(r(13), pitch=1.05, gap=.022, settle=.16)))
    # capture: the two pieces touch (light, bright, no board), then the winner lands with more weight
    for i, (p, gap) in enumerate(((1.0, .058), (.94, .071)), 1):
        clack = knock(r(20 + i), pitch=1.32 * p, contact=.0005, damp=.75, board=.22, piece=1.1, settle=0)
        land = knock(r(30 + i), pitch=.86 * p, contact=.0009, damp=1.2, board=1.3)
        add(f'capture_{i}', .24, 1.5, (0, 1.15 * clack), (gap, land))
    # castle: king down, a short slide, rook down
    add('castle', .32, 0, (0, knock(r(41), pitch=.92, settle=0)),
        (.050, .10 * noise(r(42), .09, 300, 1500, .025, .030)), (.150, .95 * knock(r(43), pitch=1.08)))
    add('check', .42, 1, (0, .50 * knock(r(51), settle=0)), (.008, .55 * bar('A5', decay=.075)),
        (.110, .80 * bar('E6', decay=.095)))
    add('promote', .85, 0, (0, .8 * knock(r(61))), (.10, .42 * bar('A4', decay=.12)), (.19, .46 * bar('E5', decay=.13)),
        (.28, .55 * bar('A5', decay=.17)), (.285, .22 * bar('C#6', decay=.14)))
    add('game_start', .90, -1, (0, .8 * knock(r(71), pitch=.9)), (.13, .6 * knock(r(72), pitch=1.05)),
        (.27, .44 * bar('A4', decay=.15)), (.40, .48 * bar('E5', decay=.17)))
    add('win', 1.5, 0, (0, .42 * bar('A4')), (.11, .44 * bar('C#5')), (.22, .46 * bar('E5')), (.33, .66 * bar('A5')),
        (.56, .34 * bar('A4', decay=.26)), (.575, .34 * bar('E5', decay=.26)), (.59, .42 * bar('A5', decay=.26)),
        (.605, .40 * bar('C#6', decay=.26)))
    add('draw', .98, -1, (0, .46 * bar('E5', decay=.15)), (.17, .44 * bar('B4', decay=.16)),
        (.36, .36 * bar('E5', decay=.17)), (.368, .36 * bar('B4', decay=.17)))
    soft = dict(contact=.0016)
    add('lose', 1.3, -1.5, (0, .52 * bar('E5', **soft)), (.19, .44 * bar('C5', **soft)),
        (.40, .46 * bar('A4', decay=.24, **soft)), (.408, .20 * bar('E5', decay=.18, **soft)))
    tick = dict(contact=.0005, damp=.85, board=.15, felt=.08, settle=0)
    add('low_time', .36, 0, (0, knock(r(81), pitch=1.22, **tick)), (.125, .85 * knock(r(82), pitch=1.02, **tick)),
        (.25, knock(r(83), pitch=1.22, **tick)))
    dull = dict(contact=.0017, damp=.7, piece=.45, felt=.05, settle=0)
    add('illegal', .20, -4, (0, knock(r(91), pitch=.80, **dull)), (.085, .7 * knock(r(92), pitch=.74, **dull)))
    add('tap', .06, -9, (0, knock(r(95), pitch=1.12, contact=.0010, damp=.6, board=.35, piece=.8, felt=.06, settle=0)),
        wet=.05)
    add('puzzle_right', .60, 0, (0, .45 * bar('E5', decay=.09)), (.095, .55 * bar('A5', decay=.15)),
        (.10, .22 * bar('C#6', decay=.12)))
    add('puzzle_wrong', .38, -2, (0, .5 * bar('C5', decay=.055, contact=.0017)),
        (.13, .5 * bar('A4', decay=.07, contact=.0019)))
    return s


def save(name, x, folder):
    """16-bit WAV with triangular dither; sounds of a second or more become Ogg Vorbis."""
    rng = np.random.default_rng(1)
    dither = (rng.random(len(x)) - rng.random(len(x))) * (np.abs(x) > 0)
    pcm = np.clip(np.round(x * 32767 + dither), -32768, 32767).astype('<i2')
    pcm[[0, -1]] = 0
    path = folder / f'{name}.wav'
    with wave.open(str(path), 'wb') as w:
        w.setparams((1, 2, RATE, 0, 'NONE', ''))
        w.writeframes(pcm.tobytes())
    if len(x) >= RATE:
        plain = ['-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact']
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', path, *plain, '-c:a', 'libvorbis', '-q:a', '8',
                        path.with_suffix('.ogg')], check=True)
        path.unlink()


if __name__ == '__main__':
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    folder.mkdir(parents=True, exist_ok=True)
    for name, samples in build().items():
        save(name, samples, folder)
        print(f'{name:14} {len(samples) / RATE * 1000:5.0f} ms')
