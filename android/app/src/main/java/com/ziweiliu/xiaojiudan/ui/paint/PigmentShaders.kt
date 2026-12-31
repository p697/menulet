package com.ziweiliu.xiaojiudan.ui.paint

/**
 * The paint on a printed menu, from the approved prints (iOS `Pigment.metal`). Colour is laid as absorbance, runs while the
 * page is wet, then dries into the paper: pigment gathers at the edges, water pushes it back, and the tooth of the sheet
 * shows where the brush was dry. Every page comes out as ink on clear film, so it sits on any paper.
 */
internal object PigmentShaders {
    /** Row 0 of every texture is the top of the page, so nothing is ever turned over. */
    const val PAGE = """#version 300 es
out vec2 v;
void main() { v = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2)); gl_Position = vec4(v * 2. - 1., 0., 1.); }
"""

    /** `COARSE` is for graphics without half-float targets: signed noise and deep pigment are packed into eight bits. */
    fun fragment(body: String, coarse: Boolean) = "#version 300 es\n" + (if (coarse) "#define COARSE\n" else "") + HEAD + body

    private const val HEAD = """precision highp float; precision highp int; precision highp sampler2D;
in vec2 v; out vec4 o;
uniform sampler2D N, S, B;
#ifdef COARSE
vec4 n4(vec2 p) { return (textureLod(N, p, 0.) - .5) * 5.; }
vec4 wet(sampler2D t, vec2 p) { vec4 c = textureLod(t, p, 0.); return vec4(c.rgb * c.rgb * 7., c.a); }
vec4 lay(vec4 c) { return vec4(sqrt(clamp(c.rgb / 7., 0., 1.)), c.a); }
#else
vec4 n4(vec2 p) { return textureLod(N, p, 0.); }
vec4 wet(sampler2D t, vec2 p) { return textureLod(t, p, 0.); }
vec4 lay(vec4 c) { return c; }
#endif
float sat(float x) { return clamp(x, 0., 1.); }
float sq(float x) { return x * x; }
float mean(vec3 c) { return dot(c, vec3(.333)); }
/// Paint never closes completely: a very heavy layer is held back.
vec3 thin(vec3 A) { A = max(A, 0.); float m = min(A.r, min(A.g, A.b)) + 1e-4; return A * (1.9 * (1. - exp(-m / 1.9)) / m); }
/// Takes the white out of a colour seen on white paper and leaves the ink alone, premultiplied.
vec4 film(vec3 c) { c = clamp(c, 0., 1.); float a = 1. - min(c.r, min(c.g, c.b)); return vec4(c - (1. - a), a); }
/// `ground` is the colour laid under the paint, and whether there is any. Where the paint stops, so does the ground.
uniform vec4 ground;
vec4 laid(vec3 c, float cover) {
    if (ground.w < .5) return film(c);
    cover = sat(cover); return vec4(clamp(c, 0., 1.) * ground.rgb * cover, cover);
}
float tooth(vec2 p) { return n4(p * 1.55).w * .62 + n4(p.yx * 2.3 + .37).w * .4 + n4(p * .7).z * .3; }
"""

    /** Height, seed, horizon, count; then where the paint and the sheet end, and how far the paint keeps from the sides and the head. */
    private const val SHEET = """uniform vec4 page, trim;
/// The masked edge of a painting that lies on more of its own paper: x keeps the paint, y is the darker line it dries to.
vec2 masked(vec2 p, float spare) {
    if (trim.z <= 0. && trim.w <= 0.) return vec2(1, 0);
    float d = 1.;
    if (trim.z > 0.) d = min(p.x, 1. - p.x) + spare - trim.z;
    if (trim.w > 0.) d = min(d, p.y - trim.w);
    d += n4(p * .16 + page.y).x * .003 + n4(p * .62 - page.y).y * .0015 + n4(p * 2.1).z * .0004;
    float k = d - .001;
    return vec2(smoothstep(-.0004, .0018, d), exp(-k * k / .0000078));
}
"""
    private const val CALM = SHEET + """uniform vec4 calm[16]; uniform vec2 dose[16];
/// The paint keeps still around a name.
float quiet(vec2 p) {
    float q = 0.;
    for (int i = 0; i < int(page.w); i++) { vec2 d = max(abs(p - calm[i].xy) - calm[i].zw, 0.); q = max(q, exp(-dot(d, d) / .0022)); }
    return q;
}
"""

    /** Four tiling fields: slow cloud, slow cloud, grain, tooth. */
    const val NOISE = """uniform sampler2D lattice;
float cell(int i) { return texelFetch(lattice, ivec2(i, 0), 0).r; }
vec2 corner(int a, int b, int p, int seed) {
    int k = int(cell(512 + ((int(cell(512 + ((int(cell(512 + ((a % p) & 255))) + (b % p)) & 1023))) + seed) & 1023)));
    return vec2(cell(k * 2), cell(k * 2 + 1));
}
float octave(vec2 at, int p, float amp, int seed) {
    vec2 f = at * float(p); ivec2 i = ivec2(floor(f)); vec2 t = f - floor(f);
    vec2 u = t * t * t * (t * (t * 6. - 15.) + 10.);
    vec2 a = corner(i.x, i.y, p, seed), b = corner(i.x + 1, i.y, p, seed), c = corner(i.x, i.y + 1, p, seed), d = corner(i.x + 1, i.y + 1, p, seed);
    float q = mix(dot(a, t), dot(b, t - vec2(1, 0)), u.x), z = mix(dot(c, t - vec2(0, 1)), dot(d, t - 1.), u.x);
    return mix(q, z, u.y) * amp;
}
void main() {
    vec2 at = (gl_FragCoord.xy - .5) / 512.;
    vec4 c = vec4(0); float A = 1., Z = 1.;
    for (int k = 0; k < 6; k++) {
        int p = min(256, 8 << k);
        c.x += octave(at, p, A, k * 7); c.y += octave(at, p, Z, k * 7 + 90);
        A *= .56; Z *= .6;
    }
    c.z = octave(at, 32, 1., 31) + octave(at, 64, .7, 37) + octave(at, 128, .5, 41);
    c.w = octave(at, 96, .6, 51) + octave(at, 170, 1., 57) + octave(at, 256, .7, 61);
    o = c / vec4(.27267, .26516, .27788, .29202);
#ifdef COARSE
    o = o / 5. + .5;
#endif
}
"""

    const val RUN = SHEET + """uniform vec2 px; uniform vec3 flow; uniform float wide;
void main() {
    vec2 p = vec2(v.x * wide - (wide - 1.) * .5, v.y * page.x); const float e = .004;
    vec2 q = p * vec2(.42, .55) + page.y;
    vec4 c = n4(q), cx = n4(q + vec2(e, 0)), cy = n4(q + vec2(0, e)), f = n4(p * vec2(1.5, 1.1) - page.y);
    float w = textureLod(S, v, 0.).a;
    vec2 cu = vec2(cy.x - c.x, -(cx.x - c.x)) / e * .05 + vec2(f.x * .25, f.y * .55 + .22);
    float keep = smoothstep(0., .03, abs(p.y - page.z));
    vec2 d = cu * flow.x * w * keep * vec2(flow.y / wide, flow.z / page.x);
    vec4 s = wet(S, v - d);
    vec4 g = (wet(S, v - d + vec2(px.x, 0)) + wet(S, v - d - vec2(px.x, 0)) + wet(S, v - d + vec2(0, px.y)) + wet(S, v - d - vec2(0, px.y))) * .25;
    o = lay(vec4(mix(s.rgb, g.rgb, .7 * w * keep), w));
}
"""

    /** dx, dy, sigma in taps. */
    const val BLUR = """uniform vec3 tap;
void main() {
    vec4 c = vec4(0); float t = 0.; int R = int(ceil(tap.z * 2.6));
    for (int i = -R; i <= R; i++) { float w = exp(-float(i * i) / (2. * tap.z * tap.z)); c += textureLod(S, v + tap.xy * float(i), 0.) * w; t += w; }
    o = c / t;
}
"""

    /** 晚霞. Every drink is one band of a wet sky; the darkest cool ones are the sea. `band`: top, overlap, tilt, two tones. */
    const val DUSK = CALM + """uniform vec4 band[17]; uniform vec3 hi[16], lo[16]; uniform vec3 sun;
float touch(vec2 p) {
    float t = 1.;
    for (int i = 0; i < int(page.w); i++) { vec2 d = max(abs(p - calm[i].xy) - calm[i].zw, 0.); t *= 1. + dose[i].y * exp(-dot(d, d) / .0016); }
    return t;
}
void main() {
    float H = page.x, seed = page.y, hz = page.z, x = v.x, y = v.y * H; int n = int(page.w);
    vec2 p = vec2(x, y);
    vec3 A = vec3(0);
    float q = (hz - y) / hz, z = 1. / (max(q, 0.) + .13);
    vec4 w = n4(p * vec2(.16, .2) + seed * .13);
    vec2 cp = vec2((x - .5) * (.035 + .022 * z) + seed * .37, z * .15 + seed * .71) + w.xy * .008;
    float c1 = n4(cp).x + .45 * n4(cp * 2.7 + .3).y;
    float c2 = n4(cp + vec2(.004, -.014)).x + .45 * n4(cp * 2.7 + vec2(.31, .26)).y;
    float sky = smoothstep(-.004, .02, hz - y), Q = quiet(p);
    float cloud = smoothstep(.35, 1.5, c1) * sky * (1. - .8 * Q), under = smoothstep(.2, 1.5, c2) * (1. - cloud) * sky * (1. - .7 * Q);
    float glow = exp(-sq(max(hz - y, 0.) / (hz * .2))) * sky;
    for (int i = 0; i < n; i++) {
        float t0 = band[i].x, t1 = band[i + 1].x, h = t1 - t0;
        if (y < t0 - .22 || y > t1 + .22) continue;
        float s = float(i) * 3.71 + seed * 9., s1 = s + 3.71;
        bool H0 = abs(t0 - hz) < 1e-4 && i > 0, H1 = abs(t1 - hz) < 1e-4;
        vec4 e = n4(vec2(x * .13 + s * .17, y * .22 + s * .31)), f = n4(vec2(x * .6 + s * .23, y * 1.1 + s * .7));
        vec4 k = n4(vec2(x * .21 - s * .41, y * .06 + s * .13));
        vec4 e1 = n4(vec2(x * .13 + s1 * .17, y * .22 + s1 * .31)), f1 = n4(vec2(x * .6 + s1 * .23, y * 1.1 + s1 * .7));
        float sw = (1. - .86 * Q) * smoothstep(.12, 1., x + .05 * e.x);
        float am = min(h, .17) * (1. - .6 * Q);
        float up = (e.x * .16 + f.x * .03 + f.z * .006) * am + band[i].z * sw, dn = (e1.x * .16 + f1.x * .03 + f1.z * .006) * am + band[i + 1].z * sw;
        float damp = smoothstep(-.5, .9, k.z * .4 + e.y * .8);
        float sT = mix(.0035, .2 * am, damp), sB = mix(.003, .24 * am, 1. - damp * .8);
        float ov = band[i].y * am, ov2 = band[i + 1].y * am;
        if (H0) { up = f.x * .0009; sT = .0022; ov = 0.; }
        if (H1) { dn = f.y * .0009; sB = .0022; ov2 = 0.; }
        float m = (i == 0 ? 1. : smoothstep(-sT, sT, y - t0 + ov - up)) * (i == n - 1 ? 1. : smoothstep(-sB, sB, t1 + ov2 + dn - y));
        float u = sat((y - t0) / h + e.x * .1);
        vec3 col = mix(hi[i], lo[i], mix(smoothstep(.08, .92, u), smoothstep(.04, .4, u), band[i].w));
        float st = n4(vec2(x * .1 + s, y * 1.9 + s * .3)).x * .5 + n4(vec2(x * .22 - s, y * 4.6)).y * .3;
        float d = 1. + (.17 * e.x + .13 * st) * (1. - .5 * Q) + .2 * (u - .45);
        A += -log(max(col, .002)) * d * m * dose[i].x;
    }
    A *= 1. - cloud * .34; A *= 1. + under * .34; A *= 1. - glow * (.2 + .3 * sun.z);
    vec2 sd = vec2((x - sun.x) / .3 + w.x * .12, (y - sun.y) / .052 + c1 * .3 + w.y * .2), s2 = sd * vec2(.5, .36);
    A *= 1. - sky * (1. - .6 * Q) * max(.985 * smoothstep(.12, .62, exp(-dot(sd, sd) * .9)), .45 * exp(-dot(s2, s2)));
    A *= 1. + sun.z * .42 * pow(max(q, 0.), 1.5) * sky;
    float r = (y - hz) / (H - hz);
    if (r > 0.) {
        float zz = 1. / (r + .09);
        vec4 g = n4(vec2((x - .5) * .05 * zz + seed, zz * .33 + seed * .5)), g2 = n4(vec2((x - .5) * .11 * zz - seed, zz * .9));
        float path = exp(-sq((x - sun.x - .04 * g.x) / (.07 + .13 * r))), gl = smoothstep(.5, 1.2, g2.x * .8 + g.y * .4 + .3 - r * .4) * path;
        A *= 1. - .66 * gl * smoothstep(0., .03, r) * (1. - .75 * Q); A *= 1. + .16 * g.x + .16 * r; A *= 1. + .45 * exp(-sq(r / .035));
    }
    o = lay(vec4(thin(A * touch(p)), sat(.5 + .45 * w.y) * (1. - .5 * Q)));
}
"""

    const val DUSK_PRINT = CALM + """uniform vec4 bloom[6];
void main() {
    float H = page.x, seed = page.y, hz = page.z;
    vec2 P = vec2(v.x, v.y * trim.y);
    float h = tooth(P), Q = quiet(P);
    vec2 q = vec2(P.x, P.y / H);
    vec4 f = n4(P * 1.3 + seed * .3), g = n4(P * vec2(.35, .4) + seed * .9);
    float nearH = smoothstep(0., .012, abs(P.y - hz));
    vec2 j = vec2(f.x * .0016 + h * .0007, f.y * .0016 / H + h * .0006 / H) * mix(.25, 1., nearH);
    vec3 A = wet(S, q + j).rgb, Bl = wet(B, q + j).rgb;
    float L = mean(A), LB = mean(Bl), rim = clamp((L - LB) / (LB + .12), -.6, .9);
    A *= 1. + rim * (.55 + .5 * smoothstep(-.3, 1., g.y));
    for (int i = 0; i < 6; i++) {
        vec4 k = bloom[i]; if (k.z <= 0.) continue;
        vec2 d = (P - k.xy) * vec2(1, 1.9); float an = length(d); if (an > k.z * 2.) continue;
        vec4 b1 = n4(P * 1.1 + k.w), b2 = n4(P * 3.1 + k.w * 2.);
        float R = k.z * (1. + .3 * b1.x + .09 * b2.y + .05 * n4(P * 7. + k.w).x), t = (an - R) / k.z;
        float inner = smoothstep(.01, -.04, t) * smoothstep(-1.15, -.12, t);
        float ring = exp(-sq(t / .035)) * step(t, 0.) + exp(-sq(t / .012)) * step(0., t), fea = smoothstep(-.6, 0., t) * smoothstep(.02, 0., t);
        A *= 1. - .27 * inner; A *= 1. + ring * .42 + fea * .12 * b2.x;
    }
    float body = sat(LB * 1.6);
    A *= 1. + (-h * .12 - n4(P * .9 + .2).z * .035) * (1. - .35 * body) + n4(P * 2.6 + seed).z * .035;
    float dry = smoothstep(1.35, 2.3, g.x * .85 + n4(vec2(P.x * .2 + seed, P.y * 2.6)).y * .9) * nearH;
    float gate = smoothstep(.25, .7, h * .55 + n4(vec2(P.x * .5, P.y * 7.)).x * .5);
    A *= 1. - .3 * dry * gate * (1. - Q);
    // The brush stops here, stroke by stroke.
    float ed = trim.x + .006 * n4(vec2(P.x * .1 + seed, .3)).x + .0013 * n4(vec2(P.x * .6, .7 + seed)).x, dd = ed - P.y;
    float k2 = smoothstep(-.0012, .0022, dd + h * .0012);
    float str = n4(vec2(P.x * .35 + seed * 2., P.y * 9.)).x * .6 + h * .7;
    float zone = smoothstep(.034, 0., dd) * smoothstep(-.4, 1., n4(vec2(P.x * .22 + seed, .9)).x);
    k2 *= 1. - zone * smoothstep(-.1, .45, str) * .95;
    A *= k2 * (1. + .5 * exp(-sq((dd - .002) / .0034)) * (1. - zone));
    vec2 m = masked(P, 0.);
    o = laid(exp(-max(A * m.x * (1. + .35 * m.y), 0.)), k2 * m.x);
}
"""

    /** 试色. Drops on a sheet; two that touch run into each other. `hi` and `lo` also carry each drop's turn and squash. */
    const val SWATCH = SHEET + """uniform float spare; uniform int count; uniform vec4 blob[40], hi[40], lo[40];
float drop(int i, vec2 p) {
    vec4 b = blob[i]; float R = b.z; vec2 q = p - b.xy;
    if (length(q) > R * 1.75 + .05) return -1.;
    float s = b.w, t = hi[i].w;
    q = mat2(cos(t), -sin(t), sin(t), cos(t)) * q; q.y *= lo[i].w;
    vec4 n1 = n4(q * .1 / max(R, .09) + s), n2 = n4(p * .55 + s * 1.7), n3 = n4(p * 1.9 + s);
    float big = smoothstep(.02, .1, R);
    return (R - length(q)) + R * .046 * n1.x * big + (R * .016 * n2.x * big + min(R * .03, .0022) * n3.y) * smoothstep(.75, 1.7, n4(p * .31 + s * 2.3).y) + R * .004 * n2.y * big;
}
void main() {
    float seed = page.y;
    vec2 p = vec2(v.x * (1. + 2. * spare) - spare, v.y * page.x);
    float m1 = -1., m2 = -1., sm = 0., f[40]; int w1 = -1;
    for (int i = 0; i < count; i++) {
        f[i] = drop(i, p);
        if (f[i] > m1) { m2 = m1; m1 = f[i]; w1 = i; } else if (f[i] > m2) { m2 = f[i]; }
        sm += exp(clamp(f[i], -.5, .12) * 95.);
    }
    float water = max(m1, log(max(sm, 1e-9)) / 95.);
    vec4 g = n4(p * vec2(.5, .62) + seed), h = n4(p * vec2(1.6, 1.5) - seed * 2.);
    vec3 A = vec3(0); float tot = 0.;
    for (int i = 0; i < count; i++) {
        if (f[i] < -.4) continue;
        vec4 b = blob[i]; float R = b.z, other = i == w1 ? m2 : m1;
        float meet = smoothstep(-.03, .03, other) * smoothstep(-.03, .03, water), soft = mix(.011, min(.13, R * .75), meet);
        float fin = (g.x * .05 + h.x * .02 + g.y * h.y * .013) * meet * min(1., R * 5.), m = smoothstep(-soft, soft, f[i] + .013 + fin);
        if (m <= 0.) continue;
        vec2 q = (p - b.xy) / R; float up = sat(.5 + .5 * q.y + .16 * n4(p * .33 + b.w).x);
        float d = .62 + .44 * up + .17 * n4(p * .24 / max(R * 2., .25) + b.w * 2.).y + .10 * g.y;
        d *= mix(1., .8 + .2 * smoothstep(.75, 0., f[i] / R), smoothstep(.08, .2, R));
        A += -log(max(mix(hi[i].rgb, lo[i].rgb, smoothstep(.18, .84, up)), .002)) * max(d, .12) * m * 1.12; tot += m;
    }
    o = lay(vec4(A / max(1., .55 + .45 * tot), sat(.5 + water / .03)));
}
"""

    const val SWATCH_PRINT = SHEET + """uniform float spare; uniform vec4 bloom[6], stain[4]; uniform vec3 tint[4];
void main() {
    float H = page.x, seed = page.y;
    vec2 P = vec2(v.x * (1. + 2. * spare) - spare, v.y * H), q = v;
    float h = tooth(P); vec4 f = n4(P * 1.3 + seed * .3), g = n4(P * vec2(.45, .5) + seed * .9);
    vec2 jj = (vec2(f.x, f.y / H) * .0011 + vec2(h, h / H) * .0006) / vec2(1. + 2. * spare, 1);
    vec4 s = wet(S, q + jj), bl = wet(B, q + jj); float w = s.a; vec3 A = s.rgb;
    float cov = smoothstep(.44, .52, w + h * .012), L = mean(A), LB = mean(bl.rgb);
    A *= 1. + clamp((L - LB) / (LB + .15), -.5, .7) * .8;
    float load = .55 + .45 * sat(.5 + g.x * .6), line = smoothstep(.46, .52, w) * (1. - smoothstep(.55, .72, w)), wide = smoothstep(.5, .62, w) * (1. - smoothstep(.66, 1., w));
    A *= 1. + (1.15 * line + .4 * wide) * load + .3 * cov * (1. - smoothstep(.72, 1.02, bl.a)); A += vec3(.05, .052, .06) * line * load;
    for (int i = 0; i < 6; i++) {
        vec4 k = bloom[i]; if (k.z <= 0.) continue;
        float an = length((P - k.xy) * vec2(1, 1.25)); if (an > k.z * 2.) continue;
        vec4 a1 = n4(P * .8 / max(.4, k.z * 4.) + k.w), b2 = n4(P * 3.1 + k.w * 2.);
        float R = k.z * (1. + .2 * a1.x + .075 * b2.y + .045 * n4(P * 7. + k.w).x), t = (an - R) / k.z;
        float inner = smoothstep(.01, -.05, t) * smoothstep(-1.5, -.1, t), ring = exp(-sq(t / .03)) * step(t, 0.) + exp(-sq(t / .011)) * step(0., t);
        float gt = smoothstep(-.9, .7, n4(P * .7 + k.w * 2.).x + .2);
        A *= 1. - .27 * inner * gt; A *= 1. + ring * .42 * gt + smoothstep(0., .05, t) * smoothstep(.45, .05, t) * .12;
    }
    A *= 1. + (-h * .13 - n4(P * .9 + .2).z * .04 + n4(P * 2.6 + seed).z * .045);
    A *= 1. - .8 * smoothstep(.9, 1.9, g.y) * (1. - smoothstep(.6, 1., w)) * smoothstep(.1, .8, h);
    vec2 m = masked(P, spare);
    A = thin(max(A, 0.) * cov * m.x * (1. + .35 * m.y));
    for (int i = 0; i < 4; i++) {
        vec4 k = stain[i]; if (k.z <= 0.) continue;
        float an = length((P - k.xy) * vec2(1, 1.06)); if (an > k.z * 1.7) continue;
        float R = k.z * (1. + .11 * n4(P * .3 + k.w).x) + .0016 * f.x, t = an - R;
        float ln = exp(-sq(t / .0016)) + .45 * exp(-sq((t + .006) / .005)) * step(t, 0.), gap = smoothstep(-1.1, .5, n4(P * .4 + k.w * 3.).y);
        A += tint[i] * (ln * .3 * gap + .022 * smoothstep(.002, -.004, t)) * (1. - cov) * m.x;
    }
    o = laid(exp(-A), cov * m.x);
}
"""

    // 长影. Late light goes through each glass and lays its colour along the cloth.

    /** What the drink dyes the light with, before it spreads. */
    const val DYE = """void main() {
    vec3 p = textureLod(S, v, 0.).rgb, m = textureLod(B, v, 0.).rgb;
    float w = max(m.g, m.b * .9), top = max(p.r, max(p.g, p.b)), low = min(p.r, min(p.g, p.b));
    float a = w > .35 ? w * clamp(.10 + (top - low) * 2.2, 0., 1.) : 0.;
    o = vec4(clamp(top - (top - p) * 1.18, 0., 1.) * a, a);
}
"""
    const val BODY = """void main() {
    vec3 m = textureLod(B, v, 0.).rgb;
    o = vec4(max(m.r * .20, max(m.g * .86, m.b * .92)), min(1., max(m.r, max(m.g, m.b)) * 1.6), 0., 1.);
}
"""
    const val FILM = """uniform vec3 base; uniform sampler2D T, D;
void main() {
    vec4 s = vec4(base, 1.) * .03 + textureLod(S, v, 0.) + textureLod(B, v, 0.) * .12 + textureLod(T, v, 0.) * .02;
    vec3 k = s.rgb / s.a; float lum = dot(k, vec3(.3, .59, .11)), low = min(k.r, min(k.g, k.b));
    if (lum < .36) k += (.36 - lum) * (.8 + .5 * (k - low));
    if (lum > .72) k = pow(max(k, 0.), vec3(1. + (lum - .72) * 4.2)) * (1. - (lum - .72) * .10);
    o = vec4(clamp(k, .03, 1.), textureLod(D, v, 0.).r);
}
"""
    const val REACH = """uniform sampler2D T;
void main() { o = vec4(textureLod(S, v, 0.).g, textureLod(B, v, 0.).g, textureLod(T, v, 0.).g, 1.); }
"""
    private const val VALUE = """float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
    vec2 i = floor(p), f = fract(p); f = f * f * f * (f * (f * 6. - 15.) + 10.);
    return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + 1.), f.x), f.y);
}
"""

    /** A strip of the page, in page widths: `box`, on a page `tall` high. */
    const val STRIP = """#version 300 es
uniform vec4 box; uniform float tall; out vec2 v;
void main() { v = mix(box.xy, box.zw, vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1))); gl_Position = vec4(v.x * 2. - 1., v.y / tall * 2. - 1., 0., 1.); }
"""

    /** `a`: foot, name range; `b`: name width, softness, size, stretch; `c`: lean, middle, foot row, seed; `d`: roughness, pixel, glass height; `cup`: how deep a stem's foot is
     *  and where its bowl begins, both nothing for a tumbler, then the row of the rim and half its width. */
    const val SHADE = VALUE + """uniform vec4 a, b, c, cup; uniform vec3 d;
void main() {
    float s = b.z, K = b.w, seed = c.w; o = vec4(1);
    vec2 r = v - a.xy;
    float z = r.y / (K * s), stem = step(1e-4, cup.x), up = z;
    // The foot of a stem lies flat on the paper, so its shadow is no longer than the foot is; what that leaves goes to the stem.
    if (stem > 0. && z < cup.y) { float q = cup.x * .34; up = z < q ? z / .34 : cup.x + (z - q) / (cup.y - q) * (cup.y - cup.x); }
    float row = c.z - up, x0 = (r.x - c.x * r.y) / (s * (1. + .28 * max(z, 0.) + stem * .12 * smoothstep(cup.y, cup.y + .22, z)));
    if (z < -.05 || row < -.10 || abs(x0) > .48) return;
    float D = max(z, 0.), t = clamp(z / d.z, 0., 1.);
    // Rays through the drink bend and gather; where more light lands, less pigment stays.
    vec4 pr = textureLod(N, vec2(.5, row), 0.);
    float R = clamp(pr.r * .45, .006, .33), G = pr.g, RR = R * 1.05, w = .006 + .030 * D, I = 0., pl = 0., pe = 0., ph = 0.;
    const int M = 40;
    if (G > .02 && abs(x0) < RR * 1.6) {
        for (int i = 0; i <= M; i++) {
            float h = mix(-RR, RR, float(i) / float(M)), x = h / R;
            float n1 = vn(vec2(h * 15. + seed, z * 8. + seed * 1.7)) - .5, n2 = vn(vec2(h * 34. + seed * 3., z * 15.)) - .5;
            float land = h - (b.y * h * (1. + .7 * x * x) + d.x * (.085 * n1 + .04 * n2)) * D * G, er = tanh(clamp((x0 - land) / w * 1.2, -9., 9.));
            if (i > 0) { float g = land - pl, m = (x0 - .5 * (land + pl)) / w; I += abs(g) < .12 * w ? exp(-m * m) * .5642 * (h - ph) / w : (h - ph) / abs(g) * .5 * abs(pe - er); }
            pl = land; pe = er; ph = h;
        }
    } else I = 1.;
    vec2 g = vec2(x0 * 8., z * 4.5) + seed; float a1 = vn(g) - .5, a2 = vn(g * 3.1 + 7.) - .5, a3 = vn(g * 7.3 + 3.) - .5;
    float still = 1. - .75 * stem * (1. - G);
    vec2 u = vec2(c.y + x0 + (a1 * .020 + a2 * .008 + a3 * .003) * still, max(0., row + (a2 * .014 + a1 * .010) * still));
    vec4 pig = textureLod(S, u, 0.); vec3 e = textureLod(B, u, 0.).rgb;
    float lost = smoothstep(-.12, .30, vn(g * .55 + 11.) - .42) * still, k = .035 + d.y + .16 * D * .6 + .20 * lost * t;
    float within = smoothstep(.5 - k, .5 + k, e.r) * smoothstep(-.10, -.005, row) * smoothstep(-.045, .004, z);
    float pool = (1. - smoothstep(.52, .90, e.g + a3 * .10)) * (1. - .75 * lost) * smoothstep(.5 - k, .62 + k, e.r);
    float line = smoothstep(.40, .58, e.r) * (1. - smoothstep(.66, .98, e.r)) * (1. - .8 * lost), body = .44 + .16 * a1 + .10 * a2;
    float open = mix(1., mix(1.08, .44, smoothstep(.45, 2., I)), G), flow = mix(.80, 1.16, smoothstep(.15, 1., t));
    float back = smoothstep(.02, 0., abs(vn(g * .8 + 21.) - .56)) * .16 * G;
    float dn = pig.a * (body * open + .58 * pool + .70 * line + back) * flow + .10 * line * within;
    // Empty glass is hardly a shadow, but its edges are: two lines up the stem, a line round the foot and a ring for the rim.
    dn += stem * (1. - G) * .30 * smoothstep(.36, .52, e.r) * (1. - smoothstep(.62, .95, e.r)) * within;
    float mouth = max(cup.w, .02), ring = length(vec2(x0 / mouth, (up - c.z + cup.z) / (mouth * .26))) - 1.;
    dn += stem * .26 * exp(-ring * ring / .006) * within;
    float q = abs(x0) / (b.x * 1.25 + .03);
    float nm = smoothstep(a.z - .05, a.z + .02, z) * smoothstep(a.w + .05, a.w - .02, z) * exp(-q * q * q);
    dn *= 1. - .50 * nm; dn = dn * within + pig.a * .10 * e.b * (1. - within) * lost;
    o = vec4(pow(max(pig.rgb, .002), vec3(dn * 1.42)), 1.);
}
"""
    const val CLOTH = VALUE + """uniform float tall;
void main() {
    vec2 q = vec2(v.x, v.y * tall), g = q * 300.; vec3 I = textureLod(S, v, 0.).rgb;
    float bite = (vn(g) + vn(g * .47 + 9.) + vn(g * 2.1 + 4.) * .6) / 2.6 - .5;
    o = film(pow(max(I, 0.), vec3(1. + bite * .55)));
}
"""

    // 合影. A washed wall with the window on it, a table, and what the glasses throw across it.

    /**
     * One glass, laid over on the table in its own colours. `at`: middle, foot and side on the page, and the glass's own middle;
     * `sun`: lean, length, the glass's foot row and height; `how`: tinted, strength.
     */
    const val CAST = """uniform vec4 at, sun; uniform vec2 how;
vec2 back(vec2 p) {
    float r = sun.z - (p.y - at.y + .015 * at.z) / (at.z * sun.y);
    return vec2(at.w + (p.x - at.x) / at.z - (sun.z - r) * sun.x, r);
}
void main() {
    // The glass is pressed almost flat: look several times along the way it is pressed.
    vec4 c = vec4(0); vec2 dx = dFdx(v), dy = dFdy(v);
    for (int i = 0; i < 12; i++) {
        vec2 u = back(v + dy * ((float(i) + .5) / 12. - .5) + dx * (float(i % 3) - 1.) * .33);
        if (all(greaterThan(u, vec2(0))) && all(lessThan(u, vec2(1)))) c += textureLod(S, u, 0.);
    }
    c /= 12.;
    if (how.x < .5) c.rgb = vec3(.50, .55, .53) * c.a;
    float t = clamp((v.y - at.y) / (sun.w * at.z * sun.y), 0., 1.);
    c *= (t < .45 ? mix(1., .8, t / .45) : mix(.8, .2, (t - .45) / .55)) * how.y;
    o = vec4(1. - c.a + c.rgb, 1.);
}
"""
    /** The dark right under a glass: middle and reach. */
    const val FOOT = """uniform vec4 at;
void main() {
    float t = min(length((v - at.xy) / at.zw), 1.);
    vec4 c = t < .55 ? mix(vec4(.20, .23, .22, .62), vec4(.27, .30, .28, .34), t / .55) : mix(vec4(.27, .30, .28, .34), vec4(.35, .38, .35, 0.), (t - .55) / .45);
    o = vec4(1. - c.a + c.rgb * c.a, 1.);
}
"""
    /** Height, horizon, seed, direction, night, then the window; the last number is how far the wash stops short of the page. */
    const val ROOM = """uniform float a[12]; uniform vec3 pig, paper, lamp; uniform float inset;
void main() {
    float H = a[0], hz = a[1], seed = a[2], X = v.x, y = v.y * H; vec2 p = vec2(X, y);
    vec4 n = n4(p * .16 + seed), m = n4(p * .62 + seed * 1.7), k = n4(p * 2.1 + seed);
    float v1 = n.x * .5, v2 = m.y * .5, v3 = k.z * .5, v4 = tooth(p) * .5; bool night = a[4] > .5;
    float d0 = min(min(X, 1. - X), y) - inset + v1 * .006 + v2 * .003 + v3 * .0006, on = inset > 0. ? smoothstep(-.0004, .0018, d0) : 1.;
    vec3 c = paper; float e = (hz - y) + v1 * .007 + v2 * .0035 + v3 * .0007, yy = y / hz, tx = a[3] > 0. ? X : 1. - X;
    if (e > -.003) {
        float within = sat((e + .002) / .0035), xx = tx + (yy - a[9]) * a[11] + v1 * .006 + v2 * .004 - a[5] - (night ? 0. : a[11] * .35);
        float soft = night ? .075 : .012, bw = a[6] / a[8] - (a[8] > 1. ? a[7] / 2. : 0.), wx = 0.;
        for (int z = 0; z < int(a[8]); z++) { float p0 = float(z) * (bw + a[7]); wx += smoothstep(p0, p0 + soft, xx) * (1. - smoothstep(p0 + bw - soft, p0 + bw, xx)); }
        float lit = sat(wx) * smoothstep(a[9], a[9] + (night ? .22 : .015), yy + v2 * .006) * (1. - smoothstep(a[10] - (night ? .05 : .06), a[10], yy + v1 * .03));
        float pool = exp(-e * e / .00005) * (night ? .05 : .22);
        float de = within * clamp((night ? .93 + .07 * (1. - yy) : .70 + .32 * (1. - yy) + tx * .10) * (night ? .95 + v1 * .09 + v2 * .05 : .84 + v1 * .17 + v2 * .07)
                               * (1. - lit * (night ? .16 : .42)) + pool + (inset > 0. ? .24 * exp(-sq((d0 - .001) / .0028)) : 0.) + v3 * .026 + v4 * .018, 0., night ? 1.06 : 1.3) * on;
        c *= 1. - (1. - pig) * de;
        float w = night ? within * clamp(lit * .42 + exp(-sq((tx - .45) / .55) - sq((yy - 1.) / .55)) * .20, 0., .6) : within * lit * .16;
        c = mix(c, lamp, w * on);
    } else if (night) c = mix(c, lamp, sat(1. - (y - hz) / (H - hz) * 1.25) * .10 * on);
    vec2 d = vec2(v1 * .008 + v2 * .003, (v1 * .004 + v2 * .0015) / H);
    float fade = smoothstep(0., .05, H - y) * (inset > 0. ? smoothstep(inset * .5, inset + .10, min(X, 1. - X) + v1 * .01) : 1.);
    c *= 1. - (1. - textureLod(S, v + d, 0.).rgb) * (1. + v3 * .05 + v1 * .10) * fade;
    o = film(c / max(paper, .01));
}
"""
}
