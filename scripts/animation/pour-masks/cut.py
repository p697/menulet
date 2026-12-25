"""Cut every drink plate into what the pour needs: the object, the liquid and the garnish.

    python scripts/animation/pour-masks/cut.py <proof dir> [--write] [id ...]

Needs numpy, scipy and pillow. Proof sheets go to <proof dir>; --write also replaces the masks in the app
(Coast/pour/<id>.webp: R object, G liquid, B garnish) and Coast/pour.json. Every glass is traced from its own picture
by the evenest outline its fine line gives; those of painted-plates/first-edition.txt may carry garnishes their recipe leaves out.
shapes.json holds the hand corrections: top (the surface), rim (nothing stands above it but fruit), add (fruit and cream),
clear (glass), less (the page between two glasses), round (a handle), shape (a whole glass).
"""
import glob, json, os, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(HERE + '/../../..')
ART = ROOT + '/Kit/Sources/Ink/Resources/Coast/'
DRESSED = set(open(ROOT + '/scripts/animation/painted-plates/first-edition.txt').read().split())  # carry more than their recipe lists
FIX = json.load(open(HERE + '/shapes.json'))['fixes']
STEM = {'coupe', 'martini', 'wine', 'nickAndNora', 'flute', 'hurricane', 'margarita'}
N = 540
Y, X = np.mgrid[0:N, 0:N].astype(float)

def recipes():
    out = {}
    for f in sorted(glob.glob(ROOT + '/Kit/Sources/Catalog/Resources/recipes-*.json')):
        d = json.load(open(f))
        for r in d if isinstance(d, list) else d.get('recipes', d): out[r['id']] = r
    return out

def plate(id):
    p = ART + 'plates/' + id + '.webp'
    return p if os.path.exists(p) else ART + id + '.jpg'

def load(id): return np.asarray(Image.open(plate(id)).convert('RGB').resize((N, N), Image.LANCZOS)) / 255.

def disk(r):
    y, x = np.ogrid[-r:r+1, -r:r+1]
    return x*x + y*y <= r*r + .5

def big(m, least):
    lab, n = nd.label(m, np.ones((3, 3)))
    return (nd.sum(m, lab, np.arange(n + 1)) >= least)[lab] & m

def strokes(a):
    lum = a @ np.array([.3, .59, .11])
    return np.clip((nd.gaussian_filter(lum, 9) - nd.gaussian_filter(lum, .9)) * 6, 0, 1)

def filled(ink, close):
    """Everything the background cannot reach once small gaps in the strokes are closed."""
    shut = nd.binary_closing(np.pad(ink, 40), disk(close))[40:-40, 40:-40] if close else ink
    lab, _ = nd.label(~shut)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    return nd.binary_opening(~np.isin(lab, edge[edge > 0]), disk(2))

def spans(m):
    """Left and right end of the object on each row, or -1."""
    any_ = m.any(1); l = np.where(any_, m.argmax(1), -1); r = np.where(any_, N - 1 - m[:, ::-1].argmax(1), -1)
    return l, r

def axis(m, stemmed):
    l, r = spans(m); ys = np.nonzero(l >= 0)[0]; top, bottom = ys[0], ys[-1]; h = bottom - top
    a, b = (int(bottom - h*.45), int(bottom - h*.08)) if stemmed else (int(bottom - h*.34), int(bottom - h*.1))
    mid = (l + r)[a:b] / 2.; w = (r - l)[a:b]
    if stemmed: mid = mid[w <= np.percentile(w, 40)]
    return float(np.median(mid)), top, bottom

def body(m, cx, stemmed):
    """The glass without what leans out of it: on each row the nearer side, mirrored."""
    l, r = spans(m); half = np.where((l >= 0) & (l < cx) & (r > cx), np.minimum(cx - l, r - cx), 0.)
    return nd.median_filter(half, 9)

def outline(id, stemmed, garnished):
    """The glass of a repainted plate. Its pencil line is fine and breaks off, so several ways of closing it are tried
    and the largest shape that is still the same left and right wins: a leak or a hole never is."""
    im = np.asarray(Image.open(plate(id)).convert('RGB').resize((N * 2, N * 2), Image.LANCZOS)) / 255.
    lum = im @ np.array([.3, .59, .11]); line = np.clip((nd.gaussian_filter(lum, 14) - nd.gaussian_filter(lum, .8)) * 6, 0, 1)
    line = line.reshape(N, 2, N, 2).max((1, 3)); a = load(id); hsv = nd.gaussian_filter(a.max(2) - a.min(2), 1); best = (0, None)
    for ink in (.55, .40, .28, .19, .13):
        for colour in (.36,):
            mark = big((line > ink) | (hsv > colour), 60)
            for close in (3, 7, 13, 21):
                m = filled(mark, close); lab, n = nd.label(m)
                if not n: continue
                m = lab == 1 + np.argmax(nd.sum(m, lab, np.arange(1, n + 1)))
                if m.sum() < 9000: continue
                cx, top, bottom = axis(m, stemmed)
                if bottom < N * .72 or bottom > N * .97: continue
                half = body(m, cx, stemmed); l, r = spans(m); rows = np.arange(N); low = rows > top + (bottom - top) * (.35 if garnished else .02)
                on = (half > 0) & low
                if not on.any(): continue
                lean = np.abs((r - cx) - (cx - l))[on].mean() / half.max(); step = np.abs(np.diff(half))[rows[1:] > top + 12]
                rough = np.minimum(step, 12)[step > 3].sum() / half.max()
                score = half.sum() * max(.02, 1 - 5 * lean) * max(.02, 1 - .30 * rough)
                if bottom < N * .82: score *= .35
                if score > best[0]: best = (score, (m, cx, half))
    return best[1]

def drawn(s):
    """A glass from its measured outline: an elliptical rim, straight runs between the given widths, a foot."""
    cx, (ry0, rr) = s['cx'] * N / 100, s['rim']; ys, hs = zip(*s['sides'])
    half = np.interp(np.arange(N), np.array(ys) * N / 100, np.array(hs) * N / 100, left=0, right=0)
    m = np.abs(X - cx) <= half[:, None]
    fy, fw, fr = s['foot']
    for cy, w, r in ((ry0, hs[0], rr), (fy, fw, fr)): m |= ((X - cx) / (w * N / 100))**2 + ((Y - cy * N / 100) / (r * N / 100))**2 <= 1
    return dict(m=m, cx=cx, half=half, top=int(ry0 * N / 100), bottom=int((fy + fr) * N / 100), s=s)

def surface(a, cx, half, rim, floor, guess):
    """The row where the drink starts: the strongest change of colour below the rim."""
    band = np.abs(X - cx) < half[:, None] * .62
    rows = np.array([a[y][band[y]].mean(0) if band[y].any() else a[0, 0] for y in range(N)])
    rows = nd.gaussian_filter1d(rows, 1.5, axis=0); best, at = 0, None
    for y in range(int(rim + 6), int(rim + (floor - rim) * .5)):
        d = np.abs(rows[y+3:y+15].mean(0) - rows[max(rim, y-15):y-2].mean(0)).sum() * (1 - .5 * abs(y - guess) / (floor - rim))
        if d > best: best, at = d, y
    return at if at and best > .10 else guess

def lip(ink, cx, half, top):
    """The far side of a round rim: the arc whose fine line is drawn most of the way round."""
    r = half[int(top + N * .03)]; x = np.linspace(-.9, .9, 90); wide = nd.maximum_filter(ink, 3); best, at = 0, None
    for cy in range(int(top - N * .015), int(top + r * .32)):
        for ry in np.arange(.08, .27, .015) * r:
            arc = lambda s: wide[np.clip((cy + s * ry * np.sqrt(1 - x * x)).astype(int), 0, N - 1), np.clip((cx + x * r).astype(int), 0, N - 1)]
            far, near = (arc(-1) > .10).mean(), (arc(1) > .10).mean()
            if far * .65 + near * .35 > best: best, at = far * .65 + near * .35, (cy, ry, r)
    return at if best > .72 else None

def poured(a, cx, half, floor, low, room):
    """The row in the middle where the drink stops above a thick base, if the picture shows one."""
    mid = np.abs(np.arange(N) - cx) < half[int(floor)] * .3; rows = nd.gaussian_filter1d(a[:, mid].mean(1), 2, axis=0)
    step = np.array([(rows[y+3:y+9].mean(0) - rows[y-9:y-3].mean(0)).sum() for y in range(int(low - room * .24), int(low) + 1)])
    return int(low - room * .24) + int(step.argmax()) if step.max() > .30 else None

def cut(job):
    id, r = job; fix = FIX.get(id, {}); glass = r['glass']; stemmed = glass in STEM; a = load(id)
    hsv = a.max(2) - a.min(2); lum = a @ np.array([.3, .59, .11]); ink = strokes(a)
    known = 'shape' in fix; dressed = bool(r['garnish']) or id in DRESSED
    more = np.zeros((N, N), bool)
    for p in fix.get('add', []) + fix.get('shape', {}).get('add', []): more |= polygon(p)
    for x, y, w, h in fix.get('round', []): more |= ((X - x * N / 100) / (w * N / 100))**2 + ((Y - y * N / 100) / (h * N / 100))**2 <= 1
    if known:
        t = drawn(fix['shape'])
        s = t['s']; m = t['m'].copy(); cx, half, rim, bottom = t['cx'], t['half'], t['top'], t['bottom']
        floor, k, guess = int(s['floor'] * N / 100), s['k'], int(s['top'] * N / 100)
    else:
        m, cx, half = outline(id, stemmed, dressed); ys = np.nonzero(half > 0)[0]; top, bottom = ys[0], ys[-1]; span = bottom - top
        if not stemmed:  # straight sides, whatever leans over them
            ys = np.arange(int(top + span * .30), int(bottom - span * .12)); slope, start = np.polyfit(ys, half[ys], 1); run = slope * np.arange(N) + start
            # Herbs may stand above the rim: it is where both sides are first drawn.
            side = nd.maximum_filter(ink, 9); at = np.arange(N); left, right = (side[at, np.clip(cx + d * run, 0, N - 1).astype(int)] for d in (-1, 1))
            both = nd.uniform_filter1d(np.minimum(left, right), 24, origin=-12); from_ = next((y for y in range(top, int(top + span * .3)) if both[y] > .22), top) if dressed else top
            high = at < top + span * .35; half = np.where(high, np.where(at >= from_ + run[top] * .10, run, 0), half)
        elif half[int(bottom - span * .10):].max() < half.max() * .48:  # a foot too pale to close: read its faint line
            near = (np.abs(X - cx) < half.max() * 1.15) & (Y > bottom - span * .06) & (Y < N * .955); faint = big((ink > .12) & near, 40)
            l, right = spans(faint); on = l >= 0
            if on.any():
                wide_ = np.minimum(cx - l, right - cx)[on].max(); rows = np.nonzero(on)[0]; low = rows[-1]; tall = wide_ * .24
                foot = wide_ * np.sqrt(np.clip(1 - ((np.arange(N) - (low - tall)) / tall)**2, 0, 1)); half = np.maximum(half, foot); bottom = low
                gap = (np.arange(N) > bottom - span * .25) & (np.arange(N) < low - tall); half[gap] = np.maximum(half[gap], 5)
        if 'rim' in fix: half[:int(fix['rim'] * N / 100)] = 0
        half = np.where(half > 0, nd.gaussian_filter1d(nd.median_filter(half, 15), 2), 0); glass_ = np.abs(X - cx) <= half[:, None]
        lean = nd.binary_opening(m & ~nd.binary_dilation(glass_, disk(3)) & (Y < top + span * .55), disk(3)); lean = big(lean, 260 if r['garnish'] else 120) if dressed else lean & False
        lab, n = nd.label(lean); lean = np.isin(lab, [i for i in range(1, n + 1) if np.percentile(hsv[lab == i], 70) > .34 or id in DRESSED and lum[lab == i].mean() < .6])
        m = nd.binary_opening(glass_, disk(3)) | (nd.binary_dilation(lean, disk(4)) & m) | more
        upper = half[:int(N * .5)].max(); rim = int(np.nonzero(half > upper * .86)[0][0]); k = .2
        if stemmed: low = [y for y in range(int(rim + (bottom - rim) * .25), bottom) if half[y] < upper * .16]; floor = low[0] if low else int(rim + (bottom - rim) * .4) + int(half[int(rim + (bottom - rim) * .4):int(bottom - (bottom - rim) * .06)].argmin())  # a hurricane's stem is only a waist
        else: floor = int(bottom - (bottom - rim) * .09 - half[int(bottom - (bottom - rim) * .2)] * .16)
        guess = rim + (floor - rim) * (1.04 - r['look'].get('fill', .78))
    wide = half[:floor].max(); room = floor - rim
    y0 = guess if known else int(fix['top'] * N / 100) if 'top' in fix else int(surface(a, cx, half, rim, floor, guess))
    inner = np.maximum(half * .955 - 1, 0); gar = np.zeros((N, N), bool)
    glassy = (np.abs(X - cx) <= half[:, None] + 2) & (Y >= rim - k * wide)
    if not known and not stemmed:
        arc = lip(ink, cx, half, int(np.nonzero(half > 0)[0][0]))
        if arc:
            cy, ry, r = arc; oval = ((X - cx) / (r + 2))**2 + ((Y - cy) / (ry + 2))**2 <= 1
            m = (m & ~((Y < cy) & glassy & ~oval & ~lean)) | (oval & (Y < cy + 1)); glassy |= oval & (nd.gaussian_filter(hsv, 2) < .28)
        low = poured(a, cx, half, floor, floor + k * half[min(floor, N-1)], room)
        if low: floor = max(int(low - k * half[min(floor, N-1)]), y0 + 8)
    if known: glassy = t['m'].copy(); m |= more; gar |= more & ~glassy
    else: m |= more; gar |= m & ~glassy & (Y < floor) | more & (Y < y0)
    # what floats: strong colour above the surface, unlike the drink itself
    drink = np.median(a[y0 + int(room*.15):floor][:, int(cx - wide*.3):int(cx + wide*.3)].reshape(-1, 3), 0)
    e = k * half[y0] * np.sqrt(np.clip(1 - ((X - cx) / max(half[y0], 1))**2, 0, 1))
    if dressed:
        odd = big((nd.gaussian_filter(np.abs(a - drink).sum(2) * (hsv > .28), 1.5) > .34) & m & (Y < y0 + e * .75), 220)
        lab, n = nd.label(odd)
        for q, box in enumerate(nd.find_objects(lab)):
            if box[1].stop - box[1].start < half[y0] * 1.15: gar |= lab == q + 1
    w = max(half[min(floor, N-1)], 1); b = k * w * np.sqrt(np.clip(1 - ((X - cx) / w)**2, 0, 1))
    liq = (Y > y0 - e) & (Y < floor + (0 if stemmed else b)) & (np.abs(X - cx) < inner[:, None]) & m
    if fix.get('opaque'): liq[:] = False
    for p in fix.get('clear', []): m |= polygon(p); gar &= ~polygon(p)
    for p in fix.get('less', []): m &= ~polygon(p); liq &= m; gar &= m
    ys = np.linspace(y0, floor, 9); prof = [[round(y / N * 100, 1), round(float(inner[int(y)]) / N * 100, 1)] for y in ys]
    reach = np.nonzero(m.any(0))[0]
    geo = dict(left=round(reach[0] / N * 100, 1), right=round(reach[-1] / N * 100, 1), cx=round(cx / N * 100, 1), k=round(k, 3), foot=round(bottom / N * 100, 1), top=round(float(np.nonzero(m.any(1))[0][0]) / N * 100, 1), profile=prof)
    return id, np.dstack([m, liq, gar]).astype(float), geo, a

def polygon(p):
    im = Image.new('L', (N, N)); ImageDraw.Draw(im).polygon([(x * N / 100, y * N / 100) for x, y in p], fill=1)
    return np.asarray(im) > 0

def tile(job):
    id, r, write = job; id, m, geo, a = cut((id, r))
    if write:
        s = np.dstack([nd.gaussian_filter(m[..., i], 1.1) for i in range(3)])
        Image.fromarray((s * 255).astype('uint8')).resize((270, 270), Image.LANCZOS).save(f'{ART}pour/{id}.webp', quality=70, method=6)
    c = 116; b = a.copy(); o, l, g = m[..., 0] > 0, m[..., 1] > 0, m[..., 2] > 0
    b[~o] = b[~o] * .25 + np.array([.1, .3, .9]) * .75
    b[l] = b[l] * .55 + np.array([0, .8, .3]) * .45; b[g] = b[g] * .55 + np.array([1, 0, .8]) * .45
    return id, geo, np.asarray(Image.fromarray((b * 255).astype('uint8')).resize((c, c), Image.LANCZOS))

if __name__ == '__main__':
    args = [x for x in sys.argv[1:] if not x.startswith('--')]; out = args[0]; write = '--write' in sys.argv
    os.makedirs(out, exist_ok=True); os.makedirs(ART + 'pour', exist_ok=True) if write else None
    R = recipes(); ids = args[1:] or sorted(R, key=lambda i: (R[i]['glass'], i))
    with ProcessPoolExecutor(6) as ex: done = list(ex.map(tile, [(i, R[i], write) for i in ids], chunksize=6))
    if write:
        kept = json.load(open(ART + 'pour.json')) if args[1:] else {}
        json.dump(kept | {i: g for i, g, _ in done}, open(ART + 'pour.json', 'w'), separators=(',', ':'), sort_keys=True)
    W, c = 17, 116
    for part in range(0, len(done), 136):
        chunk = done[part:part+136]
        sheet = Image.new('RGB', (W*c, ((len(chunk)+W-1)//W)*(c+11)), 'white'); d = ImageDraw.Draw(sheet)
        for n, (id, _, t) in enumerate(chunk):
            x, y = n % W * c, n // W * (c+11); sheet.paste(Image.fromarray(t), (x, y)); d.text((x+1, y+c-1), id[:19], fill='black')
        sheet.save(f'{out}/proof{part//136}.jpg', quality=90)
