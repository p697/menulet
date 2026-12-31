// A drink painted into its own pencil drawing. The page holds paper, the marks each ingredient leaves on it, the coloured
// shadow of the glass, pencil, ice, paint and fruit, and the light of the hour. Swift counterpart: PaintCanvas in Ink.
// Parameters arrive as one float array; the order is written once in PaintUniforms (Swift) and once here. The colour in the
// drink comes as a grid of its own, from PourWater.
#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

namespace paint {
constexpr sampler soft(coord::normalized, address::clamp_to_edge, filter::linear);

float hash(float2 p) {
    float3 v = fract(p.xyx * float3(.1031, .1030, .0973));
    v += dot(v, v.yzx + 33.33);
    return fract((v.x + v.y) * v.z);
}
float grain(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
}
float inside(float2 i) { return step(0.f, i.x) * step(i.x, 1.f) * step(0.f, i.y) * step(i.y, 1.f); }

// One sheet: the print on the left half; then the cut (above) and its soft light plus noise (below); then the drink alone, still wet.
// The cut holds the drawn object, how far inside the glass wall a point lies (half is on it), and the garnish.
struct Sheet {
    texture2d<half> image;
    float3 art(float2 u) const { return float3(image.sample(soft, float2(clamp(u.x, .001f, .999f) * .5f, u.y)).rgb); }
    float3 cut(float2 u) const { return float3(image.sample(soft, float2(.5f + clamp(u.x, .003f, .997f) * .25f, clamp(u.y, .003f, .997f) * .5f)).rgb); }
    float3 drink(float2 u) const { return float3(image.sample(soft, float2(.75f + clamp(u.x, .003f, .997f) * .25f, clamp(u.y, .003f, .997f) * .5f)).rgb); }
    float wall(float2 u) const { return (cut(u).g - .5f) * .12f; }
    float blur(float2 u) const { return float(image.sample(soft, float2(.5f + clamp(u.x, .003f, .997f) * .25f, .5f + clamp(u.y, .003f, .997f) * .5f)).r); }
    float cloud(float2 p) const {
        float2 u = clamp(fract(p * .125f), .0015f, .9985f);
        return float(image.sample(soft, float2(.5f + u.x * .25f, .5f + u.y * .5f)).b);
    }
};

// The colour in the drink, as what it takes from the light: three numbers to a cell, 8192 to a whole.
struct Dye {
    device const ushort *cell; int2 size; float4 grid;
    float3 at(int2 n) const { const int k = (clamp(n.y, 0, size.y - 1) * size.x + clamp(n.x, 0, size.x - 1)) * 3; return float3(cell[k], cell[k + 1], cell[k + 2]) / 8192; }
    float3 read(float2 i) const {
        const float2 u = (i - grid.xy) / grid.zw * float2(size) - .5f, f = fract(u);
        const int2 n = int2(floor(u));
        return mix(mix(at(n), at(n + int2(1, 0)), f.x), mix(at(n + int2(0, 1)), at(n + 1), f.x), f.y);
    }
};

// A lump of ice: a cube with round edges, clear at its skin and white at its heart, with the far edges showing through.
struct Lump {
    float half_, round, rough, seed;
    float box(float3 p) const {
        const float3 w = sin(p.yzx / half_ * 2.1f + seed) * sin(p.zxy / half_ * 1.7f + seed * 2);
        p *= 1 + mix(.030f, .13f, rough) * w;
        const float3 a = abs(p) - half_ + round;
        return length(max(a, 0.f)) + min(max(a.x, max(a.y, a.z)), 0.f) - round;
    }
    float3 normal(float3 p) const {
        const float2 e = float2(half_ * .03f, 0);
        return normalize(float3(box(p + e.xyy) - box(p - e.xyy), box(p + e.yxy) - box(p - e.yxy), box(p + e.yyx) - box(p - e.yyx)));
    }
    // How near a point is to an edge of the cube, 1 on it.
    float edge(float3 p) const { p = abs(p) / half_; return max(min(p.x, p.y), min(max(p.x, p.y), p.z)); }
};

// Crushed ice is no cube: a handful of white broken strokes, each with a side in shade and a line found here and lost there.
// How much of a point they cover, how dark they are there, and how much of the drink shows through.
float3 shards(float2 q, float seed, float pixel) {
    const float cell = .58f;
    const float2 base = floor(q / cell);
    float top = -1; float3 out = float3(0, 1, 1);
    for (int y = -1; y < 2; y++) {
        for (int x = -1; x < 2; x++) {
            const float2 g = base + float2(x, y), k = g + seed * 13.7f;
            const float h1 = hash(k), h2 = hash(k + 5.3f), h3 = hash(k + 9.1f), h4 = hash(k + 2.9f);
            const float2 c = (g + .5f + (float2(h1, h2) - .5f) * .7f) * cell;
            if (length(c) > 1.16f + .2f * h3) { continue; }
            const float t = h3 * 6.28f, cs = cos(t), sn = sin(t);
            float2 v = q - c; v = float2(cs * v.x + sn * v.y, cs * v.y - sn * v.x);
            // Broken off askew, never square.
            v.x += v.y * (h4 - .5f) * .9f;
            const float2 half_ = cell * float2(.42f + .32f * h1, .26f + .26f * h2), a = abs(v) - half_ + .04f;
            const float d = length(max(a, 0.f)) + min(max(a.x, a.y), 0.f) - .04f, m = smoothstep(pixel, -pixel, d);
            if (m < .01f || h4 < top) { continue; }
            top = h4;
            const float2 lit = float2(cs * -.5f + sn * -.8f, cs * -.8f - sn * -.5f);
            const float facet = smoothstep(-.10f, .10f, dot(v / half_, lit) + (h2 - .5f) * .9f);
            const float line = exp(-pow(d / .040f, 2)) * smoothstep(.30f, .62f, hash(floor(v * 5 / cell) + k) * .5f + .5f * h1);
            out = float3(m, mix(.80f + .10f * h1, .99f, facet) - line * .34f, mix(.44f, .20f, facet) + line * .5f);
        }
    }
    return out;
}

// One of the ellipses a round glass is made of: how far a point is from its line, outside positive, in sides.
float ring(float2 q, float2 r) { const float d = length(q / r); return (d - 1) * d / max(length(q / (r * r)), .001f); }
float froth(float2 p, float n, thread float &rim) {
    const float2 q = p * n, c = floor(q);
    float m = 9;
    for (int y = -1; y < 2; y++) {
        for (int x = -1; x < 2; x++) {
            const float2 g = c + float2(x, y), h = float2(hash(g), hash(g + 7.7f));
            m = min(m, length(q - g - h * .8f - .1f) - (.22f + .34f * hash(g + 3.1f)));
        }
    }
    rim = exp(-pow(m / .085f, 2));
    return smoothstep(.05f, -.05f, m);
}
float3 thin(float3 c, float b) { return pow(max(c, .004f), b); }
}

[[ stitchable ]] half4 paintDrink(float2 position, half4 color, device const float *a, int count, device const void *dyes, int bytes, texture2d<half> image) {
    using namespace paint;
    if (count < 680) { return color; }
    const paint::Sheet sheet{image};
    const float2 origin = float2(a[2], a[3]);
    const float side = a[4], unit = a[5], fade = a[6], time = a[7];
    // Two glasses side by side fill one after the other, each with its own surface.
    const bool apart = a[679] > 0, second = apart && (position.x - origin.x) / side > (a[676] + a[677]) * .5f;
    const float level = second ? a[675] : a[8], halfWidth = apart ? a[678] : max(a[9], .001f), oval = apart ? a[679] : a[10], axis = a[11], foot = a[12];
    const float poured = a[13], gate = a[14], tilt = a[15], scale = a[16];
    const float sun = a[17], reach = a[18], night = a[19], noon = a[20];
    const float3 sky = float3(a[21], a[22], a[23]), tint = float3(a[24], a[25], a[26]);
    const float flood = a[27];                // the drop that ran over the page, and its colour
    const float3 dropColor = float3(a[28], a[29], a[30]);
    const float middle = apart ? (second ? a[677] : a[676]) : a[31], finish = a[32], brim = a[33], loose = a[34]; // of the surface, how near the drink is to its picture, where it ends, how much still moves
    // A head stands on the drink only until the picture has its own.
    const float foam = a[35] * (1 - smoothstep(.15f, .85f, a[32])), fizz = a[36], wash = a[37], damp = a[38], wet = a[39];
    const float4 rim = float4(a[40], a[41], max(a[42], .001f), max(a[43], .001f));
    const bool opaque = a[44] > .5f, crust = a[45] > .5f;
    const float2 last = float2(a[46], a[47]);  // where the colour takes first
    const float4 bottom = float4(a[48], a[49], max(a[50], .001f), max(a[51], .001f)); // the bow the drink ends in: x, y, half width, half height
    const int marks = int(a[52]), lumps = int(a[53]), pieces = int(a[54]), specks = int(a[55]);
    const float tip = a[56], bowl = a[57];     // from how far above it is seen; the widest half of the glass
    device const float *stream = a + 58;       // x, top, head, how open; width, thick; side x, y0, y1, on; rgb
    const float4 grid = float4(a[72], a[73], a[74], a[75]);
    const Dye dye{(device const ushort *)dyes, int2(a[76], a[77]), grid};
    const float climbed = a[78], cold = a[79]; // how far its own colour has come up a cup nobody can see into, and whether it frosts
    device const float *rows = a + 80;         // 16 x rgb, from the surface down
    const float3 lid = float3(a[128], a[129], a[130]);
    device const float *wave = a + 132;        // 64
    device const float *marked = a + 196;      // 12 x (up to where, rgb, strength)
    device const float *flying = a + 256;      // 16 x (x, y, radius, flat, rgb)
    device const float *fruit = a + 368;       // 4 x (box, across, up, turn, there)
    device const float *ice = a + 400;         // 16 x (x, y, height, half, round, seed, rough, shown, three axes)
    const float focus = a[672], lidded = a[673], met = a[674]; // how sharp the picture already stands in the drink, how much of the surface is its own, how far the last paint has come down into the rest

    const float2 p = position / unit, i = (position - origin) / side;
    const float within = inside(i), pixel = 1 / (side * scale);
    const float g1 = sheet.cloud(i * 4.2f + 3), g2 = sheet.cloud(i * 15);
    const float fine = hash(floor(position * scale));
    const float fibre = grain(p * float2(420, 300)) * .6f + grain(p * float2(190, 240) + 9) * .4f;
    const float tooth = fibre - .5f;
    float3 col = float3(.982, .967, .929) * (1 + tooth * .028f + (fine - .5f) * .012f);
    col *= mix(float3(1), tint, .035f + .035f * smoothstep(.2f, 1.9f, p.y));
    const float3 clean = col;

    // The surface tips and ripples; in the finished picture the painted one goes along with it.
    const float inner = within > .5f ? sheet.wall(i) : -1.f;
    const float2 mouth = i - rim.xy;
    const float lip = ring(mouth, rim.zw), arc = sqrt(max(0.f, 1 - pow(mouth.x / rim.z, 2)));
    float2 j = i;
    j.y -= tilt * (i.x - middle) * (1 - smoothstep(level, level + .30f, i.y)) * smoothstep(0.f, .004f, inner) * smoothstep(.6f, 1.f, gate);
    const float2 edge = min(i, 1 - i);
    const float3 whole = mix(float3(1), min(sheet.art(j) * 1.012f, 1.f), smoothstep(0.f, .05f, min(edge.x, edge.y)) * within);

    // What is laid on last. It stands before the glass, so the glass behind it is drawn from its other side.
    const float3 cut = within > .5f ? sheet.cut(i) : float3(0, 0, 0);
    float laid = 0;
    for (int k = 0; k < pieces; k++) { laid = max(laid, step(fruit[k * 8], i.x) * step(i.x, fruit[k * 8 + 2]) * step(fruit[k * 8 + 1], i.y) * step(i.y, fruit[k * 8 + 3])); }
    const float crusted = crust ? 1 - smoothstep(.016f, .024f, abs(lip)) * 1.f : 0.f;
    // Salt is part of the glass, a slice of fruit that hangs over it is not.
    const float gar = cut.b * laid * (1 - crusted * (1 - smoothstep(.35f, .65f, cut.b)));
    const float2 other = float2(2 * axis - i.x, i.y);
    const bool mirrored = gar > .02f && inside(other) > .5f;
    const float2 bare = mirrored ? other : i;
    const float3 kept = mirrored ? sheet.cut(bare) : cut;
    // Heaped ice and leaves over the mouth are no part of the glass.
    const float heap = step(i.y, rim.y) * smoothstep(.004f, .010f, lip) * (1 - crusted);
    float obj = kept.r * (1 - heap);
    if (mirrored) { obj *= (1 - smoothstep(.02f, .10f, kept.b * laid)) * (1 - crusted); }
    // From the mouth down to where the drink will stand the wall is known only by its two ends.
    const float neck = clamp((i.y - rim.y) / max(brim - rim.y, .001f), 0.f, 1.f);
    const float side1 = opaque ? 1.f : abs(abs(i.x - mix(rim.x, a[131], neck)) - mix(rim.z, a[71], neck));
    const float necked = step(rim.y, i.y) * step(i.y, brim + .006f);

    // Once the drink is whole the print comes up entire, its own hand-laid washes included.
    // Colour takes where the last thing landed and spreads from there.
    const float s = smoothstep(-.17f, .17f, gate * 1.34f - g1 * .50f - .46f * smoothstep(0.f, .62f, length(i - last)) - .17f);

    // The marks on the sheet are the print's own. They creep out from the glass in the order the drink went in.
    if (within > .5f && wash > .001f) {
        const float2 from = abs(i - float2(axis, (rim.y + foot) * .5f)) - float2(bowl * .82f, (foot - rim.y) * .5f - .10f);
        const float order = clamp((length(max(from, 0.f)) + min(max(from.x, from.y), 0.f)) / .27f + (g1 - .5f) * .55f + (sheet.cloud(i * 2.1f + 40) - .5f) * .5f, .02f, 1.02f) + (g2 - .5f) * .05f;
        const float front = wash * 1.12f, away = 1 - max(cut.r, smoothstep(.02f, .3f, cut.b)), on = smoothstep(order, order + .045f, front) * away;
        const float3 taken = -log(max(whole, .02f));
        float d = max(taken.r, max(taken.g, taken.b));
        d = min(d, .16f + (d - .16f) * .45f);
        float3 own = float3(.3); float strength = 0, sum = 0;
        for (int k = 0; k < marks; k++) {
            const float start = k == 0 ? -.3f : marked[k * 5 - 5], end = k == marks - 1 ? 1.4f : marked[k * 5];
            const float w = smoothstep(start - .08f, start + .08f, order) * (1 - smoothstep(end - .08f, end + .08f, order));
            const float3 c = -log(max(float3(marked[k * 5 + 1], marked[k * 5 + 2], marked[k * 5 + 3]), .02f));
            own += w * c / max(max(c.r, max(c.g, c.b)), .05f); strength += w * marked[k * 5 + 4]; sum += w;
        }
        own = (own - .3f) / max(sum, .01f); strength /= max(sum, .01f);
        const float tide = exp(-pow((front - order - .03f) / .022f, 2)) * damp * .9f * smoothstep(.01f, .04f, d);
        const float3 fresh = exp(-own * (d * strength * (2.5f + .9f * (g1 - .5f)) + tide * .05f) * (1 + tooth * .5f));
        // Dry, they are the print's.
        const float3 mark = mix(float3(1), mix(whole, fresh, damp), on);
        col *= mix(float3(1), mark, away * (1 - s));
    }
    // Light through the glass: the shadow carries the colour of the drink.
    const float along = (foot - .012f - i.y) / .20f;
    if (along > -.12f && along < .95f) {
        const float b = .005f + .065f * max(along, 0.f);
        const float2 c = float2(i.x - sun * reach * along + (g2 - .5f) * .022f, foot - along);
        float2 cast = 0;
        for (int k = 0; k < 8; k++) {
            const float t = float(k) * 2.399f;
            const float2 q = c + b * sqrt((float(k) + .5f) / 8) * float2(cos(t), sin(t));
            if (inside(q) > .5f) { const float3 m = sheet.cut(q); const float gone = m.r * (1 - m.b); cast += float2(gone, smoothstep(.49f, .53f, m.g) * gone * smoothstep(level - .01f, level + .01f, q.y)) / 8; }
        }
        const float f = (1 - smoothstep(.05f, .88f, along)) * (1 - noon * .35f);
        const float3 shade = mix(float3(.80, .81, .83), float3(1), .18f + .25f * g1);
        // Even a black coffee lets the warmth of the sheet through its shadow.
        const float weight = min(1.f, .60f / max(-log(dot(tint, float3(.3, .59, .11))), .01f));
        const float core = exp(-pow((c.x - axis) / (halfWidth * .42f + .02f), 2));
        const float3 stain = mix(float3(1), thin(tint, .66f * weight * (1 - .40f * core)), .84f);
        float3 t = mix(float3(1), shade, cast.x * .64f);
        t = mix(t, stain, cast.y * wet * .84f);
        col *= mix(float3(1), t, f);
    }
    // The drop from the card draws back off the page and into its glass.
    if (flood > 0) {
        const float back = flood * flood * (3 - 2 * flood);
        const float d = length((i - float2(axis, mix(level, foot, .35f))) * float2(1, .82f)) * side / unit + (grain(p * 5) - .5f) * .16f + (grain(p * 17) - .5f) * .05f;
        const float reach = back * 2.0f, m = 1 - smoothstep(reach - .10f, reach, d);
        const float wetness = grain(p * 3.1f + 8) * .7f + grain(p * 8 + 2) * .3f;
        col = mix(col, clean * pow(max(dropColor, .02f), (.35f + .8f * wetness) * .5f), m * smoothstep(0.f, .25f, flood));
    }
    // What stands in front of the shadow hides it; only the glass lets a little through.
    col = mix(col, clean, smoothstep(.05f, .24f, 1 - min(whole.r, min(whole.g, whole.b))) * s * .88f);
    col = mix(col, clean, max(obj, gar * s) * .86f);
    const float contact = length((i - float2(axis + sun * .03f, foot - .012f)) * float2(1, 3.6));
    col *= 1 - .17f * exp(-contact * contact * 26) * (.6f + .8f * g2) * (1 - .6f * s);
    const float3 ground = col;

    const bool settled = gate >= .9999f && loose < .0005f;
    if (settled) {
        col = ground * whole;
    } else {
        // The empty glass is a pencil drawing: its walls, its mouth and its foot, and nothing of what it will hold.
        const float room = smoothstep(.0035f, .0095f, mirrored ? sheet.wall(bare) : inner);
        const float base = smoothstep(-.007f, -.002f, ring(i - bottom.xy, bottom.zw)) * step(bottom.y, i.y);
        const float over = step(i.y, rim.y + rim.w * arc) * step(abs(mouth.x), rim.z);
        const float lines = max(max(1 - max(room, opaque ? over * smoothstep(-.006f, -.010f, lip) : 0.f), 1 - smoothstep(.0035f, .0075f, abs(lip))), max(max(base, crusted), necked * (1 - smoothstep(.007f, .013f, side1))));
        const float3 plain = sheet.art(bare);
        const float lum = dot(plain, float3(.3, .59, .11)), soften = max(sheet.blur(bare), .02f), vivid = max(plain.r, max(plain.g, plain.b)) - min(plain.r, min(plain.g, plain.b));
        // What is heaped over a cup hides the far side of its mouth.
        const float veiled = opaque && cold > .5f ? 1 - smoothstep(-.35f, -.15f, mouth.y / rim.w) : 0.f;
        const float line = (1 - veiled) * clamp((soften - lum) * 6, 0.f, 1.f) * smoothstep(.04f, .13f, 1 - lum) * (1 - .72f * smoothstep(.15f, .40f, vivid)) * lines;
        // Where fruit hides both sides of the mouth it is drawn on from what is known of it.
        const float unseen = necked * (1 - smoothstep(.2f, .6f, obj)), hand = (.55f + .9f * g1) * within;
        const float drawn = max(line, max((mirrored && (kept.b > .1f || crusted > .5f) ? .5f : mix(.16f, .5f, veiled)) * exp(-pow(lip / .0016f, 2)), unseen * .5f * exp(-pow(side1 / .0016f, 2))) * hand);
        const float3 pencil = mix(float3(1), float3(.17, .21, .20), drawn * .80f * max(obj, max(step(abs(lip), .006f), unseen * step(side1, .006f))));

        // The surface is the mouth seen again lower down: an ellipse from wall to wall, level once the glass is still.
        const float shy = .0030f * smoothstep(.42f, .74f, sheet.cloud(i * 7 + 60)) + .0010f * g2;
        const float held = opaque ? -lip - .008f : inner - shy;
        const float liq = (opaque ? smoothstep(-pixel, pixel * 1.5f, -lip - .006f) : smoothstep(-pixel * .5f, pixel * 1.5f, inner)) * smoothstep(-pixel, max(.0014f, pixel), held) * within;
        const float x = (i.x - middle) / halfWidth, bow = sqrt(max(0.f, 1 - x * x)), e = oval * halfWidth * bow;
        const float wn = clamp(x * .5f + .5f, 0.f, 1.f) * 63; const int w0 = min(int(wn), 62);
        const float ripple = mix(wave[w0], wave[w0 + 1], wn - float(w0)) * bow;
        const float lev = level + ripple + tilt * (i.x - middle), nn = (g2 - .5f) * .004f * bow;
        const float head = min(foam * (.86f + .28f * sheet.cloud(float2(i.x * 9, 3))), max(lev - oval * halfWidth - rim.y + rim.w, 0.f)) * smoothstep(0.f, .5f, bow + .35f), crown = lev - head;
        const float front = lev + e, back = crown - e, frothy = smoothstep(0.f, .012f, foam);
        const float cover = smoothstep(-.0016f, .0016f, i.y + nn * .45f - back) * wet;
        const float body = smoothstep(-.0022f, .0022f, i.y + nn * .22f - front - (sheet.cloud(i * 38) - .5f) * .010f * step(.004f, foam)), face = smoothstep(-.002f, .002f, i.y - (crown + e));
        const float ready = finish * smoothstep(0.f, .35f, gate);

        // The ice, from the back of the glass to the front: how it shades what is behind it, how thin it makes the drink, its own
        // light and dark, and what of it is dry.
        float3 lump = float3(1); float bareIce = 1, dry = 0;
        const float2 look = i + float2(ripple * .6f * cos(i.y * 60), 0) * body * liq;
        if (inner > -.03f || i.y < rim.y + rim.w || opaque) {
            const float ca = sqrt(1 - tip * tip);
            for (int k = 0; k < lumps; k++) {
                device const float *c = ice + k * 17;
                const float2 q = look - float2(c[0], c[1]);
                const float h = c[3];
                if (dot(q, q) > h * h * 3.4f) { continue; }
                if (c[6] > .5f) {
                    const float2 way = normalize(float2(c[8], c[9]) + float2(1e-4f, 0));
                    const float3 s3 = shards(float2(way.x * q.x + way.y * q.y, way.x * q.y - way.y * q.x) / h, c[5], pixel / h);
                    // Under the surface the picture has its own, and they give way to those.
                    const float cov = s3.x * c[7] * (1 - body * liq * smoothstep(.25f, .95f, finish));
                    lump = mix(lump, float3(mix(1.f, s3.y, .30f), s3.z, s3.y), cov);
                    bareIce *= 1 - cov;
                    dry = mix(dry, smoothstep(.0012f, -.0012f, i.y - (wet > .5f ? lev : 9.f)), cov);
                    continue;
                }
                const Lump shape{h, c[4], c[6], c[5]};
                const float3x3 m = float3x3(float3(c[8], c[9], c[10]), float3(c[11], c[12], c[13]), float3(c[14], c[15], c[16]));
                const float3 ro = float3(q, h * 2) * m, rd = float3(0, 0, -1) * m;
                float t = 0, near = 9; float3 at = ro;
                for (int n = 0; n < 22; n++) {
                    at = ro + rd * t;
                    const float d = shape.box(at);
                    near = min(near, d);
                    if (d < h * .003f || t > h * 4) { break; }
                    t += d * .92f;
                }
                const float cov = (1 - smoothstep(-.1f * pixel, pixel * 1.3f, near)) * c[7];
                if (cov < .004f) { continue; }
                const float3 nf = shape.normal(at), nv = m * nf, side3 = abs(nf);
                float3 in = refract(rd, nf, 1 / 1.31f);
                if (dot(in, in) < .1f) { in = rd; }
                float r = h * .05f; float3 far = at;
                for (int n = 0; n < 14; n++) { far = at + in * r; const float d = -shape.box(far); if (d < h * .006f || r > h * 4) { break; } r += d * .95f; }
                const float2 uv = (side3.x > side3.y && side3.x > side3.z ? at.yz : side3.y > side3.z ? at.xz : at.xy) / h;
                const float n1 = sheet.cloud(uv * 2.3f + c[5] * 3.1f), n2 = sheet.cloud(uv * 8 + c[5]);
                const float lit = dot(nv, normalize(float3(-.42, -.78, .46))), turned = 1 - clamp(nv.z, 0.f, 1.f);
                float tone = mix(.64f, .985f, smoothstep(-.40f, .70f, lit)) - (n1 - .47f) * .26f - (n2 - .5f) * .10f;
                const float3 heart = (at + far) * .5f / h;
                const float core = exp(-dot(heart, heart) * 1.5f) * (1 - .55f * turned);
                tone = mix(tone, 1.f, core * smoothstep(.22f, .62f, n1 + .25f * (n2 - .4f)) * .80f);
                const float hidden = smoothstep(.84f, .93f, shape.edge(far)) * smoothstep(.34f, .60f, sheet.cloud(uv * 1.6f + c[5] * 5) + .08f) * (1 - turned);
                const float crest = smoothstep(.80f, .93f, shape.edge(at));
                tone -= hidden * .085f;
                tone = mix(tone, 1.f, crest * smoothstep(-.1f, .5f, lit) * .7f * smoothstep(.30f, .55f, n2 + .10f)) - crest * (1 - smoothstep(-.4f, .1f, lit)) * .06f;
                // A pencil line round it, lost here and found there.
                tone -= smoothstep(.62f, .90f, turned) * smoothstep(.30f, .56f, sheet.cloud(uv * 3 + c[5] * 7) + .10f) * .26f;
                tone = clamp(tone, .30f, 1.f);
                const float3 there = m * at;
                const float above = smoothstep(-.0012f, .0012f, (wet > .5f ? lev : 9.f) - (c[2] + there.y * ca - there.z * tip) + (g2 - .5f) * .003f);
                float clear = mix(.86f, .40f, smoothstep(-.35f, .75f, lit)) + (n1 - .47f) * .55f + (n2 - .5f) * .22f;
                clear = mix(clear, .34f, core * .55f * smoothstep(.25f, .6f, n1 + .1f));
                clear = mix(clear, .26f, crest * smoothstep(-.2f, .5f, lit) * smoothstep(.32f, .56f, n2 + .08f) * .8f);
                clear = clamp(mix(clear, .98f, smoothstep(.55f, .95f, turned) * .75f * (1 - crest * .4f)) + hidden * .10f, .2f, 1.f);
                lump = mix(lump, float3(mix(1.f, tone, .30f), clear, tone), cov);
                bareIce *= 1 - cov;
                dry = mix(dry, above, cov);
            }
        }

        // Paint in water: thin here, gathered there, and never one flat tone.
        const float2 warp = float2(sheet.cloud(i * 9 + time * .02f) - .5f, sheet.cloud(i * 9 + 17 - time * .02f) - .5f) * .018f;
        const float3 takes = max(dye.read(i + warp), 0.f);
        const float3 gx = dye.read(i + warp + float2(.006f, 0)) - dye.read(i + warp - float2(.006f, 0)), gy = dye.read(i + warp + float2(0, .006f)) - dye.read(i + warp - float2(0, .006f));
        const float seam = min(length(float2(length(gx), length(gy))) * .55f, 1.f);
        const float3 mm = exp(-takes);
        // Clear spirit is one even wash: the grain of the sheet in it would be noise.
        const float pale = 1 - smoothstep(.10f, .34f, max(takes.r, max(takes.g, takes.b)));
        const float load = .80f + .62f * (g1 - .28f) + .26f * (g2 - .5f) + .22f * smoothstep(lev, lev + .34f, i.y) + seam * .30f;
        float3 w = thin(max(mm, .02f), mix(clamp(load, .55f, 1.5f), .92f + .30f * smoothstep(lev, lev + .5f, i.y), pale)) * (1 + tooth * .20f * (1 - pale));
        w = mix(w, thin(mm, .62f), (1 - body) * .75f);
        // The nearer it is to being this drink, the more it is the picture itself, wet and out of focus.
        const float row = clamp((i.y - brim) / max(bottom.y - brim, .01f), 0.f, 1.f) * 15; const int r0 = min(int(row), 14);
        const float3 tone = mix(float3(rows[r0 * 3], rows[r0 * 3 + 1], rows[r0 * 3 + 2]), float3(rows[r0 * 3 + 3], rows[r0 * 3 + 4], rows[r0 * 3 + 5]), row - float(r0));
        const float3 taken = -log(max(tone, .02f)) * .92f, own = mix(sheet.drink(i + warp * .6f), min(sheet.art(i) * 1.012f, 1.f), focus * (1 - smoothstep(.02f, .2f, cut.b)));
        // What was stirred away from the picture darkens it, and hardly makes it lighter: light added to paper is no pigment.
        const float3 off = takes - taken, astray = select(clamp(off, 0.f, .8f), max(off, -.8f) * .3f, off < 0);
        float3 pic = thin(own, 1 + ((.22f * (g1 - .28f) + .12f * (g2 - .5f)) * (1 - focus))) * exp(-astray * .85f * body * smoothstep(0.f, .5f, loose) * ((apart || met >= 0) ? 0.f : 1.f));
        const float3 deep = float3(rows[39], rows[40], rows[41]);
        if (met >= 0) {
            // The rest lies dark below until the last paint has come down to it; where they meet they run into the swirls of the picture.
            const float low = (i.y - lev) / max(bottom.y - lev, .02f), reached = met * 1.75f - .25f - low - (sheet.cloud(i * float2(7, 4) + float2(0, -time * .02f)) - .5f) * .60f;
            pic = mix(thin(deep, clamp(load, .7f, 1.3f)), pic, smoothstep(-.18f, .12f, reached));
        }
        w = mix(w, thin(w, 1 - finish) * thin(pic, finish), body);
        // The surface is that of the picture, brought down to where the drink stands. Until its last layer goes in, it is what lies below seen from above.
        const float2 lifted = i + float2(0, brim - lev);
        const float3 mine = mix(sheet.drink(lifted), min(sheet.art(lifted) * 1.012f, 1.f), focus * (1 - smoothstep(.02f, .2f, sheet.cut(lifted).b)));
        const float3 below = thin(met >= 0 ? deep : sheet.drink(float2(i.x, lev + e + .012f)), .55f);
        const float3 top = mix(below, mix(thin(lid, .80f + .5f * (g1 - .28f) + .25f * (g2 - .5f)), mine, .8f), lidded);
        w = mix(w, top, (1 - body) * max(finish, ready) * (1 - frothy));
        w = mix(w, w * (1.06f + .5f * (x * .12f - (i.y - lev) / max(e, .004f) * .10f)), (1 - body) * (1 - ready));
        w *= 1 - (.20f + .14f * pale) * exp(-abs(i.y + nn * .22f - front) / .0036f) * (1 - .6f * frothy) - (.13f + .12f * pale) * exp(-abs(i.y + nn * .45f - back) / .0034f);
        // It dries darker along the wall, more where it stood wettest, and the round of the glass turns away from the light.
        const float gathered = exp(-pow((held - .0030f) / .0030f, 2)) * (.10f + .34f * smoothstep(.34f, .62f, sheet.cloud(i * 5.3f + 17)));
        w = mix(w, w * w, ((.30f * (1 - smoothstep(0.f, .030f, held))) * body + gathered * (.35f + .65f * body)) * (1 - .5f * finish));
        // Clear, it shows only where it stands against the wall.
        w *= 1 - pale * body * (1 - finish) * float3(.17f, .13f, .12f) * exp(-pow(held / .0050f, 2));
        if (fizz > .003f) {
            float up = 0;
            for (int k = 0; k < 2; k++) {
                const float n = k == 0 ? 46 : 78;
                float2 q = float2(i.x * n, i.y * n * .55f + time * (k == 0 ? 2.1f : 2.9f));
                q.x += .25f * sin(q.y * 1.7f + float(k));
                const float2 c = floor(q);
                if (hash(c + float(k) * 9) > 1 - .34f * fizz) {
                    const float2 f = (fract(q) - .5f - float2(hash(c + 2) - .5f, hash(c + 5) - .5f) * .45f) * float2(1, 1 / .55f);
                    const float r = .10f + .14f * hash(c + 1), d = length(f);
                    up += exp(-pow((d - r) / .05f, 2)) * (.55f + .45f * smoothstep(.2f, -.3f, f.x + f.y)) + .25f * smoothstep(r, 0.f, d) * smoothstep(.1f, -.2f, f.x + f.y);
                }
            }
            w = mix(w, min(float3(1), w * 1.5f + .34f), clamp(up, 0.f, 1.f) * body * .62f);
        }
        // Ice takes the place of drink, so there it is paler, and shows its own light and dark.
        const float dip = 1 - dry;
        float3 iced = thin(w, lump.g) * lump.r;
        iced = mix(iced, iced * (1 - (1 - lump.b) * float3(.95, .8, .68) * .26f), 1 - smoothstep(.2f, 1.3f, dot(takes, float3(.33))));
        w = mix(w, iced, max(body, dip * (1 - frothy)));
        if (foam > .001f) {
            float r1, r3;
            const float f1 = froth(i + float2(0, ripple), 52, r1); froth(i * 1.03f + .3f, 125, r3);
            const float some = smoothstep(.52f, .70f, sheet.cloud(i * 22));
            const float3 cream = mix(float3(.995, .965, .94), thin(mm, .45f), .16f + .30f * smoothstep(.3f, .75f, sheet.cloud(i * 13 + 4)));
            float3 fo = cream * (1 - r1 * .13f * some - r3 * .035f + f1 * .02f) * (1 - .16f * exp(-pow((i.y - front) / .0035f, 2)));
            fo = mix(fo, cream * (1 - .12f * exp(-abs(i.y - (crown + e)) / .003f)), 1 - face);
            w = mix(w, fo, (1 - body) * .93f * frothy);
        }

        // Dry ice is bare paper and pencil. Behind copper or clay it is out of sight.
        const float seen = opaque ? 1 - smoothstep(-.004f, 0.f, i.y - rim.y - rim.w * arc * .94f) * step(abs(mouth.x), rim.z * 1.04f) : 1.f;
        const float keep = mix(1.f, smoothstep(-.0045f, -.001f, inner), opaque ? 0.f : smoothstep(rim.y + .02f, rim.y + .05f, i.y)) * seen;
        // What stands out of a drink takes the light of the drink, not the cold of the paper.
        const float near = keep * wet * (1 - smoothstep(0.f, .25f, level - i.y));
        float3 dryIce = 1 - (1 - max(lump.b, .40f)) * mix(float3(1.02, .82, .68) * mix(.95f, .62f, wet), float3(.42, .40, .38), near) * keep;
        dryIce = mix(dryIce, dryIce * thin(max(mm, .06f), .26f), (1 - bareIce) * near);
        const float here = liq * cover;
        const float under = here * max(body, dip * (1 - frothy)), lost = here * (1 - body) * frothy * face * .80f;
        float3 g = mix(float3(1), w, here);
        g = mix(g, mix(float3(1), thin(mm, .35f), .16f), here * (1 - body) * (1 - bareIce) * mix(.97f * dry, .36f, frothy));
        g *= 1 - .22f * exp(-pow((dry - .5f) / .28f, 2)) * here * (1 - body) * (1 - bareIce) * (1 - frothy);
        col = mix(col, clean, here * .72f * (1 - (1 - bareIce) * (1 - under) * (1 - lost)));
        col *= mix(g, g * pencil, .55f * here + 1 - here);
        col *= mix(float3(1), dryIce, (1 - under) * (1 - lost));

        // Copper, silver and clay hide the drink and take on its cold instead: their colour comes up with the level behind an edge of
        // frost, with the drops that stand on them.
        if (opaque && climbed > .001f) {
            const float round = (i.x - axis) / max(bowl * 1.12f, .001f), sag = rim.w * sqrt(max(0.f, 1 - round * round));
            const float front = mix(foot + .015f, rim.y - rim.w * 1.2f, climbed) + sag + (g1 - .5f) * .050f + (g2 - .5f) * .022f;
            const float metal = max(obj, crusted) * (1 - gar) * smoothstep(-.0050f, .0015f, lip), up = i.y - front;
            const float3 own = min(sheet.art(bare) * 1.012f, 1.f);
            // Frost is thickest where it has just formed, and fine as salt at its edge.
            const float rime = cold * exp(-max(up, 0.f) / .045f) * smoothstep(-.030f, .004f, up + (grain(i * 210) - .5f) * .030f);
            const float3 frosted = mix(own, 1 - (1 - own) * float3(.34, .26, .22), rime * (.62f + .5f * (g2 - .4f)));
            col = mix(col, ground * frosted, metal * smoothstep(-.004f, .014f, up + (grain(i * 150) - .5f) * .012f));
            col *= 1 - rime * metal * float3(.10, .055, .030) * (1 - smoothstep(0.f, .014f, up));
        }

        // The pour, one loaded brush stroke. It leaves the bottle broad and thins as it falls.
        if (stream[3] > .001f) {
            const float sx = stream[0], t0 = stream[1], hd = stream[2], thick = stream[5];
            const float3 ink = float3(stream[10], stream[11], stream[12]);
            const float fall = smoothstep(-.5f, level, i.y), run = grain(float2(i.y * mix(9.f, 2.f, thick) - time * mix(5.f, 1.6f, thick), 1));
            const float sw = stream[4] * mix(1.f, .36f, fall) * (1 + thick * .5f * exp(-pow((i.y - hd) / .02f, 2))) * (1 + (.48f * run - .22f) * (1 - .75f * thick)) * stream[3];
            const float xs = sx + .0038f * sin(i.y * 13 - time * 7) * (1 - smoothstep(level - .5f, level, i.y)) * (1 - .6f * thick);
            const float ends = smoothstep(t0, t0 + .09f, i.y) * (1 - smoothstep(hd - .012f, hd, i.y)), dx = abs(i.x - xs), bd = max(sw * (.30f + .70f * ends), pixel * .7f);
            // Pigment, not glass: thin in places, darker where it dries at the edge, and the edge itself unsteady.
            const float bleed = (grain(float2(i.x * 260, i.y * 70 - time * 24)) - .5f) * .0016f;
            const float body2 = .62f + .55f * grain(float2(i.x * 120, i.y * 11 - time * 9)) + .30f * smoothstep(bd * .45f, bd, dx);
            float3 sc = thin(max(mix(float3(1), ink, .94f), .02f), body2) * (1 + tooth * .16f);
            sc = mix(sc, min(float3(1), sc * 1.35f + .1f), thick * .55f * exp(-pow(dx / (bd * .35f), 2)) * step(i.x, xs));
            // Into copper or clay it goes over the rim and is not seen again.
            col = mix(col, clean * sc * mix(1.f, pencil.g, step(rim.y, i.y) * .8f), step(.001f, ends) * (1 - smoothstep(bd - .0010f, bd + .0012f, dx + bleed)) * .96f * seen);
            const float dv = i.y - hd, plume = exp(-pow((i.x - xs) / (stream[4] * (.7f + max(dv, 0.f) * 22)), 2)) * exp(-max(dv, 0.f) / .035f) * step(0.f, dv) * step(hd, level + .03f) * step(level - .03f, hd);
            col = mix(col, clean * thin(ink, .75f), plume * .55f * here);
            // Off a cube it runs down the side.
            if (stream[9] > .5f && i.y > stream[7] && i.y < stream[8]) {
                const float k = (i.y - stream[7]) / max(stream[8] - stream[7], .001f), xx = mix(xs, stream[6], smoothstep(0.f, .62f, k)), ww = stream[4] * .42f * (.7f + .6f * grain(float2(i.y * 60 - time * 9, 4)));
                col = mix(col, clean * thin(ink, .8f), (1 - smoothstep(ww - .001f, ww + .0014f, abs(i.x - xx) * mix(.55f, 1.f, k))) * stream[3] * .85f * seen);
            }
        }
        for (int k = 0; k < specks; k++) {
            device const float *d = flying + k * 7;
            float2 q = i - float2(d[0], d[1]);
            q.y *= q.y < 0 ? d[3] : 1.f;
            const float r = length(q);
            if (r > d[2] * 2) { continue; }
            const float m = 1 - smoothstep(d[2] - .0009f, d[2] + .0009f, r + (sheet.cloud(i * 40 + float(k)) - .5f) * d[2] * .3f);
            col = mix(col, clean * thin(max(float3(d[4], d[5], d[6]), .02f), .8f + .6f * smoothstep(d[2] * .5f, d[2], r)), m * .95f * seen);
        }

        // The picture comes up, last of all over what may still move.
        // At the wall the picture's own edge stays, or what is stirred would end in a line of its own.
        const float moving = loose * liq * cover * (1 - gar) * mix(1.f, smoothstep(-.002f, .022f, held), s);
        col = mix(col, ground * whole, s * mix(1.f, s, cut.r) * (1 - moving) * within);
        // Fruit comes whole, straight off the print.
        for (int k = 0; k < pieces; k++) {
            device const float *f = fruit + k * 8;
            if (f[7] <= .001f) { continue; }
            const float2 m = float2(f[0] + f[2], f[1] + f[3]) * .5f, q = i - m - float2(f[4], f[5]);
            const float cs = cos(f[6]), sn = sin(f[6]);
            const float2 u = float2(cs * q.x + sn * q.y, cs * q.y - sn * q.x) + m;
            if (u.x < f[0] || u.y < f[1] || u.x > f[2] || u.y > f[3]) { continue; }
            const float3 piece = sheet.cut(u);
            // Metal and clay hide the drink but not what stands over the rim, which there belongs to the fruit.
            const float2 above = u - rim.xy;
            const float solid = smoothstep(.30f, .62f, max(piece.b, opaque ? piece.r * step(above.y, -rim.w * sqrt(max(0.f, 1 - pow(above.x / rim.z, 2)))) : 0.f)) * f[7] * (crust ? max(smoothstep(.016f, .024f, abs(ring(u - rim.xy, rim.zw))), smoothstep(.35f, .65f, piece.b)) : 1.f)
                // What hangs into the drink is not clean enough to fall with the rest. It ends as paint does, never in a line.
                * (1 - smoothstep(.002f, .006f, sheet.wall(u)) * smoothstep(-.012f, .004f, u.y - level + oval * halfWidth + (sheet.cloud(u * 22) - .5f) * .05f));
            col = mix(col, clean * min(sheet.art(u) * 1.012f, 1.f), solid);
        }
    }

    // The light of the hour.
    const float drift = (sheet.cloud(p * 2.6f + float2(time * .03f, 0)) - .5f) * .10f;
    const float2 q = float2(p.x + (p.y - .9f) * sun * .62f, p.y + p.x * .10f * sun);
    float pane = smoothstep(.02f, .16f, q.x + drift) * (1 - smoothstep(.80f, .98f, q.x + drift));
    pane *= smoothstep(.10f, .30f, q.y + drift) * (1 - smoothstep(1.62f, 1.92f, q.y + drift));
    pane *= 1 - .55f * (1 - smoothstep(0.f, .055f, abs(q.x - .5f + drift * .5f))) - .45f * (1 - smoothstep(0.f, .05f, abs(q.y - 1.02f + drift * .5f)));
    // Where the page goes on below as plain paper, the light has evened out before it gets there.
    const float ends2 = smoothstep(fade - unit * .62f, fade - unit * .06f, position.y);
    const float3 day = mix(mix(sky * .962f, float3(1.012, 1.0, .985), mix(pane, 1.f, noon)), float3(1), ends2);
    const float away = length((position - (origin + side * float2(axis - .13f, .38))) / side * float2(1.18, .98));
    // On a large page the glass reaches almost to the top; the name there still stands outside the light.
    const float brow = mix(.38f, 1.f, smoothstep(0.f, max(1.f, origin.y + side * .30f), position.y));
    const float pool = exp(-away * away * 2.0f) * (1 - ends2) * brow;
    // Beyond the lamp the sheet is the page's own dark paper.
    const float3 lamp = float3(1, .885, .715) * pool * .98f + float3(.125, .108, .096) * (1 - pool);
    col *= mix(day, lamp, night);
    const float glow = length((i - float2(axis + sun * .12f, foot - .02f)) * float2(1, 2.1)) * 3.4f;
    col += night * pow(tint, float3(1.5)) * .20f * exp(-glow * glow) * step(.01f, poured);
    col += (fine - .5f) * .006f;

    const float alpha = 1 - smoothstep(fade - unit * .22f, fade, position.y);
    return half4(half3(clamp(col, 0.f, 1.f)) * half(alpha), half(alpha));
}

// Every drink on one sheet: a pencilled ring for each, and paint in the ones that have some. Swift counterpart: ColourCard.
// The picture holds one texel per drink, 64 to a row, in three bands: the colour at its foot, the colour at its head, and
// how much of it is painted.
[[ stitchable ]] half4 paintColours(float2 position, half4 color, device const float *a, int count, texture2d<half> image) {
    using namespace paint;
    if (count < 24) { return color; }
    constexpr sampler exact(coord::normalized, address::clamp_to_edge, filter::nearest);
    const float2 size = float2(a[0], a[1]), origin = float2(a[2], a[3]);
    const float cell = a[4];
    const int rows = int(a[5]), total = int(a[6]);
    const float2 touch = float2(a[7], a[8]);
    const float lift = a[9], mine = a[10], night = a[11], scale = a[12];
    const int chosen = int(a[13]);
    const float bloom = a[14];
    const float3 sky = float3(a[15], a[16], a[17]);
    const float2 sheet = float2(image.get_width(), image.get_height());

    const float unit = max(size.x, size.y / 2.164);
    const float2 p = position / unit;
    const float fine = hash(floor(position * scale));
    const float fibre = grain(p * float2(420, 300)) * .6f + grain(p * float2(190, 240) + 9) * .4f, tooth = fibre - .5f;
    float3 col = float3(.982, .967, .929) * (1 + tooth * .028f + (fine - .5f) * .012f);
    const float3 clean = col;

    // Under the finger the sheet swells, so a drop the size of a lentil can be read. The swollen part stands at `lens`, off
    // the fingertip and in from the edges; around it the sheet eases back to where it lies.
    const float reach = cell * 5.f;
    const float2 lens = mix(touch, float2(a[18], a[19]), lift);
    const float2 away = position - lens;
    const float near = clamp(1 - dot(away, away) / (reach * reach), 0.f, 1.f);
    const float swell = 1.f + lift * a[20] * near * near;
    const float2 sheetPoint = touch + away / swell + (lens - touch) * (1.f - near * near * (3.f - 2.f * near));
    const float2 q = (sheetPoint - origin) / cell;
    const float pixel = 1 / (cell * swell);
    const float ragged = (grain(q * 3.1f) - .5f) * .10f + (grain(q * 9) - .5f) * .035f;
    const float cloud = grain(q * 2.1f + 40) * .65f + grain(q * 6.3f + 7) * .35f;

    // Rows go two by two, and folded each two are one: see `ColourGrid`.
    const float fold = a[21], width = a[22] / cell, couple = a[23] / cell;
    const int nearby = int(floor(q.y / couple - .5f));
    float cover = 0;
    for (int k = 0; k < 8; k++) {
        const int row = (nearby + (k >> 2)) * 2 + ((k >> 1) & 1), partner = row ^ 1;
        if (row < 0 || row >= rows) { continue; }
        const float y = (row / 2 + .5f + (row < partner ? -.25f : .25f) * (1 - fold)) * couple;
        if (abs(q.y - y) > .8f) { continue; }
        // Some rows hold a drop less than others and space them wider, so that any number makes a whole sheet.
        const int first = row * total / rows, own = max(1, (row + 1) * total / rows - first);
        const int other = partner < rows ? (partner + 1) * total / rows - partner * total / rows : 0;
        const bool begins = own > other || (own == other && row < partner);
        const float start = width * mix(.5f / own, other > 0 ? (begins ? .5f : 1.5f) / (own + other) : .5f / own, fold);
        const float pitch = width * mix(1.f / own, other > 0 ? 2.f / (own + other) : 1.f / own, fold);
        const float2 c = float2(floor((q.x - start) / pitch) + (k & 1), row);
        if (c.x < 0 || c.x >= own) { continue; }
        const int n = first + int(c.x);
        const float s = hash(c + 3.1f), s2 = hash(c * 1.7f + 11.f), s3 = hash(c.yx * 2.3f + 5.f);
        const float2 center = float2(start + c.x * pitch, y) + (float2(s, s2) - .5f) * .16f;
        const float2 v = q - center;
        if (dot(v, v) > .50f) { continue; }
        const float angle = atan2(v.y, v.x);
        const float shape = 1 + .05f * sin(angle * 2 + s * 6.28f) + .035f * sin(angle * 3 + s2 * 6.28f) + .02f * sin(angle * 5 + s3 * 6.28f);
        const float r = (.411f + .105f * s3) * shape, d = length(v);

        // Pencil, pressed harder on one side.
        const float press = .40f + .30f * sin(angle + s2 * 6.28f), wide = max(.028f, pixel * .62f);
        const float2 slot = float2(n % 64, n / 64) + .5f;
        const float band = sheet.y / 3;
        const float2 state = float2(image.sample(exact, (slot + float2(0, band * 2)) / sheet).rg);
        const float shrink = mine * (1.f - state.x);
        const float ring = exp(-pow((d - r * (1.02f - .31f * shrink)) / wide, 2)) * press * (.75f + .5f * fibre);
        col *= mix(float3(1), float3(.36, .41, .39), ring * .46f);
        // The held one is circled in ink.
        if (n == chosen) {
            col *= mix(float3(1), float3(.10, .24, .20), exp(-pow((d - r * 1.13f) / .022f, 2)) * lift * (1.f - bloom) * (.72f + .4f * fibre));
        }

        const float3 low = float3(image.sample(exact, slot / sheet).rgb), high = float3(image.sample(exact, (slot + float2(0, band)) / sheet).rgb);
        // Paint dries off the drinks not yet had, one after another across the sheet.
        const float order = clamp(mine * 1.9f - (c.x / own * .35f + float(n) / total * .45f + s * .1f), 0.f, 1.f);
        const float full = mix(1.f, state.x, smoothstep(0.f, 1.f, order)) * state.y;
        if (full < .004f) { continue; }
        const float edge = d - r * (.55f + .45f * full) + ragged * .55f;
        const float m = 1 - smoothstep(-.02f - .10f * smoothstep(.45f, .7f, cloud), .012f + pixel, edge);
        // The colour gathers on the side the sheet was tipped to.
        const float pooled = exp(-pow(min(edge + .03f, 0.f) / .035f, 2)) * step(edge, .02f) * (.30f + .85f * smoothstep(-.6f, .9f, sin(angle + s * 2.6f - .5f)));
        const float3 tone = mix(high, low, smoothstep(-.20f, .20f, v.y + (cloud - .5f) * .22f));
        const float pale = smoothstep(.80f, .95f, min(tone.r, min(tone.g, tone.b)));
        // Laid thin in places, so the paper shows through it.
        const float bare = smoothstep(.60f, .82f, grain(q * 4.3f + s * 9 + 60));
        float den = m * (.86f + .48f * (cloud - .5f) + .32f * smoothstep(-.35f, .35f, v.y) - .12f * bare) + pooled * m * (.46f + .4f * pale);
        den *= (1 + tooth * .36f) * full;
        col *= pow(max(tone, .02f), max(den, 0.f));
        cover = max(cover, m * full);
    }

    // The chosen drop runs until its colour is the page.
    if (bloom > 0 && chosen >= 0) {
        const float2 slot = float2(chosen % 64, chosen / 64) + .5f;
        const float3 tone = mix(float3(image.sample(exact, slot / sheet).rgb), float3(image.sample(exact, (slot + float2(0, sheet.y / 3)) / sheet).rgb), .4f);
        const float2 from = (position - lens) / unit;
        const float d = length(from) + (grain(p * 5) - .5f) * .16f + (grain(p * 17) - .5f) * .05f, r = bloom * 2.7f;
        const float m = 1 - smoothstep(r - .03f, r, d), rim = exp(-pow(min(d - r + .008f, 0.f) / .012f, 2)) + .5f * exp(-pow((d - r + .07f) / .03f, 2));
        // Half its strength is kept: the first page takes over from there.
        const float thin = 1 - .5f * smoothstep(.40f, 1.f, bloom), wet = grain(p * 3.1f + 8) * .7f + grain(p * 8 + 2) * .3f;
        col = mix(col, clean * pow(max(tone, .02f), ((.35f + .8f * wet) + rim * .5f) * thin), m);
    }

    const float2 middle = mix(size * float2(.5, .44), touch, lift * .75f);
    const float far = length((position - middle) / unit * float2(1.15, .82));
    // By night the lamp is turned down on the paper and stays on the paint, or the palest would be lost in its light.
    const float glow = exp(-far * far * 3.1f);
    const float3 lamp = mix(float3(1, .835, .60) * (glow * .46f + .05f), float3(1, .90, .74) * (glow * .42f + .56f), cover) + float3(.026, .040, .046);
    const float warm = grain(p * 1.4f + 3) * .5f + smoothstep(.1f, 1.7f, p.y + p.x * .3f) * .5f;
    col *= mix(mix(float3(1), sky, warm * .75f), lamp, night);
    col += (fine - .5f) * .006f;
    return half4(half3(clamp(col, 0.f, 1.f)), 1);
}
