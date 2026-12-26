"""Packs the source code of this version for everybody: dist/sunlit-chess-<version>-source.tar.gz (GPL, section 6).

The exact source of the chess packages goes along, in case somebody takes them off the internet. Not included: the first
test apps, plans and notes that are not needed for building.

With a folder as argument, the same files without the packages are copied there instead, for the public repository. Files that
no longer exist here are removed there.
"""
import os, re, shutil, subprocess, sys, tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LEFT_OUT = ('apps/bench_', 'docs/PLAN.md', 'docs/DEVICES.md', 'docs/BUILD_NOTES.md', 'docs/milestone-1/', 'docs/art-directions/', 'docs/store/')
PACKAGES = r'dartchess|lc0|multistockfish\w*'
CACHE = Path(os.environ.get('PUB_CACHE') or Path(os.environ['LOCALAPPDATA']) / 'Pub/Cache') / 'hosted/pub.dev'

version = re.search(r'^version: (\S+)', (ROOT / 'apps/mobile/pubspec.yaml').read_text('utf8'), re.M)[1]
listed = subprocess.run(['git', '-C', ROOT, 'ls-files', '-coz', '--exclude-standard'], capture_output=True, check=True).stdout
files = [f for f in listed.decode('utf8').split('\0') if f and not f.startswith(LEFT_OUT) and (ROOT / f).is_file()]

if len(sys.argv) > 1:
    public = Path(sys.argv[1])
    if not (public / '.git').is_dir(): sys.exit(f'{public} is not a git repository')
    there = subprocess.run(['git', '-C', public, 'ls-files', '-z'], capture_output=True, check=True).stdout.decode('utf8').split('\0')
    for old in set(filter(None, there)) - set(files): (public / old).unlink(missing_ok=True)
    for f in files:
        (public / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / f, public / f)
    sys.exit(print(f'{public}: {len(files)} files of version {version}'))

lock = (ROOT / 'apps/mobile/pubspec.lock').read_text('utf8')
packages = [f'{n}-{v}' for n, v in re.findall(rf'^  ({PACKAGES}):\n(?:    .*\n)*?    version: "(.+)"', lock, re.M)]
missing = [p for p in packages if not (CACHE / p).is_dir()]
if missing or len(packages) < 5: sys.exit(f'Packages not found: {missing or packages}')

top = f'sunlit-chess-{version}'
out = ROOT / 'dist' / f'{top}-source.tar.gz'
out.parent.mkdir(exist_ok=True)


def plain(entry):
    """No build leftovers, and no names of this computer's users."""
    if entry.name.rsplit('/', 1)[-1] in ('.cxx', 'build', '.dart_tool', '.gradle') and entry.isdir(): return None
    entry.uid = entry.gid = 0
    entry.uname = entry.gname = ''
    return entry


with tarfile.open(out, 'w:gz') as tar:
    for f in files: tar.add(ROOT / f, f'{top}/{f}', filter=plain)
    for p in packages: tar.add(CACHE / p, f'{top}/third_party/{p}', filter=plain)
print(f'{out}: {len(files)} files, {", ".join(packages)}, {out.stat().st_size / 1e6:.0f} MB')
