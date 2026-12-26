// The paper cut-outs in Menulet's menu prototype, printed from the public catalogue.
// Run from repository root with Node, rsvg-convert and cwebp. No network or fonts.
import { mkdirSync, readdirSync, readFileSync } from 'node:fs'
import { execFileSync } from 'node:child_process'

const rnd = (s) => {
  let a = s * 2654435761 >>> 0
  return () => {
    a |= 0
    a = a + 0x6D2B79F5 | 0
    let t = Math.imul(a ^ a >>> 15, 1 | a)
    t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t
    return ((t ^ t >>> 14) >>> 0) / 4294967296
  }
}
const hash = (s) => {
  let h = 7
  for (const c of s) h = Math.imul(h, 31) + c.charCodeAt(0) | 0
  return h >>> 0
}
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), mixn = (a, b, t) => a + (b - a) * t, TAU = Math.PI * 2

/* ===== 颜色：OKLCH，油墨 ===== */
const lin = (v) => v <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4,
  gam = (v) => v <= .0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - .055
const lab = (h) => {
  const [r, g, b] = [1, 3, 5].map((i) => lin(parseInt(h.slice(i, i + 2), 16) / 255)),
    l = Math.cbrt(.4122214708 * r + .5363325363 * g + .0514459929 * b),
    m = Math.cbrt(.2119034982 * r + .6806995451 * g + .1073969566 * b),
    s = Math.cbrt(.0883024619 * r + .2817188376 * g + .6299787005 * b)
  return [
    .2104542553 * l + .793617785 * m - .0040720468 * s,
    1.9779984951 * l - 2.428592205 * m + .4505937099 * s,
    .0259040371 * l + .7827717662 * m - .808675766 * s,
  ]
}
const hex = ([L, a, b]) => {
  const c = (k) => {
    const l = (L + .3963377774 * a * k + .2158037573 * b * k) ** 3,
      m = (L - .1055613458 * a * k - .0638541728 * b * k) ** 3,
      s = (L - .0894841775 * a * k - 1.291485548 * b * k) ** 3
    return [
      4.0767416621 * l - 3.3077115913 * m + .2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - .3413193965 * s,
      -.0041960863 * l - .7034186147 * m + 1.707614701 * s,
    ]
  }
  let k = 1, v = c(1)
  while (k > .1 && v.some((x) => x < -.002 || x > 1.002)) {
    k -= .04
    v = c(k)
  }
  return '#' + v.map((x) => Math.round(gam(clamp(x)) * 255).toString(16).padStart(2, '0')).join('')
}
const dE = (a, b) => {
    const x = lab(a), y = lab(b)
    return Math.hypot(1.15 * (x[0] - y[0]), x[1] - y[1], x[2] - y[2])
  },
  mix = (a, b, t) => {
    const x = lab(a), y = lab(b)
    return hex(x.map((v, i) => mixn(v, y[i], t)))
  },
  Lof = (h) => lab(h)[0],
  over = (h, k = .13) => {
    const [L, a, b] = lab(h)
    return hex([L * (1 - k), a * 1.04, b * 1.02])
  }
const press = (h) => {
  const [L, a, b] = lab(h), c = Math.hypot(a, b)
  if (c < .022) return L > .8 ? hex([.94, a * 1.2, b * 1.2 + .012]) : hex([L, a, b])
  const C = clamp(c * 1.32, c < .07 && L > .85 ? .075 : .05, .2),
    l = L > .86 ? mixn(L, .87, .6) : L < .3 ? mixn(L, .27, .5) : L
  return hex([l, a / c * C, b / c * C])
}
const CREAM = '#F6ECD9'
/* ===== 剪刀 ===== */
const cat = (P, n = 10) => {
  const o = [], g = (i) => P[clamp(i, 0, P.length - 1)]
  for (let i = 0; i < P.length - 1; i++) {
    const b = P[i], c = P[i + 1], a = b[2] ? b : g(i - 1), d = c[2] ? c : g(i + 2)
    for (let k = 0; k < n; k++) {
      const t = k / n, q = t * t, u = q * t
      o.push(
        [0, 1].map((j) =>
          .5 *
          (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * q +
            (3 * b[j] - a[j] - 3 * c[j] + d[j]) * u)
        ),
      )
    }
  }
  o.push(P[P.length - 1].slice(0, 2))
  return o
}
const rdp = (p, e) => {
  if (p.length < 3) return p
  const [a, b] = [p[0], p[p.length - 1]], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1e-6
  let m = 0, k = 0
  for (let i = 1; i < p.length - 1; i++) {
    const d = l < 1e-5
      ? Math.hypot(p[i][0] - a[0], p[i][1] - a[1])
      : Math.abs((b[0] - a[0]) * (a[1] - p[i][1]) - (a[0] - p[i][0]) * (b[1] - a[1])) / l
    if (d > m) {
      m = d
      k = i
    }
  }
  return m > e ? [...rdp(p.slice(0, k + 1), e).slice(0, -1), ...rdp(p.slice(k), e)] : [a, b]
}
/** 一圈点 → 手剪的一片：先微微走形，再切成直口，转弯处只磨掉一点角 */
const snip = (p, seed = 1, tol = .5, amp = .6) => {
  const r = rnd(seed),
    f = [r() * 9, r() * 9, .05 + r() * .04],
    w = p.map((
      [x, y],
    ) => [
      x + amp * Math.sin(y * f[2] * 1.7 + f[0]) + amp * .5 * Math.sin(x * .19 + f[1]),
      y + amp * Math.sin(x * f[2] * 1.6 + f[1]),
    ])
  const h = w.length >> 1,
    q = [...rdp(w.slice(0, h + 1), tol).slice(0, -1), ...rdp([...w.slice(h), w[0]], tol).slice(0, -1)],
    n = q.length
  let s = ''
  for (let i = 0; i < n; i++) {
    const a = q[(i + n - 1) % n],
      b = q[i],
      c = q[(i + 1) % n],
      u = [b[0] - a[0], b[1] - a[1]],
      v = [c[0] - b[0], c[1] - b[1]],
      lu = Math.hypot(...u) || 1,
      lv = Math.hypot(...v) || 1,
      cs = (u[0] * v[0] + u[1] * v[1]) / lu / lv,
      k = cs > .8 ? .30 : .0,
      ru = Math.min(lu * k, 3),
      rv = Math.min(lv * k, 3)
    const A = [b[0] - u[0] / lu * ru, b[1] - u[1] / lu * ru], B = [b[0] + v[0] / lv * rv, b[1] + v[1] / lv * rv]
    s += (i ? 'L' : 'M') + A.map((x) => x.toFixed(2)) + (k ? 'Q' + [...b, ...B].map((x) => x.toFixed(2)) : '')
  }
  return s + 'Z'
}
const oval = (x, y, a, b = a, n = 40, rot = 0) =>
  Array.from({ length: n }, (_, i) => {
    const t = i / n * TAU, c = Math.cos(t) * a, s = Math.sin(t) * b
    return [x + c * Math.cos(rot) - s * Math.sin(rot), y + c * Math.sin(rot) + s * Math.cos(rot)]
  })
const P = (d, f, x = '') => `<path d="${d}" fill="${f}"${x}/>`
const strip = (line, w0, w1 = w0, wm = null) => {
  const c = cat(line, 8), n = c.length - 1, L = [], R = []
  c.forEach((p, i) => {
    const a = c[Math.max(0, i - 1)],
      b = c[Math.min(n, i + 1)],
      dx = b[0] - a[0],
      dy = b[1] - a[1],
      l = Math.hypot(dx, dy) || 1,
      t = i / n,
      w = (wm == null ? mixn(w0, w1, t) : t < .5 ? mixn(w0, wm, t * 2) : mixn(wm, w1, t * 2 - 1)) / 2
    L.push([p[0] - dy / l * w, p[1] + dx / l * w])
    R.unshift([p[0] + dy / l * w, p[1] - dx / l * w])
  })
  return [...L, ...R]
}

/* ===== 17 种杯子：右半边 [半宽, 高度, 是否转角] ===== */
const F = (
  y,
  w,
  s = 2.1,
) => [[s, y - 13], [s + .5, y - 8], [s + 3.2, y - 5], [w * .72, y - 2.7], [w, y - 1.7, 1], [w - .4, y, 1]]
const GL = {
  coupe: {
    h: 96,
    p: [[42, 0, 1], [42.2, 5], [39, 16], [30, 26], [16, 32.6], [5, 36.5], [2.4, 42], [2, 60], ...F(96, 24.5)],
    lv: 6,
    bot: 33.5,
    wall: 2.3,
  },
  martini: {
    h: 104,
    p: [[39, 0, 1], [36.5, 3.6], [20, 24], [5, 44], [2.4, 50], [2, 68], ...F(104, 25)],
    lv: 7,
    bot: 43,
    wall: 2.4,
  },
  margarita: {
    h: 102,
    p: [
      [43, 0, 1],
      [43, 5],
      [39, 15],
      [30, 21],
      [21.5, 23.5],
      [20, 28],
      [17, 36],
      [9, 43],
      [3, 47],
      [2.1, 55],
      [2, 70],
      ...F(102, 24),
    ],
    lv: 5,
    bot: 43.5,
    wall: 2.2,
  },
  nickAndNora: {
    h: 108,
    p: [[21.5, 0, 1], [23.6, 12], [23, 24], [17.5, 36], [6.5, 45], [2.4, 50], [2, 66], ...F(108, 22)],
    lv: 10,
    bot: 44,
    wall: 2.2,
  },
  flute: {
    h: 122,
    p: [[11.2, 0, 1], [12.6, 16], [12.4, 34], [8.6, 52], [3, 64], [1.9, 70], [1.8, 90], ...F(122, 17, 1.8)],
    lv: 9,
    bot: 61,
    wall: 1.9,
  },
  wine: {
    h: 118,
    p: [[20, 0, 1], [25.5, 10], [30, 25], [28, 40], [17.5, 52], [5, 58], [2.4, 63], [2, 80], ...F(118, 23.5)],
    lv: 15,
    bot: 55.5,
    wall: 2.3,
  },
  snifter: {
    h: 92,
    p: [[24, 0, 1], [33, 14], [41.5, 34], [38, 52], [22, 64], [6, 69], [4, 73], [4.4, 79], [16, 86], [28, 89.5, 1], [
      27.6,
      92,
      1,
    ]],
    lv: 30,
    bot: 65,
    wall: 2.6,
  },
  hurricane: {
    h: 112,
    p: [
      [22, 0, 1],
      [18.6, 9],
      [15.6, 20],
      [16.6, 32],
      [22, 46],
      [24, 58],
      [21, 71],
      [11, 82],
      [4.6, 87],
      [6.2, 91],
      [4.4, 95],
      [8, 101],
      [20, 107.5, 1],
      [19.6, 112, 1],
    ],
    lv: 7,
    bot: 82,
    wall: 2.3,
  },
  irishCoffee: {
    h: 102,
    p: [[27, 0, 1], [24.6, 10], [22.6, 28], [22.4, 48], [19, 62], [8, 71], [5, 75], [7.4, 79], [5, 84], [9, 91], [
      25,
      97.6,
      1,
    ], [24.6, 102, 1]],
    lv: 7,
    bot: 67,
    wall: 2.6,
    ear: [[21, 14], [34, 10], [42, 20], [41, 36], [33, 47], [19, 50]],
    ew: 4.4,
  },
  julep: {
    h: 92,
    p: [[34, 0, 1], [34, 5.5, 1], [31.6, 6.5, 1], [29.6, 34], [26.4, 83, 1], [28.6, 84.5, 1], [28.4, 92, 1]],
    solid: '#B9C3C6',
    lv: 0,
    bot: 5,
    wall: 2,
  },
  rocks: { h: 72, p: [[40, 0, 1], [39.4, 24], [38.2, 60], [36.6, 69], [33, 72, 1]], lv: 19, bot: 61, wall: 3.2 },
  highball: { h: 106, p: [[25.6, 0, 1], [25.2, 40], [24, 94], [23, 103], [20.6, 106, 1]], lv: 14, bot: 95, wall: 2.8 },
  collins: {
    h: 122,
    p: [[18.4, 0, 1], [18.2, 50], [17.6, 112], [16.8, 120], [15, 122, 1]],
    lv: 13,
    bot: 111,
    wall: 2.5,
  },
  shot: { h: 62, p: [[28, 0, 1], [25.6, 20], [21.6, 54], [20.8, 60], [18.6, 62, 1]], lv: 10, bot: 46, wall: 2.8 },
  copperMug: {
    h: 76,
    p: [[33, 0, 1], [33.6, 4, 1], [32, 5.5, 1], [38, 20], [40, 38], [37, 56], [29, 72], [25, 76, 1]],
    solid: '#C8713F',
    lv: 0,
    bot: 4,
    wall: 2,
    ear: [[33, 14], [47, 8], [57, 16], [55, 36], [46, 56], [33, 60]],
    ew: 6,
    brass: '#D9A548',
  },
  teacup: {
    h: 60,
    p: [[34, 0, 1], [33, 16], [29, 34], [22, 48], [17, 53, 1], [18, 58, 1], [17, 60, 1]],
    lv: 9,
    bot: 48,
    wall: 2.8,
    ear: [[31, 10], [43, 7], [50, 15], [47, 29], [37, 38], [26, 40]],
    ew: 4.2,
  },
  bowl: {
    h: 60,
    p: [[58, 0, 1], [58.5, 5, 1], [56, 7, 1], [52, 26], [38, 44], [24, 51, 1], [27, 58, 1], [26, 60, 1]],
    solid: '#7FA88F',
    lv: 0,
    bot: 5,
    wall: 2,
  },
  tiki: {
    h: 98,
    p: [[27, 0, 1], [27.6, 6, 1], [25.6, 8, 1], [26.6, 40], [26.2, 88, 1], [28, 90, 1], [27.4, 98, 1]],
    solid: '#8A4A2C',
    lv: 0,
    bot: 5,
    wall: 2,
  },
}
const of = (d) => GL[d.id === 'scorpion_bowl' ? 'bowl' : d.glass] || GL.rocks
const half = (g, n = 10) => cat(g.p, n),
  wAt = (c, y) => {
    for (let i = 1; i < c.length; i++) {
      if (c[i][1] >= y) {
        const a = c[i - 1], b = c[i], t = (y - a[1]) / ((b[1] - a[1]) || 1)
        return mixn(a[0], b[0], clamp(t))
      }
    }
    return c[c.length - 1][0]
  }
const ring = (R) => [...R, ...R.slice().reverse().map(([x, y]) => [-x, y])]

/* ===== 装饰 ===== */
const PEEL = {
  orange: ['#EE7F1F', '#FBE3B4', '#F7A236'],
  lemon: ['#F0C22E', '#FCF3CF', '#F7DA58'],
  lime: ['#5F9A34', '#EAF3C6', '#A9CB4C'],
  grapefruit: ['#EF8E5B', '#FBE4CF', '#E9604F'],
}
const wheel = (k, x, y, r, seed, a0 = 0, a1 = TAU, dn = 8) => {
  const [c, p, f] = PEEL[k],
    full = a1 - a0 > 6.2,
    arc = (q, o = [x, y]) => {
      const n = 36,
        l = Array.from({ length: n + (full ? 0 : 1) }, (_, i) => {
          const t = a0 + (a1 - a0) * i / n
          return [o[0] + Math.cos(t) * q, o[1] + Math.sin(t) * q]
        })
      return l
    }
  let s = P(snip(arc(r), seed, .3, .25), c) + P(snip(arc(r * .87), seed + 1, .25, .2), p)
  const m = full ? dn : Math.max(3, Math.round(dn * (a1 - a0) / TAU))
  for (let i = 0; i < m; i++) {
    const g = .075,
      b = a0 + (a1 - a0) * (i + g) / m,
      e = a0 + (a1 - a0) * (i + 1 - g) / m,
      am = (b + e) / 2,
      q = r * .10,
      o = [x + Math.cos(am) * q * 1.2, y + Math.sin(am) * q * 1.2],
      R = r * .78
    s += P(
      snip(
        [
          o,
          ...Array.from({ length: 7 }, (_, j) => {
            const t = mixn(b, e, j / 6)
            return [x + Math.cos(t) * R, y + Math.sin(t) * R]
          }),
        ],
        seed + 3 + i,
        .12,
        .12,
      ),
      f,
    )
  }
  return s
}
const leaf = (x, y, l, w, a, c, rib, seed) => {
  const L = cat([[0, 0, 1], [l * .22, -w * .42], [l * .52, -w * .5], [l * .8, -w * .24], [l, 0, 1]], 7),
    pt = ([u, v]) => [x + u * Math.cos(a) - v * Math.sin(a), y + u * Math.sin(a) + v * Math.cos(a)],
    p = [...L, ...L.slice(1, -1).reverse().map(([u, v]) => [u, -v * .94])].map(pt)
  return P(snip(p, seed, .28, .2), c) +
    P(snip(strip([[l * .1, 0], [l * .45, -.4], [l * .82, 0]].map(pt), 1.5, .3), seed + 9, .1, .05), rib)
}
const mint = (x, y, s, seed) => {
  const a = '#2F7D4B', b = '#55A05B', d = '#1E5B3A'
  return [[-2.75, 17, 10, b], [-.35, 17, 10, a], [-2.15, 21, 11.5, a], [-.95, 21, 11.5, b], [-1.57, 24, 13, a]].map((
    [t, l, w, c],
    i,
  ) => leaf(x, y, l * s, w * s, t, c, c === a ? b : d, seed + i * 7)).join('')
}
const twist = (k, x, y, s, seed) => {
  const [c, p] = PEEL[k]
  return P(
    snip(
      strip(
        [
          [x - 13 * s, y + 5 * s],
          [x - 6 * s, y - 6 * s],
          [x + 4 * s, y - 7 * s],
          [x + 9 * s, y + 3 * s],
          [x + 5 * s, y + 14 * s],
          [x + 8 * s, y + 24 * s],
          [x + 15 * s, y + 27 * s],
        ],
        2.2 * s,
        1.4 * s,
        6.6 * s,
      ),
      seed,
      .22,
      .2,
    ),
    c,
  ) +
    P(
      snip(
        strip(
          [[x - 7 * s, y - 2.4 * s], [x, y - 5 * s], [x + 5.6 * s, y - .6 * s], [x + 4.4 * s, y + 8 * s]],
          .6 * s,
          .5 * s,
          2.4 * s,
        ),
        seed + 2,
        .15,
        .1,
      ),
      p,
    )
}
const cherry = (x, y, r, seed, dark, stem = 1) =>
  (stem
    ? P(
      snip(
        strip([[x + r * .1, y - r * .7], [x + r * .7, y - r * 2], [x + r * 2, y - r * 2.9]], 1, 1.3),
        seed + 4,
        .15,
        .1,
      ),
      dark ? '#5E1622' : '#6B7A34',
    )
    : '') +
  P(snip(oval(x, y, r, r * .95), seed, .22, .2), dark ? '#6E1326' : '#C5202F') +
  P(snip(oval(x - r * .36, y - r * .32, r * .26, r * .13, 16, -.7), seed + 2, .08, .05), '#F6D6C6')
const berry = (x, y, r, seed, black) => {
  const c = black ? '#35173A' : '#C22348', h = black ? '#6D3F76' : '#EE7C8B', n = 8
  let s = P(
    snip(
      Array.from({ length: 64 }, (_, i) => {
        const t = i / 64 * TAU, q = r * (1 + .10 * Math.abs(Math.sin(t * n / 2)))
        return [x + Math.cos(t) * q * .95, y + Math.sin(t) * q * 1.05]
      }),
      seed,
      .12,
      .1,
    ),
    c,
  )
  for (const [u, v] of [[-.45, -.4], [.12, -.5], [-.15, .02], [.45, -.05], [-.5, .4], [.2, .48]]) {
    s += P(snip(oval(x + u * r, y + v * r, r * .15, r * .13, 12), seed + u * 99 | 0, .05, .05), h)
  }
  return s
}
const pine = (x, y, s, seed, a = .32) => {
  const R = (u, v) => [x + (u * Math.cos(a) - v * Math.sin(a)) * s, y + (u * Math.sin(a) + v * Math.cos(a)) * s]
  let o = ''
  for (
    const [t, l, c] of [[-2.35, 17, '#2F7D4B'], [-.8, 17, '#2F7D4B'], [-1.95, 21, '#6FA547'], [-1.2, 21, '#6FA547'], [
      -1.57,
      24,
      '#2F7D4B',
    ]]
  ) {
    const b = R(0, -13)
    o += leaf(b[0], b[1], l * s, 6 * s, t + a, c, c, seed + t * 9 | 0)
  }
  const z = []
  for (let i = 0; i <= 14; i++) {
    const t = -2.35 + 1.56 * i / 14
    z.push(R(Math.cos(t) * (i % 2 ? 25 : 22.6), 12 + Math.sin(t) * (i % 2 ? 25 : 22.6)))
  }
  o += P(snip([R(0, 12), ...z], seed, .1, .1), '#B9762A')
  o += P(
    snip(
      [
        R(0, 12),
        ...Array.from({ length: 9 }, (_, i) => {
          const t = -2.28 + 1.42 * i / 8
          return R(Math.cos(t) * 20, 12 + Math.sin(t) * 20)
        }),
      ],
      seed + 1,
      .2,
      .1,
    ),
    '#F4C63E',
  )
  for (const t of [-1.95, -1.57, -1.2]) {
    o += P(
      snip(
        strip([R(Math.cos(t) * 6, 12 + Math.sin(t) * 6), R(Math.cos(t) * 17, 12 + Math.sin(t) * 17)], .5 * s, 1.6 * s),
        seed + 5,
        .05,
        .05,
      ),
      '#E0982B',
    )
  }
  return o
}
const crumbs = (w, y, c, seed) => {
  const r = rnd(seed), t = [], b = []
  const n = 26
  for (let i = 0; i <= n; i++) {
    const x = mixn(-w, w, i / n)
    t.push([x, y - 1.6 - r() * 1.8])
    b.unshift([x, y + 1.4 + r() * 1.8])
  }
  return P(snip([...t, ...b], seed, .05, .05), c)
}

const FOAM = new Set(['egg_white', 'cream', 'ice_cream', 'irish_cream', 'egg', 'espresso'])
/** 画一杯。原点在杯口中心，返回 {svg, 外框} */
function glass(d, c, seed, side = 1, leg = 0) {
  const g0 = of(d),
    g = leg ? { ...g0, h: g0.h + leg, p: g0.p.map((q) => q[1] > g0.bot + 10 ? [q[0], q[1] + leg, q[2]] : q) } : g0,
    h = half(g),
    r = rnd(seed),
    id = 'k' + (seed % 1e6) + '_' + (glass.n = (glass.n || 0) + 1),
    tilt = (r() - .5) * 2.4,
    gs = d.garnish || [],
    W = g.p[0][0],
    ices = d.ice,
    solid = g.solid
  const body = ring(h).map(([x, y]) => [x, y + (y < 1 ? tilt * x / W * .5 : 0)]), B = snip(body, seed, .46, .55)
  let back = '',
    front = ''
  const ext = { l: -Math.max(...h.map((p) => p[0])), r: Math.max(...h.map((p) => p[0])), t: 0, b: g.h }
  const grow = (x0, y0, x1) => {
    ext.l = Math.min(ext.l, x0)
    ext.t = Math.min(ext.t, y0)
    ext.r = Math.max(ext.r, x1)
  }
  // 杯身
  let s = ''
  if (g.ear) {
    s += P(snip(strip(g.ear, g.ew, g.ew * .8), seed + 3, .25, .25), g.brass || (solid ? solid : c.glass))
    grow(0, 0, Math.max(...g.ear.map((e) => e[0])) + 3)
  }
  const foamy = d.items?.some((i) => FOAM.has(i.id)) && !solid, mound = ices === 'crushed'
  const lv = g.lv * (foamy && d.glass !== 'irishCoffee' ? .7 : 1) * (mound ? .55 : 1)
  const inner = (y) => Math.max(0, wAt(h, y) - g.wall)
  const liquid = (y0, y1, sd, wob = 0) => {
    const R = [], n = 26
    for (let i = 0; i <= n; i++) {
      const y = mixn(y0, y1, i / n)
      R.push([inner(y), y])
    }
    if (['rocks', 'highball', 'collins', 'shot', 'teacup'].includes(d.glass) && y1 >= g.bot - .1) {
      R[n] = [R[n][0] - 3, y1]
      R[n - 1] = [R[n - 1][0] - .6, R[n - 1][1]]
    }
    const p = ring(R).map(([x, y]) => [x, y + (Math.abs(y - y0) < .01 ? tilt * 1.5 * x / W : 0)])
    if (wob) {
      const top = []
      for (let i = 0; i <= 20; i++) {
        const t = mixn(-1, 1, i / 20), x = t * inner(y0)
        top.push([x, y0 + wob * Math.sin(t * 4 + sd)])
      }
      return snip([...top, ...R.slice(1), ...R.slice(1).reverse().map(([x, y]) => [-x, y])], sd, .3, .25)
    }
    return snip(p, sd, .32, .3)
  }
  const [lo, hi] = [c.liq[0], c.liq[c.liq.length - 1]], two = c.liq.length > 1 && dE(lo, hi) > .10
  const defs = `<clipPath id="${id}"><path d="${B}"/></clipPath>`
  s += P(B, solid ? solid : c.glass)
  // 杯子右侧的一条暗面：同一版墨叠一次
  const shade = snip(
    [
      ...cat(
        [[W * .62, -9], [W * .40, g.h * .2], [W * .46, g.h * .5], [W * .05 + 1.2, g.h * .8], [W * .35, g.h + 4]],
        8,
      ),
      [W * 2, g.h + 4],
      [W * 2, -9],
    ],
    seed + 5,
    .4,
    .3,
  )
  s += `<g clip-path="url(#${id})">${P(shade, over(solid || c.glass, solid ? .17 : .085))}</g>`
  if (!solid) {
    const lid = id + 'L', lp = liquid(lv, g.bot, seed + 11)
    s += `<g transform="translate(${c.off})"><clipPath id="${lid}"><path d="${lp}"/></clipPath>${
      P(lp, two ? hi : lo)
    }<g clip-path="url(#${lid})">`
    if (two) {
      s += P(liquid(mixn(lv, g.bot, c.liq.length > 2 ? .56 : .5), g.bot + 6, seed + 12, 3.2), lo) +
        (c.liq.length > 2 ? P(liquid(mixn(lv, g.bot, .30), mixn(lv, g.bot, .60), seed + 14, 2.6), c.liq[1]) : '')
    }
    s += P(shade, '#14203a', ' opacity=".15"')
    // 冰
    const ic = mix(two ? hi : lo, '#FFFFFF', .55),
      ic2 = mix(two ? hi : lo, '#FFFFFF', .30),
      ic3 = mix(two ? hi : lo, '#FFFFFF', .78),
      slip = (x, y, q, a, f) => {
        const n = 4 + (r() < .45), e = .86 + r() * .3, o = r() * .5
        return P(
          snip(
            Array.from({ length: n }, (_, i) => {
              const t = o + i / n * 6.283 + (r() - .5) * .55, l = q * (.92 + r() * .26)
              return [x + Math.cos(t + a) * l * 1.1, y + Math.sin(t + a) * l * e]
            }),
            seed + (x * 7 + y * 3 | 0),
            .05,
            .12,
          ),
          f,
        )
      } // 一片平的手剪纸，没有立体面
    const iw = inner(mixn(lv, g.bot, .3)), tall = g.bot - lv
    if (ices === 'bigCube' || ices === 'cubes') {
      s += `</g><clipPath id="${lid}i"><path d="${lp}"/><rect x="-80" y="-30" width="160" height="${
        lv + 32
      }"/></clipPath><g clip-path="url(#${lid}i)">`
    }
    if (ices === 'bigCube') {
      const q = Math.min(iw, tall)
      s += slip(iw * .36, lv + q * .66, q * .36, .9, ic2) + slip(-iw * .26, lv + q * .50, q * .42, .35, ic) +
        slip(iw * .16, lv + q * .12, q * .30, .6, ic3)
    } else if (ices === 'sphere') s += P(snip(oval(0, lv + iw * .66, iw * .6), seed + 31, .3, .2), ic)
    else if (ices === 'cubes') {
      const q = Math.min(iw * .52, tall * .34), n = tall > iw * 2.1 ? 3 : 2 + (r() < .5), sg = r() < .5 ? -1 : 1
      ;[[.36, 1.75, ic2], [-.34, .92, ic], [.30, .16, ic3]].slice(3 - n).forEach(([u, v, f]) =>
        s += slip(sg * u * iw, lv + q * (.45 + v * 1.05), q * (.86 + r() * .3), r() * 1.5, f)
      )
    } else if (mound) {
      const n = Math.round(iw * tall / 120)
      for (let i = 0; i < n; i++) {
        const y = lv + 3 + ((i * .618) % 1) * (tall - 8),
          w = inner(y) - 3,
          x = (r() * 2 - 1) * w,
          q = 2.8 + r() * 3,
          a = r() * 6
        s += P(
          snip(
            [0, 1, 2, 3].slice(0, r() > .4 ? 4 : 3).map(
              (k) => [x + Math.cos(a + k * 1.7) * q * (k % 2 ? .7 : 1.1), y + Math.sin(a + k * 1.7) * q],
            ),
            seed + i,
            .05,
            .05,
          ),
          i % 3 ? ic : ic2,
        )
      }
    }
    if (mound && d.items.some((i) => i.id === 'mint')) {
      for (const [u, v, a] of [[-.45, .32, -.5], [.35, .55, .6], [-.2, .80, -2.4]]) {
        s += leaf(u * iw, mixn(lv, g.bot, v), 13, 7.5, a, '#3F9150', '#8CC27A', seed + v * 50 | 0)
      }
    }
    s += '</g>'
    if (foamy) {
      const f = d.items.some((i) => i.id === 'espresso') && lab(lo)[0] < .5
          ? '#C99A62'
          : mix(two ? hi : lo, '#FFF8EA', .78),
        fd = d.glass === 'irishCoffee' ? 13 : Math.min(8, tall * .24)
      s += P(liquid(lv, lv + fd, seed + 16), f)
      if (/coffeeBeans/.test(gs)) {
        for (const [u, a] of [[-6, .5], [1, -.3], [7, .7]]) {
          front += P(snip(oval(u, lv + fd * .5, 3.4, 2.1, 18, a), seed + u + 40, .1, .05), '#2B160E') +
            P(snip(oval(u, lv + fd * .5, 2.6, .35, 10, a), seed + u + 50, .03, .02), f)
        }
      } else if (d.items.some((i) => i.id === 'angostura_bitters')) {
        for (const u of [-8, 0, 8]) {
          front += P(snip(oval(u, lv + fd * .5 + (u ? 1 : -1), 1.7), seed + u + 60, .06, .05), '#A5432A')
        }
      }
    }
    s += '</g>'
    // 左侧一刀高光
    const x0 = (t) => -inner(t) + (d.glass === 'collins' || d.glass === 'flute' ? 3.2 : 5.2),
      hy = mixn(lv, g.bot, .16),
      he = mixn(lv, g.bot, d.glass === 'margarita' ? .36 : .66)
    const hl = []
    for (let i = 0; i <= 8; i++) {
      const y = mixn(hy, he, i / 8)
      hl.push([x0(y), y])
    }
    s += P(
      snip(strip(hl, .5, .4, W > 22 ? 2.7 : 1.7), seed + 21, .1, .1),
      Lof(c.glass) > .72 ? mix(c.glass, '#FFFFFF', .35) : mix(two ? hi : lo, '#FFFFFF', .72),
    )
  } else {
    if (d.glass === 'copperMug') {
      for (let y = 17, k = 0; y < 72; y += 12, k++) {
        const w = wAt(h, y) - 7
        for (let x = -w + (k % 2 ? 8.5 : 0); x < w; x += 17) {
          s += P(
            snip(
              cat([[x - 6, y + 1, 1], [x, y + 4], [x + 6, y + 1, 1], [x, y + 2], [x - 6, y + 1, 1]], 4),
              seed + x * 3 + y | 0,
              .05,
              .1,
            ),
            over(solid, x > W * .3 ? .30 : .20),
          )
        }
      }
    }
    if (d.glass === 'julep') {
      s += P(snip(strip([[-32.5, 9], [32.5, 9]], 1.3), seed + 2, .1, .1), over(solid, .3)) +
        P(snip(strip([[-27, 80], [27, 80]], 1.3), seed + 3, .1, .1), over(solid, .3)) +
        P(snip(strip([[-26, 15], [-24.4, 42], [-22, 70]], .5, .4, 3.4), seed + 4, .1, .1), '#EEF2EF')
    }
    if (d.glass === 'tiki' && g === GL.bowl) {
      for (let x = -44; x <= 44; x += 14.7) {
        const y = 20 + (1 - (x / 50) ** 2) * 6
        s += P(
          snip([[x - 5, y], [x, y - 7], [x + 5, y], [x, y + 7]], seed + x | 0, .1, .15),
          x > 10 ? over(solid, .3) : mix(solid, '#FFFFFF', .35),
        )
      }
    } else if (d.glass === 'tiki') {
      const e = '#F0CF94', k = '#4A2216'
      for (const m of [-1, 1]) {
        s += P(snip([[m * 4, 30], [m * 20, 24], [m * 21, 33], [m * 12, 39], [m * 4, 37]], seed + m, .15, .2), e) +
          P(snip(oval(m * 12, 32.5, 3), seed + m + 4, .12, .1), k) +
          P(snip([[m * 3, 24], [m * 21, 16], [m * 22, 20], [m * 4, 28]], seed + m + 7, .12, .1), k)
      }
      s += P(snip([[-3, 36], [3, 36], [7, 52], [-7, 52]], seed + 8, .15, .2), k) +
        P(snip([[-19, 60], [19, 59], [17, 78], [-17, 79]], seed + 9, .2, .3), k)
      for (let x = -14; x < 14; x += 7) {
        s += P(snip([[x, 61.5], [x + 5.4, 61.4], [x + 4.8, 67], [x + .4, 67.2]], seed + x | 0, .05, .1), e) +
          P(snip([[x, 77], [x + 5.2, 77], [x + 4.8, 71.6], [x + .4, 71.4]], seed + x + 3 | 0, .05, .1), e)
      }
    }
    back += P(
      snip(
        cat([[-W + 3, 3, 1], [-W * .7, -5], [-W * .2, -8.5], [W * .35, -7.5], [W * .75, -4], [W - 3, 3, 1]], 6),
        seed + 17,
        .3,
        .4,
      ),
      mound ? '#EDF3EE' : lo,
    )
    grow(0, -9, 0)
  }
  if (mound) {
    const w = wAt(h, 0) - 2.4, m = []
    const n = 15
    for (let i = 0; i <= n; i++) {
      const t = i / n * 2 - 1
      m.push([t * w, -(1 - t * t) * (solid ? 14 : 10) - (i % 2 ? 2.6 : 0) + 1])
    }
    const cc = solid ? '#EDF3EE' : mix(hi, '#FFFFFF', .66)
    back += P(snip([...m, [w, solid ? 4 : lv + 4], [-w, solid ? 4 : lv + 4]], seed + 18, .1, .2), cc)
    grow(0, -14, 0)
    for (let i = 0; i < 7; i++) {
      const x = (r() * 2 - 1) * w * .75, y = -(1 - (x / w) ** 2) * (solid ? 14 : 10) * r() * .8, q = 2 + r() * 2
      back += P(
        snip([[x - q, y], [x, y - q * .8], [x + q, y + q * .3], [x, y + q]], seed + i + 70, .05, .05),
        over(cc, .10),
      )
    }
  }
  if (ices === 'hot') {
    for (const u of [-9, 7]) {
      back += P(
        snip(strip([[u, -5], [u + 4, -12], [u - 3, -20], [u + 2, -29]], .6, .4, 3.2), seed + u + 90, .12, .1),
        c.glass,
      )
      grow(0, -30, 0)
    }
  }
  const s0 = side
  if (mound && ['hurricane', 'tiki', 'julep'].includes(d.glass) && !gs.includes('umbrella')) {
    back = P(
      snip(strip([[W * .25, 8], [W * .62, -26]], 3.4), seed + 33, .1, .1),
      dE('#D5452C', c.bg) > .2 ? '#D5452C' : CREAM,
    ) + back
    grow(0, -27, 0)
  }
  const citrus = (k, kind) => {
    const small = W < 20 ? .84 : 1,
      R = (kind === 'Wheel' ? 14.5 : 16) * small,
      x = side * (W - (kind === 'Wheel' ? 1 : 3)),
      y = kind === 'Wheel' ? -3.5 : 1
    if (kind === 'Wheel') front += wheel(k, x, y, R, seed + 44)
    else if (kind === 'Slice') {
      front += wheel(
        k,
        x + side * 2,
        y + 2,
        R * 1.08,
        seed + 45,
        -Math.PI * .80 - side * .14,
        Math.PI * .20 - side * .14,
        10,
      )
    } else front += wheel(k, x + side * 1, y + 4, R * 1.02, seed + 46, -Math.PI * .86, -Math.PI * .10, 8)
    side > 0 ? grow(0, y - R, x + R + 2) : grow(x - R - 2, y - R, 0)
    side = -side
  }
  const put = {
    mint() {
      const x = s0 * (gs.length > 1 ? -W * .42 : -W * .2)
      back += mint(x, mound ? -4 : 1, 1.02, seed + 20)
      grow(x - 20, -26, x + 20)
    },
    pineapple() {
      back += pine(s0 * W * .62, -5, .98, seed + 22, s0 * .34)
      grow(s0 < 0 ? -W * .62 - 26 : 0, -40, s0 > 0 ? W * .62 + 26 : 0)
    },
    cherry() {
      if (['coupe', 'martini', 'nickAndNora'].includes(d.glass)) front += cherry(1, g.bot - 7.5, 4.8, seed + 23, 1, 0)
      else if (d.glass === 'rocks' && !mound) front += cherry(-W * .42, g.bot - 7, 6, seed + 23, 1, 0)
      else {
        back += cherry(-W * .25, mound ? -13 : -3, 5.6, seed + 23, 0)
        grow(0, -32, 0)
      }
    },
    berries() {
      const bl = d.items.some((i) => /mure|blackberr|cassis/.test(i.id)),
        y = mound ? -10 : lv + (foamy ? 1.5 : -1),
        q = W < 30 ? 4.8 : 5.6
      front += berry(-9, y, q, seed + 24, bl) + berry(1.5, y + 1.4, q * 1.02, seed + 25, bl) +
        berry(-3.6, y - 7.4, q * .98, seed + 26, bl)
      grow(0, y - 14, 0)
    },
    olive() {
      front += P(snip(strip([[W * .86, -7], [-W * .22, g.bot * .55]], 1), seed + 27, .05, .05), '#B98A3A') +
        [.38, .66].map((t, i) => {
          const x = mixn(W * .86, -W * .22, t), y = mixn(-7, g.bot * .55, t)
          return P(snip(oval(x, y, 5.2, 4.2, 22, -.7), seed + 28 + i, .15, .1), '#8A9A35') +
            P(snip(oval(x - 3, y + 2.4, 1.5), seed + i + 38, .05, .05), '#C5302A')
        }).join('')
      grow(0, -8, 0)
    },
    lychee() {
      front += P(snip(strip([[W * .95, -9], [-W * .4, 4]], 1), seed + 27, .05, .05), '#B98A3A') +
        P(snip(oval(-3, -2, 8), seed + 28, .22, .2), '#F8E4DC') +
        P(snip(oval(12, -6, 8), seed + 29, .22, .2), '#F3CFC8')
      grow(0, -14, 0)
    },
    nutmeg() {
      for (let i = 0; i < 16; i++) {
        front += P(
          snip(oval((r() * 2 - 1) * W * .5, lv + 2 + r() * 4, .7 + r() * .6), seed + i + 100, .03, .05),
          '#8A4B22',
        )
      }
    },
    saltRim() {
      front += crumbs(W + 1, 0, '#FFFDF6', seed + 61)
    },
    sugarRim() {
      front += crumbs(W + 1, 0, '#FFF6E2', seed + 61)
    },
    cucumber() {
      front += P(snip(oval(W * .7, 0, 13), seed + 62, .25, .2), '#3E8248') +
        P(snip(oval(W * .7, 0, 11), seed + 63, .2, .2), '#D3E5A4') + Array.from({ length: 7 }, (_, i) =>
          P(
            snip(
              oval(W * .7 + Math.cos(i * .9) * 5.4, Math.sin(i * .9) * 5.4, 1.9, .9, 10, i * .9),
              seed + i + 64,
              .05,
              .05,
            ),
            '#A2C46C',
          )).join('')
      grow(0, -14, W * .7 + 14)
    },
    celery() {
      back += P(snip(strip([[-W * .1, 12], [-W * .32, -26]], 8, 6), seed + 65, .2, .2), '#A6C45C') +
        mint(-W * .34, -20, .9, seed + 66)
      grow(-W * .34 - 19, -44, 0)
    },
    strawberry() {
      front += P(
        snip(
          cat([[W * .62, 14, 1], [W * .62 - 9, 3], [W * .62 - 6, -7], [W * .62, -8], [W * .62 + 7, -7], [
            W * .62 + 9,
            3,
          ], [W * .62, 14, 1]], 6),
          seed + 67,
          .2,
          .2,
        ),
        '#D22B36',
      ) + leaf(W * .62, -7, 9, 5, -2.6, '#2F7D4B', '#55A05B', seed + 68) +
        leaf(W * .62, -7, 9, 5, -.5, '#2F7D4B', '#55A05B', seed + 69)
      grow(0, -13, W * .62 + 10)
    },
    appleSlice() {
      for (const k of [0, 1]) {
        front += P(snip(oval(W * .55 + k * 8, -3 - k * 2, 12, 7, 30, -.5), seed + 71 + k, .2, .2), '#C8342E') +
          P(snip(oval(W * .55 + k * 8 + 1, -1.4 - k * 2, 10.4, 5.6, 30, -.5), seed + 73 + k, .2, .2), '#FBEFC9')
      }
      grow(0, -16, W * .55 + 20)
    },
    umbrella() {
      const u = -W * .75
      back += P(snip(strip([[-W * .1, 8], [u, -24]], 1.4), seed + 74, .05, .05), '#B98A3A') +
        P(
          snip(
            cat([[u - 22, -15, 1], [u - 15, -28], [u - 2, -35], [u + 11, -30], [u + 18, -20, 1]], 6),
            seed + 75,
            .25,
            .2,
          ),
          '#DE5338',
        ) + P(snip([[u - 2, -35], [u - 9, -16.5], [u + 4, -18.5]], seed + 76, .1, .1), '#F4C9A6')
      grow(u - 23, -36, 0)
    },
    jasmine() {
      const x = 2, y = lv - 1
      for (let i = 0; i < 5; i++) front += leaf(x, y, 9, 5.4, -1.57 + i * 1.257, '#FFF9EA', '#EFE3B8', seed + 76 + i)
      front += P(snip(oval(x, y, 1.8), seed + 82, .05, .05), '#E5B23A')
      grow(0, y - 10, 0)
    },
    cinnamon() {
      back += P(snip(strip([[-W * .2, 14], [-W * .62, -24]], 5), seed + 83, .15, .15), '#9A5228') +
        P(snip(strip([[-W * .2, 12], [-W * .60, -23]], 1), seed + 84, .05, .05), '#5E2C14')
      grow(-W * .62 - 4, -25, 0)
    },
    candiedGinger() {
      front += P(
        snip([[W * .5, -8], [W * .5 + 13, -10], [W * .5 + 15, 2], [W * .5 + 2, 5]], seed + 85, .15, .2),
        '#E9B552',
      )
      grow(0, -11, W * .5 + 16)
    },
    coffeeBeans() {},
  }
  for (
    const k of [
      'celery',
      'umbrella',
      'cinnamon',
      'pineapple',
      'mint',
      'orangeSlice',
      'orangeWheel',
      'lemonWheel',
      'limeWheel',
      'grapefruitSlice',
      'lemonWedge',
      'limeWedge',
      'orangeTwist',
      'lemonTwist',
      'limeTwist',
      'appleSlice',
      'cucumber',
      'strawberry',
      'candiedGinger',
      'lychee',
      'olive',
      'cherry',
      'berries',
      'jasmine',
      'nutmeg',
      'saltRim',
      'sugarRim',
    ]
  ) {
    if (gs.includes(k)) {
      const m = k.match(/^(orange|lemon|lime|grapefruit)(Slice|Wheel|Wedge|Twist)$/)
      if (!m) put[k]?.()
      else if (m[2] === 'Twist') {
        const q = W < 20 ? .72 : .9
        {
          const a = `<g transform="translate(${side * (W - 4)} 2)${side < 0 ? ' scale(-1 1)' : ''}">${
            twist(m[1], 0, 0, q, seed + 30)
          }</g>`
          front += a
        }
        side > 0 ? grow(0, -8, W + 13 * q) : grow(-W - 13 * q, -8, 0)
        side = -side
      } else citrus(m[1], m[2])
    }
  }
  return { svg: `<defs>${defs}</defs>${back}${s}${front}`, ext }
}

const root = 'Kit/Sources/Catalog/Resources'
const output = 'Kit/Sources/Ink/Resources/Coast/cuts'
mkdirSync(output, { recursive: true })
for (const file of readdirSync(root).filter((x) => /^recipes-.*\.json$/.test(x)).sort()) {
  for (const recipe of JSON.parse(readFileSync(root + '/' + file))) {
    if (!/^[a-z0-9_]+$/i.test(recipe.id)) throw new Error('Invalid recipe ID: ' + recipe.id)
    const seed = hash(recipe.id) % 9973 + 7
    const liq = recipe.look.colors.map(press)
    if (recipe.id === 'bramble') liq.reverse()
    const art = glass(
      { ...recipe, items: recipe.items.map((x) => ({ id: x.ingredient })) },
      {
        liq,
        bg: '#0F4C53',
        glass: liq.every((x) => Lof(x) > .82) ? '#A9C0C2' : '#F4E4C8',
        off: [.66, .75],
      },
      seed,
      1,
    )
    const { l, r, t, b } = art.ext
    const width = r - l + 12, height = b - t + 13
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${
      Math.round(560 * width / height)
    }" height="560" viewBox="${l - 6} ${t - 9} ${width} ${height}">${art.svg}</svg>`
    if (/NaN|undefined|Infinity/.test(svg)) throw new Error('Invalid plate ' + recipe.id)
    const png = execFileSync('rsvg-convert', [], { input: svg, maxBuffer: 4e6 })
    execFileSync('cwebp', ['-quiet', '-q', '92', '-sharp_yuv', '-o', output + '/' + recipe.id + '.webp', '--', '-'], {
      input: png,
    })
  }
}
