"""Read off every drink plate where its ice lies, how its liquid is coloured from top to bottom, and which fruit goes on last.

    python scripts/animation/pour-rest/place.py <proof dir> [--write] [--keep-ice] [id ...]

Needs numpy, scipy, pillow and opencv. Writes Coast/rest.json. The pour drops whole cubes of ice and lets them float; at the
end each one drifts to the place found here, so that the picture can come up around it. The glass is measured by
pour-masks/cut.py. rest.json, per drink, in sides of the print:
  rim      middle x, middle y, half width, half height of the rim
  rows     the liquid's own colour in 16 steps from the surface to the bottom, ice and fruit left out; lid: its surface
  ice      x, y, half edge, then the turn as a quaternion, one per cube; a sphere has no turn
  fruit    boxes (left, top, right, bottom) of what is laid on last, in the order it goes on
fixes.json holds what the search gets wrong: the rim, ice or fruit by hand, and where the ribs of a glass begin, which are
not ice. A rim under mint, crushed ice or a slice of fruit is the one it most often puts in the wrong place, and the empty
glass is then drawn with its mouth off its walls; PourTests looks for that in every glass. --keep-ice leaves the ice as it was, which is the slow part.
"""
import json, os, sys
from concurrent.futures import ProcessPoolExecutor
import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE + '/../pour-masks')
import cut as masks
N, ART, W = 840, masks.ART, np.array([.3, .59, .11])
FIX = json.load(open(HERE + '/fixes.json')) if os.path.exists(HERE + '/fixes.json') else {}
KEPT = json.load(open(ART + 'rest.json')) if '--keep-ice' in sys.argv or os.environ.get('KEEP_ICE') else None
CORNER = np.array([[a, b, c] for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)], float)
EDGE = np.array([(i, j) for i in range(8) for j in range(i + 1, 8) if (CORNER[i] != CORNER[j]).sum() == 1])
SIZE = {'cubes': (.034, .085), 'bigCube': (.085, .135)}
Y, X = np.mgrid[0:N, 0:N].astype(float)

def turns(q):
    w, x, y, z = (q / np.linalg.norm(q, axis=1, keepdims=True)).T
    return np.stack([1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w), 2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w), 2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)], 1).reshape(-1, 3, 3)

def seen(q, tilt):
    """Per pose the eight corners as drawn (unit half edge) and the weight of each of its twelve edges: outline 1, near corner .55, hidden 0."""
    c = np.sqrt(1 - tilt * tilt); p = np.einsum('nij,kj->nki', turns(q), CORNER * .93); flat = np.stack([p[..., 0], p[..., 1] * c + p[..., 2] * tilt], -1); R = turns(q)
    toward = np.stack([R[:, 2] * c - R[:, 1] * tilt], 1)[:, 0]                     # the depth of each face normal
    w = np.zeros((len(q), 12))
    for e, (i, j) in enumerate(EDGE):
        k = np.nonzero(CORNER[i] == CORNER[j])[0]; a, b = (toward[:, m] * CORNER[i][m] > 0 for m in k); w[:, e] = np.where(a ^ b, 1., np.where(a & b, .55, 0.))
    return flat, w

def score(P, flat, w, x, y, h, light):
    """How well the lines of the picture run along the edges, and how much paler it is inside than around."""
    t = np.linspace(.08, .92, 9); a, b = flat[:, EDGE[:, 0]], flat[:, EDGE[:, 1]]; pts = a[:, :, None] * (1 - t)[None, None, :, None] + b[:, :, None] * t[None, None, :, None]
    u = (pts[..., 0] * h[:, None, None] + x[:, None, None]) * N; v = (pts[..., 1] * h[:, None, None] + y[:, None, None]) * N
    take = lambda m, u, v: m[np.clip(v, 0, N - 1).astype(int), np.clip(u, 0, N - 1).astype(int)]
    e = take(P, u, v); line = (np.minimum(e, 1).mean(2) * w).sum(1) / w.sum(1); low = np.where(w > .9, e.mean(2), 9).min(1)
    g = np.linspace(-.6, .6, 5); gu, gv = np.meshgrid(g, g); ins = take(light, (x[:, None] + gu.ravel()[None] * h[:, None]) * N, (y[:, None] + gv.ravel()[None] * h[:, None]) * N).mean(1)
    mid = pts.mean(2); out = np.where(w > .9, 1, 0); ou = (mid[..., 0] * 1.28 * h[:, None] + x[:, None]) * N; ov = (mid[..., 1] * 1.28 * h[:, None] + y[:, None]) * N
    around = (take(light, ou, ov) * out).sum(1) / out.sum(1)
    return line + .25 * np.minimum(low, .5) + .9 * np.clip(ins - around, -.2, .35) + .25 * np.clip(ins, -.2, .5)

def outline(flat, x, y, h):
    m = np.zeros((N // 4, N // 4), np.uint8); p = (flat * h + [x, y]) * N / 4; cv2.fillConvexPoly(m, cv2.convexHull(np.round(p * 16).astype(np.int32)), 1, shift=4); return m > 0

def cubes(a, g, gar, tone, kind, rng, tilt, ribs):
    lum = a @ W; soft = nd.gaussian_filter(lum, 1.0); line = np.clip((nd.gaussian_filter(lum, 7) - soft) * 5, 0, 1); ridge = np.clip((soft - nd.gaussian_filter(lum, 7)) * 5, 0, 1)
    grad = np.hypot(nd.sobel(soft, 0), nd.sobel(soft, 1)); grad = np.clip(grad / np.percentile(grad[g.deep > 8], 92), 0, 1); P = np.maximum(np.maximum(line, ridge), grad * .8)
    k0, w0 = g.round(g.top), g.room(g.top); bow = k0 * w0 * np.sqrt(np.clip(1 - ((X - g.mid(g.top)) / w0)**2, 0, 1)); ry, rw, rk = g.rim; lip = rk * rw * np.sqrt(np.clip(1 - ((X - g.mid(ry)) / rw)**2, 0, 1))
    blind = np.minimum.reduce([np.abs(Y - g.top - bow), np.abs(Y - g.top + bow), np.abs(Y - ry - lip), np.abs(Y - ry + lip)]) < 9  # lines of the glass and of the surface, which are nobody's edge
    P[blind | (g.deep < 9) | nd.binary_dilation(gar, iterations=4)] *= .1; P[Y < g.top - bow - .05 * N] = 0
    light = nd.gaussian_filter(np.clip((lum - tone) / np.maximum(1 - tone, .15), -.5, 1), 3); light[(g.deep < 5) | gar] = 0
    lo, hi = SIZE[kind]; w = g.room(g.top + (g.floor[0] - g.top) * .3) / N
    if kind == 'cubes': lo, hi = max(lo, w * .27), min(hi, w * .46)
    else: lo, hi = w * .42, w * .66
    lo, hi = min(lo, hi * .8), hi; fl = min(g.floor[0] / N, ribs); found = []; taken = np.zeros((N // 4, N // 4)); most = 1 if kind == 'bigCube' else 5 if fl - g.top / N > .34 else 3
    while len(found) < most:
        n = 60000; q = rng.standard_normal((400, 4)); flat, wt = seen(q, tilt); r = rng.integers(0, 400, n); h = rng.uniform(lo, hi, n) if not found else np.full(n, np.mean([f[2] for f in found])) * rng.uniform(.93, 1.07, n)
        y = rng.uniform(g.top / N - h * .15, np.maximum(fl - h * 1.1, g.top / N + h * .1)); half = np.interp(y * N, g.ys, g.half) / N - g.wall / N; x = np.interp(y * N, g.ys, g.centre) / N + rng.uniform(-1, 1, n) * np.maximum(half - h * 1.05, .002)
        free = taken[np.clip(y * N / 4, 0, N // 4 - 1).astype(int), np.clip(x * N / 4, 0, N // 4 - 1).astype(int)]
        s = np.concatenate([score(P, flat[r[i:i+6000]], wt[r[i:i+6000]], x[i:i+6000], y[i:i+6000], h[i:i+6000], light) for i in range(0, n, 6000)]) - free * .6; top = np.argsort(-s)[:48]
        Q, x, y, h, s = q[r[top]], x[top], y[top], h[top], s[top]; h0 = h.copy()
        for step in range(130):
            z = .22 * (1 - step / 130) + .015; Q1 = Q / np.linalg.norm(Q, axis=1, keepdims=True) + rng.standard_normal(Q.shape) * z; x1, y1 = x + rng.standard_normal(len(x)) * z * .05, y + rng.standard_normal(len(y)) * z * .05; h1 = np.clip(h + rng.standard_normal(len(h)) * z * .02, lo if not found else h0 * .97, hi if not found else h0 * 1.03)
            y1 = np.maximum(y1, g.top / N - h1 * .25); f1, w1 = seen(Q1, tilt); free = taken[np.clip(y1 * N / 4, 0, N // 4 - 1).astype(int), np.clip(x1 * N / 4, 0, N // 4 - 1).astype(int)]; s1 = score(P, f1, w1, x1, y1, h1, light) - free * .6; k = s1 > s
            Q[k], x[k], y[k], h[k], s[k] = Q1[k], x1[k], y1[k], h1[k], s1[k]
        for b in np.argsort(-s):
            m = outline(seen(Q[b:b+1], tilt)[0][0], x[b], y[b], h[b])
            if (taken[m] > 0).mean() < .30: break
        else: break
        if len(found) >= (1 if kind == 'bigCube' else 2) and s[b] < .62 * found[0][4] + .06: break
        found.append((x[b], y[b], h[b], Q[b] / np.linalg.norm(Q[b]), s[b])); taken[m] = 1
    found.sort(key=lambda f: f[1])  # one that hangs far below the rest is no ice but a stain
    if len(found) > 2 and found[-1][1] - found[-2][1] > 3.2 * found[-1][2]: found.pop()
    return found

def ball(a, g, rng):
    lum = nd.gaussian_filter(a @ W, 1.5); e = np.hypot(nd.sobel(lum, 0), nd.sobel(lum, 1)); t = np.linspace(0, 2 * np.pi, 60)[:-1]; best = (0,)
    for r in np.arange(g.room(g.top) * .42, g.room(g.top) * .8, 2.):
        for cy in np.arange(g.top - r * .4, g.floor[0] - r * .8, 3.):
            for cx in np.arange(g.cx - 40, g.cx + 41, 4.):
                s = nd.map_coordinates(e, [cy + r * np.sin(t), cx + r * np.cos(t)], order=1).mean()
                if s > best[0]: best = (s, cx, cy, r)
    return [(best[1] / N, best[2] / N, best[3] / N, None, best[0])]

def tidy(boxes, rim):
    """Leaves out slivers of the rim and tips of ice that pass for fruit, and joins what belongs to one piece."""
    big = lambda b: (b[2] - b[0]) * (b[3] - b[1]) / N**2
    joined = True
    while joined:
        joined = False
        for i in range(len(boxes)):
            for j in range(len(boxes)):
                b, c = boxes[i], boxes[j]
                if i != j and big(b) < .012 and max(b[0], c[0]) - min(b[2], c[2]) < .016 * N and max(b[1], c[1]) - min(b[3], c[3]) < .016 * N:
                    boxes[j] = [min(b[0], c[0]), min(b[1], c[1]), max(b[2], c[2]), max(b[3], c[3])]; del boxes[i]; joined = True; break
            if joined: break
    out = []
    for b in boxes:
        x0, y0, x1, y1 = (v / N for v in b); w, h = x1 - x0, y1 - y0; near = abs((y0 + y1) / 2 - rim[1]) < rim[3] + .03
        if w < .045 or h < .055 and w > 1.6 * h and near or y0 > rim[1] - rim[3] and max(w, h) < .13: continue
        out.append(b)
    return out

def place(job):
    try: return measure(job)
    except Exception as e: print('FAILED', job[0], repr(e), flush=True); return None

def measure(job):
    id, r = job; rng = np.random.default_rng(sum(map(ord, id))); _, m, g, gar, liq, geo = masks.cut((id, r)); a, fix = g.a, FIX.get(id, {}); lum = a @ W; sat = a.max(2) - a.min(2)
    ry, rw, rk = g.rim; rim = fix.get('rim', [g.mid(ry) / N, ry / N, rw / N, rk * rw / N]); rk = rim[3] / rim[2]; tilt = float(np.clip(rk, .06, .30)); opaque = bool(g.fix.get('opaque')); hidden = nd.binary_dilation(gar, iterations=6)
    # the liquid's own colour, row by row: the darker half of what is there, for ice only ever makes it paler
    k0, w0 = g.round(g.top), g.room(g.top); bow = k0 * w0 * np.sqrt(np.clip(1 - ((X - g.mid(g.top)) / w0)**2, 0, 1)); body = (g.deep > 9) & (Y > g.top + bow + 4) & ~hidden; tone = np.tile(lum.mean(), (N, N)); rows, wt = np.zeros((N, 3)), np.zeros(N)
    for y in range(int(g.top), int(g.floor[0] + g.floor[1] * g.floor[1]) if opaque else int(min(N - 1, g.floor[0] + 8))):
        q = np.nonzero(body[y])[0]
        if len(q) > 16: c = a[y, q]; l = lum[y, q]; k = (l >= np.percentile(l, 18)) & (l <= np.percentile(l, 62)); rows[y] = c[k].mean(0); wt[y] = min(1, len(q) / 60)
    if wt.sum() > 5:
        sm = nd.gaussian_filter1d(rows * wt[:, None], 9, axis=0) / np.maximum(nd.gaussian_filter1d(wt, 9), 1e-5)[:, None]; ok = np.nonzero(nd.gaussian_filter1d(wt, 9) > .05)[0]; sm[:ok[0]] = sm[ok[0]]; sm[ok[-1]:] = sm[ok[-1]]
    else: c = [int(r['look']['colors'][0][i:i+2], 16) / 255 for i in (1, 3, 5)]; sm = np.tile(c, (N, 1))
    tone = np.repeat((sm @ W)[:, None], N, 1); at = np.linspace(g.top, g.floor[0], 16); hexed = lambda c: '%02X%02X%02X' % tuple(int(round(np.clip(v, 0, 1) * 255)) for v in c)
    lid = (g.deep > 9) & (Y < g.top + bow - 3) & (Y > g.top - bow + 3) & ~hidden; over = np.median(a[lid], 0) if lid.sum() > 200 and not opaque else np.sqrt(sm[int(g.top)])
    crust = bool({'saltRim', 'sugarRim'} & set(r['garnish'])); far = np.hypot((X - rim[0] * N) / (rim[2] * N), (Y - rim[1] * N) / max(rim[3] * N, 1))
    if crust: gar = gar & ~((np.abs(far - 1) * rim[3] * N < .022 * N) & (np.abs(X - rim[0] * N) < rim[2] * N * 1.06))  # it was there before the drink
    out = dict(rim=[round(float(v), 4) for v in rim], rows=''.join(hexed(sm[int(y)]) for y in at), lid=hexed(over)); kind = r['ice']; ice = []
    if KEPT is not None and 'ribs' not in fix: ice = [(q[0], q[1], q[2], np.array(q[3:]) if len(q) > 3 else None, 0) for q in KEPT.get(id, {}).get('ice', [])]
    elif 'ice' in fix: ice = [(q[0], q[1], q[2], np.array(q[3:]) if len(q) > 3 else None, 1) for q in fix['ice']]
    elif kind in SIZE and not opaque: ice = cubes(a, g, gar, tone, kind, rng, tilt, fix.get('ribs', 1))
    elif kind == 'sphere': ice = ball(a, g, rng)
    if opaque: out['opaque'] = 1
    if crust: out['crust'] = 1
    if ice: out['ice'] = [[round(float(v), 4) for v in (q[0], q[1], q[2], *(q[3] if q[3] is not None else ()))] for q in ice]
    # what is laid on last; a handle is part of the glass, however it was cut
    gar = nd.binary_opening(gar & ~((g.deep > 4) & (sat < .42) & (Y > g.top - bow - 6) & (Y < g.top + bow + 6)), iterations=2) if not opaque else gar & (Y < ry + rk * rw * .9) & (nd.gaussian_filter(sat, 2) > .22)
    lip = rim[3] * N * np.sqrt(np.clip(1 - ((X - rim[0] * N) / (rim[2] * N))**2, 0, 1)); ry = rim[1] * N
    lab, n = nd.label(nd.binary_dilation(gar, iterations=2)); boxes, kept = [], []
    for q, box in enumerate(nd.find_objects(lab)):
        z = (lab[box] == q + 1) & gar[box]
        if z.sum() < 420: continue
        own = np.median(a[box][z], 0); row = int(np.clip((box[0].start + box[0].stop) / 2, g.top, N - 1)); close = min(np.abs(own - sm[row]).sum(), np.abs(own - np.sqrt(sm[row])).sum())
        proud = (Y[box][z] < ry - lip[box][z] - 3).mean()  # how much of it stands out of the glass
        if not opaque and proud < .25 and close < .30 and (g.deep[box][z] > 0).mean() > .6: continue  # the drink itself, up the wall
        x0, x1, y0, y1 = box[1].start, box[1].stop, box[0].start, box[0].stop; tint = np.median(sat[box][z]); side = x0 > g.cx + rw * .55 or x1 < g.cx - rw * .55
        glass = tint < .20 and side and y1 > g.top + (g.floor[0] - g.top) * .45 and y0 > ry - .03 * N
        (kept if glass else boxes).append([x0, y0, x1, y1])
    merged = True
    while merged:
        merged = False
        for i in range(len(boxes)):
            for j in range(i + 1, len(boxes)):
                b, c = boxes[i], boxes[j]; both = max(0, min(b[2], c[2]) - max(b[0], c[0])) * max(0, min(b[3], c[3]) - max(b[1], c[1]))
                if both > 0 or len(boxes) > 3 and (i, j) == (len(boxes) - 2, len(boxes) - 1): boxes[i] = [min(b[0], c[0]), min(b[1], c[1]), max(b[2], c[2]), max(b[3], c[3])]; del boxes[j]; merged = True; break
            if merged: break
    boxes = tidy(boxes, rim)
    boxes.sort(key=lambda b: (b[2] - b[0]) * (b[3] - b[1])); boxes = fix.get('fruit', [[round(v / N, 4) for v in (b[0] - 3, b[1] - 3, b[2] + 3, b[3] + 3)] for b in boxes])
    if boxes: out['fruit'] = boxes
    if kept: out['handle'] = [round(v / N, 4) for v in kept[0]]
    im = Image.fromarray((a * 255).astype('uint8')).convert('RGB'); d = ImageDraw.Draw(im); left = N - 40
    for i, y in enumerate(at): d.rectangle([left, 60 + i * 20, N - 6, 80 + i * 20], fill='#' + out['rows'][i * 6:i * 6 + 6])
    d.rectangle([left, 36, N - 6, 56], fill='#' + out['lid']); d.ellipse([(rim[0] - rim[2]) * N, (rim[1] - rim[3]) * N, (rim[0] + rim[2]) * N, (rim[1] + rim[3]) * N], outline='#0060FF', width=3)
    for q in ice:
        if q[3] is None: d.ellipse([(q[0] - q[2]) * N, (q[1] - q[2]) * N, (q[0] + q[2]) * N, (q[1] + q[2]) * N], outline='#00C030', width=4); continue
        f, w = seen(q[3][None], tilt); p = (f[0] * q[2] + [q[0], q[1]]) * N
        for (i, j), v in zip(EDGE, w[0]):
            if v: d.line([tuple(p[i]), tuple(p[j])], fill='#00C030' if v > .9 else '#80FF30', width=5)
    for b in boxes: d.rectangle([v * N for v in b], outline='#FF00B0', width=4)
    if kept: d.rectangle(kept[0], outline='#FF9000', width=4)
    return id, out, np.asarray(im.resize((300, 300), Image.LANCZOS)), [round(float(q[4]), 2) for q in ice]

if __name__ == '__main__':
    args = [x for x in sys.argv[1:] if not x.startswith('--')]; proof = args[0]; os.makedirs(proof, exist_ok=True); R = masks.recipes(); ids = args[1:] or sorted(R, key=lambda i: (R[i]['ice'], R[i]['glass'], i))
    with ProcessPoolExecutor(int(os.environ.get('JOBS', 6))) as ex: done = list(ex.map(place, [(i, R[i]) for i in ids], chunksize=2)); done = [d for d in done if d]
    if '--write' in sys.argv:
        p = os.environ.get('REST', ART + 'rest.json'); kept = json.load(open(p)) if args[1:] and os.path.exists(p) else {}; json.dump(kept | {i: o for i, o, *_ in done}, open(p, 'w'), separators=(',', ':'), sort_keys=True)
    for part in range(0, len(done), 40):
        chunk = done[part:part+40]; sheet = Image.new('RGB', (2400, (len(chunk) + 7) // 8 * 316), 'white'); d = ImageDraw.Draw(sheet)
        for n, (id, _, t, s) in enumerate(chunk): x, y = n % 8 * 300, n // 8 * 316; sheet.paste(Image.fromarray(t), (x, y)); d.text((x + 4, y + 300), f'{id} {s}', fill='black')
        sheet.save(f'{proof}/rest{part // 40:02d}.jpg', quality=86)
