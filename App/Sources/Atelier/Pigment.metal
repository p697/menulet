// The paint on a printed menu. Colour is laid as absorbance, runs while the page is wet, then dries into the paper:
// pigment gathers at the edges, water pushes it back, and the tooth of the sheet shows where the brush was dry.
// Every page comes out as ink on clear film, so it sits on any paper; on the chalkboard the same paint lies on a white of its own.
// Swift counterpart: PigmentPress in Ink.
#include <metal_stdlib>
using namespace metal;

namespace pigment {
constexpr sampler tiled(coord::normalized, address::repeat, filter::linear);
constexpr sampler held(coord::normalized, address::clamp_to_edge, filter::linear);
using Tex = texture2d<float>;

struct Point { float4 at [[position]]; float2 v; };

// Only floats, so one array in Swift has the same layout.
struct Page {
    /// `sides` and `head` say how far the paint stops short of the page there; 0 lets it run off.
    float H, seed, hz, n, edge, full, sides, head;
    float calm[64], tone[16];
};
struct Dusk {
    Page page;
    float b[37], ovl[37], tilt[37], two[36], gain[36], hi[108], lo[108], bloom[24], sun[2], single;
};
struct Swatch {
    Page page;
    /// `spare` is how much more paper is painted on either side of the page, so a drop near the edge stays whole.
    float count, spare, blob[160], form[80], hi[120], lo[120], bloom[24], stain[16], tint[12];
};
struct Shade { float box[4], foot[2], name[3], soft, s, K, tn, cx, fy, seed, rough, px, hgt, H, base, neck; };
struct Room {
    float H, hz, seed, dir, night, x0, w, gap, bars, y0, y1, sl;
    float pig[3], paper[3], lamp[3];
    /// How far the wash stops short of the page, when the page lies on more of its own paper.
    float trim;
};

float4 n4(Tex N, float2 p) { return N.sample(tiled, p, level(0)); }
float sat(float x) { return clamp(x, 0.f, 1.f); }
float2 two(constant float *a, int i) { return float2(a[i * 2], a[i * 2 + 1]); }
float3 three(constant float *a, int i) { return float3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2]); }
float4 four(constant float *a, int i) { return float4(a[i * 4], a[i * 4 + 1], a[i * 4 + 2], a[i * 4 + 3]); }

/// The paint keeps still around a name.
/// How many of them have a name on the paint. The page of a crowded month has none.
int named(constant Page &a) { return a.calm[2] > 0 ? min(int(a.n), 16) : 0; }
float quiet(constant Page &a, float2 p) {
    float q = 0;
    for (int i = 0; i < named(a); i++) { float4 c = four(a.calm, i); float2 d = max(abs(p - c.xy) - c.zw, 0.f); q = max(q, exp(-dot(d, d) / .0022f)); }
    return q;
}
float touch(constant Page &a, float2 p) {
    float t = 1;
    for (int i = 0; i < named(a); i++) { float4 c = four(a.calm, i); float2 d = max(abs(p - c.xy) - c.zw, 0.f); t *= 1 + a.tone[i] * exp(-dot(d, d) / .0016f); }
    return t;
}
float tooth(Tex N, float2 p) { return n4(N, p * 1.55f).w * .62f + n4(N, p.yx * 2.3f + .37f).w * .4f + n4(N, p * .7f).z * .3f; }
/// The masked edge of a painting that lies on more of its own paper: x keeps the paint, y is the darker line it dries to.
float2 masked(constant Page &a, Tex N, float2 p, float spare) {
    if (a.sides <= 0 && a.head <= 0) { return float2(1, 0); }
    float d = 1;
    if (a.sides > 0) { d = min(p.x, 1 - p.x) + spare - a.sides; }
    if (a.head > 0) { d = min(d, p.y - a.head); }
    d += n4(N, p * .16f + a.seed).x * .003f + n4(N, p * .62f - a.seed).y * .0015f + n4(N, p * 2.1f).z * .0004f;
    float k = d - .001f;
    return float2(smoothstep(-.0004f, .0018f, d), exp(-k * k / .0000078f));
}
/// Paint never closes completely: a very heavy layer is held back.
float3 thin(float3 A) { A = max(A, 0.f); float m = min(A.r, min(A.g, A.b)) + 1e-4f; return A * (1.9f * (1 - exp(-m / 1.9f)) / m); }
/// Takes the white out of a colour seen on white paper and leaves the ink alone, premultiplied.
float4 film(float3 c) { c = clamp(c, 0.f, 1.f); float a = 1 - min(c.r, min(c.g, c.b)); return float4(c - (1 - a), a); }
/// `ground` is the colour laid under the paint, and whether there is any. Where the paint stops, so does the ground.
float4 laid(float3 c, constant float *ground, float cover) {
    if (ground[3] < .5f) { return film(c); }
    cover = sat(cover); return float4(clamp(c, 0.f, 1.f) * three(ground, 0) * cover, cover);
}
}

using namespace pigment;

vertex Point pigmentPage(uint i [[vertex_id]]) {
    float2 v = float2((i << 1) & 2, i & 2);
    return { float4(v.x * 2 - 1, 1 - v.y * 2, 0, 1), v };
}

// MARK: noise. Four tiling fields: slow cloud, slow cloud, grain, tooth.

struct Lattice { constant float *grad; constant float *perm; };
static float octave(Lattice l, float2 v, int p, float amp, int seed) {
    float2 f = v * p; int2 i = int2(floor(f)); float2 t = f - floor(f);
    float2 u = t * t * t * (t * (t * 6 - 15) + 10);
    auto at = [&](int a, int b) {
        int k = int(l.perm[(int(l.perm[(int(l.perm[(a % p) & 255]) + (b % p)) & 1023]) + seed) & 1023]);
        return float2(l.grad[k * 2], l.grad[k * 2 + 1]);
    };
    float2 a = at(i.x, i.y), b = at(i.x + 1, i.y), c = at(i.x, i.y + 1), d = at(i.x + 1, i.y + 1);
    float q = mix(dot(a, t), dot(b, t - float2(1, 0)), u.x), z = mix(dot(c, t - float2(0, 1)), dot(d, t - 1), u.x);
    return mix(q, z, u.y) * amp;
}
fragment float4 pigmentNoise(Point in [[stage_in]], constant float *a [[buffer(0)]]) {
    Lattice l{a, a + 512};
    float2 v = in.at.xy - .5f; v /= 512;
    float4 o = 0;
    float A = 1, B = 1;
    for (int k = 0; k < 6; k++, A *= .56f, B *= .6f) {
        int p = min(256, 8 << k);
        o.x += octave(l, v, p, A, k * 7); o.y += octave(l, v, p, B, k * 7 + 90);
    }
    o.z = octave(l, v, 32, 1, 31) + octave(l, v, 64, .7f, 37) + octave(l, v, 128, .5f, 41);
    o.w = octave(l, v, 96, .6f, 51) + octave(l, v, 170, 1, 57) + octave(l, v, 256, .7f, 61);
    return o / float4(.27267f, .26516f, .27788f, .29202f);
}

// MARK: shared passes

struct Run { float px, py, step, ax, ay, wide; };
fragment float4 pigmentRun(Point in [[stage_in]], constant Page &a [[buffer(0)]], constant Run &r [[buffer(1)]], Tex N [[texture(0)]], Tex S [[texture(1)]]) {
    float2 v = in.v, p = float2(v.x * r.wide - (r.wide - 1) * .5f, v.y * a.H), px = float2(r.px, r.py);
    const float e = .004f;
    float2 q = p * float2(.42f, .55f) + a.seed;
    float4 c = n4(N, q), cx = n4(N, q + float2(e, 0)), cy = n4(N, q + float2(0, e)), f = n4(N, p * float2(1.5f, 1.1f) - a.seed);
    float wet = S.sample(held, v).a;
    float2 cu = float2(cy.x - c.x, -(cx.x - c.x)) / e * .05f + float2(f.x * .25f, f.y * .55f + .22f);
    float keep = smoothstep(0.f, .03f, abs(p.y - a.hz));
    float2 d = cu * r.step * wet * keep * float2(r.ax / r.wide, r.ay / a.H);
    float4 s = S.sample(held, v - d);
    float4 g = (S.sample(held, v - d + float2(px.x, 0)) + S.sample(held, v - d - float2(px.x, 0))
              + S.sample(held, v - d + float2(0, px.y)) + S.sample(held, v - d - float2(0, px.y))) * .25f;
    return float4(mix(s.rgb, g.rgb, .7f * wet * keep), wet);
}
fragment float4 pigmentBlur(Point in [[stage_in]], constant float *a [[buffer(0)]], Tex S [[texture(0)]]) {
    // dx, dy, sigma in taps
    float4 c = 0; float t = 0; const int R = int(ceil(a[2] * 2.6f));
    for (int i = -R; i <= R; i++) { float w = exp(-float(i * i) / (2 * a[2] * a[2])); c += S.sample(held, in.v + float2(a[0], a[1]) * i) * w; t += w; }
    return c / t;
}

// MARK: 晚霞. Every drink is one band of a wet sky; the darkest cool ones are the sea.

fragment float4 pigmentDusk(Point in [[stage_in]], constant Dusk &a [[buffer(0)]], Tex N [[texture(0)]]) {
    const float H = a.page.H, seed = a.page.seed, hz = a.page.hz, x = in.v.x, y = in.v.y * H;
    const int n = int(a.page.n);
    const float2 p = float2(x, y), sun = float2(a.sun[0], a.sun[1]);
    float3 A = 0;
    float q = (hz - y) / hz, z = 1 / (max(q, 0.f) + .13f);
    float4 w = n4(N, p * float2(.16f, .2f) + seed * .13f);
    float2 cp = float2((x - .5f) * (.035f + .022f * z) + seed * .37f, z * .15f + seed * .71f) + w.xy * .008f;
    float c1 = n4(N, cp).x + .45f * n4(N, cp * 2.7f + .3f).y;
    float c2 = n4(N, cp + float2(.004f, -.014f)).x + .45f * n4(N, cp * 2.7f + float2(.31f, .26f)).y;
    float sky = smoothstep(-.004f, .02f, hz - y), Q = quiet(a.page, p);
    float cloud = smoothstep(.35f, 1.5f, c1) * sky * (1 - .8f * Q), under = smoothstep(.2f, 1.5f, c2) * (1 - cloud) * sky * (1 - .7f * Q);
    float glow = exp(-pow(max(hz - y, 0.f) / (hz * .2f), 2.f)) * sky;
    for (int i = 0; i < n; i++) {
        float t0 = a.b[i], t1 = a.b[i + 1], h = t1 - t0;
        if (y < t0 - .22f || y > t1 + .22f) { continue; }
        float s = float(i) * 3.71f + seed * 9, s1 = s + 3.71f;
        bool H0 = abs(t0 - hz) < 1e-4f && i > 0, H1 = abs(t1 - hz) < 1e-4f;
        float4 e = n4(N, float2(x * .13f + s * .17f, y * .22f + s * .31f)), f = n4(N, float2(x * .6f + s * .23f, y * 1.1f + s * .7f));
        float4 k = n4(N, float2(x * .21f - s * .41f, y * .06f + s * .13f));
        float4 e1 = n4(N, float2(x * .13f + s1 * .17f, y * .22f + s1 * .31f)), f1 = n4(N, float2(x * .6f + s1 * .23f, y * 1.1f + s1 * .7f));
        float sw = (1 - .86f * Q) * smoothstep(.12f, 1.f, x + .05f * e.x);
        float am = min(h, .17f) * (1 - .6f * Q);
        float up = (e.x * .16f + f.x * .03f + f.z * .006f) * am + a.tilt[i] * sw, dn = (e1.x * .16f + f1.x * .03f + f1.z * .006f) * am + a.tilt[i + 1] * sw;
        float wet = smoothstep(-.5f, .9f, k.z * .4f + e.y * .8f);
        float sT = mix(.0035f, .2f * am, wet), sB = mix(.003f, .24f * am, 1 - wet * .8f);
        float ov = a.ovl[i] * am, ov2 = a.ovl[i + 1] * am;
        if (H0) { up = f.x * .0009f; sT = .0022f; ov = 0; }
        if (H1) { dn = f.y * .0009f; sB = .0022f; ov2 = 0; }
        float m = (i == 0 ? 1.f : smoothstep(-sT, sT, y - t0 + ov - up)) * (i == n - 1 ? 1.f : smoothstep(-sB, sB, t1 + ov2 + dn - y));
        float u = sat((y - t0) / h + e.x * .1f);
        float3 col = mix(three(a.hi, i), three(a.lo, i), mix(smoothstep(.08f, .92f, u), smoothstep(.04f, .4f, u), a.two[i]));
        float st = n4(N, float2(x * .1f + s, y * 1.9f + s * .3f)).x * .5f + n4(N, float2(x * .22f - s, y * 4.6f)).y * .3f;
        float d = 1 + (.17f * e.x + .13f * st) * (1 - .5f * Q) + .2f * (u - .45f);
        A += -log(max(col, .002f)) * d * m * a.gain[i];
    }
    A *= 1 - cloud * .34f; A *= 1 + under * .34f; A *= 1 - glow * (.2f + .3f * a.single);
    float2 sd = float2((x - sun.x) / .3f + w.x * .12f, (y - sun.y) / .052f + c1 * .3f + w.y * .2f), s2 = sd * float2(.5f, .36f);
    A *= 1 - sky * (1 - .6f * Q) * max(.985f * smoothstep(.12f, .62f, exp(-dot(sd, sd) * .9f)), .45f * exp(-dot(s2, s2)));
    A *= 1 + a.single * .42f * pow(max(q, 0.f), 1.5f) * sky;
    float r = (y - hz) / (H - hz);
    if (r > 0) {
        float zz = 1 / (r + .09f);
        float4 g = n4(N, float2((x - .5f) * .05f * zz + seed, zz * .33f + seed * .5f)), g2 = n4(N, float2((x - .5f) * .11f * zz - seed, zz * .9f));
        float path = exp(-pow((x - sun.x - .04f * g.x) / (.07f + .13f * r), 2.f)), gl = smoothstep(.5f, 1.2f, g2.x * .8f + g.y * .4f + .3f - r * .4f) * path;
        A *= 1 - .66f * gl * smoothstep(0.f, .03f, r) * (1 - .75f * Q); A *= 1 + .16f * g.x + .16f * r; A *= 1 + .45f * exp(-pow(r / .035f, 2.f));
    }
    return float4(thin(A * touch(a.page, p)), sat(.5f + .45f * w.y) * (1 - .5f * Q));
}

fragment float4 pigmentDuskPrint(Point in [[stage_in]], constant Dusk &a [[buffer(0)]], constant float *ground [[buffer(1)]], Tex N [[texture(0)]], Tex S [[texture(1)]], Tex B [[texture(2)]]) {
    const float H = a.page.H, seed = a.page.seed, hz = a.page.hz;
    float2 P = float2(in.v.x, in.v.y * a.page.full);
    float h = tooth(N, P), Q = quiet(a.page, P);
    float2 q = float2(P.x, P.y / H);
    float4 f = n4(N, P * 1.3f + seed * .3f), g = n4(N, P * float2(.35f, .4f) + seed * .9f);
    float nearH = smoothstep(0.f, .012f, abs(P.y - hz));
    float2 j = float2(f.x * .0016f + h * .0007f, f.y * .0016f / H + h * .0006f / H) * mix(.25f, 1.f, nearH);
    float3 A = S.sample(held, q + j).rgb, Bl = B.sample(held, q + j).rgb;
    float L = dot(A, float3(.333f)), LB = dot(Bl, float3(.333f)), rim = clamp((L - LB) / (LB + .12f), -.6f, .9f);
    A *= 1 + rim * (.55f + .5f * smoothstep(-.3f, 1.f, g.y));
    for (int i = 0; i < 6; i++) {
        float4 k = four(a.bloom, i); if (k.z <= 0) { continue; }
        float2 d = (P - k.xy) * float2(1, 1.9f); float an = length(d); if (an > k.z * 2) { continue; }
        float4 b1 = n4(N, P * 1.1f + k.w), b2 = n4(N, P * 3.1f + k.w * 2);
        float R = k.z * (1 + .3f * b1.x + .09f * b2.y + .05f * n4(N, P * 7 + k.w).x), t = (an - R) / k.z;
        float inner = smoothstep(.01f, -.04f, t) * smoothstep(-1.15f, -.12f, t);
        float ring = exp(-pow(t / .035f, 2.f)) * step(t, 0.f) + exp(-pow(t / .012f, 2.f)) * step(0.f, t), fea = smoothstep(-.6f, 0.f, t) * smoothstep(.02f, 0.f, t);
        A *= 1 - .27f * inner; A *= 1 + ring * .42f + fea * .12f * b2.x;
    }
    float body = sat(LB * 1.6f);
    A *= 1 + (-h * .12f - n4(N, P * .9f + .2f).z * .035f) * (1 - .35f * body) + n4(N, P * 2.6f + seed).z * .035f;
    float dry = smoothstep(1.35f, 2.3f, g.x * .85f + n4(N, float2(P.x * .2f + seed, P.y * 2.6f)).y * .9f) * nearH;
    float gate = smoothstep(.25f, .7f, h * .55f + n4(N, float2(P.x * .5f, P.y * 7)).x * .5f);
    A *= 1 - .3f * dry * gate * (1 - Q);
    // The brush stops here, stroke by stroke.
    float ed = a.page.edge + .006f * n4(N, float2(P.x * .1f + seed, .3f)).x + .0013f * n4(N, float2(P.x * .6f, .7f + seed)).x, dd = ed - P.y;
    float k2 = smoothstep(-.0012f, .0022f, dd + h * .0012f);
    float str = n4(N, float2(P.x * .35f + seed * 2, P.y * 9)).x * .6f + h * .7f;
    float zone = smoothstep(.034f, 0.f, dd) * smoothstep(-.4f, 1.f, n4(N, float2(P.x * .22f + seed, .9f)).x);
    k2 *= 1 - zone * smoothstep(-.1f, .45f, str) * .95f;
    A *= k2 * (1 + .5f * exp(-pow((dd - .002f) / .0034f, 2.f)) * (1 - zone));
    float2 m = masked(a.page, N, P, 0);
    return laid(exp(-max(A * m.x * (1 + .35f * m.y), 0.f)), ground, k2 * m.x);
}

// MARK: 试色. Drops on a sheet; two that touch run into each other.

static float drop(constant Swatch &a, Tex N, int i, float2 p) {
    float4 b = four(a.blob, i); float R = b.z; float2 q = p - b.xy;
    if (length(q) > R * 1.75f + .05f) { return -1; }
    float s = b.w, t = a.form[i * 2];
    q = float2x2(cos(t), -sin(t), sin(t), cos(t)) * q; q.y *= a.form[i * 2 + 1];
    float4 n1 = n4(N, q * .1f / max(R, .09f) + s), n2 = n4(N, p * .55f + s * 1.7f), n3 = n4(N, p * 1.9f + s);
    float big = smoothstep(.02f, .1f, R);
    return (R - length(q)) + R * .046f * n1.x * big + (R * .016f * n2.x * big + min(R * .03f, .0022f) * n3.y) * smoothstep(.75f, 1.7f, n4(N, p * .31f + s * 2.3f).y) + R * .004f * n2.y * big;
}
fragment float4 pigmentSwatch(Point in [[stage_in]], constant Swatch &a [[buffer(0)]], Tex N [[texture(0)]]) {
    const float seed = a.page.seed; const int count = min(int(a.count), 40);
    float2 p = float2(in.v.x * (1 + 2 * a.spare) - a.spare, in.v.y * a.page.H);
    float m1 = -1, m2 = -1, sm = 0, f[40]; int w1 = -1;
    for (int i = 0; i < count; i++) {
        f[i] = drop(a, N, i, p);
        if (f[i] > m1) { m2 = m1; m1 = f[i]; w1 = i; } else if (f[i] > m2) { m2 = f[i]; }
        sm += exp(clamp(f[i], -.5f, .12f) * 95);
    }
    float water = max(m1, log(max(sm, 1e-9f)) / 95);
    float4 g = n4(N, p * float2(.5f, .62f) + seed), h = n4(N, p * float2(1.6f, 1.5f) - seed * 2);
    float3 A = 0; float tot = 0;
    for (int i = 0; i < count; i++) {
        if (f[i] < -.4f) { continue; }
        float4 b = four(a.blob, i); float R = b.z, o = i == w1 ? m2 : m1;
        float meet = smoothstep(-.03f, .03f, o) * smoothstep(-.03f, .03f, water), soft = mix(.011f, min(.13f, R * .75f), meet);
        float fin = (g.x * .05f + h.x * .02f + g.y * h.y * .013f) * meet * min(1.f, R * 5), m = smoothstep(-soft, soft, f[i] + .013f + fin);
        if (m <= 0) { continue; }
        float2 q = (p - b.xy) / R; float up = sat(.5f + .5f * q.y + .16f * n4(N, p * .33f + b.w).x);
        float d = .62f + .44f * up + .17f * n4(N, p * .24f / max(R * 2, .25f) + b.w * 2).y + .10f * g.y;
        d *= mix(1.f, .8f + .2f * smoothstep(.75f, 0.f, f[i] / R), smoothstep(.08f, .2f, R));
        A += -log(max(mix(three(a.hi, i), three(a.lo, i), smoothstep(.18f, .84f, up)), .002f)) * max(d, .12f) * m * 1.12f; tot += m;
    }
    return float4(A / max(1.f, .55f + .45f * tot), sat(.5f + water / .03f));
}
fragment float4 pigmentSwatchPrint(Point in [[stage_in]], constant Swatch &a [[buffer(0)]], constant float *ground [[buffer(1)]], Tex N [[texture(0)]], Tex S [[texture(1)]], Tex B [[texture(2)]]) {
    const float H = a.page.H, seed = a.page.seed;
    float2 P = float2(in.v.x * (1 + 2 * a.spare) - a.spare, in.v.y * H), q = in.v;
    float h = tooth(N, P); float4 f = n4(N, P * 1.3f + seed * .3f), g = n4(N, P * float2(.45f, .5f) + seed * .9f);
    float2 jj = (float2(f.x, f.y / H) * .0011f + float2(h, h / H) * .0006f) / float2(1 + 2 * a.spare, 1);
    float4 s = S.sample(held, q + jj), bl = B.sample(held, q + jj); float w = s.a; float3 A = s.rgb;
    float cov = smoothstep(.44f, .52f, w + h * .012f), L = dot(A, float3(.333f)), LB = dot(bl.rgb, float3(.333f));
    A *= 1 + clamp((L - LB) / (LB + .15f), -.5f, .7f) * .8f;
    float load = .55f + .45f * sat(.5f + g.x * .6f), line = smoothstep(.46f, .52f, w) * (1 - smoothstep(.55f, .72f, w)), wide = smoothstep(.5f, .62f, w) * (1 - smoothstep(.66f, 1.f, w));
    A *= 1 + (1.15f * line + .4f * wide) * load + .3f * cov * (1 - smoothstep(.72f, 1.02f, bl.a)); A += float3(.05f, .052f, .06f) * line * load;
    for (int i = 0; i < 6; i++) {
        float4 k = four(a.bloom, i); if (k.z <= 0) { continue; }
        float an = length((P - k.xy) * float2(1, 1.25f)); if (an > k.z * 2) { continue; }
        float4 a1 = n4(N, P * .8f / max(.4f, k.z * 4) + k.w), b2 = n4(N, P * 3.1f + k.w * 2);
        float R = k.z * (1 + .2f * a1.x + .075f * b2.y + .045f * n4(N, P * 7 + k.w).x), t = (an - R) / k.z;
        float inner = smoothstep(.01f, -.05f, t) * smoothstep(-1.5f, -.1f, t), ring = exp(-pow(t / .03f, 2.f)) * step(t, 0.f) + exp(-pow(t / .011f, 2.f)) * step(0.f, t);
        float gt = smoothstep(-.9f, .7f, n4(N, P * .7f + k.w * 2).x + .2f);
        A *= 1 - .27f * inner * gt; A *= 1 + ring * .42f * gt + smoothstep(0.f, .05f, t) * smoothstep(.45f, .05f, t) * .12f;
    }
    A *= 1 + (-h * .13f - n4(N, P * .9f + .2f).z * .04f + n4(N, P * 2.6f + seed).z * .045f);
    A *= 1 - .8f * smoothstep(.9f, 1.9f, g.y) * (1 - smoothstep(.6f, 1.f, w)) * smoothstep(.1f, .8f, h);
    float2 m = masked(a.page, N, P, a.spare);
    A = thin(max(A, 0.f) * cov * m.x * (1 + .35f * m.y));
    for (int i = 0; i < 4; i++) {
        float4 k = four(a.stain, i); if (k.z <= 0) { continue; }
        float an = length((P - k.xy) * float2(1, 1.06f)); if (an > k.z * 1.7f) { continue; }
        float R = k.z * (1 + .11f * n4(N, P * .3f + k.w).x) + .0016f * f.x, t = an - R;
        float ln = exp(-pow(t / .0016f, 2.f)) + .45f * exp(-pow((t + .006f) / .005f, 2.f)) * step(t, 0.f), gap = smoothstep(-1.1f, .5f, n4(N, P * .4f + k.w * 3).y);
        A += three(a.tint, i) * (ln * .3f * gap + .022f * smoothstep(.002f, -.004f, t)) * (1 - cov) * m.x;
    }
    return laid(exp(-A), ground, cov * m.x);
}

// MARK: 长影. Late light goes through each glass and lays its colour along the cloth.

/// What the drink dyes the light with, before it spreads.
fragment float4 pigmentDye(Point in [[stage_in]], Tex plate [[texture(0)]], Tex mask [[texture(1)]]) {
    float3 p = plate.sample(held, in.v).rgb, m = mask.sample(held, in.v).rgb;
    float w = max(m.g, m.b * .9f), hi = max(p.r, max(p.g, p.b)), lo = min(p.r, min(p.g, p.b));
    float a = w > .35f ? w * clamp(.10f + (hi - lo) * 2.2f, 0.f, 1.f) : 0.f;
    return float4(clamp(hi - (hi - p) * 1.18f, 0.f, 1.f) * a, a);
}
fragment float4 pigmentBody(Point in [[stage_in]], Tex mask [[texture(1)]]) {
    float3 m = mask.sample(held, in.v).rgb;
    return float4(max(m.r * .20f, max(m.g * .86f, m.b * .92f)), min(1.f, max(m.r, max(m.g, m.b)) * 1.6f), 0, 1);
}
fragment float4 pigmentFilm(Point in [[stage_in]], constant float *base [[buffer(0)]], Tex a [[texture(0)]], Tex b [[texture(1)]], Tex c [[texture(2)]], Tex d [[texture(3)]]) {
    float4 s = float4(base[0], base[1], base[2], 1) * .03f + a.sample(held, in.v) + b.sample(held, in.v) * .12f + c.sample(held, in.v) * .02f;
    float3 k = s.rgb / s.a; float lum = dot(k, float3(.3f, .59f, .11f)), lo = min(k.r, min(k.g, k.b));
    if (lum < .36f) { k += (.36f - lum) * (.8f + .5f * (k - lo)); }
    if (lum > .72f) { k = pow(k, 1 + (lum - .72f) * 4.2f) * (1 - (lum - .72f) * .10f); }
    return float4(clamp(k, .03f, 1.f), d.sample(held, in.v).r);
}
fragment float4 pigmentReach(Point in [[stage_in]], Tex a [[texture(0)]], Tex b [[texture(1)]], Tex c [[texture(2)]]) {
    return float4(a.sample(held, in.v).g, b.sample(held, in.v).g, c.sample(held, in.v).g, 1);
}

static float h1(float2 p) { p = fract(p * float2(123.34f, 456.21f)); p += dot(p, p + 45.32f); return fract(p.x * p.y); }
static float vn(float2 p) {
    float2 i = floor(p), f = fract(p); f = f * f * f * (f * (f * 6 - 15) + 10);
    return mix(mix(h1(i), h1(i + float2(1, 0)), f.x), mix(h1(i + float2(0, 1)), h1(i + 1), f.x), f.y);
}
struct Cast { float4 at [[position]]; float2 q; };
vertex Cast pigmentCast(uint i [[vertex_id]], constant Shade &a [[buffer(0)]]) {
    float2 q = mix(float2(a.box[0], a.box[1]), float2(a.box[2], a.box[3]), float2(i & 1, i >> 1));
    return { float4(q.x * 2 - 1, 1 - q.y / a.H * 2, 0, 1), q };
}
fragment float4 pigmentShade(Cast in [[stage_in]], constant Shade &a [[buffer(0)]], Tex T [[texture(0)]], Tex Q [[texture(1)]], Tex P [[texture(2)]]) {
    const float s = a.s, seed = a.seed;
    float2 r = in.q - float2(a.foot[0], a.foot[1]);
    float z = r.y / (a.K * s), stem = step(1e-4f, a.base), up = z;
    // The foot of a stem lies flat on the paper, so its shadow is no longer than the foot is; what that leaves goes to the stem.
    if (stem > 0 && z < a.neck) { float q = a.base * .34f; up = z < q ? z / .34f : a.base + (z - q) / (a.neck - q) * (a.neck - a.base); }
    float v = a.fy - up, b = (r.x - a.tn * r.y) / (s * (1 + .28f * max(z, 0.f) + stem * .12f * smoothstep(a.neck, a.neck + .22f, z)));
    if (z < -.05f || v < -.10f || abs(b) > .48f) { return 1; }
    float D = max(z, 0.f), t = clamp(z / a.hgt, 0.f, 1.f);
    // Rays through the drink bend and gather; where more light lands, less pigment stays.
    float4 pr = P.sample(held, float2(.5f, v));
    float R = clamp(pr.r * .45f, .006f, .33f), S = pr.g, RR = R * 1.05f, w = .006f + .030f * D, I = 0, pl = 0, pe = 0, ph = 0;
    const int M = 40;
    if (S > .02f && abs(b) < RR * 1.6f) {
        for (int i = 0; i <= M; i++) {
            float h = mix(-RR, RR, float(i) / M), x = h / R;
            float n1 = vn(float2(h * 15 + seed, z * 8 + seed * 1.7f)) - .5f, n2 = vn(float2(h * 34 + seed * 3, z * 15)) - .5f;
            float land = h - (a.soft * h * (1 + .7f * x * x) + a.rough * (.085f * n1 + .04f * n2)) * D * S, er = tanh(clamp((b - land) / w * 1.2f, -9.f, 9.f));
            if (i > 0) { float d = land - pl, m = (b - .5f * (land + pl)) / w; I += abs(d) < .12f * w ? exp(-m * m) * .5642f * (h - ph) / w : (h - ph) / abs(d) * .5f * abs(pe - er); }
            pl = land; pe = er; ph = h;
        }
    } else { I = 1; }
    float2 g = float2(b * 8, z * 4.5f) + seed; float a1 = vn(g) - .5f, a2 = vn(g * 3.1f + 7) - .5f, a3 = vn(g * 7.3f + 3) - .5f;
    float still = 1 - .75f * stem * (1 - S);
    float2 u = float2(a.cx + b + (a1 * .020f + a2 * .008f + a3 * .003f) * still, max(0.f, v + (a2 * .014f + a1 * .010f) * still));
    float4 pig = T.sample(held, u); float3 e = Q.sample(held, u).rgb;
    float lost = smoothstep(-.12f, .30f, vn(g * .55f + 11) - .42f) * still, k = .035f + a.px + .16f * D * .6f + .20f * lost * t;
    float in_ = smoothstep(.5f - k, .5f + k, e.r) * smoothstep(-.10f, -.005f, v) * smoothstep(-.045f, .004f, z);
    float pool = (1 - smoothstep(.52f, .90f, e.g + a3 * .10f)) * (1 - .75f * lost) * smoothstep(.5f - k, .62f + k, e.r);
    float line = smoothstep(.40f, .58f, e.r) * (1 - smoothstep(.66f, .98f, e.r)) * (1 - .8f * lost), body = .44f + .16f * a1 + .10f * a2;
    float open = mix(1.f, mix(1.08f, .44f, smoothstep(.45f, 2.f, I)), S), flow = mix(.80f, 1.16f, smoothstep(.15f, 1.f, t));
    float back = smoothstep(.02f, 0.f, abs(vn(g * .8f + 21) - .56f)) * .16f * S;
    float dn = pig.a * (body * open + .58f * pool + .70f * line + back) * flow + .10f * line * in_;
    // Empty glass is hardly a shadow, but its edges are: two lines up the stem, a line round the foot and a ring for the rim.
    dn += stem * (1 - S) * .30f * smoothstep(.36f, .52f, e.r) * (1 - smoothstep(.62f, .95f, e.r)) * in_;
    float mouth = max(pr.a * .45f, .02f), ring = length(float2(b / mouth, (up - a.fy + pr.b) / (mouth * .26f))) - 1;
    dn += stem * .26f * exp(-ring * ring / .006f) * in_;
    float nm = smoothstep(a.name[0] - .05f, a.name[0] + .02f, z) * smoothstep(a.name[1] + .05f, a.name[1] - .02f, z) * exp(-pow(abs(b) / (a.name[2] * 1.25f + .03f), 3.f));
    dn *= 1 - .50f * nm; dn = dn * in_ + pig.a * .10f * e.b * (1 - in_) * lost;
    return float4(pow(max(pig.rgb, .002f), dn * 1.42f), 1);
}
fragment float4 pigmentCloth(Point in [[stage_in]], constant float *a [[buffer(0)]], Tex L [[texture(0)]]) {
    float2 q = float2(in.v.x, in.v.y * a[0]), g = q * 300; float3 I = L.sample(held, in.v).rgb;
    float bite = (vn(g) + vn(g * .47f + 9) + vn(g * 2.1f + 4) * .6f) / 2.6f - .5f;
    return film(pow(I, 1 + bite * .55f));
}

// MARK: 合影. A washed wall with the window on it, a table, and what the glasses throw across it.

fragment float4 pigmentRoom(Point in [[stage_in]], constant Room &a [[buffer(0)]], Tex N [[texture(0)]], Tex S [[texture(1)]]) {
    float X = in.v.x, y = in.v.y * a.H; float2 p = float2(X, y);
    float4 n = n4(N, p * .16f + a.seed), m = n4(N, p * .62f + a.seed * 1.7f), k = n4(N, p * 2.1f + a.seed);
    float v1 = n.x * .5f, v2 = m.y * .5f, v3 = k.z * .5f, v4 = tooth(N, p) * .5f;
    const bool night = a.night > .5f; const float3 pig = three(a.pig, 0), paper = three(a.paper, 0), lamp = three(a.lamp, 0);
    float d0 = min(min(X, 1 - X), y) - a.trim + v1 * .006f + v2 * .003f + v3 * .0006f, on = a.trim > 0 ? smoothstep(-.0004f, .0018f, d0) : 1.f;
    float3 c = paper; float e = (a.hz - y) + v1 * .007f + v2 * .0035f + v3 * .0007f, yy = y / a.hz, tx = a.dir > 0 ? X : 1 - X;
    if (e > -.003f) {
        float in_ = sat((e + .002f) / .0035f), xx = tx + (yy - a.y0) * a.sl + v1 * .006f + v2 * .004f - a.x0 - (night ? 0.f : a.sl * .35f);
        float soft = night ? .075f : .012f, bw = a.w / a.bars - (a.bars > 1 ? a.gap / 2 : 0.f), wx = 0;
        for (int z = 0; z < int(a.bars); z++) { float p0 = z * (bw + a.gap); wx += smoothstep(p0, p0 + soft, xx) * (1 - smoothstep(p0 + bw - soft, p0 + bw, xx)); }
        float lit = sat(wx) * smoothstep(a.y0, a.y0 + (night ? .22f : .015f), yy + v2 * .006f) * (1 - smoothstep(a.y1 - (night ? .05f : .06f), a.y1, yy + v1 * .03f));
        float pool = exp(-e * e / .00005f) * (night ? .05f : .22f);
        float de = in_ * clamp((night ? .93f + .07f * (1 - yy) : .70f + .32f * (1 - yy) + tx * .10f) * (night ? .95f + v1 * .09f + v2 * .05f : .84f + v1 * .17f + v2 * .07f)
                               * (1 - lit * (night ? .16f : .42f)) + pool + (a.trim > 0 ? .24f * exp(-pow((d0 - .001f) / .0028f, 2.f)) : 0.f) + v3 * .026f + v4 * .018f, 0.f, night ? 1.06f : 1.3f) * on;
        c *= 1 - (1 - pig) * de;
        float w = night ? in_ * clamp(lit * .42f + exp(-pow((tx - .45f) / .55f, 2.f) - pow((yy - 1) / .55f, 2.f)) * .20f, 0.f, .6f) : in_ * lit * .16f;
        c = mix(c, lamp, w * on);
    } else if (night) { c = mix(c, lamp, sat(1 - (y - a.hz) / (a.H - a.hz) * 1.25f) * .10f * on); }
    float2 d = float2(v1 * .008f + v2 * .003f, (v1 * .004f + v2 * .0015f) / a.H);
    float fade = smoothstep(0.f, .05f, a.H - y) * (a.trim > 0 ? smoothstep(a.trim * .5f, a.trim + .10f, min(X, 1 - X) + v1 * .01f) : 1.f);
    c *= 1 - (1 - S.sample(held, in.v + d).rgb) * (1 + v3 * .05f + v1 * .10f) * fade;
    return film(c / max(paper, .01f));
}

// MARK: 彩窗. Two loose grids of points: large pieces for the wall, small ones inside a glass, and lead wherever two meet.

struct Pieces { float gap; int2 size; Tex at, ink; };
/// The nearest piece to `p`, how much further the next one is, and a number of its own.
static float3 piece(Pieces g, float2 p, thread float2 &gap, thread float &own) {
    int2 here = int2(floor(p / g.gap)) + 1, best = 0; float a = 1e9f, b = 1e9f;
    for (int v = -1; v <= 1; v++) { for (int u = -1; u <= 1; u++) {
        int2 cell = clamp(here + int2(u, v), int2(0), g.size - 1);
        float e = distance(p, g.at.read(uint2(cell)).xy);
        if (e < a) { b = a; a = e; best = cell; } else if (e < b) { b = e; }
    } }
    gap = float2(b - a, g.gap); own = h1(float2(best) + .5f);
    return g.ink.read(uint2(best)).rgb;
}
fragment float4 pigmentLead(Point in [[stage_in]], constant float *a [[buffer(0)]], Tex cups [[texture(0)]],
                            Tex bigAt [[texture(1)]], Tex bigInk [[texture(2)]], Tex smallAt [[texture(3)]], Tex smallInk [[texture(4)]]) {
    const float unit = 1 / 1080.f, rim = 4.2f * a[8] * unit; float3 sum = 0;
    Pieces big{a[2], int2(a[3], a[4]), bigAt, bigInk}, small{a[5], int2(a[6], a[7]), smallAt, smallInk};
    for (int k = 0; k < 4; k++) {
        float2 p = float2(in.v.x, in.v.y * a[0]) + (float2(k & 1, k >> 1) - .5f) * .5f * a[1];
        auto cup = [&](float2 d) { return cups.sample(held, (p + d) / float2(1, a[0])).a > .16f; };
        bool inside = cup(0), edge = cup(float2(rim, 0)) != cup(float2(-rim, 0)) || cup(float2(0, rim)) != cup(float2(0, -rim));
        float2 gap; float own; float3 c = piece(inside ? small : big, p, gap, own);
        float bar = edge ? 0.f : smoothstep((inside ? 2 : 4) * a[8] * unit, (inside ? 4 : 7) * a[8] * unit, gap.x);
        float2 q = p * 1080;
        // Blown and then rolled flat, every piece keeps the pull of it: long bent streaks, in each its own way.
        float turn = own * 2.4f - 1.9f; float2 r = float2(cos(turn) * q.x + sin(turn) * q.y, cos(turn) * q.y - sin(turn) * q.x) + own * 400;
        r.y += 9 * vn(r / 70); float pull = vn(float2(r.x / 110, r.y / 15)) * .6f + vn(float2(r.x / 60, r.y / 5) + 31) * .4f;
        c = c * (.78f + .22f * vn(r / 46) + .28f * pull) + clamp(gap.x / gap.y, 0.f, 1.f) * .077f;
        sum += mix(float3(24, 22, 26) / 255, clamp(c, 0.f, 1.f), bar);
    }
    return float4(sum / 4, 1);
}
