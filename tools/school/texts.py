"""Takes the texts of the lessons out for a translator, checks them, and puts them back.

  python tools/school/texts.py out de FOLDER      writes FOLDER/<chapter>.json: a list of {at, en, de}
  python tools/school/texts.py check de FOLDER    says what is missing or cannot be right
  python tools/school/texts.py back de FOLDER     checks, then writes the texts into packages/game_app/assets/school

"at" is the place in the lesson file, such as fork/steps/3/options/2/text. Only the value of the language is changed.
"""
import json
import pathlib
import re
import sys

HOME = pathlib.Path(__file__).resolve().parents[2] / 'packages/game_app/assets/school'
MOVE = re.compile(r'\{([^{}]*)\}')


def texts(value, at=()):
    """Every text with its place, as (at, the dictionary with the languages)."""
    if isinstance(value, dict):
        if isinstance(value.get('en'), str):
            yield '/'.join(at), value
        else:
            for k, v in value.items():
                yield from texts(v, at if k == 'lessons' else (*at, k))
    elif isinstance(value, list):
        for i, v in enumerate(value, 1):
            yield from texts(v, (*at, v.get('id', str(i)) if isinstance(v, dict) else str(i)))


def load(path):
    return json.loads(path.read_text(encoding='utf-8'))


def out(language, folder):
    folder.mkdir(parents=True, exist_ok=True)
    for f in sorted(HOME.glob('*.json')):
        rows = [{'at': at, 'en': t['en'], language: t.get(language, '')} for at, t in texts(load(f))]
        (folder / f.name).write_text(json.dumps(rows, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
        print(f.stem, len(rows))


def check(language, folder):
    wrong = []
    for path in sorted(folder.glob('*.json')):
        now = dict(texts(load(HOME / path.name)))
        rows = {r['at']: r for r in load(path)}
        for at in now.keys() ^ rows.keys():
            wrong.append(f'{path.stem} {at}: only on one side')
        for at in now.keys() & rows.keys():
            en, own = now[at]['en'], rows[at].get(language, '')
            say = lambda what: wrong.append(f'{path.stem} {at}: {what}')
            if rows[at]['en'] != en:
                say('the English has changed')
            if not own.strip():
                say('missing')
                continue
            if own != own.strip() or '  ' in own or '\u2014' in own:
                say('space or dash')
            if sorted(MOVE.findall(own)) != sorted(MOVE.findall(en)):
                say(f'other moves: {MOVE.findall(own)}, not {MOVE.findall(en)}')
            bare = MOVE.sub('', own)
            if '{' in bare or '}' in bare or re.search(r'(^|[^A-Za-z])[KQRBNDTLS]x?[a-h][1-8]', bare):
                say('a move or a brace outside {}')
            squares = lambda s: sorted(set(re.findall(r'\b[a-h][1-8]\b', MOVE.sub('', s))))
            if squares(own) != squares(en):
                say(f'other squares: {squares(own)}, not {squares(en)}')
            if len(own) > max(60, len(en) * 1.45) or len(own) > 330:
                say(f'{len(own)} letters for {len(en)}')
            if language == 'sr' and re.search(r'[A-Za-z]', re.sub(r'\b[a-h]([1-8]|\b)', '', bare)):
                say('Latin letters')
    print('\n'.join(wrong))
    print(f'{len(wrong)} points in {language}')
    return not wrong


def back(language, folder):
    if not check(language, folder):
        sys.exit(1)
    for path in sorted(folder.glob('*.json')):
        chapter, rows = load(HOME / path.name), {r['at']: r[language] for r in load(path)}
        for at, t in texts(chapter):
            t[language] = rows[at]
        (HOME / path.name).write_text(json.dumps(chapter, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    if len(sys.argv) != 4 or sys.argv[1] not in ('out', 'check', 'back'):
        sys.exit(__doc__)
    {'out': out, 'check': check, 'back': back}[sys.argv[1]](sys.argv[2], pathlib.Path(sys.argv[3]))
