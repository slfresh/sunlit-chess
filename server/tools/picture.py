"""Makes src/picture.ts, the picture of the invite link: python tools/picture.py picture.png (1024 x 500, needs Pillow)."""
import base64, io, sys, textwrap
from pathlib import Path
from PIL import Image

picture = Image.open(sys.argv[1]).convert('RGB')
jpeg = io.BytesIO()
picture.save(jpeg, 'JPEG', quality=82, optimize=True, progressive=True)
lines = textwrap.wrap(base64.b64encode(jpeg.getvalue()).decode(), 118)
target = Path(__file__).resolve().parents[1] / 'src/picture.ts'
head = target.read_text('utf8').split('export const')[0]
target.write_text(
    f'{head}export const INVITE_PICTURE = {{ width: {picture.width}, height: {picture.height}, base64:\n'
    + ' +\n'.join(f'  "{line}"' for line in lines) + ',\n};\n', 'utf8', newline='\n')
print(target, f'{len(jpeg.getvalue()) // 1024} KB')
