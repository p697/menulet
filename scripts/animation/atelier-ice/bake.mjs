// Offline rigid-body bake. Dimensions match the inner glass and rounded ice in atelier.metal.
// Rebuild on macOS with "npm ci && node bake.mjs". The app needs only the
// resulting property list. No physics engine or JS runs on the phone.
import R from '@dimforge/rapier3d-compat/rapier.es.js';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
await R.init();

// First settle in an empty glass, then sample positions across the range of
// visible liquid levels. Both tracks meet at the very same contact solution.
// The shader accepts no more than 32 ice blocks, even in the crushed preset.
// For ordinary cubes, choose a landing with several contacts across the
// base. Face the entire solution towards the camera so the nearest pieces
// don't hide one another. No individual blocks are moved into place.
const tracks = [
  { glass: 'highball', ice: 'crushed', count: 29, half: 0.158, spread: 0.048, interval: 0.061, seed: 465 },
  { glass: 'highball', ice: 'cubes', count: 8, half: 0.215, spread: 0.042, interval: 0.211, seed: 24933, facing: -79 },
  { glass: 'rocks', ice: 'bigCube', count: 1, half: 0.525, spread: 0, interval: 0, seed: 12 },
  { glass: 'rocks', ice: 'cubes', count: 6, half: 0.255, spread: 0.042, interval: 0.276, seed: 26374, facing: 150 },
  { glass: 'wine', ice: 'cubes', count: 6, half: 0.251, spread: 0.047, interval: 0.282, seed: 841, facing: 58 },
  { glass: 'rocks', ice: 'crushed', count: 27, half: 0.175, spread: 0.053, interval: 0.063, seed: 371 },
  { glass: 'wine', ice: 'crushed', count: 25, half: 0.172, spread: 0.049, interval: 0.07, seed: 308 },
  { glass: 'collins', ice: 'cubes', count: 10, half: 0.196, spread: 0.039, interval: 0.185, seed: 25410, facing: 52 },
  { glass: 'collins', ice: 'crushed', count: 29, half: 0.144, spread: 0.051, interval: 0.062, seed: 276 },
  { glass: 'highball', ice: 'bigCube', count: 1, half: 0.408, spread: 0, interval: 0, seed: 901 },
  { glass: 'collins', ice: 'bigCube', count: 1, half: 0.352, spread: 0, interval: 0, seed: 110 },
  { glass: 'wine', ice: 'bigCube', count: 1, half: 0.425, spread: 0, interval: 0, seed: 549 },
  { glass: 'mixingGlass', ice: 'cubes', count: 5, half: 0.222, spread: 0.053, interval: 0.257, seed: 431 },
];
const fallingFrames = 180,
  fillingFrames = 180;
const { sin, cos, sqrt, PI, min, max, hypot } = Math;
const vec = (x, y, z) => ({ x, y, z }),
  sat = (x) => max(0, min(1, x));
function bake({ glass, ice, count, half, spread, interval, seed, facing = 0 }) {
  const angle = (facing * PI) / 180;
  const c = cos(angle),
    s = sin(angle),
    cw = cos(angle / 2),
    sy = sin(angle / 2);
  const wine = glass === 'wine',
    rocks = glass === 'rocks',
    big = ice === 'bigCube',
    crushed = ice === 'crushed';
  const mixing = glass === 'mixingGlass',
    collins = glass === 'collins';
  const bottom = wine ? 1.29 : rocks ? 0.22 : mixing ? 0.16 : 0.154;
  const rim = wine ? 3.28 : rocks ? 2.1 : mixing ? 2.33 : collins ? 3.08 : 2.92;
  const radius = rocks ? 0.973 : mixing ? 0.761 : collins ? 0.594 : 0.679;
  if (count < 1 || count > 32) throw Error('Ice record overflow');

  const world = new R.World(vec(0, -39, 0));
  const dt = 1 / 240;
  world.timestep = dt;
  world.numSolverIterations = 13;
  world.integrationParameters.normalizedAllowedLinearError = 0.0003;

  const rand = () => (seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 4294967296;
  const levels = wine
    ? Array.from({ length: 19 }, (_, i) => {
        const a = -PI / 2 + 0.0001 + ((Math.asin(0.816 / 1.174) + PI / 2 - 0.0001) * i) / 18;
        return [2.464 + 1.174 * sin(a), 1.024 * cos(a) - 0.01];
      })
    : [
        [bottom, radius - 0.014],
        [rim, radius - 0.014],
      ];
  const base = world.createRigidBody(R.RigidBodyDesc.fixed());
  if (!wine)
    world.createCollider(
      R.ColliderDesc.cylinder(bottom / 2, radius + 0.03).setTranslation(0, bottom / 2, 0),
      base,
    );
  const sides = 32;
  for (let j = 1; j < levels.length; j++) {
    for (let i = 0; i < sides; i++) {
      const points = [];
      for (const [y, r] of levels.slice(j - 1, j + 1))
        for (const u of [i, i + 1])
          for (const pad of [0, 0.08]) {
            const a = (2 * PI * u) / sides,
              rad = max(0.0001, r) + pad;
            points.push(rad * cos(a), y, rad * sin(a));
          }
      const panel = R.ColliderDesc.convexHull(new Float32Array(points));
      world.createCollider(panel.setFriction(0.27).setRestitution(0.075), base);
    }
  }
  const cubes = [];
  const stride = 8 * count;
  const bytes = Buffer.alloc((fallingFrames + fillingFrames + 1) * stride * 2);
  let next = 0,
    over = 0,
    worst = 0;
  for (let f = 0; f <= fallingFrames + fillingFrames; f++) {
    // Fill slowly enough that buoyancy reaches a stable contact solution.
    const substeps = f <= fallingFrames ? 4 : 32;
    for (let step = 1; step <= substeps; step++) {
      const t = (f - 1 + step / substeps) / 60;
      if (cubes.length < count && t >= next) {
        const i = cubes.length;
        const sc = half + spread * rand();
        const ang = i * 2.39996 + 0.36 * rand(),
          dist = big
            ? 0.015
            : wine
              ? 0.144
              : crushed
                ? (rocks ? 0.41 : 0.165) + 0.09 * rand()
                : rocks
                  ? 0.37
                  : 0.185;
        const q = [rand() - 0.5, rand() - 0.5, rand() - 0.5, rand() - 0.5];
        const [qx, qy, qz, qw] = big
          ? [0.018, 0.232, 0.007, Math.sqrt(1 - 0.018 ** 2 - 0.232 ** 2 - 0.007 ** 2)]
          : q.map((v) => v / hypot(...q));
        const b = world.createRigidBody(
          R.RigidBodyDesc.dynamic()
            .setTranslation(dist * cos(ang), wine ? 4.84 : rocks ? 4.15 : 4.45, dist * sin(ang))
            .setRotation({ x: qx, y: qy, z: qz, w: qw })
            .setAngvel(big ? vec(0.16, 0.88, -0.105) : vec(rand() * 6 - 3, rand() * 7 - 3, rand() * 6 - 3))
            .setLinvel(big ? 0 : rand() * 0.46 - 0.23, -2.9, big ? 0 : rand() * 0.46 - 0.23)
            .setCcdEnabled(true)
            .setCanSleep(false),
        );
        const br = sc * (0.127 + 0.063 * sin(3.7 * i + 0.622));
        world.createCollider(
          R.ColliderDesc.roundCuboid(sc - br, sc - br, sc - br, br)
            .setDensity(0.92)
            .setFriction(0.38)
            .setRestitution(0.115),
          b,
        );
        cubes.push({ b, sc, br });
        next += interval + (crushed ? 0.011 * rand() : 0);
      }

      // Water is 8% denser than ice. A fully submerged cube is buoyant, a
      // shallowly immersed one still presses against its neighbours.
      const fraction = sat((f - 1 + step / substeps - fallingFrames) / fillingFrames);
      const liquid = bottom + (rim - bottom) * fraction;
      for (const { b, sc } of cubes) {
        const p = b.translation(),
          v = b.linvel();
        const wet = sat(0.5 + (liquid - p.y) / (2 * sc));
        const force = dt * b.mass() * wet;
        b.applyImpulse(vec(-v.x * force * 6.5, (39 / 0.92 - 9 * v.y) * force, -v.z * force * 6.5), true);
        b.setAngularDamping(0.35 + wet * 5);
      }
      world.step();
    }
    let off = f * stride;
    for (const { b, sc, br } of cubes) {
      const p = b.translation(),
        r = b.rotation();
      if (p.y < 0.11 || hypot(p.x, p.z) > 1.22) throw Error('escaped cube ' + JSON.stringify(p));
      // A rounded cuboid is the convex hull of eight spheres. Project the
      // small solver tolerances back inside the true glass, prior to export.
      const offsets = [];
      for (let j = 0; j < 8; j++) {
        const h = sc - br,
          x = j & 1 ? h : -h,
          y = j & 2 ? h : -h,
          z = j & 4 ? h : -h;
        const u = 2 * (r.y * z - r.z * y),
          v = 2 * (r.z * x - r.x * z),
          w = 2 * (r.x * y - r.y * x);
        offsets.push([
          x + r.w * u + r.y * w - r.z * v,
          y + r.w * v + r.z * u - r.x * w,
          z + r.w * w + r.x * v - r.y * u,
        ]);
      }
      for (let pass = 0; pass < 9; pass++)
        for (const [dx, dy, dz] of offsets) {
          const x = p.x + dx,
            y = p.y + dy,
            z = p.z + dz;
          if (y > (wine ? 3.28 : rim) + br) continue;
          if (wine) {
            const factor = hypot(x / 1.024, (y - 2.464) / 1.174, z / 1.024) + br / 1.024;
            if (factor > 1) {
              const a = (factor - 1) / (factor - br / 1.024);
              p.x -= a * x;
              p.y -= a * (y - 2.464);
              p.z -= a * z;
            }
          } else {
            p.y += max(0, bottom + br - y);
            const a = max(0, 1 - (radius - br) / hypot(x, z));
            p.x -= x * a;
            p.z -= z * a;
          }
        }
      for (const [dx, dy, dz] of offsets) {
        const x = p.x + dx,
          y = p.y + dy,
          z = p.z + dz;
        if (y > (wine ? 3.28 : rim) + br) continue;
        const gap = wine
          ? 1.024 * (hypot(x / 1.024, (y - 2.464) / 1.174, z / 1.024) - 1) + br
          : max(bottom + br - y, hypot(x, z) + br - radius);
        worst = max(worst, gap);
      }
      const raw = b.translation();
      over = max(over, hypot(p.x - raw.x, p.y - raw.y, p.z - raw.z));

      // One yaw about the symmetry axis, applied to both the centre and
      // the orientation (yaw * rotation) throughout the drop and rise.
      if (facing) {
        [p.x, p.z] = [c * p.x + s * p.z, c * p.z - s * p.x];
        [r.x, r.y, r.z, r.w] = [
          cw * r.x + sy * r.z,
          cw * r.y + sy * r.w,
          cw * r.z - sy * r.x,
          cw * r.w - sy * r.y,
        ];
      }

      // Little endian signed Q3.12. Half a unit is under 0.04 px projected
      // onto a 960 px canvas. Zero side length terminates the occupied slots.
      for (const value of [p.x, p.y, p.z, sc, r.x, r.y, r.z, r.w]) {
        if (!Number.isFinite(value)) throw Error('invalid pose');
        bytes.writeInt16LE(Math.round(value * 4096), 2 * off++);
      }
    }
  }
  world.free();
  console.log(glass, ice, bytes.length, 'bytes, wall penetration', worst.toFixed(6));
  if (over > 0.115 || worst > 0.0005) throw Error('wall clearance');
  return bytes;
}

const poses = tracks.map((rig) => {
  const key = rig.glass + '-' + rig.ice;
  const data = bake(rig);
  return (
    '<key>' +
    key +
    '</key><dict><key>count</key><integer>' +
    rig.count +
    '</integer>' +
    '<key>poses</key><data>' +
    data.toString('base64') +
    '</data></dict>'
  );
});
const plist =
  '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>' +
  '<key>falling</key><integer>' +
  fallingFrames +
  '</integer><key>filling</key><integer>' +
  fillingFrames +
  '</integer><key>tracks</key><dict>' +
  poses.join('') +
  '</dict></dict></plist>';
const output = fileURLToPath(new URL('../../../App/Sources/Atelier/AtelierIce.plist', import.meta.url));
execFileSync('plutil', ['-convert', 'binary1', '-o', output, '-'], { input: plist });
