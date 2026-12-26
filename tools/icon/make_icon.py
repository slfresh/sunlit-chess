"""Builds the app icon files from three renders of our own rook in window light.

python make_icon.py <work folder> [--render]   (needs Pillow and numpy; --render also Blender and C:/dev/chess-art)

The renders cover the whole 108 dp of an Android adaptive icon. Launchers show the middle 72 dp, so the full icon is
that middle part, and the rook stays inside the 66 dp circle that no launcher ever cuts.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / 'apps/mobile/assets/icon'
ART = Path('C:/dev/chess-art/scripts')
BASH = 'C:/Program Files/Git/bin/bash.exe'
SIZE = 1536                                         # 1024 / (72 / 108)
SAFE = 33 / 108                                     # radius of the never-cut circle, as a part of the canvas
SHADE = np.array([26, 10, 2]) / 255                 # colour of the cast shadow on the lit wood


def render(work):
    for layer in ('all', 'piece', 'bg'):
        subprocess.run([BASH, './blender.sh', '-P', 'icon.py', '--', 'R', 'white', layer, str(SIZE), '512',
                        (work / f'{layer}.png').as_posix()], cwd=ART, check=True, stdout=subprocess.DEVNULL)


def blur(a, radius):
    """Two box blurs, which is close to a Gaussian."""
    n = 2 * radius + 1
    for axis in (0, 1, 0, 1):
        pad = [(radius + 1, radius) if k == axis else (0, 0) for k in (0, 1)]
        total = np.cumsum(np.pad(a, pad, mode='edge'), axis=axis)
        a = (np.take(total, range(n, total.shape[axis]), axis) - np.take(total, range(total.shape[axis] - n), axis)) / n
    return a


def load(path):
    return np.asarray(Image.open(path).convert('RGBA')) / 255


def smooth(a, low, high):
    t = np.clip((a - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def shadow_alpha(full, back, piece):
    """Shadow that turns the empty table into the table with the rook. Under the rook it is filled from around."""
    d = back - SHADE
    a = np.clip(((back - full) * d).sum(-1) / ((d ** 2).sum(-1) + .01), 0, 1)
    a = smooth(blur(a, 1), .03, 1) * .97
    seen = (blur((piece > 0).astype(float), 2) < .001).astype(float)
    near = blur(a * seen, 5) / np.maximum(blur(seen, 5), 1e-3)
    return np.where(seen > 0, a, near)


def foreground(full, back, piece):
    p, s = piece[..., 3], shadow_alpha(full, back, piece[..., 3])
    a = p + s * (1 - p)
    rgb = (piece[..., :3] * p[..., None] + SHADE * (s * (1 - p))[..., None]) / np.maximum(a, 1e-6)[..., None]
    return np.dstack([np.where(a[..., None] > 0, rgb, 0), a])


def rook_outline():
    """Right half of the rook seen straight from the side, bottom to top; same proportions as rook() in pieces.py."""
    def curve(a, b, c, d):
        t = np.linspace(0, 1, 40)[:, None]
        a, b, c, d = (np.array(q) for q in (a, b, c, d))
        return (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d
    return np.vstack([[(.355, 0), (.355, .078)], curve((.335, .078), (.350, .125), (.320, .175), (.275, .190)),
                      curve((.255, .200), (.225, .300), (.182, .420), (.178, .610)),
                      [(.212, .610), (.212, .660), (.186, .660)],
                      curve((.186, .660), (.190, .705), (.245, .705), (.262, .765)), [(.262, .960)]])


def one_colour():
    """One flat colour for themed icons: the rook, and beside it the shadow it casts in the sun."""
    half = rook_outline()
    outline = np.vstack([half, half[::-1] * (-1, 1)])
    notches = [[(a, .845), (b, .845), (b, 1.1), (a, 1.1)] for a, b in ((-.150, -.058), (.058, .150))]
    grooves = [[(-.5, z - w), (.5, z - w), (.5, z + w), (-.5, z + w)] for z, w in ((.198, .014), (.752, .013))]
    scale, foot = .42 * SIZE, np.array([.425, .698]) * SIZE
    stand = lambda q: q * (scale, -scale) + foot
    fall = lambda q: q @ np.array([(.62, .34), (.60, -.44)]) * scale * .93 + foot + np.array([.045, -.035]) * SIZE

    def draw(place, cuts):
        im = Image.new('L', (SIZE, SIZE))
        pen = ImageDraw.Draw(im)
        pen.polygon([tuple(q) for q in place(outline)], fill=255)
        for cut in cuts:
            pen.polygon([tuple(q) for q in place(np.array(cut))], fill=0)
        return np.asarray(im) / 255
    rook, solid, shadow = draw(stand, notches + grooves), draw(stand, []), draw(fall, notches)
    a = np.maximum(rook, .45 * shadow * (blur(solid, 11) < .02))         # paler, so it reads as a shadow
    y, x = np.nonzero(a)
    reach = np.hypot(x / SIZE - .5, y / SIZE - .5).max()
    if reach > SAFE:
        sys.exit(f'the one-colour icon leaves the safe circle: {reach:.3f}')
    return np.dstack([np.ones((SIZE, SIZE, 3)), a])


def picture(a, size=None):
    im = Image.fromarray((np.clip(a, 0, 1) * 255).round().astype('uint8'))
    if size and im.mode == 'RGBA':                  # premultiplied colour, so edges get no dark or light rim
        return im.convert('RGBa').resize((size, size), Image.LANCZOS).convert('RGBA')
    return im.resize((size, size), Image.LANCZOS) if size else im


def main(work):
    full, piece, back = (load(work / f'{n}.png') for n in ('all', 'piece', 'bg'))
    full, back = full[..., :3], back[..., :3]
    yy, xx = np.nonzero(piece[..., 3] > .05)
    reach = np.hypot(xx / SIZE - .5, yy / SIZE - .5).max()
    if reach > SAFE:
        sys.exit(f'the rook leaves the safe circle: {reach:.3f} > {SAFE:.3f}')
    front = foreground(full, back, piece)
    again = front[..., :3] * front[..., 3:] + back * (1 - front[..., 3:])
    edge = SIZE // 6
    OUT.mkdir(parents=True, exist_ok=True)
    picture(full[edge:-edge, edge:-edge]).save(OUT / 'icon_1024.png', optimize=True)
    picture(front, 432).save(OUT / 'adaptive_foreground_432.png', optimize=True)
    picture(back, 432).save(OUT / 'adaptive_background_432.png', optimize=True)
    picture(one_colour(), 432).save(OUT / 'monochrome_432.png', optimize=True)
    off = np.abs(again - full) * 255
    print(f'rook reaches {reach:.3f} of {SAFE:.3f}; layers differ from the full render by {off.mean():.2f} levels '
          f'on average, {np.percentile(off.max(-1), 99.9):.0f} at the 99.9th percentile')


if __name__ == '__main__':
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    if '--render' in sys.argv:
        render(folder)
    main(folder)
