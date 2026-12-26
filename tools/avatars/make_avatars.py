"""Draws the 16 player pictures into packages/game_app/assets/avatars. Run: python make_avatars.py"""
import re
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / 'packages/game_app/assets/avatars'
INK, CREAM = '#2B211C', '#F4E8D0'


def num(v):
    return f'{round(v, 1):g}'


def sym(half):
    """Closes a half outline that runs from the middle line back to it (M, L, Q and C only) with its mirror image."""
    segs = [(c, [float(n) for n in re.findall(r'-?[\d.]+', a)]) for c, a in re.findall(r'([MLQC])([^MLQC]*)', half)]
    d, pts, back = '', None, []
    for c, a in segs:
        p = list(zip(a[::2], a[1::2]))
        d += c + ' '.join(f'{num(x)} {num(y)}' for x, y in p)
        if c != 'M':
            back.append(c + ' '.join(f'{num(100 - x)} {num(y)}' for x, y in [*p[:-1][::-1], pts]))
        pts = p[-1]
    return d + ''.join(back[::-1]) + 'Z'


def path(d, fill):
    return f'<path d="{d}" fill="{fill}"/>'


def line(d, color, width):
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>'


def dot(x, y, r, fill, ry=None):
    if ry:
        return f'<ellipse cx="{x}" cy="{y}" rx="{r}" ry="{ry}" fill="{fill}"/>'
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}"/>'


def both(shape):
    """A shape and its mirror image."""
    return shape + f'<g transform="matrix(-1 0 0 1 100 0)">{shape}</g>'


def scaled(k, dx, dy, *shapes):
    """Shapes made smaller around the middle, then moved."""
    x, y = num(50 - 50 * k + dx), num(50 - 50 * k + dy)
    return f'<g transform="matrix({k} 0 0 {k} {x} {y})">{"".join(shapes)}</g>'


# name: (rim, field, shapes)
ART = {
    'fox': ('#2C4037', '#41604F', [
        path(sym('M50 35C56 35 60 33 64 30L82 11C87 24 88 38 84 49C82 57 76 63 71 68C63 75 57 86 50 88'), '#C7622D'),
        both(path('M85 46C72 47 61 53 57 67L50 88C57 86 63 75 71 68C76 63 82 57 85 46Z', CREAM)),
        both(path('M79.5 21L68 33L80.5 40C82 34 81.500 27 79.500 21Z', INK)),
        both(dot(65, 51, 4, INK, 4.6)),
        path(sym('M50 78C55 78 58 80 57 83C56 87 53 90 50 90'), INK),
    ]),
    'owl': ('#251811', '#3E2A1F', [
        path(sym('M50 27C58 27 66 21 75 10C75 19 77 28 79 37C85 56 82 80 68 94L50 98'), '#B98E5F'),
        both(path('M80 42C86 58 83 80 68 94C67 78 70 60 80 42Z', '#855D3E')),
        path(sym('M50 58C60 58 67 64 67 74C67 84 60 92 50 94'), CREAM),
        line('M41 69L45 73L49 69M51 69L55 73L59 69M41 80L45 84L49 80M51 80L55 84L59 80', '#7A5437', 2.6),
        both(dot(65, 41, 15.5, CREAM) + dot(64, 41, 10.5, '#D9952B') + dot(63, 41, 6, INK)),
        path(sym('M50 45L56 50L50 62'), INK),
    ]),
    'otter': ('#4D7280', '#7FA5AE', [
        both(dot(73, 24, 5, '#543524')),
        path(sym('M50 14C64 14 75 20 76 31C77 39 73 44 69 48C75 62 78 82 77 100L50 100'), '#6E4A34'),
        path(sym('M50 40C62 40 68 48 65 58C62 68 60 72 50 72'), '#D9BE94'),
        both(line('M66 41L81 38M66 45L80 47', INK, 1.8)),
        both(dot(58.5, 42, 10.5, CREAM, 8.5) + dot(63, 28, 3.6, INK)),
        path(sym('M50 31C57 31 60 33 59 36C58 40 54 42 50 42'), INK),
        path(sym('M50 65C59 63 67 69 67 76L55 89L50 89'), '#E09A72'),
        line('M50 68V86M41 70L47 86M59 70L53 86', '#A85F42', 2),
        both(path('M77 68C70 68 62 72 60 78C60 83 66 86 80 85Z', '#543524')),
        path('M0 90Q12 84 25 90T50 90T75 90T100 90V100H0Z', '#4D7280'),
    ]),
    'bear': ('#A87B31', '#D9AE5E', [
        both(dot(76, 27, 14, '#5A3A28') + dot(76, 27, 7, '#93674A')),
        path(sym('M50 20C72 20 86 36 86 56C86 78 70 90 50 90'), '#5A3A28'),
        path(sym('M50 52C63 52 71 60 71 69C71 80 62 86 50 86'), '#D3AC80'),
        both(dot(68, 47, 4, INK)),
        path(sym('M50 56C57 56 61 58 60 62C59 67 54 69 50 69'), INK),
        line('M50 67V74M42 76Q50 80 50 74Q50 80 58 76', INK, 2.6),
    ]),
    'hare': ('#7C8557', '#B4BC8C', [
        path('M0 91H100V100H0Z', '#7C8557'),
        scaled(.94, 0, 3,
               path('M57 38C44 30 34 18 33 4C44 7 57 20 64 33Z', '#7B5638'),
               path('M61 35C52 23 50 10 55 1C65 7 71 20 71 33Z', '#A37850'),
               path('M33 4C33 9 34 13 36 17L46 12C42 8 37 5 33 4ZM55 1C52 6 51 11 52 16L66 14C63 8 60 4 55 1Z', INK),
               path('M57 38C62 30 72 30 78 36C84 40 87 45 85 49C82 53 76 54 72 55C74 66 72 78 73 87L79 92H65L58 78L50 92H24C14 84 14 70 24 60C34 50 50 54 57 38Z', '#A37850'),
               path('M66 57C58 62 56 70 58 78L65 92H68C66 80 70 68 72 55Z', CREAM),
               path('M28 92C22 78 32 66 44 70C54 74 52 84 46 87H56C60 88 60 92 58 92Z', '#7B5638'),
               dot(17, 80, 7, CREAM),
               dot(73, 41, 3.4, INK)),
    ]),
    'wolf': ('#1E283A', '#34435E', [
        dot(56, 44, 34, '#E8D9B2'),
        path('M8 100L20 84L16 82L26 68L22 66L34 52L24 35L44 38C48 37 52 33 55 28L68 12Q73 8 77 13L76 18L67 33L78 25Q82 27 80 31L70 47C67 53 68 59 71 64L68 66L75 77L71 79L80 100Z', '#5F6570'),
        path('M66 48C54 58 50 76 52 100H80L71 79L75 77L68 66L71 64C68 59 67 53 70 47Z', '#9FA3A8'),
        path('M68 12Q73 8 77 13L76 18Q70 18 68 12Z', INK),
        path('M29 39L43 42L37 49Z', INK),
        line('M52 42L57 37', INK, 3.2),
    ]),
    'heron': ('#94604A', '#C98F75', [
        path('M8 100C12 80 30 68 50 74C66 78 74 88 76 100Z', '#56697A'),
        path('M50 26C40 32 42 44 52 52C60 58 57 66 40 76C48 78 50 82 48 90C74 84 78 60 66 48C60 42 60 40 66 38Z', CREAM),
        path('M42 30C46 18 60 14 70 24L72 38C62 42 50 42 42 30Z', CREAM),
        path('M68 25L97 38L68 39Z', '#F0BC52'),
        path('M66 27C56 20 48 22 40 30C32 38 22 40 12 36C24 48 40 44 48 34C54 28 60 30 66 27Z', INK),
        dot(65, 31, 2.8, INK),
    ]),
    'badger': ('#7A3E29', '#B0674A', [
        path(sym('M50 40C70 40 90 60 92 100L50 100'), '#6F6A66'),
        both(dot(80, 29, 9, INK) + dot(81, 26, 5, CREAM)),
        path(sym('M50 14C64 14 78 22 82 36C84 50 72 62 63 76C60 84 56 90 50 90'), CREAM),
        both(path('M59 15C70 17 79 24 82 36C83 48 72 60 63 74C60 72 58 66 57 58C55 44 56 28 59 15Z', INK)),
        both(dot(67, 45, 3.2, CREAM)),
        path(sym('M50 77C57 77 61 79 60 83C59 88 54 91 50 91'), INK),
    ]),
    'lynx': ('#4C4A28', '#7A7746', [
        scaled(.9, 0, 4,
               both(line('M71 18L76 2', INK, 5)),
               path(sym('M50 29C55 29 58 28 61 26L72 11C78 20 81 28 81 37C85 45 87 52 86 57L95 76L81 74L79 90L66 80C62 86 56 88 50 88'), '#CFA877'),
               both(path('M71 19L63 30L76 37C78 31 76 25 71 19Z', INK)),
               both(path('M86 57L95 76L81 74L79 90L66 80C75 74 81 68 86 57Z', CREAM)),
               path(sym('M50 62C60 60 68 64 67 72C66 80 58 85 50 85'), CREAM),
               both(path('M57 52C61 44 70 43 76 46C74 54 65 58 57 52Z', INK) + dot(66.5, 49.5, 4.6, '#F5D65C')),
               path(sym('M50 62C55 61 58 63 57 65C56 68 53 70 50 71'), INK),
               line('M50 34V43M42 34L44 42M58 34L56 42', '#7A5234', 3)),
    ]),
    'seal': ('#93AAA9', '#CBDAD7', [
        path('M0 82L20 76L46 80L74 75L100 81V100H0Z', '#F5F3EA'),
        path('M90 38C89 28 79 18 67 19C55 20 51 32 46 44C39 56 30 64 20 64L8 52C6 60 8 68 14 72L10 82C18 82 24 80 28 78C44 86 66 86 76 80C82 72 77 60 78 49C86 48 91 44 90 38Z', '#56616A'),
        dot(82, 40.5, 7.5, '#A9B3B5', 6.5),
        path('M83 33C87 32 91 34 90 37C89 40 84 39 83 33Z', INK),
        line('M80 40L66 38M80 43L67 45', CREAM, 1.8),
        path('M56 62C60 70 57 82 44 91C60 93 72 84 71 70Z', '#38414A'),
        dot(71, 30, 3.6, INK),
    ]),
    'crane': ('#35506B', '#56789A', [
        scaled(.94, -1, 2,
               path('M46 54C40 36 26 20 8 16C8 34 18 54 40 64Z', CREAM),
               path('M50 52C52 34 62 16 80 6C88 26 80 46 62 62Z', CREAM),
               path('M8 16C8 25 10 34 15 42L24 26C19 21 14 18 8 16ZM80 6C85 19 84 32 77 44L65 23C69 16 74 10 80 6Z', INK),
               line('M34 69L8 80M34 72L11 85', INK, 2.6),
               path('M26 70C38 56 56 52 68 57L86 46L89 51L71 65C58 75 42 77 26 70Z', CREAM),
               path('M71 55L86 46L89 51L74 63Z', INK),
               path('M89 43L101 42L91 51Z', '#E0B65E'),
               dot(87.5, 47, 5, '#C8372A')),
    ]),
    'stag': ('#4B1F26', '#7A3A41', [
        both(line('M57 42C60 32 78 36 82 24C84 18 82 14 79 11M67 35C67 27 65 20 62 13M79 30C84 31 88 28 89 25', CREAM, 5)),
        both(path('M60 49C70 41 82 43 90 49C84 57 72 61 62 57Z', '#8A5B38')),
        path(sym('M50 39C58 39 64 43 65 50C65 62 61 72 60 81C59 89 55 93 50 93'), '#C08C5A'),
        path(sym('M50 75C56 75 60 77 60 83C59 90 55 93 50 93'), CREAM),
        both(dot(60, 56, 3.4, INK)),
        path(sym('M50 78C55 78 58 80 57 83C56 87 53 88 50 88'), INK),
    ]),
    'turtle': ('#B79E68', '#E6D3A3', [
        '<g transform="rotate(35 50 50)">',
        both(path('M62 30C72 16 86 16 94 28C84 30 78 38 72 46Z', '#66854E')),
        both(path('M66 68C76 70 80 78 78 88C70 86 64 80 60 74Z', '#66854E')),
        path(sym('M50 6C57 6 60 11 60 17C60 22 58 28 57 32L50 32'), '#66854E'),
        path(sym('M50 24C68 24 77 38 76 54C75 70 64 84 50 88'), '#3F5A3F'),
        path(sym('M50 38L60 44L60 58L50 64') + sym('M50 29C56 29 61 31 64 34L60 39L50 34')
             + sym('M50 68L60 62L66 70C62 76 56 80 50 82'), '#A8B777'),
        both(path('M64 43L69 38C72 44 72 58 69 66L64 59Z', '#A8B777')),
        both(dot(55.5, 13, 1.8, INK)),
        '</g>',
    ]),
    'raven': ('#8D83A0', '#C3BACF', [
        path('M0 82L100 74V82L0 92Z', '#7A5437'),
        path('M94 37C88 28 78 24 72 23C66 12 50 12 44 26C38 40 24 52 6 86L14 90L18 86L24 90C34 82 44 80 52 78C66 74 74 62 73 50L70 48L74 46L71 43C80 42 88 40 94 37Z', INK),
        path('M44 40C34 52 24 66 16 84C34 80 54 72 58 54C58 46 50 40 44 40Z', '#4E5875'),
        dot(65, 27, 2.8, CREAM),
        line('M50 78V84M60 74V83', INK, 3.5),
    ]),
    'moth': ('#36243B', '#5B4160', [
        scaled(.95, 0, 1,
               both(line('M52 34C54 22 64 14 79 13M54 27L51 23M57 22L54 17M61 18L59 13M66 15L65 10M72 13L72 9M55 27L60 27M58 22L63 23M63 18L67 20M68 15L72 18M74 14L77 17', '#D8A968', 2.2)),
               both(path('M52 52C66 50 80 56 81 68C81 80 70 90 64 90C58 82 54 70 52 60Z', '#B98A5E')),
               both(path('M51 40C62 28 80 24 97 30C96 46 84 60 66 62L52 56Z', '#E2C79A')),
               both(path('M97 30C96 46 84 60 66 62L68 55C80 52 87 44 89 28Z', '#8C5A3C')),
               both(dot(73, 42, 7, INK) + dot(73, 42, 3, CREAM)),
               path(sym('M50 30C56 30 58 35 57 40C61 46 59 66 50 84'), CREAM),
               line('M43 52H57M44 60H56M46 68H54', '#8C5A3C', 3)),
    ]),
    'koi': ('#143F45', '#2C666B', [
        scaled(1, 0, 1,
               path('M60 32C72 27 83 34 86 48C76 49 66 48 59 44ZM37 34C26 33 16 42 16 56C27 55 35 51 40 46Z', '#E3B894'),
               path('M50 70C60 76 74 76 85 66C87 80 78 88 65 85C67 92 60 98 47 97C51 90 50 84 47 77Z', '#E3B894'),
               path('M47 5C58 5 64 15 63 28C62 44 52 58 58 78L48 80C36 66 33 50 34 36C33 20 37 6 47 5Z', CREAM),
               path('M41 11C46 7 55 9 57 17C54 26 44 26 39 21ZM35 39C42 32 57 34 60 40C56 51 48 55 36 53ZM42 65C46 60 50 60 54 63C54 69 56 74 58 78L48 80Z', '#D2502F'),
               dot(37.5, 18, 2.6, INK), dot(59.5, 18, 2.6, INK)),
    ]),
}


def svg(rim, field, shapes):
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">'
            '<defs><clipPath id="c"><circle cx="50" cy="50" r="46.5"/></clipPath></defs>'
            f'<circle cx="50" cy="50" r="50" fill="{rim}"/><circle cx="50" cy="50" r="46.5" fill="{field}"/>'
            f'<g clip-path="url(#c)">{"".join(shapes)}</g></svg>\n')


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    for name, art in ART.items():
        text = svg(*art)
        assert len(text) < 4096, name
        (OUT / f'{name}.svg').write_text(text, encoding='utf-8', newline='\n')
        print(name, len(text))
