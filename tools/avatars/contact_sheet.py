"""Draws all avatars at 200, 96 and 40 px, and 40 px in grey, with headless Chrome.
Run: python contact_sheet.py <chrome.exe> <new work folder>"""
import subprocess
import sys
from pathlib import Path

from make_avatars import ART, OUT

chrome, work = sys.argv[1], Path(sys.argv[2]).resolve()
work.mkdir(parents=True, exist_ok=True)


def shot(name, body, width, height):
    page = work / f'{name}.html'
    page.write_text(f'<body style="margin:0;font:12px sans-serif">{body}</body>', encoding='utf-8')
    subprocess.run([chrome, '--headless=new', '--disable-gpu', '--hide-scrollbars', f'--user-data-dir={work / "profile"}',
                    f'--window-size={width},{height}', f'--screenshot={work / name}.png', page.as_uri()],
                   check=True, capture_output=True, timeout=90)


def pics(size, style='', labels=False):
    cell = 'display:inline-block;margin:6px;text-align:center;vertical-align:top'
    return ''.join(f'<span style="{cell}"><img width={size} height={size} style="display:block;{style}" '
                   f'src="{(OUT / n).as_uri()}.svg">{n if labels else ""}</span>' for n in ART)


grounds = ['#5a3b28', '#ead9b8', '#f4f4f2', '#77797c']
shot('big', f'<div style="background:#ead9b8">{pics(200, labels=True)}</div>', 1700, 460)
shot('small', ''.join(f'<div style="background:{g};width:900px">{pics(40)}</div>' for g in grounds)
     + f'<div style="background:#ead9b8;width:900px">{pics(40, "filter:grayscale(1)")}</div>'
     + f'<div style="background:#ead9b8;width:900px">{pics(96)}</div>', 900, 510)
