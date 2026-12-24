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
struct Sheet {
    texture2d<half> image;
    float3 art(float2 u) const { return float3(image.sample(soft, float2(clamp(u.x, .001f, .999f) * (2.f / 3), u.y)).rgb); }
    float3 cut(float2 u) const { return float3(image.sample(soft, float2(2.f / 3 + clamp(u.x, .003f, .997f) / 3, clamp(u.y, .003f, .997f) * .5f)).rgb); }
    float blur(float2 u) const { return float(image.sample(soft, float2(2.f / 3 + clamp(u.x, .003f, .997f) / 3, .5f + clamp(u.y, .003f, .997f) * .5f)).r); }
    float cloud(float2 p) const {
        float2 u = clamp(fract(p * .125f), .0015f, .9985f);
        return float(image.sample(soft, float2(2.f / 3 + u.x / 3, .5f + u.y * .5f)).b);
    }
};
}

[[ stitchable ]] half4 paintDrink(float2 position, half4 color, device const float *a, int count, texture2d<half> image) {
    using namespace paint;
    if (count < 84) { return color; }
    const paint::Sheet sheet{image};
    const float2 size = float2(a[0], a[1]);
    const float2 origin = float2(a[2], a[3]);
    const float side = a[4], unit = a[5], fade = a[6], time = a[7];
    const float level = a[8], halfWidth = max(a[9], .001f), round = a[10], axis = a[11], foot = a[12];
    const float poured = a[13], gate = a[14], tilt = a[15], ring = a[16];
    const float streamX = a[17], streamTop = a[18], streamOn = a[19], bandY = a[20], band = a[21];
    const float sun = a[22], reach = a[23], night = a[24], noon = a[25], scale = a[26];
    const float3 mixed = float3(a[27], a[28], a[29]), bandColor = float3(a[30], a[31], a[32]);
    const float3 tint = float3(a[33], a[34], a[35]), streamColor = float3(a[36], a[37], a[38]), sky = float3(a[39], a[40], a[41]);
    device const float *wash = a + 42;       // 6 x (x, y, radius, density)
    device const float *washColor = a + 66;  // 6 x rgb, 84 floats in all

    const float2 p = position / unit;
    const float2 i = (position - origin) / side;
    const float g1 = sheet.cloud(i * 4.2f + 3), g2 = sheet.cloud(i * 15);
    const float fine = hash(floor(position * scale));
    const float fibre = grain(p * float2(420, 300)) * .6f + grain(p * float2(190, 240) + 9) * .4f;
    const float tooth = fibre - .5f;
    float3 col = float3(.982, .967, .929) * (1 + tooth * .028f + (fine - .5f) * .012f);
    col *= mix(float3(1), tint, .035f + .035f * smoothstep(.2f, 1.9f, p.y));
    const float3 clean = col;

    // Each ingredient leaves its own wash on the sheet, as large as its share of the glass.
    for (int k = 0; k < 6; k++) {
        const float4 w = float4(wash[k * 4], wash[k * 4 + 1], wash[k * 4 + 2], wash[k * 4 + 3]);
        if (w.z < .002f) { continue; }
        const float2 q = i - w.xy;
        const float d = length(q * float2(1, 1.12)) + (sheet.cloud(i * 3.1f + float(k) * 13.7f) - .5f) * .34f + (g2 - .5f) * .085f;
        const float m = 1 - smoothstep(w.z - .035f, w.z, d);
        const float e = (d - w.z + .016f) / .011f;
        float den = m * (.24f + .55f * pow(sheet.cloud(i * 5 + float(k) * 3), 1.4f) + .16f * smoothstep(-.25f, .25f, q.y)) + exp(-e * e) * .8f * .15f;
        den *= 1 + tooth * .55f;
        col *= mix(float3(1), float3(washColor[k * 3], washColor[k * 3 + 1], washColor[k * 3 + 2]), clamp(den * w.w, 0.f, 1.f));
    }

    // Light through the glass: the shadow carries the colour of the drink.
    const float along = (foot - .012f - i.y) / .20f;
    if (along > -.12f && along < .95f) {
        const float b = .004f + .03f * max(along, 0.f);
        const float2 s = float2(i.x - sun * reach * along + (g2 - .5f) * .022f, foot - along);
        float2 cast = 0;
        for (int k = 0; k < 6; k++) {
            const float t = float(k) * 1.047f;
            const float2 q = s + b * float2(cos(t), sin(t));
            if (inside(q) > .5f) { const float3 m = sheet.cut(q); cast += float2(m.r, m.g * step(level, q.y)) / 6; }
        }
        const float f = (1 - smoothstep(.1f, .95f, along)) * (1 - noon * .35f);
        const float3 shade = mix(float3(.80, .81, .83), float3(1), .18f + .25f * g1);
        const float3 stain = mix(float3(1), pow(tint, float3(.72)), .82f);
        float3 t = mix(float3(1), shade, cast.x * .62f);
        t = mix(t, stain, cast.y * step(.01f, poured) * .86f);
        col *= mix(float3(1), t, f);
    }
    const float contact = length((i - float2(axis + sun * .03f, foot - .012f)) * float2(1, 3.6));
    col *= 1 - .17f * exp(-contact * contact * 26) * (.6f + .8f * g2);

    // The glass.
    if (inside(i) > .5f) {
        const float3 m0 = sheet.cut(i);
        const float obj = m0.r, liq = m0.g, gar = m0.b;
        const float deep = 1 - smoothstep(level, level + .30f, i.y);
        float2 j = i;
        j.y -= tilt * (i.x - axis) * deep * liq;
        j.x += .0022f * sin(i.y * 38 + time * 1.1f) * liq * gate * ring;
        const float3 img = sheet.art(j);
        const float lum = dot(sheet.art(i), float3(.3, .59, .11)), soften = max(sheet.blur(i), .02f);
        const float line = clamp((soften - lum) * 6, 0.f, 1.f), detail = pow(clamp(lum / soften, .2f, 1.7f), .75f);
        const float x = (i.x - axis) / halfWidth, e = round * halfWidth * sqrt(max(0.f, 1 - x * x));
        const float lev = level + tilt * (i.x - axis) + .0016f * sin(i.x * 70 + time * 9) * ring, nn = (g2 - .5f) * .016f;
        const float front = lev + e, back = lev - e, wet = step(.0005f, poured);
        const float cover = smoothstep(-.003f, .003f, i.y + nn * .45f - back) * wet;
        const float body = smoothstep(-.003f, .003f, i.y + nn * .22f - front);
        const float s = smoothstep(-.09f, .09f, gate * 1.25f - g1 * .55f - (1 - smoothstep(level - .1f, foot, i.y)) * .35f - .09f);
        float3 mm = mix(mixed, bandColor, abs(band) * smoothstep(-.03f, .03f, (bandY - i.y) * sign(band) + (g1 - .5f) * .10f + (g2 - .5f) * .04f));
        float3 w = mm * mix(1.f, detail, .8f) * (1 + tooth * .14f);
        w = mix(w, float3(1), (1 - body) * .26f);
        w *= 1 - .20f * exp(-abs(i.y + nn * .22f - front) / .0042f) - .13f * exp(-abs(i.y + nn * .45f - back) / .004f);
        w = mix(w, w * w, .35f * smoothstep(.62f, .98f, abs(x)) * body);
        const float rr = length(float2(i.x - streamX, (i.y - lev) / max(round, .05f)));
        w *= 1 + (1 - body) * ring * .22f * sin(rr * 120 - time * 16) * exp(-rr * 11);
        const float3 pencil = mix(float3(1), float3(.17, .21, .20), line * .80f) * (1 - .035f * obj);
        const float here = max(cover, s);
        const float3 inGlass = mix(pencil, mix(w * mix(float3(1), pencil, .55f), img, s), here);
        const float soaked = mix(max(s, smoothstep(0.f, .05f, i.y - front + nn) * wet), s, gar);
        const float3 c = mix(mix(pencil, img, soaked), inGlass, liq * (1 - gar * (1 - here)));
        const float opaque = max(gar * s * .96f, liq * here * .72f);
        col = mix(col, clean, opaque * obj);
        col *= mix(float3(1), c, obj);
    }

    // The pour, one loaded brush stroke.
    const float sw = .0058f + .0026f * grain(float2(i.y * 9 - time * 5, 1));
    const float xs = streamX + .0045f * sin(i.y * 13 - time * 7) * (1 - smoothstep(level - .5f, level, i.y)) * .6f;
    const float dx = abs(i.x - xs), on = step(streamTop, i.y) * step(i.y, level + .004f) * streamOn;
    float3 sc = mix(float3(1), streamColor, .92f) * (1 - .10f * grain(float2(i.x * 300, i.y * 26 - time * 30)));
    sc *= 1 - .24f * smoothstep(sw * .55f, sw, dx);
    col = mix(col, mix(clean, float3(1), .3f) * sc, on * (1 - smoothstep(sw - .0006f, sw + .0018f, dx)) * .95f);

    // The light of the hour.
    const float drift = (sheet.cloud(p * 2.6f + float2(time * .03f, 0)) - .5f) * .10f;
    const float2 q = float2(p.x + (p.y - .9f) * sun * .62f, p.y + p.x * .10f * sun);
    float pane = smoothstep(.02f, .16f, q.x + drift) * (1 - smoothstep(.80f, .98f, q.x + drift));
    pane *= smoothstep(.10f, .30f, q.y + drift) * (1 - smoothstep(1.62f, 1.92f, q.y + drift));
    pane *= 1 - .55f * (1 - smoothstep(0.f, .055f, abs(q.x - .5f + drift * .5f))) - .45f * (1 - smoothstep(0.f, .05f, abs(q.y - 1.02f + drift * .5f)));
    const float3 day = mix(sky * .962f, float3(1.012, 1.0, .985), mix(pane, 1.f, noon));
    const float away = length((position - (origin + side * float2(axis, .60))) / side * float2(1.28, 1.12));
    const float pool = exp(-away * away * 2.7f);
    const float3 lamp = float3(1, .835, .60) * (pool * .98f + .018f) + float3(.026, .040, .046);
    col *= mix(day, lamp, night);
    const float glow = length((i - float2(axis + sun * .12f, foot - .02f)) * float2(1, 2.1)) * 3.4f;
    col += night * pow(tint, float3(1.5)) * .20f * exp(-glow * glow) * step(.01f, poured);
    col += (fine - .5f) * .006f;

    const float alpha = 1 - smoothstep(fade - unit * .22f, fade, position.y);
    return half4(half3(clamp(col, 0.f, 1.f)) * half(alpha), half(alpha));
}
