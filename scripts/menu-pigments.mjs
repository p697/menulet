// The small blot beside a drink's name, for both printers. The large washes are painted on the device.
// Run with Node 22 and cwebp.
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

mask('bloom-0', 600, 600, (x, y, g) => {
  const s = 31
  const u = x - .50, v = y - .50
  const a = Math.atan2(v, u)
  const wave = clouds(x * 3 + s, y * 3.4)
  const wash = clouds(x * 14 + s, y * 14, .72)
  const rim = .419 - Math.hypot(u, v) + .029 * Math.cos(3 * a + s) + .024 * wave + .01 * wash + .003 * g
  const drop = .79 + .13 * wash + .09 * wave + .15 * v + .126 * g
  const ring = .27 * Math.exp(-Math.abs(rim - .012) / .011)
  return (drop + ring) * ease(-.005, .008, rim) * ease(.50, .487, Math.max(Math.abs(u), Math.abs(v)))
})
