package com.ziweiliu.xiaojiudan.ui.paint

/**
 * The two shaders of iOS `App/Sources/Atelier/Paint.metal`, in AGSL (Android 13 and later). Parameters arrive as one float
 * array in the order written there. Any change to the painting belongs in both files.
 */
internal object PaintShaders {
    private const val HELPERS = """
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
        float sq(float v) { return v * v; }
        float3 soak(float3 c, float by) { return pow(max(c, float3(.02)), float3(by)); }
        float3 deepen(float3 c, float by) { return pow(max(c, float3(.004)), float3(by)); }
    """

    /** A drink painted into its own pencil drawing: paper, washes, the coloured shadow, pencil, paint and the hour's light. */
    const val DRINK = "uniform float a[92]; uniform shader image;" + HELPERS + """
        float inside(float2 i) { return step(0, i.x) * step(i.x, 1) * step(0, i.y) * step(i.y, 1); }
        // One sheet, 1296 by 864: the print on the left; at the right the cut (above) and its soft light plus noise (below).
        // The cut holds the drawn object, how far inside the glass wall a point lies (half is on it), and the garnish.
        float3 art(float2 u) { return float3(image.eval(float2(clamp(u.x, .001, .999), clamp(u.y, .001, .999)) * 864).rgb); }
        float3 cutAt(float2 u) { return float3(image.eval(float2(864, 0) + clamp(u, .003, .997) * 432).rgb); }
        float wall(float2 u) { return (cutAt(u).g - .5) * .12; }
        float blurAt(float2 u) { return float(image.eval(float2(864, 432) + clamp(u, .003, .997) * 432).r); }
        float cloud(float2 p) { return float(image.eval(float2(864, 432) + clamp(fract(p * .125), .0015, .9985) * 432).b); }
        half4 main(float2 position) {
            float2 origin = float2(a[2], a[3]);
            float side = a[4], unit = a[5], fade = a[6], time = a[7];
            float level = a[8], halfWidth = max(a[9], .001), oval = a[10], axis = a[11], foot = a[12];
            float poured = a[13], gate = a[14], tilt = a[15], ring = a[16];
            float streamX = a[17], streamTop = a[18], streamHead = a[19], streamOn = a[20], bandY = a[21], band = a[22];
            float sun = a[23], reach = a[24], night = a[25], noon = a[26], scale = a[27];
            float3 mixed = float3(a[28], a[29], a[30]), bandColor = float3(a[31], a[32], a[33]);
            float3 tint = float3(a[34], a[35], a[36]), streamColor = float3(a[37], a[38], a[39]), sky = float3(a[40], a[41], a[42]);
            float flood = a[85];                // the drop that ran over the page, and its colour
            float3 dropColor = float3(a[86], a[87], a[88]);
            float middle = a[89], finish = a[90], brim = a[91]; // of the surface, how near the drink is to its picture, and where it ends: 92 in all

            // Past its own end there is no canvas, only the page.
            if (position.y >= fade) { return half4(0); }
            float2 p = position / unit;
            float2 i = (position - origin) / side;
            float g1 = cloud(i * 4.2 + 3), g2 = cloud(i * 15);
            float fine = hash(floor(position * scale));
            float fibre = grain(p * float2(420, 300)) * .6 + grain(p * float2(190, 240) + 9) * .4;
            float tooth = fibre - .5;
            float3 col = float3(.982, .967, .929) * (1 + tooth * .028 + (fine - .5) * .012);
            col *= mix(float3(1), tint, .035 + .035 * smoothstep(.2, 1.9, p.y));
            float3 clean = col;

            // Once the drink is whole the print comes up entire, its own hand-laid washes included, and the ones left by the pour
            // dry pale beneath it. Its paper is white, and the last of its shade is let go toward the edges.
            float2 rim2 = min(i, 1 - i);
            float3 whole = mix(float3(1), min(art(i) * 1.012, 1.), smoothstep(0., .05, min(rim2.x, rim2.y)));
            // Colour takes where the last drop landed and spreads from there.
            float s = smoothstep(-.09, .09, gate * 1.30 - g1 * .50 - .42 * smoothstep(0., .62, length(i - float2(streamX, level))) - .09);
            float dried = s;
            float drawn = smoothstep(.05, .24, 1 - min(whole.r, min(whole.g, whole.b))) * dried;

            // Each ingredient leaves its own wash on the sheet, as large as its share of the glass.
            for (int k = 0; k < 6; k++) {
                float4 w = float4(a[43 + k * 4], a[43 + k * 4 + 1], a[43 + k * 4 + 2], a[43 + k * 4 + 3]);
                if (w.z < .002) { continue; }
                float2 q = i - w.xy;
                // One slow wander for the whole shape and a finer one for the tide line it dries to.
                float roam = cloud(i * 2.3 + float(k) * 13.7) - .5, curl = cloud(i * 7.5 + float(k) * 5.1) - .5;
                // A splash is a small oval thing; only a wash has room to wander.
                float free = min(1., w.z / .13);
                bool fleck = w.z < .03;
                float d = length(q * float2(1, 1.10)) + (roam * .36 + curl * .10 + (g2 - .5) * .05) * free
                    + (fleck ? (cloud(i * 34 + float(k) * 3.7) - .5) * w.z * 1.7 : 0.) - w.z;
                // Wet in places, dry in others: the same edge is lost here and found there.
                float wetness = smoothstep(.38, .66, cloud(i * 1.9 + float(k) * 7.3 + 20));
                float soft = min(mix(.022, .13, wetness), w.z * (fleck ? .16 : .75)), m = 1 - smoothstep(-soft, fleck ? .0008 : .003, d);
                // A fleck dries with a hard rim all the way oval, as the ones on the print do.
                float tide = fleck ? exp(-sq((d + .0012) / .0011)) * .8
                    : exp(-sq(min(d + .006, 0.) / .0075)) * step(d, .003) * (1 - .85 * wetness) * smoothstep(.44, .62, cloud(i * 3.1 + float(k) * 9.1 + 50));
                float second = exp(-sq((d + .035 + curl * .10) / .006)) * (1 - wetness) * .25 * free;
                // Where it stayed wettest a second wave of water pushed the colour back, in the largest wash only.
                float drop = length((q - w.z * float2(-.30, .34)) * float2(.8, 1.3)) + roam * .30 + curl * .16 - w.z * .46;
                float edgeless = smoothstep(.35, .62, cloud(i * 2.7 + 31)), large = smoothstep(.16, .24, w.z);
                float back = (1 - smoothstep(-.10, .02, drop)) * .30 * large, bloom = exp(-sq(drop / .006)) * .16 * edgeless * large;
                float settle = .55 + .9 * (cloud(i * 3.7 + float(k) * 3) - .35) + .22 * smoothstep(-.25, .25, q.y);
                bool water = w.w < 0;
                float3 own = max(float3(a[67 + k * 3], a[67 + k * 3 + 1], a[67 + k * 3 + 2]), float3(.02));
                // Water carries only so much: a dark spirit spreads out as pale as any other, and never reads as a stain.
                float thinned = fleck ? 1. : min(1., .62 / max(-log(dot(own, float3(.3, .59, .11))), .01));
                float den = m * (water ? .07 : max(settle, .12) * .38 * (1 - back) + bloom) + (tide + second) * (water ? .20 : fleck ? .30 : .20) * (fleck ? 1. : 1 - .9 * dried);
                den *= (1 + tooth * .42) * mix(1., fleck ? .8 : .22, dried);
                col *= soak(own, max(den, 0.) * abs(w.w) * thinned);
            }

            // Light through the glass: the shadow carries the colour of the drink.
            float along = (foot - .012 - i.y) / .20;
            if (along > -.12 && along < .95) {
                float b = .005 + .055 * max(along, 0.);
                float2 s = float2(i.x - sun * reach * along + (g2 - .5) * .022, foot - along);
                float2 thrown = float2(0);
                for (int k = 0; k < 6; k++) {
                    float t = float(k) * 1.047;
                    float2 q = s + b * float2(cos(t), sin(t));
                    if (inside(q) > .5) { float3 m = cutAt(q); thrown += float2(m.r, step(.5, m.g) * step(level, q.y)) / 6; }
                }
                float f = (1 - smoothstep(0., .85, along)) * (1 - noon * .35);
                float3 shade = mix(float3(.80, .81, .83), float3(1), .18 + .25 * g1);
                // Even a black coffee lets the warmth of the sheet through its shadow.
                float weight = min(1., .60 / max(-log(dot(tint, float3(.3, .59, .11))), .01));
                float3 stain = mix(float3(1), pow(tint, float3(.72 * weight)), .82);
                float3 t = mix(float3(1), shade, thrown.x * .62);
                t = mix(t, stain, thrown.y * step(.01, poured) * .86);
                col *= mix(float3(1), t, f);
            }
            // The drop from the card draws back off the page and into its glass.
            if (flood > 0) {
                float back = flood * flood * (3 - 2 * flood);
                float d = length((i - float2(axis, mix(level, foot, .35))) * float2(1, .82)) * side / unit + (grain(p * 5) - .5) * .16 + (grain(p * 17) - .5) * .05;
                float reach = back * 2.0, m = 1 - smoothstep(reach - .10, reach, d);
                float wetness = grain(p * 3.1 + 8) * .7 + grain(p * 8 + 2) * .3;
                col = mix(col, clean * soak(dropColor, (.35 + .8 * wetness) * .5), m * smoothstep(0., .25, flood));
            }
            // What stands in front of the washes hides them; only the empty glass lets a little through.
            col = mix(col, clean, drawn * .88);
            // The glass stands on the sheet: washes and its own shadow pass behind it.
            if (inside(i) > .5) { col = mix(col, clean, cutAt(i).r * .86); }
            float contact = length((i - float2(axis + sun * .03, foot - .012)) * float2(1, 3.6));
            col *= 1 - .17 * exp(-contact * contact * 26) * (.6 + .8 * g2) * (1 - .6 * dried);
            float3 ground = col;

            // The glass.
            if (inside(i) > .5) {
                float3 m0 = cutAt(i);
                float obj = m0.r, gar = m0.b, inner = wall(i), pixel = 1 / (side * scale);
                // The wall is where the paint stops. Along it the paint is a little shy in places, and only ever on the inside.
                float shy = .0030 * smoothstep(.42, .74, cloud(i * 7 + 60)) + .0010 * g2, held = inner - shy;
                float room = smoothstep(-pixel * .5, pixel * 1.5, inner), liq = room * smoothstep(-pixel, max(.0014, pixel), held);
                float deep = 1 - smoothstep(level, level + .30, i.y);
                float2 j = i;
                j.y -= tilt * (i.x - middle) * deep * liq;
                j.x += .0022 * sin(i.y * 38 + time * 1.1) * liq * gate * ring;
                float3 img = art(j);
                float lum = dot(art(i), float3(.3, .59, .11)), soften = max(blurAt(i), .02);
                // Only a drawn line is pencilled; the pale edge of a wash on the print is not one.
                // In the liquid that leaves the edges of its ice: the unevenness of the paint there would grey the whole glass.
                float within = smoothstep(.002, .010, inner) * (1 - gar);
                float line = clamp((soften - lum - .05 * within) * 6, 0., 1.) * smoothstep(.04, .13, 1 - lum) * (1 - .30 * within), detail = pow(clamp(lum / soften, .2, 1.7), .75);
                float3 plain = art(i);
                float vivid = max(plain.r, max(plain.g, plain.b)) - min(plain.r, min(plain.g, plain.b));
                // The surface is the rim seen again lower down: an ellipse from wall to wall, level once the glass is still.
                float x = (i.x - middle) / halfWidth, bow = sqrt(max(0., 1 - x * x)), e = oval * halfWidth * bow;
                float lev = level + tilt * (i.x - middle), nn = (g2 - .5) * .004 * bow;
                float front = lev + e, back = lev - e, wet = step(.0005, poured);
                float cover = smoothstep(-.0016, .0016, i.y + nn * .45 - back) * wet;
                float body = smoothstep(-.0022, .0022, i.y + nn * .22 - front);
                // A layer meets the rest in the same bow as the surface. What floats has the surface to itself from its first drop.
                float apart = (bandY + e - i.y) * sign(band) + (g1 - .5) * .07 + (g2 - .5) * .03;
                float layer = max(smoothstep(-.02, .02, apart), (1 - body) * step(0., band));
                float3 mm = mix(mixed, bandColor, abs(band) * layer);
                // Paint in water: thin here, gathered there, and never one flat tone.
                float load = .80 + .62 * (g1 - .28) + .26 * (g2 - .5) + .22 * smoothstep(lev, lev + .34, i.y);
                float3 w = soak(mm, clamp(load, .55, 1.35)) * mix(1., detail, .8) * (1 + tooth * .20);
                w = mix(w, mm, (1 - body) * .55);
                // The nearer it is to being this drink, the more of the picture's own paint shows, its lights and its dark edge included.
                // Where a layer is still to come it keeps to itself, and the painted surface rides down to wherever this one stands.
                float own = finish * (1 - (1 - abs(band)) * step(.0005, abs(band)) * max(layer, smoothstep(-.17, -.05, apart)));
                float2 lid = float2(j.x, j.y - level + brim);
                w = mix(w, deepen(w, 1 - own) * deepen(img, own), body * own);
                w = mix(w, art(lid), (1 - body) * own * own);
                w *= 1 - .20 * exp(-abs(i.y + nn * .22 - front) / .0036) - .13 * exp(-abs(i.y + nn * .45 - back) / .0034);
                // It dries darker along the wall, more where it stood wettest, and the round of the glass turns away from the light.
                float gathered = exp(-sq((held - .0030) / .0030)) * (.10 + .34 * smoothstep(.34, .62, cloud(i * 5.3 + 17)));
                w = mix(w, w * w, ((.30 * (1 - smoothstep(0., .030, held))) * body + gathered * (.35 + .65 * body)) * (1 - .8 * own));
                float rr = length(float2(i.x - streamX, (i.y - lev) / max(oval, .05)));
                w *= 1 + (1 - body) * ring * .22 * sin(rr * 120 - time * 16) * exp(-rr * 11);
                float3 pencil = mix(float3(1), float3(.17, .21, .20), line * .80 * (1 - .72 * smoothstep(.15, .40, vivid)));
                float here = max(cover, s);
                float3 inGlass = mix(pencil, mix(w * mix(float3(1), pencil, .55 * (1 - own)), img, s), here);
                // Glass, stem and garnish stay pencil until the drink is whole.
                float3 c = mix(mix(pencil, img, s), inGlass, liq * (1 - gar * (1 - here)));
                float opaque = max(gar * s * .96, liq * here * .72);
                col = mix(col, clean, opaque * obj);
                col *= mix(float3(1), c, obj);
                // The cut has done its work: what is left to see is the drawing itself, rim and leaf whole.
                col = mix(col, ground * whole, dried * mix(1., s, obj));
            }

            // The pour, one loaded brush stroke.
            // It leaves the bottle broad and thins as it falls.
            float fall = smoothstep(-.4, level, i.y);
            float run = grain(float2(i.y * 9 - time * 5, 1)), sw = mix(.0074, .0026, fall) * (.78 + .48 * run);
            float xs = streamX + .0045 * sin(i.y * 13 - time * 7) * (1 - smoothstep(level - .5, level, i.y)) * .6;
            float ends = smoothstep(streamTop, streamTop + .10, i.y) * (1 - smoothstep(streamHead - .05, streamHead, i.y));
            // Into copper or clay it goes over the rim and is not seen again.
            float shut = 1.;
            if (inside(i) > .5 && wall(i) < -.055) { shut = 1 - smoothstep(brim - .030, brim - .004, i.y); }
            float dx = abs(i.x - xs), body = sw * (.35 + .65 * ends), on = step(.001, ends) * step(i.y, level + .004) * streamOn * shut;
            // Pigment, not glass: thin in places, darker where it dries at the edge, and the edge itself unsteady.
            float bleed = (grain(float2(i.x * 260, i.y * 70 - time * 24)) - .5) * .0016;
            float thick = .62 + .55 * grain(float2(i.x * 120, i.y * 11 - time * 9)) + .30 * smoothstep(body * .45, body, dx);
            float3 sc = soak(mix(float3(1), streamColor, .94), thick) * (1 + tooth * .16);
            col = mix(col, clean * sc, on * (1 - smoothstep(body - .0010, body + .0012, dx + bleed)) * .96);

            // The light of the hour.
            float drift = (cloud(p * 2.6 + float2(time * .03, 0)) - .5) * .10;
            float2 q = float2(p.x + (p.y - .9) * sun * .62, p.y + p.x * .10 * sun);
            float pane = smoothstep(.02, .16, q.x + drift) * (1 - smoothstep(.80, .98, q.x + drift));
            pane *= smoothstep(.10, .30, q.y + drift) * (1 - smoothstep(1.62, 1.92, q.y + drift));
            pane *= 1 - .55 * (1 - smoothstep(0., .055, abs(q.x - .5 + drift * .5))) - .45 * (1 - smoothstep(0., .05, abs(q.y - 1.02 + drift * .5)));
            // Where the page goes on below as plain paper, the light has evened out before it gets there.
            float ends2 = smoothstep(fade - unit * .62, fade - unit * .06, position.y);
            float3 day = mix(mix(sky * .962, float3(1.012, 1.0, .985), mix(pane, 1., noon)), float3(1), ends2);
            float away = length((position - (origin + side * float2(axis - .13, .38))) / side * float2(1.18, .98));
            // On a large page the glass reaches almost to the top; the name there still stands outside the light.
            float brow = mix(.38, 1., smoothstep(0., max(1., origin.y + side * .30), position.y));
            float pool = exp(-away * away * 2.0) * (1 - ends2) * brow;
            // Beyond the lamp the sheet is the page's own dark paper.
            float3 lamp = float3(1, .885, .715) * pool * .98 + float3(.125, .108, .096) * (1 - pool);
            col *= mix(day, lamp, night);
            float glow = length((i - float2(axis + sun * .12, foot - .02)) * float2(1, 2.1)) * 3.4;
            col += night * pow(tint, float3(1.5)) * .20 * exp(-glow * glow) * step(.01, poured);
            col += (fine - .5) * .006;

            float alpha = 1 - smoothstep(fade - unit * .22, fade, position.y);
            return half4(half3(clamp(col, 0., 1.)) * half(alpha), half(alpha));
        }
    """

    /** Every drink on one sheet: a pencilled ring for each, and paint in the ones that have some. */
    const val COLOURS = "uniform float a[22]; uniform shader image;" + HELPERS + """
        half4 main(float2 position) {
            float2 size = float2(a[0], a[1]), origin = float2(a[2], a[3]);
            float cell = a[4];
            float columns = a[5], total = a[6];
            float2 touch = float2(a[7], a[8]);
            float lift = a[9], mine = a[10], night = a[11], scale = a[12];
            float chosen = a[13];
            float bloom = a[14];
            float3 sky = float3(a[15], a[16], a[17]);
            float rows = a[18]; // rows in one band of the picture

            float unit = max(size.x, size.y / 2.164);
            float2 p = position / unit;
            float fine = hash(floor(position * scale));
            float fibre = grain(p * float2(420, 300)) * .6 + grain(p * float2(190, 240) + 9) * .4, tooth = fibre - .5;
            float3 col = float3(.982, .967, .929) * (1 + tooth * .028 + (fine - .5) * .012);
            float3 clean = col;

            // Find candidate cells by undoing the radial push. Shade around their translated
            // centres in screen space so the round watercolour stains keep their shape.
            float reach = cell * 4.6;
            float2 focus = float2(a[19], a[20]);
            float hollow = max(0., a[21]) * (1. - bloom);
            float2 ray = position - focus;
            float gap = length(ray);
            float span = hollow * 2.15;
            bool displaced = hollow > .5 && gap < span + cell * 1.5;
            bool inside = displaced && gap < hollow - cell * .65;
            float2 away = position - touch;
            float near = clamp(1 - dot(away, away) / (reach * reach), 0., 1.);
            float swell = 1 + lift * (hollow > 0. ? .28 : .78) * near * near;
            float unpushed = max(0., (gap - hollow) * (2.15 / 1.15));
            float2 sheetPoint = displaced ? focus + ray * (min(gap, unpushed) / max(.01, gap)) : touch + away / swell;
            float2 q = (sheetPoint - origin) / cell;
            float pixel = 1 / (cell * swell);
            float ragged = (grain(q * 3.1) - .5) * .10 + (grain(q * 9) - .5) * .035;
            float cloud = grain(q * 2.1 + 40) * .65 + grain(q * 6.3 + 7) * .35;

            float2 base = displaced ? floor(q) - 1. : floor(q - .5);
            // AGSL loop bounds have to be static. Only the displaced annulus needs nine samples.
            for (int k = 0; k < 9; k++) {
                if (inside || (!displaced && k >= 4)) { continue; }
                float2 c = base + (displaced ? float2(mod(float(k), 3), floor(float(k) / 3.))
                                            : float2(mod(float(k), 2), floor(float(k) * .5)));
                if (c.x < 0 || c.y < 0 || c.x >= columns) { continue; }
                float n = c.y * columns + c.x;
                if (n >= total) { continue; }
                float s = hash(c + 3.1), s2 = hash(c * 1.7 + 11.), s3 = hash(c.yx * 2.3 + 5.);
                float2 center = c + .5 + (float2(s, s2) - .5) * .16;
                float2 v = q - center;
                float visible = 1.;
                if (displaced) {
                    float2 initial = origin + center * cell - focus;
                    float radius = max(length(initial), .001);
                    float push = clamp(1. - radius / span, 0., 1.);
                    float2 shifted = initial * (1. + push * hollow / radius);
                    v = (ray - shifted) / (cell * (1. - push * .29));
                    // A whole stain fades before it crosses the page title, the pan tray or the tabs.
                    float2 landed = (focus + shifted - origin) / cell;
                    float2 margin = min(landed, float2(columns, ceil(total / columns)) - landed);
                    visible = smoothstep(-.02, .42, min(margin.x, margin.y));
                }
                if (dot(v, v) > .50) { continue; }
                float angle = atan(v.y, v.x);
                float shape = 1 + .05 * sin(angle * 2 + s * 6.28) + .035 * sin(angle * 3 + s2 * 6.28) + .02 * sin(angle * 5 + s3 * 6.28);
                float r = (.411 + .105 * s3) * shape, d = length(v);

                // Pencil, pressed harder on one side.
                float press = .40 + .30 * sin(angle + s2 * 6.28), wide = max(.028, pixel * .62);
                float2 slot = float2(mod(n, 64), floor(n / 64)) + .5;
                float2 state = float2(image.eval(slot + float2(0, rows * 2)).rg);
                float shrink = mine * (1. - state.x);
                float ring = exp(-sq((d - r * (1.02 - .31 * shrink)) / wide)) * press * (.75 + .5 * fibre) * visible;
                col *= mix(float3(1), float3(.36, .41, .39), ring * .46);
                float3 low = float3(image.eval(slot).rgb), high = float3(image.eval(slot + float2(0, rows)).rgb);
                // Paint dries off the drinks not yet had, one after another across the sheet.
                float order = clamp(mine * 1.9 - (c.x / columns * .35 + n / total * .45 + s * .1), 0., 1.);
                float full = mix(1., state.x, smoothstep(0., 1., order)) * state.y;
                if (full < .004) { continue; }
                float edge = d - r * (.55 + .45 * full) + ragged * .55;
                float m = 1 - smoothstep(-.02 - .10 * smoothstep(.45, .7, cloud), .012 + pixel, edge);
                // The colour gathers on the side the sheet was tipped to.
                float pooled = exp(-sq(min(edge + .03, 0.) / .035)) * step(edge, .02) * (.30 + .85 * smoothstep(-.6, .9, sin(angle + s * 2.6 - .5)));
                float3 tone = mix(high, low, smoothstep(-.20, .20, v.y + (cloud - .5) * .22));
                float pale = smoothstep(.80, .95, min(tone.r, min(tone.g, tone.b)));
                // Laid thin in places, so the paper shows through it.
                float bare = smoothstep(.60, .82, grain(q * 4.3 + s * 9 + 60));
                float den = m * (.86 + .48 * (cloud - .5) + .32 * smoothstep(-.35, .35, v.y) - .12 * bare) + pooled * m * (.46 + .4 * pale);
                den *= (1 + tooth * .36) * full * visible;
                col *= soak(tone, max(den, 0.));
            }

            // The chosen drop runs until its colour is the page.
            if (bloom > 0 && chosen >= 0) {
                float2 slot = float2(mod(chosen, 64), floor(chosen / 64)) + .5;
                float3 tone = mix(float3(image.eval(slot).rgb), float3(image.eval(slot + float2(0, rows)).rgb), .4);
                float2 from = (position - touch) / unit;
                float d = length(from) + (grain(p * 5) - .5) * .16 + (grain(p * 17) - .5) * .05, r = bloom * 2.7;
                float m = 1 - smoothstep(r - .03, r, d), rim = exp(-sq(min(d - r + .008, 0.) / .012)) + .5 * exp(-sq((d - r + .07) / .03));
                // Half its strength is kept: the first page takes over from there.
                float thin = 1 - .5 * smoothstep(.40, 1., bloom), wet = grain(p * 3.1 + 8) * .7 + grain(p * 8 + 2) * .3;
                col = mix(col, clean * soak(tone, ((.35 + .8 * wet) + rim * .5) * thin), m);
            }

            float2 middle = mix(size * float2(.5, .44), touch, lift * .75);
            float far = length((position - middle) / unit * float2(1.15, .82));
            float3 lamp = float3(1, .835, .60) * (exp(-far * far * 3.1) * 1.02 + .05) + float3(.026, .040, .046);
            float warm = grain(p * 1.4 + 3) * .5 + smoothstep(.1, 1.7, p.y + p.x * .3) * .5;
            col *= mix(mix(float3(1), sky, warm * .75), lamp, night);
            col += (fine - .5) * .006;
            return half4(half3(clamp(col, 0., 1.)), 1);
        }
    """

    /** A single stain of `COLOURS`, without its sheet: what the paint takes from the light, to be multiplied onto a page. */
    const val DROP = "uniform float2 size; uniform float grit; uniform float seed; uniform float3 low; uniform float3 high;" + HELPERS + """
        half4 main(float2 position) {
            float cell = min(size.x, size.y);
            float2 c = float2(mod(seed, 9), floor(seed / 9));
            float2 v = (position - size * .5) / cell, q = v + c + .5;
            float pixel = 1 / cell;
            float2 fibres = position / grit / 393;
            float fibre = grain(fibres * float2(420, 300)) * .6 + grain(fibres * float2(190, 240) + 9) * .4, tooth = fibre - .5;
            float ragged = (grain(q * 3.1) - .5) * .10 + (grain(q * 9) - .5) * .035;
            float cloud = grain(q * 2.1 + 40) * .65 + grain(q * 6.3 + 7) * .35;
            float s = hash(c + 3.1), s2 = hash(c * 1.7 + 11.), s3 = hash(c.yx * 2.3 + 5.);
            float angle = atan(v.y, v.x);
            float shape = 1 + .05 * sin(angle * 2 + s * 6.28) + .035 * sin(angle * 3 + s2 * 6.28) + .02 * sin(angle * 5 + s3 * 6.28);
            float r = (.395 + .03 * s3) * shape, d = length(v);
            float press = .40 + .30 * sin(angle + s2 * 6.28), wide = max(.028, pixel * .62);
            float3 col = mix(float3(1), float3(.36, .41, .39), exp(-sq((d - r * 1.02) / wide)) * press * (.75 + .5 * fibre) * .46);
            float edge = d - r + ragged * .55;
            float m = 1 - smoothstep(-.02 - .10 * smoothstep(.45, .7, cloud), .012 + pixel, edge);
            float pooled = exp(-sq(min(edge + .03, 0.) / .035)) * step(edge, .02) * (.30 + .85 * smoothstep(-.6, .9, sin(angle + s * 2.6 - .5)));
            float3 tone = mix(high, low, smoothstep(-.20, .20, v.y + (cloud - .5) * .22));
            float pale = smoothstep(.80, .95, min(tone.r, min(tone.g, tone.b)));
            float bare = smoothstep(.60, .82, grain(q * 4.3 + s * 9 + 60));
            float den = m * (.86 + .48 * (cloud - .5) + .32 * smoothstep(-.35, .35, v.y) - .12 * bare) + pooled * m * (.46 + .4 * pale);
            col *= soak(tone, max(den * (1 + tooth * .36), 0.));
            return half4(half3(clamp(col, 0., 1.)), 1);
        }
    """
}
