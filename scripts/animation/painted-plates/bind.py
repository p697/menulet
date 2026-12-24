"""Bind painted pictures into the app: one paper white, one size, webp.

    python scripts/animation/painted-plates/bind.py <pictures dir> [id ...]

Needs numpy and pillow. A picture replaces the plate of the same id and its name joins painted.txt. Cut its
masks afterwards with ../pour-masks/cut.py.
"""
import glob, os, sys
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../../..')
ART = ROOT + '/Kit/Sources/Ink/Resources/Coast/'; LIST = os.path.dirname(os.path.abspath(__file__)) + '/painted.txt'
SIDE = 840

def paper(im):
    """The paper is multiplied onto the page, so it has to be white: its own shade, read along the edges, is divided out."""
    a = np.asarray(im.convert('RGB')).astype(float); edge = np.concatenate([a[:24].reshape(-1, 3), a[-24:].reshape(-1, 3), a[:, :24].reshape(-1, 3), a[:, -24:].reshape(-1, 3)])
    return Image.fromarray(np.clip(a / np.median(edge, 0) * 255.5, 0, 255).astype('uint8'))

if __name__ == '__main__':
    src = sys.argv[1]; ids = sys.argv[2:] or sorted(os.path.basename(p)[:-4] for p in glob.glob(src + '/*.png')); total = 0
    for i in ids:
        im = paper(Image.open(f'{src}/{i}.png')).resize((SIDE, SIDE), Image.LANCZOS); old = ART + i + '.jpg'
        if os.path.exists(old): im.save(old, quality=88, optimize=True); total += os.path.getsize(old)
        else: out = ART + 'plates/' + i + '.webp'; im.save(out, quality=80, method=6); total += os.path.getsize(out)
    names = sorted((set(open(LIST).read().split()) if os.path.exists(LIST) else set()) | set(ids)); open(LIST, 'w').write('\n'.join(names) + '\n')
    print(len(ids), 'plates,', total // 1024, 'KB')
