"""Cut every drink plate into what the pour needs: the object, the room inside the glass and the garnish.

    python scripts/animation/pour-masks/cut.py <proof dir> [--write] [id ...]

Needs numpy, scipy and pillow. Proof sheets go to <proof dir>; --write also replaces the masks in the app
(Coast/pour/<id>.webp: R object, G how far inside the wall, B garnish) and Coast/pour.json. Run patch.py afterwards.

A glass is the same left and right while a handle, a straw or a slice of lemon is not. So the axis is where the picture
mirrors best, and the outline is the line drawn on both sides of it. The wall is as thick as the paper left between that
line and the drink; the drink stops at the bow drawn above the base.
shapes.json holds the hand corrections, in hundredths of the side: top (the middle of the surface), rim (the middle of the
rim), floor (row and roundness of the bottom), wall (its thickness), end (where the bowl closes), shape (outline by hand),
add (fruit and cream), clear (glass, not fruit), curved (a tumbler that is not straight), flat (how much flatter than the rim the surface is seen), less (not part of the drawing), opaque (metal, wood and china).
pickleback is two glasses side by side, which this cannot cut: its mask and its outline in pour.json were made by hand.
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
STEM = {'coupe', 'martini', 'wine', 'nickAndNora', 'flute', 'hurricane', 'margarita', 'irishCoffee'}
ROUND = STEM | {'teacup', 'copperMug', 'tiki', 'shot'}  # the rest have straight sides
N, SIDE = 840, 270
REACH = .06  # the wall channel runs from this far outside the wall to this far inside, in sides
EASE = {'shot': 45, 'martini': 26, 'hurricane': 22, 'flute': 44, 'wine': 18, 'nickAndNora': 18, 'coupe': 16}  # over how many rows an outline is drawn in one stroke
WALL = {'highball': 5.5, 'collins': 5.5}  # where the drink is too pale to show it, in pixels
Y, X = np.mgrid[0:N, 0:N].astype(float)
QUARTER = np.linspace(0, 1, 40)[:-1]
BOW = np.linspace(-.86, .86, 61)

def recipes():
    out = {}
    for f in sorted(glob.glob(ROOT + '/Kit/Sources/Catalog/Resources/recipes-*.json')):
        d = json.load(open(f))
        for r in d if isinstance(d, list) else d.get('recipes', d): out[r['id']] = r
    return out

def load(id):
    p = ART + 'plates/' + id + '.webp'
    return np.asarray(Image.open(p if os.path.exists(p) else ART + id + '.jpg').convert('RGB').resize((N, N), Image.LANCZOS)) / 255.

def pick(plane, y, x): return nd.map_coordinates(plane, [y, x], order=1, mode='nearest')

def rowwise(plane, x):
    """The plane at one list of columns per row."""
    x = np.clip(x, 0, N - 1.01); i = x.astype(int); f = x - i; y = np.arange(len(x))[:, None]
    return plane[y, i] * (1 - f) + plane[y, i + 1] * f

def big(m, least):
    lab, n = nd.label(m, np.ones((3, 3)))
    return (nd.sum(m, lab, np.arange(n + 1)) >= least)[lab] & m

def polygon(p):
    im = Image.new('L', (N, N)); ImageDraw.Draw(im).polygon([(x * N / 100, y * N / 100) for x, y in p], fill=1)
    return np.asarray(im) > 0

def marks(a):
    """Drawn lines, and any sharp change of colour from left to right."""
    lum = a @ np.array([.3, .59, .11]); line = np.clip((nd.gaussian_filter(lum, 8) - nd.gaussian_filter(lum, .9)) * 7, 0, 1)
    s = nd.gaussian_filter(a, (1.2, 1.2, 0))
    return line, np.clip(np.abs(np.roll(s, -1, 1) - np.roll(s, 1, 1)).sum(2) * 4, 0, 1)

def axis(line, turn):
    e = nd.gaussian_filter1d(np.maximum(line, turn), 1.2, axis=1)[int(N * .30):int(N * .95)]; w = np.arange(4, int(N * .36))
    pad = np.zeros((N, N)); pad[:len(e)] = e; best = (0, 0)
    for cx in np.arange(N * .42, N * .58, .5):
        s = np.minimum(rowwise(pad, np.repeat((cx - w)[None], N, 0)), rowwise(pad, np.repeat((cx + w)[None], N, 0))).sum()
        if s > best[0]: best = (s, cx)
    return best[1]

def follow(score, reach, bend):
    """The best way down the rows, one column in each, moving at most `reach` at a step."""
    rows, wide = score.shape; best = score[0].copy(); back = np.zeros((rows, wide), int); at = np.arange(wide)
    steps = np.arange(-reach, reach + 1); cost = bend * np.abs(steps)
    for r in range(1, rows):
        pad = np.pad(best, reach, constant_values=-1e9); cand = np.stack([pad[reach + s:reach + s + wide] - c for s, c in zip(steps, cost)])
        k = cand.argmax(0); back[r] = np.clip(at + steps[k], 0, wide - 1); best = cand[k, at] + score[r]
    path = np.zeros(rows, int); path[-1] = best.argmax()
    for r in range(rows - 1, 0, -1): path[r-1] = back[r, path[r]]
    return path

def eased(y, v, w, reach, bends=1, rounds=4):
    """Local straight or bent runs through what was measured, letting go of what does not belong."""
    y = np.asarray(y, float); at = y[::4] if len(y) > 40 else y; keep = np.ones(len(v))
    for _ in range(rounds):
        found = []
        for q in at:
            x = (y - q) / reach; k = np.where(np.abs(x) < 1, (1 - np.abs(x)**3)**3, 0) * w * keep + 1e-9
            M = np.stack([x**d for d in range(bends + 1)], 1); found.append(np.linalg.solve((M * k[:, None]).T @ M + np.eye(bends + 1) * 1e-6, (M * k[:, None]).T @ v)[0])
        out = np.interp(y, at, found); off = np.abs(v - out); keep = np.clip(1 - (off / (5 * (np.median(off) + .35)))**2, 0, 1)**2
    return out

def straight(P, path, foot):
    """The side of a tumbler, from the rows no fruit reaches."""
    ys = np.arange(int(foot - N * .42), int(foot - N * .05)); w = P[ys, path[ys].astype(int)] + .02; keep = np.ones(len(ys)); M = np.stack([ys, np.ones(len(ys))], 1)
    for _ in range(8):
        k = (w * keep)[:, None]; b, a = np.linalg.solve((M * k).T @ M, (M * k).T @ path[ys]); r = np.abs(path[ys] - a - b * ys); keep = np.clip(1 - (r / (4 * np.median(r) + 1))**2, 0, 1)**2
    return a + b * np.arange(N)

def rings(P, path, rows, ks, least=20):
    """How well an ellipse round the glass is drawn, on its far and its near side."""
    for yc in rows:
        for rx in (path[yc], path[yc] + 3, path[yc] - 3) if path[yc] >= least else ():
            for k in ks:
                far, near = (pick(P, yc + way * k * rx * np.sqrt(1 - QUARTER**2), QUARTER * rx).mean() for way in (-1, 1)); yield far, near, yc, rx, k

def bow(p, yc, k, way):
    """The colours just above and below one half of an ellipse inside the glass, and how much of it is drawn."""
    c, w = p.mid(yc), p.room(yc); y = yc + way * k * w * np.sqrt(1 - BOW * BOW); x = c + BOW * w
    return (*(np.stack([pick(p.soft[..., q], y + d, x) for q in range(3)], 1) for d in (-5, 5)), pick(p.thick, y, x))

class Glass:
    """One glass, measured on its picture. Pixels of an N wide print."""
    def __init__(self, id, r):
        fix = self.fix = FIX.get(id, {}); a = self.a = load(id); glass = r['glass']; stem = self.stem = glass in STEM; self.shot = glass == 'shot'; curved = glass in ROUND or 'curved' in fix; line, turn = marks(a)
        px = lambda v: v * N / 100
        self.line = line; self.soft = nd.gaussian_filter(a, (1.6, 1.6, 0)); self.thick = nd.maximum_filter(line, 3)
        if 'shape' in fix: self.drawn(fix['shape'])
        else:
            cx = self.cx = px(fix['cx']) if 'cx' in fix else axis(line, turn)
            e = nd.maximum_filter1d(np.maximum(line, turn * .8), 3, axis=1); w = np.repeat(np.arange(int(N * .40))[None], N, 0); l, right = rowwise(e, cx - w), rowwise(e, cx + w)
            P = np.minimum(l, right) * .7 + np.sqrt(np.minimum(l, right) * np.maximum(l, right)) * .3
            beyond = np.pad(np.cumsum((P**2)[:, ::-1], 1)[:, ::-1], ((0, 0), (0, 6)))[:, 6:]; score = P - .10 * np.minimum(beyond, 8); score[:, :6] = -.2
            path = follow(score, 12, .035).astype(float); wide = nd.maximum_filter(P, 3); ks = np.arange(.08, .36, .014)
            def bottom():
                found = [(near * .65 + far * .35, yc, rx, k) for far, near, yc, rx, k in rings(wide, path, range(int(N * .74), int(N * .96), 2), ks, N * .1)]; top = max(found)[0]
                good = [q for q in found if q[0] > top * .88]; low = max(q[1] + q[2] * q[3] for q in good); return max(q for q in good if q[1] + q[2] * q[3] > low - 9)
            foot = bottom()
            if not curved: path = straight(P, path, foot[1]); foot = bottom()
            most = path[int(N * .2):int(foot[1] - N * .12)].max() if stem else np.median(path[int(foot[1] - N * .3):int(foot[1] - N * .05)])
            rows = range(int(px(fix['rim'])) - 2, int(px(fix['rim'])) + 3) if 'rim' in fix else range(int(N * .03), int(N * .46), 2)
            found = [(min(far, near) * .5 + far * .3 + near * .2, yc, rx, k) for far, near, yc, rx, k in rings(wide, path, rows, ks, most * .62)]; top = max(found)[0]
            good = [q for q in found if q[0] > top * .80]; high = min(q[1] for q in good); rim = max(q for q in good if q[1] < high + 8)
            self.rim, self.foot = rim[1:], foot[1:]; ys = self.ys = np.arange(int(rim[1]), int(foot[1]) + 1); h = path[ys]
            if curved: h = eased(ys, nd.median_filter(h, 9), P[ys, h.astype(int)] + .03, EASE.get(glass, 14), 2, 3)
            # each side on its own, close to the outline they share
            off = np.arange(-8, 8.5, .5); e = np.maximum(line, turn * .8); sides = []; slope = np.abs(np.gradient(h))
            for s in (-1, 1):
                E = np.stack([pick(e, ys.astype(float), cx + s * (h + o)) for o in off], 1); E = nd.uniform_filter1d(E, 9, axis=0) - .012 * np.abs(off); p = follow(E, 1, .06)
                sides.append(np.clip(eased(ys, off[p], E[np.arange(len(ys)), p].clip(.02) * (slope < 1.2) + 1e-3, 70, 1, 5), -6, 6))
            self.left, self.right = cx - h - sides[0], cx + h + sides[1]
        self.half, self.centre = (self.right - self.left) / 2, (self.right + self.left) / 2
        self.wall = px(fix['wall']) if 'wall' in fix else self.thickness(WALL.get(glass, 8.))
        self.floor = tuple(np.array(fix['floor']) * (N / 100, 1)) if 'floor' in fix else self.bottom()
        self.flat = fix.get('flat', 1.); self.walls(); self.top = px(fix['top']) if 'top' in fix else self.surface()
        if 'flat' not in fix: self.settle()

    def drawn(self, s):
        """An outline by hand: straight runs between the given widths, an elliptical rim and foot."""
        self.cx = s['cx'] * N / 100; at, hs = (np.array(v) * N / 100 for v in zip(*s['sides'])); fy, fw, fr = s['foot']
        self.ys = np.arange(int(at[0]), int(at[-1]) + 1); h = nd.gaussian_filter1d(np.interp(self.ys, at, hs), 6); self.left, self.right = self.cx - h, self.cx + h
        self.rim = (at[0], hs[0], s['rim'] / s['sides'][0][1]); self.foot = (fy * N / 100, fw * N / 100, fr / fw)

    def mid(self, y): return float(np.interp(y, self.ys, self.centre))
    def room(self, y): return max(float(np.interp(y, self.ys, self.half)) - self.wall, 1.)
    def round(self, y):
        """How round a level looks: the lower it lies, the more of it is seen."""
        t = np.clip((y - self.rim[0]) / (self.foot[0] - self.rim[0]), 0, 1); k = self.rim[2] + (self.foot[2] - self.rim[2]) * t; return k * (self.flat + (1 - self.flat) * np.clip((y - self.top) / (self.floor[0] - self.top), 0, 1)) if self.flat != 1 else k

    def bowl(self):
        """The row where a bowl closes over its stem."""
        if 'end' in self.fix: return int(self.fix['end'] * N / 100 - self.ys[0])
        h, n = self.half, len(self.ys); wide = int(h[:int(n * .62)].argmax()); neck = wide + int(h[wide:int(n * .80)].argmin()); shut = h[neck] + .13 * (h[wide] - h[neck])
        return next(j for j in range(wide, neck + 1) if h[j] <= shut)

    def thickness(self, usual):
        """From the outline to where the drink's own colour begins, on both sides, wherever the picture shows it."""
        ys, n, a = self.ys, len(self.ys), nd.gaussian_filter(self.a, (3, .6, 0)); J = np.arange(int(n * .12), self.bowl() if self.stem else int(n * .84)); T = np.arange(0, 34, .5)
        lean = 1 / np.sqrt(1 + np.gradient(self.half)**2)[J]; found, sure = [], []
        for s, edge in ((-1, self.left), (1, self.right)):
            x = edge[J][:, None] - s * T[None] / lean[:, None]; y = np.repeat(ys[J][:, None], len(T), 1).astype(float); ink = 1 - np.stack([pick(a[..., c], y, x) for c in range(3)], -1)
            own = nd.uniform_filter1d(ink[:, 50:].mean(1), 25, axis=0)[:, None]; share = (ink * own).sum(-1) / np.maximum((own**2).sum(-1), .02)
            gap = share[:, 6:34].argmin(1) + 6; pale = share[:, 6:34].min(1); half = (1 + np.clip(pale, 0, 1)) / 2
            t = np.array([next((T[k] for k in range(gap[r], len(T)) if share[r, k] >= half[r]), T[gap[r]]) for r in range(len(J))])
            found.append(np.where(pale > .72, 3., t)); sure.append(np.clip(np.sqrt((own**2).sum(-1))[:, 0] - .12, .002, 1) * np.where(pale > .72, .4, 1) * (lean > .45) * (t < 26) + 1e-4)
        t, w = np.concatenate(found), np.concatenate(sure); order = t.argsort(); run = w[order].cumsum(); t = float(t[order][np.searchsorted(run, run[-1] / 2)]); trust = np.clip((w.mean() - .12) / .25, 0, 1)
        return float(np.clip(t * trust + usual * (1 - trust), 3.5, 12.5))

    def bottom(self):
        """The bow where the drink ends over the base."""
        n = len(self.ys); low = self.foot[2]; best = (-9,)
        if self.stem: end = self.ys[self.bowl()]; rows, ks = np.arange(end - n * .13, end + 1.), np.arange(.04, .44, .03)
        else: rows, ks = np.arange(self.ys[-1] - n * .24, self.ys[-1] - n * .02), np.arange(max(.05, low * .4), low * 1.35 + .02, .012)
        for yc in rows:
            for k in ks:
                above, below, line = bow(self, yc, k, 1); s = np.clip((below - above).sum(1), -.2, .6).mean() + line.mean() * .55
                if s > best[0]: best = (s, yc, k)
        return best[1:]

    def walls(self):
        """How far inside the wall every pixel lies, in pixels, open to the top."""
        S = 2; ys, l, r = self.ys, self.left, self.right; up = np.arange(-int(N * .12), 0)  # the sides run on over the rim
        run = lambda v: np.concatenate([v[0] + (v[14] - v[0]) / 14 * up * .5, v]); ys = np.concatenate([ys[0] + up, ys]); l, r = run(l), run(r); turn = np.linspace(0, np.pi, 41)[1:-1]; mid, half, sag = (l[-1] + r[-1]) / 2, (r[-1] - l[-1]) / 2, self.foot[2] * self.foot[1]
        pts = [(x * S, y * S) for x, y in zip(l, ys)] + [((mid - half * np.cos(q)) * S, (ys[-1] + sag * np.sin(q)) * S) for q in turn] + [(x * S, y * S) for x, y in zip(r[::-1], ys[::-1])]
        im = Image.new('L', (N * S, N * S)); ImageDraw.Draw(im).polygon([(x + S / 2 - .5, y + S / 2 - .5) for x, y in pts], fill=1); body = np.asarray(im) > 0; body = np.pad(body[int(ys[0]) * S:], ((int(ys[0]) * S, 0), (0, 0))) if ys[0] > 0 else body
        deep = nd.distance_transform_edt(np.pad(body, ((1, 0), (0, 0)), mode='edge')[1:]) / S
        yc, k = self.floor; c, w = self.mid(yc), self.room(yc) + (3 if self.stem else 0); gy, gx = np.mgrid[0:N * S, 0:N * S] / S; u = np.clip((gx - c) / w, -1, 1)
        room = (deep >= self.wall) & (gy <= yc + k * w * np.sqrt(1 - u * u)); lab, _ = nd.label(room); room = lab == lab[int((yc - 4) * S), int(c * S)]; top = int(max(ys[0], 0) * S + self.wall * S) + 4; room[:top] = room[top]
        soft = 5 if self.stem else 20 if self.shot else 3; ball = np.hypot(*np.mgrid[-soft * S:soft * S + 1, -soft * S:soft * S + 1]) <= soft * S  # no corner is sharper than a brush
        pad = np.pad(room, ((soft * S * 2, 0), (0, 0)), mode='edge'); inside = nd.distance_transform_edt(pad) > soft * S; room = (nd.distance_transform_edt(~inside) <= soft * S)[soft * S * 2:]
        tall = np.pad(room, ((N // 4, 0), (0, 0)), mode='edge')
        d = (nd.distance_transform_edt(tall) - nd.distance_transform_edt(~tall))[N // 4:] / S; self.deep = d.reshape(N, S, N, S).mean((1, 3))

    def surface(self):
        """The middle row of the surface: the highest bow, clear of the rim, that is drawn on either side and paler over it than under it."""
        ry, fl = self.rim[0], self.floor[0]; lip = ry + self.rim[2] * self.rim[1] + 7; rows = np.arange(ry + 4, ry + (fl - ry) * .7); s = np.full(len(rows), -9.)
        for j, yc in enumerate(rows):
            k = self.round(yc)
            if yc + k * self.room(yc) < lip: continue
            above, below, near = bow(self, yc, k, 1); over, under, far = bow(self, yc, k, -1)
            s[j] = np.median(np.clip(np.abs(above - below).sum(1), 0, .8)) * .7 + np.median(np.clip((over - under).sum(1), -.2, .8)) * .9 + near.mean() * .5 + far.mean() * .35
        return rows[np.nonzero((s == nd.maximum_filter1d(s, 13)) & (s > s.max() * .80))[0][0]]

    def settle(self):
        """How round this one surface was painted, where both of its edges can be seen."""
        usual = self.round(self.top); best = (-9, self.top, 1.); lip = min(self.rim[0] + self.rim[2] * self.rim[1] + 7, self.top + usual * self.room(self.top))
        for yc in np.arange(self.top - 16, self.top + 16.5):
            for part in np.arange(.45, 1.2, .05):
                k = usual * part
                if yc + k * self.room(yc) < lip: continue
                above, below, near = bow(self, yc, k, 1); over, under, far = bow(self, yc, k, -1)
                s = np.median(np.clip(np.abs(above - below).sum(1), 0, .6)) + np.median(np.clip((over - under).sum(1), -.2, .6)) + near.mean() * .4 + far.mean() * .4 - .3 * abs(part - 1) - .008 * abs(yc - self.top)
                if s > best[0]: best = (s, yc, part)
        _, self.top, self.flat = best

    def oval(self, y, w, k, grow=0): return ((X - self.mid(y)) / (w + grow))**2 + ((Y - y) / (k * w + grow))**2 <= 1

def solid(held, g):
    """Leaves out the washes round the glass and the shadow at its foot: neither has an outline."""
    lab, n = nd.label(held, np.ones((3, 3))); keep = [False]; hsv = g.a.max(2) - g.a.min(2)
    for q, box in enumerate(nd.find_objects(lab)):
        at = lab[box] == q + 1; low = box[0].start; tone = np.median(hsv[box][at])
        if low > g.rim[0] + N * .04 and at.sum() < 6000 and tone < .5 or low > g.foot[0] - N * (.06 if tone > .1 else .2): keep.append(False)
        else: keep.append((g.line[box][at] > .20).mean() > .16 or tone > .55)
    return np.array(keep)[lab]

def cut(job):
    id, r = job; g = Glass(id, r); fix, a = g.fix, g.a; hsv = a.max(2) - a.min(2); dressed = bool(r['garnish']) or id in DRESSED
    body = np.zeros((N, N), bool)
    for y, l, right in zip(g.ys, g.left, g.right): body[y] = (X[y] >= l - 1) & (X[y] <= right + 1)
    body |= g.oval(*g.rim, 2) | g.oval(*g.foot, 2); body[Y < g.rim[0]] &= g.oval(*g.rim, 2)[Y < g.rim[0]]
    # whatever is drawn on from the glass: a handle, fruit, a straw
    ink = big((g.line > .20) | (hsv > .34), 30) & (Y < g.foot[0]); drawn = nd.binary_closing(ink, iterations=2) | nd.binary_closing(np.pad(ink & ~nd.binary_dilation(body, iterations=2), 20), np.hypot(*np.mgrid[-13:14, -13:14]) <= 13)[20:-20, 20:-20]; lab, n = nd.label(drawn | nd.binary_dilation(body, iterations=2), np.ones((3, 3)))
    held = (lab == lab[int(g.floor[0]), int(g.cx)]) & drawn; holes, n = nd.label(nd.binary_fill_holes(held | body) & ~(held | body)); size = nd.sum(np.ones_like(holes), holes, np.arange(n + 1)); size[0] = 1e9
    held |= (size < 4200)[holes]; held = nd.binary_dilation(solid(nd.binary_opening(held & ~body, iterations=2), g), iterations=3) & ~body
    more = np.zeros((N, N), bool)
    for p in fix.get('add', []): more |= polygon(p)
    m = body | held | more; y0, w0, k0 = g.top, g.room(g.top), g.round(g.top); back = y0 - k0 * w0 * np.sqrt(np.clip(1 - ((X - g.mid(y0)) / w0)**2, 0, 1)); liq = (g.deep > 0) & (Y > back)
    gar = (held & (Y < g.floor[0])) | more & (Y < y0)
    # what floats: strong colour above the surface, unlike the drink itself
    if dressed:
        drink = np.median(a[int(y0 + (g.floor[0] - y0) * .15):int(g.floor[0]), int(g.cx - w0 * .6):int(g.cx + w0 * .6)].reshape(-1, 3), 0)
        odd = big((nd.gaussian_filter(np.abs(a - drink).sum(2) * (hsv > .28), 2.3) > .34) & m & (Y < 2 * y0 - back - k0 * w0 * .25), 530); lab, n = nd.label(odd)
        for q, box in enumerate(nd.find_objects(lab)):
            if box[1].stop - box[1].start < w0 * 1.15: gar |= lab == q + 1
    for p in fix.get('clear', []): gar &= ~polygon(p)
    for p in fix.get('less', []): m &= ~polygon(p); gar &= m
    if fix.get('opaque'): g.deep[:] = -N; liq[:] = False
    pc = lambda v, d=1: round(float(v) / N * 100, d); rows = np.linspace(g.top, g.floor[0], 13)
    def span(y):  # the room the wall really leaves there, the round of the bowl included
        x = np.nonzero(g.deep[int(round(y))] > 0)[0]; return ((x[-1] - x[0] + 1) / 2, (x[-1] + x[0]) / 2) if len(x) > 4 else (g.room(y), g.mid(y))
    prof = [[pc(y, 2), pc(span(y)[0], 2), pc(span(y)[1], 2), round(float(g.round(y) if g.stem else k0 + (g.floor[1] - k0) * (y - g.top) / (g.floor[0] - g.top)), 3)] for y in rows]
    reach, tall = np.nonzero(m.any(0))[0], np.nonzero(m.any(1))[0]
    geo = dict(left=pc(reach[0]), right=pc(reach[-1]), cx=pc(g.cx, 2), foot=pc(g.foot[0] + g.foot[1] * g.foot[2]), top=pc(tall[0]), profile=prof)
    return id, m, g, gar, liq, geo

def tile(job):
    id, r, write = job; _, m, g, gar, liq, geo = cut((id, r))
    if write:
        soft = lambda v: nd.gaussian_filter(v.astype(float), 1.7); s = np.dstack([soft(m), np.clip(.5 + g.deep / N / REACH / 2, 0, 1), soft(gar)])
        s = np.dstack([np.asarray(Image.fromarray(s[..., i].astype('float32')).resize((SIDE, SIDE), Image.BOX)) for i in range(3)])
        Image.fromarray((s * 255 + .5).astype('uint8')).save(f'{ART}pour/{id}.webp', lossless=True, quality=100, method=6)
    im = Image.fromarray((np.where(gar[..., None], g.a * .6 + np.array([1, 0, .8]) * .4, g.a) * 255).astype('uint8')).resize((N * 2, N * 2), Image.BICUBIC); d = ImageDraw.Draw(im)
    big_ = lambda v: np.asarray(Image.fromarray(v.astype('float32')).resize((N * 2, N * 2), Image.BICUBIC)); b = np.array(im); deep = big_(g.deep); inside = big_(liq * 1.) > .5
    b[(np.abs(deep) < .8)] = [0, 190, 60]; ring = inside ^ nd.binary_erosion(inside, iterations=3); b[ring] = [0, 60, 255]; o = big_(m * 1.) > .5; b[o ^ nd.binary_erosion(o, iterations=2)] = [255, 120, 0]
    return id, geo, np.asarray(Image.fromarray(b).resize((420, 420), Image.LANCZOS))

if __name__ == '__main__':
    args = [x for x in sys.argv[1:] if not x.startswith('--')]; out = args[0]; write = '--write' in sys.argv
    os.makedirs(out, exist_ok=True); os.makedirs(ART + 'pour', exist_ok=True) if write else None
    R = recipes(); ids = args[1:] or sorted(R, key=lambda i: (R[i]['glass'], i))
    with ProcessPoolExecutor(8) as ex: done = list(ex.map(tile, [(i, R[i], write) for i in ids], chunksize=4))
    if write:
        kept = json.load(open(ART + 'pour.json')) if args[1:] else {}
        json.dump(kept | {i: g for i, g, _ in done}, open(ART + 'pour.json', 'w'), separators=(',', ':'), sort_keys=True)
    W, c = 5, 420
    for part in range(0, len(done), 20):
        chunk = done[part:part+20]; sheet = Image.new('RGB', (W*c, ((len(chunk)+W-1)//W)*(c+16)), 'white'); d = ImageDraw.Draw(sheet)
        for n, (id, _, t) in enumerate(chunk): x, y = n % W * c, n // W * (c+16); sheet.paste(Image.fromarray(t), (x, y)); d.text((x+4, y+c), id, fill='black', font_size=14)
        sheet.save(f'{out}/proof{part//20:02d}.jpg', quality=88)
