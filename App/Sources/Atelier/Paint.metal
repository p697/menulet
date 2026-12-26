// A drink painted into its own pencil drawing. The page holds paper, washes left by each ingredient, the coloured
// shadow of the glass, pencil, paint, and the light of the hour. Swift counterpart: PaintCanvas in Ink.
// Parameters arrive as one float array; the order is written once in PaintUniforms (Swift) and once here.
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

// One sheet: the print on the left two thirds; at the right the cut (above) and its soft light plus noise (below).
// The cut holds the drawn object, how far inside the glass wall a point lies (half is on it), and the garnish.
struct Sheet {
    texture2d<half> image;
    float3 art(float2 u) const { return float3(image.sample(soft, float2(clamp(u.x, .001f, .999f) * (2.f / 3), u.y)).rgb); }
    float3 cut(float2 u) const { return float3(image.sample(soft, float2(2.f / 3 + clamp(u.x, .003f, .997f) / 3, clamp(u.y, .003f, .997f) * .5f)).rgb); }
    float wall(float2 u) const { return (cut(u).g - .5f) * .12f; }
    float blur(float2 u) const { return float(image.sample(soft, float2(2.f / 3 + clamp(u.x, .003f, .997f) / 3, .5f + clamp(u.y, .003f, .997f) * .5f)).r); }
    float cloud(float2 p) const {
        float2 u = clamp(fract(p * .125f), .0015f, .9985f);
        return float(image.sample(soft, float2(2.f / 3 + u.x / 3, .5f + u.y * .5f)).b);
    }
};
}

[[ stitchable ]] half4 paintDrink(float2 position, half4 color, device const float *a, int count, texture2d<half> image) {
    using namespace paint;
    if (count < 92) { return color; }
    const paint::Sheet sheet{image};
    const float2 origin = float2(a[2], a[3]);
    const float side = a[4], unit = a[5], fade = a[6], time = a[7];
    const float level = a[8], halfWidth = max(a[9], .001f), round = a[10], axis = a[11], foot = a[12];
    const float poured = a[13], gate = a[14], tilt = a[15], ring = a[16];
    const float streamX = a[17], streamTop = a[18], streamHead = a[19], streamOn = a[20], bandY = a[21], band = a[22];
    const float sun = a[23], reach = a[24], night = a[25], noon = a[26], scale = a[27];
    const float3 mixed = float3(a[28], a[29], a[30]), bandColor = float3(a[31], a[32], a[33]);
    const float3 tint = float3(a[34], a[35], a[36]), streamColor = float3(a[37], a[38], a[39]), sky = float3(a[40], a[41], a[42]);
    device const float *wash = a + 43;       // 6 x (x, y, radius, density), density below zero for water
    device const float *washColor = a + 67;  // 6 x rgb
    const float flood = a[85];                // the drop that ran over the page, and its colour
    const float3 dropColor = float3(a[86], a[87], a[88]);
    const float middle = a[89], finish = a[90], brim = a[91]; // of the surface, how near the drink is to its picture, and where it ends: 92 in all

    const float2 p = position / unit;
    const float2 i = (position - origin) / side;
    const float g1 = sheet.cloud(i * 4.2f + 3), g2 = sheet.cloud(i * 15);
    const float fine = hash(floor(position * scale));
    const float fibre = grain(p * float2(420, 300)) * .6f + grain(p * float2(190, 240) + 9) * .4f;
    const float tooth = fibre - .5f;
    float3 col = float3(.982, .967, .929) * (1 + tooth * .028f + (fine - .5f) * .012f);
    col *= mix(float3(1), tint, .035f + .035f * smoothstep(.2f, 1.9f, p.y));
    const float3 clean = col;

    // Once the drink is whole the print comes up entire, its own hand-laid washes included, and the ones left by the pour
    // dry pale beneath it. Its paper is white, and the last of its shade is let go toward the edges.
    const float2 rim2 = min(i, 1 - i);
    const float3 whole = mix(float3(1), min(sheet.art(i) * 1.012f, 1.f), smoothstep(0.f, .05f, min(rim2.x, rim2.y)));
    // Colour takes where the last drop landed and spreads from there.
    const float s = smoothstep(-.09f, .09f, gate * 1.30f - g1 * .50f - .42f * smoothstep(0.f, .62f, length(i - float2(streamX, level))) - .09f);
    const float dried = s;
    const float drawn = smoothstep(.05f, .24f, 1 - min(whole.r, min(whole.g, whole.b))) * dried;

    // Each ingredient leaves its own wash on the sheet, as large as its share of the glass.
    for (int k = 0; k < 6; k++) {
        const float4 w = float4(wash[k * 4], wash[k * 4 + 1], wash[k * 4 + 2], wash[k * 4 + 3]);
        if (w.z < .002f) { continue; }
        const float2 q = i - w.xy;
        // One slow wander for the whole shape and a finer one for the tide line it dries to.
        const float roam = sheet.cloud(i * 2.3f + float(k) * 13.7f) - .5f, curl = sheet.cloud(i * 7.5f + float(k) * 5.1f) - .5f;
        // A splash is a small round thing; only a wash has room to wander.
        const float free = min(1.f, w.z / .13f);
        const bool fleck = w.z < .03f;
        const float d = length(q * float2(1, 1.10)) + (roam * .36f + curl * .10f + (g2 - .5f) * .05f) * free
            + (fleck ? (sheet.cloud(i * 34 + float(k) * 3.7f) - .5f) * w.z * 1.7f : 0.f) - w.z;
        // Wet in places, dry in others: the same edge is lost here and found there.
        const float wetness = smoothstep(.38f, .66f, sheet.cloud(i * 1.9f + float(k) * 7.3f + 20));
        const float soft = min(mix(.022f, .13f, wetness), w.z * (fleck ? .16f : .75f)), m = 1 - smoothstep(-soft, fleck ? .0008f : .003f, d);
        // A fleck dries with a hard rim all the way round, as the ones on the print do.
        const float tide = fleck ? exp(-pow((d + .0012f) / .0011f, 2)) * .8f
            : exp(-pow(min(d + .006f, 0.f) / .0075f, 2)) * step(d, .003f) * (1 - .85f * wetness) * smoothstep(.44f, .62f, sheet.cloud(i * 3.1f + float(k) * 9.1f + 50));
        const float second = exp(-pow((d + .035f + curl * .10f) / .006f, 2)) * (1 - wetness) * .25f * free;
        // Where it stayed wettest a second wave of water pushed the colour back, in the largest wash only.
        const float drop = length((q - w.z * float2(-.30, .34)) * float2(.8, 1.3)) + roam * .30f + curl * .16f - w.z * .46f;
        const float edgeless = smoothstep(.35f, .62f, sheet.cloud(i * 2.7f + 31)), large = smoothstep(.16f, .24f, w.z);
        const float back = (1 - smoothstep(-.10f, .02f, drop)) * .30f * large, bloom = exp(-pow(drop / .006f, 2)) * .16f * edgeless * large;
        const float settle = .55f + .9f * (sheet.cloud(i * 3.7f + float(k) * 3) - .35f) + .22f * smoothstep(-.25f, .25f, q.y);
        const bool water = w.w < 0;
        const float3 own = max(float3(washColor[k * 3], washColor[k * 3 + 1], washColor[k * 3 + 2]), .02f);
        // Water carries only so much: a dark spirit spreads out as pale as any other, and never reads as a stain.
        const float thinned = fleck ? 1.f : min(1.f, .62f / max(-log(dot(own, float3(.3, .59, .11))), .01f));
        float den = m * (water ? .07f : max(settle, .12f) * .38f * (1 - back) + bloom) + (tide + second) * (water ? .20f : fleck ? .30f : .20f) * (fleck ? 1.f : 1 - .9f * dried);
        den *= (1 + tooth * .42f) * mix(1.f, fleck ? .8f : .22f, dried);
        col *= pow(own, max(den, 0.f) * abs(w.w) * thinned);
    }

    // Light through the glass: the shadow carries the colour of the drink.
    const float along = (foot - .012f - i.y) / .20f;
    if (along > -.12f && along < .95f) {
        const float b = .005f + .055f * max(along, 0.f);
        const float2 s = float2(i.x - sun * reach * along + (g2 - .5f) * .022f, foot - along);
        float2 cast = 0;
        for (int k = 0; k < 6; k++) {
            const float t = float(k) * 1.047f;
            const float2 q = s + b * float2(cos(t), sin(t));
            if (inside(q) > .5f) { const float3 m = sheet.cut(q); cast += float2(m.r, step(.5f, m.g) * step(level, q.y)) / 6; }
        }
        const float f = (1 - smoothstep(0.f, .85f, along)) * (1 - noon * .35f);
        const float3 shade = mix(float3(.80, .81, .83), float3(1), .18f + .25f * g1);
        // Even a black coffee lets the warmth of the sheet through its shadow.
        const float weight = min(1.f, .60f / max(-log(dot(tint, float3(.3, .59, .11))), .01f));
        const float3 stain = mix(float3(1), pow(tint, float3(.72f * weight)), .82f);
        float3 t = mix(float3(1), shade, cast.x * .62f);
        t = mix(t, stain, cast.y * step(.01f, poured) * .86f);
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
    // What stands in front of the washes hides them; only the empty glass lets a little through.
    col = mix(col, clean, drawn * .88f);
    // The glass stands on the sheet: washes and its own shadow pass behind it.
    if (inside(i) > .5f) { col = mix(col, clean, sheet.cut(i).r * .86f); }
    const float contact = length((i - float2(axis + sun * .03f, foot - .012f)) * float2(1, 3.6));
    col *= 1 - .17f * exp(-contact * contact * 26) * (.6f + .8f * g2) * (1 - .6f * dried);
    const float3 ground = col;

    // The glass.
    if (inside(i) > .5f) {
        const float3 m0 = sheet.cut(i);
        const float obj = m0.r, gar = m0.b, inner = sheet.wall(i), pixel = 1 / (side * scale);
        // The wall is where the paint stops. Along it the paint is a little shy in places, and only ever on the inside.
        const float shy = .0030f * smoothstep(.42f, .74f, sheet.cloud(i * 7 + 60)) + .0010f * g2, held = inner - shy;
        const float room = smoothstep(-pixel * .5f, pixel * 1.5f, inner), liq = room * smoothstep(-pixel, max(.0014f, pixel), held);
        const float deep = 1 - smoothstep(level, level + .30f, i.y);
        float2 j = i;
        j.y -= tilt * (i.x - middle) * deep * liq;
        j.x += .0022f * sin(i.y * 38 + time * 1.1f) * liq * gate * ring;
        const float3 img = sheet.art(j);
        const float lum = dot(sheet.art(i), float3(.3, .59, .11)), soften = max(sheet.blur(i), .02f);
        // Only a drawn line is pencilled; the pale edge of a wash on the print is not one.
        // In the liquid that leaves the edges of its ice: the unevenness of the paint there would grey the whole glass.
        const float within = smoothstep(.002f, .010f, inner) * (1 - gar);
        const float line = clamp((soften - lum - .05f * within) * 6, 0.f, 1.f) * smoothstep(.04f, .13f, 1 - lum) * (1 - .30f * within), detail = pow(clamp(lum / soften, .2f, 1.7f), .75f);
        const float3 plain = sheet.art(i);
        const float vivid = max(plain.r, max(plain.g, plain.b)) - min(plain.r, min(plain.g, plain.b));
        // The surface is the rim seen again lower down: an ellipse from wall to wall, level once the glass is still.
        const float x = (i.x - middle) / halfWidth, bow = sqrt(max(0.f, 1 - x * x)), e = round * halfWidth * bow;
        const float lev = level + tilt * (i.x - middle), nn = (g2 - .5f) * .004f * bow;
        const float front = lev + e, back = lev - e, wet = step(.0005f, poured);
        const float cover = smoothstep(-.0016f, .0016f, i.y + nn * .45f - back) * wet;
        const float body = smoothstep(-.0022f, .0022f, i.y + nn * .22f - front);
        // A layer meets the rest in the same bow as the surface. What floats has the surface to itself from its first drop.
        const float apart = (bandY + e - i.y) * sign(band) + (g1 - .5f) * .07f + (g2 - .5f) * .03f;
        const float layer = max(smoothstep(-.02f, .02f, apart), (1 - body) * step(0.f, band));
        const float3 mm = mix(mixed, bandColor, abs(band) * layer);
        // Paint in water: thin here, gathered there, and never one flat tone.
        const float load = .80f + .62f * (g1 - .28f) + .26f * (g2 - .5f) + .22f * smoothstep(lev, lev + .34f, i.y);
        float3 w = pow(max(mm, .02f), clamp(load, .55f, 1.35f)) * mix(1.f, detail, .8f) * (1 + tooth * .20f);
        w = mix(w, mm, (1 - body) * .55f);
        // The nearer it is to being this drink, the more of the picture's own paint shows, its lights and its dark edge included.
        // Where a layer is still to come it keeps to itself, and the painted surface rides down to wherever this one stands.
        const float own = finish * (1 - (1 - abs(band)) * step(.0005f, abs(band)) * max(layer, smoothstep(-.17f, -.05f, apart)));
        const float2 lid = float2(j.x, j.y - level + brim);
        w = mix(w, pow(max(w, .004f), 1 - own) * pow(max(img, .004f), own), body * own);
        w = mix(w, sheet.art(lid), (1 - body) * own * own);
        w *= 1 - .20f * exp(-abs(i.y + nn * .22f - front) / .0036f) - .13f * exp(-abs(i.y + nn * .45f - back) / .0034f);
        // It dries darker along the wall, more where it stood wettest, and the round of the glass turns away from the light.
        const float gathered = exp(-pow((held - .0030f) / .0030f, 2)) * (.10f + .34f * smoothstep(.34f, .62f, sheet.cloud(i * 5.3f + 17)));
        w = mix(w, w * w, ((.30f * (1 - smoothstep(0.f, .030f, held))) * body + gathered * (.35f + .65f * body)) * (1 - .8f * own));
        const float rr = length(float2(i.x - streamX, (i.y - lev) / max(round, .05f)));
        w *= 1 + (1 - body) * ring * .22f * sin(rr * 120 - time * 16) * exp(-rr * 11);
        const float3 pencil = mix(float3(1), float3(.17, .21, .20), line * .80f * (1 - .72f * smoothstep(.15f, .40f, vivid)));
        const float here = max(cover, s);
        const float3 inGlass = mix(pencil, mix(w * mix(float3(1), pencil, .55f * (1 - own)), img, s), here);
        // Glass, stem and garnish stay pencil until the drink is whole.
        const float3 c = mix(mix(pencil, img, s), inGlass, liq * (1 - gar * (1 - here)));
        const float opaque = max(gar * s * .96f, liq * here * .72f);
        col = mix(col, clean, opaque * obj);
        col *= mix(float3(1), c, obj);
        // The cut has done its work: what is left to see is the drawing itself, rim and leaf whole.
        col = mix(col, ground * whole, dried * mix(1.f, s, obj));
    }

    // The pour, one loaded brush stroke.
    // It leaves the bottle broad and thins as it falls.
    const float fall = smoothstep(-.4f, level, i.y);
    const float run = grain(float2(i.y * 9 - time * 5, 1)), sw = mix(.0074f, .0026f, fall) * (.78f + .48f * run);
    const float xs = streamX + .0045f * sin(i.y * 13 - time * 7) * (1 - smoothstep(level - .5f, level, i.y)) * .6f;
    const float ends = smoothstep(streamTop, streamTop + .10f, i.y) * (1 - smoothstep(streamHead - .05f, streamHead, i.y));
    // Into copper or clay it goes over the rim and is not seen again.
    const float shut = inside(i) > .5f && sheet.wall(i) < -.055f ? 1 - smoothstep(brim - .030f, brim - .004f, i.y) : 1.f;
    const float dx = abs(i.x - xs), body = sw * (.35f + .65f * ends), on = step(.001f, ends) * step(i.y, level + .004f) * streamOn * shut;
    // Pigment, not glass: thin in places, darker where it dries at the edge, and the edge itself unsteady.
    const float bleed = (grain(float2(i.x * 260, i.y * 70 - time * 24)) - .5f) * .0016f;
    const float thick = .62f + .55f * grain(float2(i.x * 120, i.y * 11 - time * 9)) + .30f * smoothstep(body * .45f, body, dx);
    const float3 sc = pow(max(mix(float3(1), streamColor, .94f), .02f), thick) * (1 + tooth * .16f);
    col = mix(col, clean * sc, on * (1 - smoothstep(body - .0010f, body + .0012f, dx + bleed)) * .96f);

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
    if (count < 21) { return color; }
    constexpr sampler exact(coord::normalized, address::clamp_to_edge, filter::nearest);
    const float2 size = float2(a[0], a[1]), origin = float2(a[2], a[3]);
    const float cell = a[4];
    const int columns = int(a[5]), total = int(a[6]);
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

    // Under the finger the sheet swells, so a drop the size of a lentil can be read.
    const float reach = cell * 4.6f;
    // Invert the radial displacement only to locate candidate cells. Move their centres
    // forward and shade round drops in screen space, so no colour stretches into a ring.
    const float2 focus = float2(a[18], a[19]);
    const float hollow = max(0.f, a[20]) * (1.f - bloom);
    const float2 ray = position - focus;
    const float distance = length(ray);
    const float span = hollow * 2.15f;
    const bool displaced = hollow > .5f && distance < span + cell * 1.5f;
    const bool inside = displaced && distance < hollow - cell * .65f;
    const float2 away = position - touch;
    const float near = clamp(1 - dot(away, away) / (reach * reach), 0.f, 1.f);
    const float swell = 1.f + lift * (hollow > 0.f ? .28f : .78f) * near * near;
    const float unpushed = max(0.f, (distance - hollow) * (2.15f / 1.15f));
    const float2 sheetPoint = displaced ? focus + ray * (min(distance, unpushed) / max(.01f, distance)) : touch + away / swell;
    const float2 q = (sheetPoint - origin) / cell;
    const float pixel = 1 / (cell * swell);
    const float ragged = (grain(q * 3.1f) - .5f) * .10f + (grain(q * 9) - .5f) * .035f;
    const float cloud = grain(q * 2.1f + 40) * .65f + grain(q * 6.3f + 7) * .35f;

    const float2 base = displaced ? floor(q) - 1.f : floor(q - .5f);
    const int samples = inside ? 0 : (displaced ? 9 : 4);
    for (int k = 0; k < samples; k++) {
        const float2 c = base + (displaced ? float2(k % 3, k / 3) : float2(k & 1, k >> 1));
        if (c.x < 0 || c.y < 0 || c.x >= columns) { continue; }
        const int n = int(c.y) * columns + int(c.x);
        if (n >= total) { continue; }
        const float s = hash(c + 3.1f), s2 = hash(c * 1.7f + 11.f), s3 = hash(c.yx * 2.3f + 5.f);
        const float2 center = c + .5f + (float2(s, s2) - .5f) * .16f;
        float2 v = q - center;
        if (displaced) {
            const float2 initial = origin + center * cell - focus;
            const float radius = max(length(initial), .001f);
            const float push = clamp(1.f - radius / span, 0.f, 1.f);
            v = (ray - initial * (1.f + push * hollow / radius)) / (cell * (1.f - push * .29f));
        }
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

        const float3 low = float3(image.sample(exact, slot / sheet).rgb), high = float3(image.sample(exact, (slot + float2(0, band)) / sheet).rgb);
        // Paint dries off the drinks not yet had, one after another across the sheet.
        const float order = clamp(mine * 1.9f - (c.x / columns * .35f + float(n) / total * .45f + s * .1f), 0.f, 1.f);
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
    }


    // Keep the header and the palette clear even when the finger is in an outer row.
    if (hollow > 0.f) {
        const float last = origin.y + ceil(float(total) / float(columns)) * cell;
        const float border = min(position.y - origin.y, last - position.y);
        col = mix(clean, col, smoothstep(-.48f * cell, .1f * cell, border));
    }

    // The chosen drop runs until its colour is the page.
    if (bloom > 0 && chosen >= 0) {
        const float2 slot = float2(chosen % 64, chosen / 64) + .5f;
        const float3 tone = mix(float3(image.sample(exact, slot / sheet).rgb), float3(image.sample(exact, (slot + float2(0, sheet.y / 3)) / sheet).rgb), .4f);
        const float2 from = (position - touch) / unit;
        const float d = length(from) + (grain(p * 5) - .5f) * .16f + (grain(p * 17) - .5f) * .05f, r = bloom * 2.7f;
        const float m = 1 - smoothstep(r - .03f, r, d), rim = exp(-pow(min(d - r + .008f, 0.f) / .012f, 2)) + .5f * exp(-pow((d - r + .07f) / .03f, 2));
        // Half its strength is kept: the first page takes over from there.
        const float thin = 1 - .5f * smoothstep(.40f, 1.f, bloom), wet = grain(p * 3.1f + 8) * .7f + grain(p * 8 + 2) * .3f;
        col = mix(col, clean * pow(max(tone, .02f), ((.35f + .8f * wet) + rim * .5f) * thin), m);
    }

    const float2 middle = mix(size * float2(.5, .44), touch, lift * .75f);
    const float far = length((position - middle) / unit * float2(1.15, .82));
    const float3 lamp = float3(1, .835, .60) * (exp(-far * far * 3.1f) * 1.02f + .05f) + float3(.026, .040, .046);
    const float warm = grain(p * 1.4f + 3) * .5f + smoothstep(.1f, 1.7f, p.y + p.x * .3f) * .5f;
    col *= mix(mix(float3(1), sky, warm * .75f), lamp, night);
    col += (fine - .5f) * .006f;
    return half4(half3(clamp(col, 0.f, 1.f)), 1);
}
