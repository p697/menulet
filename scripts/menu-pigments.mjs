// One set of wet-on-wet masks for both printers. Run with Node 22 and cwebp.
// Keep only opacity: the drink supplies all colour, including its separate layers.
import { execFileSync } from 'node:child_process'
import { crc32, deflateSync } from 'node:zlib'

const u32 = (n) => {
  const b = Buffer.alloc(4)
  b.writeUInt32BE(n)
  return b
}
function chunk(name, data = Buffer.alloc(0)) {
  const bytes = Buffer.concat([Buffer.from(name), data])
  return Buffer.concat([u32(data.length), bytes, u32(crc32(bytes))])
}

let seed = 20261226
const random = () => (seed = seed * 16807 % 2147483647) / 2147483647
const field = Float32Array.from({ length: 256 ** 2 }, () => random() * 2 - 1)
const at = (x, y) => field[(x & 255) + (y & 255) * 256]
const smooth = (t) => t * t * (3 - 2 * t)
const ease = (a, b, x) => smooth(Math.min(1, Math.max(0, (x - a) / (b - a))))
const mix = (a, b, t) => a + (b - a) * t
function noise(x, y) {
  const i = Math.floor(x), j = Math.floor(y)
  const u = smooth(x - i), v = smooth(y - j)
  return mix(mix(at(i, j), at(i + 1, j), u), mix(at(i, j + 1), at(i + 1, j + 1), u), v)
}
function clouds(x, y, falloff = 0.64) {
  let n = 0, f = 1
  for (let i = 0; i < 7; i++, f *= falloff) {
    n += noise(x, y) * f
    const t = x
    x = 1.8 * x - 1.1 * y + 40
    y = 1.1 * t + 1.8 * y + 17
  }
  return n
}
function mask(name, w, h, draw) {
  const line = w * 4 + 1, pixels = Buffer.alloc(line * h, 255)
  for (let j = 0; j < h; j++) {
    pixels[j * line] = 0
    for (let i = 0; i < w; i++) {
      const x = i / w, y = j / h
      const grain = (random() - .5) + noise(i / 1.78, j / 1.63) * .67 + noise(i / 4, j / 4) * .45
      const alpha = draw(x, y, grain)
      pixels[j * line + (i + 1) * 4] = Math.round(Math.min(1, Math.max(0, alpha)) * 255)
    }
  }
  const header = Buffer.concat([u32(w), u32(h), Buffer.from([8, 6, 0, 0, 0])])
  const png = Buffer.concat([
    Buffer.from('89504e470d0a1a0a', 'hex'),
    chunk('IHDR', header),
    chunk('IDAT', deflateSync(pixels)),
    chunk('IEND'),
  ])
  execFileSync('cwebp', [
    '-quiet',
    '-alpha_q',
    '87',
    '-q',
    '85',
    '-o',
    'Kit/Sources/Ink/Resources/Coast/menu-' + name + '.webp',
    '--',
    '-',
  ], { input: png })
}

for (let k = 0; k < 2; k++) {
  const s = 31 + k * 58
  mask('wash-' + k, 1024, 430, (x, y, g) => {
    const warp = clouds(x * 2.3 + s, y * 2.2)
    const flow = clouds(x * 9.8, y * 5 + s, .73)
    const streak = clouds(x * 3 + s, y * 55 + warp * .78)
    const wet = .5 + .47 * noise(x * 5 + s, 1 + y)
    const edge = .382 - Math.abs(y - .5 + warp * .071 + flow * .024 + g * .006)
    const fog = .015 + wet * .075
    const rim = Math.exp(-Math.abs(edge - .034) / .026)
    const water = .86 + .125 * flow + .095 * warp + .061 * streak + g * .105 + rim * .17
    return ease(-fog, fog, edge) * water * ease(.5, .484, Math.abs(.5 - y))
  })
  mask('bloom-' + k, 600, 600, (x, y, g) => {
    const u = x - .50, v = y - .50
    const a = Math.atan2(v, u)
    const wave = clouds(x * 3 + s, y * 3.4)
    const wash = clouds(x * 14 + s, y * 14, .72)
    const rim = .419 - Math.hypot(u, v) + .029 * Math.cos(3 * a + s) + .024 * wave + .01 * wash + .003 * g
    const drop = .79 + .13 * wash + .09 * wave + .15 * v + .126 * g
    const ring = .27 * Math.exp(-Math.abs(rim - .012) / .011)
    return (drop + ring) * ease(-.005, .008, rim) * ease(.50, .487, Math.max(Math.abs(u), Math.abs(v)))
  })
}

mask('ray', 160, 800, (x, y, g) => {
  const flow = clouds(x * 7.3, y * 4.8)
  const u = x - .50 + flow * .033
  const edge = .40 - Math.abs(u) - .068 * y
  const fall = 1 - y - .065 * Math.abs(u) - .12 * clouds(x * 4, y * 4)
  const ink = .24 + .085 * g + .13 * flow + .25 * y + .3 * Math.exp(-Math.abs(edge - .04) / .045)
  return ink * ease(-.008, .022, edge) * ease(0, .018, fall) * ease(1, .972, y) * ease(0, .05, y)
})

// A skyline is cut by an oblique ridge. The wet edge gathers pigment below
// the peaks; the same plate can face either way on successive sheets.
for (let k = 0; k < 2; k++) {
  const phase = 14 + k * 96
  mask('ridge-' + k, 1024, 430, (x, y, g) => {
    const hill = clouds(x * 3 + phase, 8 + .12 * y)
    const wind = clouds(x * 12 + phase, y * 8, .78)
    const wash = clouds(x * 5 + phase, y * 30, .66)
    const tilt = .21 * Math.sin(x * 4 + phase) - .24 * x
    const dx = .34 - tilt - .1 * hill - wind * .044 - g * .009
    const edge = y - dx
    const water = .74 + .11 * wind + .12 * hill + .11 * wash + g * .11
    const dark = Math.exp(-Math.abs(edge - .064) / .035) * .3
    return (water + dark) * ease(-.042, .089, edge) * ease(1, .68, y)
  })
}
mask('ripples', 1024, 224, (x, y, g) => {
  const n = clouds(x * 4, 33 + y * 79, .7)
  const strip = Math.exp(-Math.pow((x - .72 + n * .04) / (.13 + y * .22), 2))
  const white = ease(.2, 1.2, n + g * .24) * strip
  const sun = 1 - ease(.022, .16, Math.hypot(x - .72, y * 1.55 - .2) + n * .017)
  return (white * .70 + sun * .75) * ease(1, .39, y) * ease(0, .12, y)
})
