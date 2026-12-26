"""Assemble one local file. All videos, thumbnails and the cover are inline."""
from base64 import b64encode
import json
from pathlib import Path
import subprocess
import sys
from Movies import encoder

work, folder = map(Path, sys.argv[1:3])
page = Path(__file__).with_name('Review.html').read_text()


def inline(data, kind='image/png'):
    return f'data:{kind};base64,' + b64encode(data).decode('ascii')


def still(key, index, width):
    return inline(subprocess.check_output([
        encoder, '-v', 'error', '-i', work / key / f'frame-{index:05d}.png',
        '-filter:v', f'scale={width}:-1:flags=lanczos', '-frames:v', '1',
        '-f', 'image2pipe', '-vcodec', 'png', '-']))


def mirrored():
    return inline(subprocess.check_output([
        encoder, '-v', 'error', '-i', work / 'L/frame-00166.png', '-i', work / 'R/frame-00166.png',
        '-filter_complex', 'hstack,scale=240:120:flags=lanczos', '-frames:v', '1',
        '-f', 'image2pipe', '-vcodec', 'png', '-']))


thumbs = []
for key, suffix in [('day', ''), ('night', '-dark')]:
    thumbs.append([still(key, n, 144) for n in [76,162,344,449,576,707,805,968]])
    page = page.replace(f'poster{suffix}.png', still(key, 76, 896))
page = page.replace('__THUMBS__', json.dumps(thumbs)).replace('mirror.png', mirrored())
for suffix in ['', '-dark', '-mirror']:
    name = f'OneTwo{suffix}.mp4'
    page = page.replace(name, inline((folder / name).read_bytes(), 'video/mp4'))
(folder / 'OneTwo-C3.html').write_text(page)
