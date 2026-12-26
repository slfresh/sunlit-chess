"""Measures the finished files, fails (exit 1) when one breaks its limits, and draws a waveform and spectrogram sheet.

python check.py [sound folder] [picture.png]      (needs numpy, ffmpeg; Pillow for the picture)
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

import measure as m
from synth import MOVE_LOUDNESS, OUT

# name: (shortest ms, longest ms, loudness relative to a move, contacts)
SPEC = {
    'move_1': (80, 160, 0, 1), 'move_2': (80, 160, 0, 1), 'move_3': (80, 160, 0, 1),
    'capture_1': (150, 300, 1.5, 2), 'capture_2': (150, 300, 1.5, 2), 'castle': (200, 400, 0, 2),
    'check': (200, 500, 1, 2), 'promote': (400, 999, 0, 4), 'game_start': (400, 999, -1, 4),
    'win': (1000, 1800, 0, 5), 'draw': (400, 999, -1, 3), 'lose': (1000, 1800, -1.5, 3),
    'low_time': (200, 500, 0, 3), 'illegal': (100, 250, -4, 2), 'tap': (30, 80, -9, 1),
    'puzzle_right': (300, 700, 0, 2), 'puzzle_wrong': (200, 500, -2, 2),
}


def run(*command):
    return subprocess.run(command, check=True, capture_output=True).stdout


def load(path):
    raw = run('ffmpeg', '-v', 'error', '-i', path, '-f', 'f32le', '-c:a', 'pcm_f32le', '-')
    info = run('ffprobe', '-v', 'error', '-show_entries', 'stream=sample_rate,channels', '-of', 'csv=p=0', path)
    return np.frombuffer(raw, '<f4').astype(float), info.decode().strip()


def problems(name, x, info, suffix):
    low, high, rel, hits = SPEC[name]
    ms, tail = len(x) / m.RATE * 1000, np.abs(x[-48:]).max()
    found = m.contacts(x)
    yield info == '48000,1', f'format {info}'
    yield (suffix == '.wav') == (ms < 1000), f'{suffix} at {ms:.0f} ms'
    yield low <= ms <= high, f'length {ms:.0f} ms'
    yield abs(m.loudness(x) - MOVE_LOUDNESS - rel) < .7, f'loudness {m.loudness(x):.1f}'
    yield m.peak_db(x) < -1, f'peak {m.peak_db(x):.1f} dB'
    yield abs(x[0]) < .002 and tail < .002, f'ends at {x[0]:.4f} / {tail:.4f}'
    yield abs(x.mean()) < .002, f'offset {x.mean():.4f}'
    yield m.onset_ms(x) < 5, f'starts late, {m.onset_ms(x):.1f} ms'
    yield m.share(x, 0, 120) < .05, 'rumble'
    yield m.share(x, 5000, 24000) < .03, 'harsh highs'
    yield len(found) == hits, f'contacts {found}'


def picture(sounds, path):
    from PIL import Image, ImageDraw
    w, h, cols = 420, 250, 4
    sheet = Image.new('RGB', (w * cols, h * -(-len(sounds) // cols)), 'white')
    draw = ImageDraw.Draw(sheet)
    size, bins = 1024, np.geomspace(100, 16000, 150)
    for i, (name, x) in enumerate(sounds.items()):
        left, top = i % cols * w, i // cols * h
        ms = len(x) / m.RATE * 1000
        draw.text((left + 8, top + 4), f'{name}   {ms:.0f} ms   100 Hz - 16 kHz', fill='black')
        y = np.pad(x, size // 2)
        at = np.linspace(0, len(x) - 1, w - 20).astype(int)
        spec = np.array([np.abs(np.fft.rfft(y[k:k + size] * np.hanning(size))) for k in at]).T
        db = 20 * np.log10(spec / spec.max() + 1e-9)
        rows = (bins[::-1] * size / m.RATE).round().astype(int)
        v = np.clip((db[rows] + 70) / 70, 0, 1)
        rgb = np.stack([v ** .7, v ** 1.6, .35 * v ** .5 + .3 * v ** 6], -1)
        sheet.paste(Image.fromarray((rgb * 255).astype('uint8')), (left + 10, top + 20))
        wave = [np.abs(part).max() for part in np.array_split(x, w - 20)]
        for k, a in enumerate(wave):
            draw.line((left + 10 + k, top + 208 - a * 36, left + 10 + k, top + 208 + a * 36), fill='#5a3a20')
    sheet.save(path)


if __name__ == '__main__':
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    files = {p.stem: p for p in folder.iterdir() if p.suffix in ('.wav', '.ogg')}
    failed = [f'missing or unexpected: {sorted(set(files) ^ set(SPEC))}'] if set(files) != set(SPEC) else []
    sounds = {}
    print('name            ms   peak   loud  onset  -20dB  centre  500-4k  contacts')
    for name in (n for n in SPEC if n in files):
        x, info = load(files[name])
        sounds[name] = x
        print(f'{name:13}{len(x) / m.RATE * 1000:5.0f} {m.peak_db(x):6.1f} {m.loudness(x):6.1f} '
              f'{m.onset_ms(x):6.1f} {m.decay_ms(x):6.0f} {m.centroid(x):7.0f} '
              f'{m.share(x, 500, 4000):7.0%}  {m.contacts(x)}')
        failed += [f'{name}: {why}' for ok, why in problems(name, x, info, files[name].suffix) if not ok]
    for a, b in (('move_1', 'move_2'), ('move_1', 'move_3'), ('move_2', 'move_3'), ('capture_1', 'capture_2')):
        n = min(len(sounds[a]), len(sounds[b]))
        alike = abs(np.corrcoef(sounds[a][:n], sounds[b][:n])[0, 1])
        if alike > .95:
            failed.append(f'{a} and {b} are nearly the same ({alike:.2f})')
    if len(sys.argv) > 2:
        picture(sounds, sys.argv[2])
    print('\n'.join(failed) or 'all within limits')
    sys.exit(bool(failed))
