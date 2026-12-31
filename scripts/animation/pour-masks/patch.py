"""Mend the mattes by hand where cut.py cannot know better. Run after `cut.py --write`; needs only pillow.

    python scripts/animation/pour-masks/patch.py [id ...]

patches.json holds points in pixels of the matte (270 across):
open: bare paper shut in between leaves, a handle or a peel and the glass. From the point outwards all white paper is taken out.
fill: a hole in cream, fruit or china that is as white as the paper. It is closed again, as `garnish` or as `glass`.
Running it twice changes nothing.
"""
import json, os, sys
from PIL import Image, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.abspath(HERE + '/../../../Kit/Sources/Ink/Resources/Coast/')
N = 270

def flood(x, y, inside):
    """All the pixels like the one at (x, y) that hang together with it; the nearest one if it is just beside them."""
    near = sorted((dx * dx + dy * dy, (y + dy) * N + x + dx) for dx in range(-3, 4) for dy in range(-3, 4))
    start = next((i for _, i in near if inside(i)), None)
    if start is None: return set()
    seen, front = {start}, [start]
    for i in front:
        for j in (i - 1, i + 1, i - N, i + N):
            if 0 <= j < N * N and j not in seen and inside(j): seen.add(j); front.append(j)
    return seen

def mend(id, open_, fill):
    path = f'{ART}/pour/{id}.webp'; matte = Image.open(path).convert('RGB'); red, _, blue = matte.split()
    cover = ImageChops.lighter(red, blue).tobytes(); px = matte.load(); plate = f'{ART}/plates/{id}.webp'
    r, g, b = Image.open(plate if os.path.exists(plate) else f'{ART}/{id}.jpg').convert('RGB').resize((N, N), Image.LANCZOS).split()
    white = ImageChops.darker(ImageChops.darker(r, g), b).tobytes(); sizes = []
    for x, y in open_:
        paper = flood(x, y, lambda i: white[i] >= 248 and cover[i] >= 24); sizes.append(len(paper))
        for i in paper: px[i % N, i // N] = (0, px[i % N, i // N][1], 0)
    for x, y, kind in fill:
        hole = flood(x, y, lambda i: cover[i] < 128); assert len(hole) < 3000, f'{id}: {x},{y} is not shut in'; sizes.append(len(hole))
        for i in hole: px[i % N, i // N] = (255, px[i % N, i // N][1], 255 if kind == 'garnish' else 0)
    matte.save(path, lossless=True, quality=100, method=6)
    return sizes

if __name__ == '__main__':
    patches = json.load(open(HERE + '/patches.json'))
    for id in sys.argv[1:] or sorted({*patches['open'], *patches['fill']}):
        print(id, mend(id, patches['open'].get(id, []), patches['fill'].get(id, [])))
