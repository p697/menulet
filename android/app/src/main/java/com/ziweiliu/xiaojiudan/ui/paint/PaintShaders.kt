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

    /** A drink painted into its own pencil drawing: paper, marks, the coloured shadow, pencil, ice, paint, fruit and the hour's light. */
    /**
     * What `DRINK` says before its numbers are packed. There `a` is written as one array of single numbers, as [PaintFrame]
     * writes it, but a phone gives each of those the room of four.
     */
    const val DRINK_SOURCE = """
        uniform float a[84];
        uniform float4 marked[24];  // per mark: from, to, strength; rgb
        uniform float4 flying[32];  // per drop: x, y, radius, flat; rgb
        uniform float4 fruit[8];    // per piece: its box; across, up, turn, there
        uniform float4 ice[80];     // per lump: x, y, height, half; round, seed, rough, shown; three axes
        uniform shader image;
        // The water: what each cell takes from the light, by eights. Below it a row of the finished drink's colours from the
        // surface down, and one of the surface from wall to wall.
        uniform shader dyes;
    """ + HELPERS + """
        float inside(float2 i) { return step(0, i.x) * step(i.x, 1) * step(0, i.y) * step(i.y, 1); }
        // One sheet, 1296 by 864: the print on the left; at the right the cut (above) and its soft light plus noise (below).
        // The cut holds the drawn object, how far inside the glass wall a point lies (half is on it), and the garnish.
        float3 art(float2 u) { return float3(image.eval(float2(clamp(u.x, .001, .999), clamp(u.y, .001, .999)) * 864).rgb); }
        float3 cutAt(float2 u) { return float3(image.eval(float2(864, 0) + clamp(u, .003, .997) * 432).rgb); }
        float wall(float2 u) { return (cutAt(u).g - .5) * .12; }
        float blurAt(float2 u) { return float(image.eval(float2(864, 432) + clamp(u, .003, .997) * 432).r); }
        float cloud(float2 p) { return float(image.eval(float2(864, 432) + clamp(fract(p * .125), .0015, .9985) * 432).b); }
        float3 dyeAt(float2 i) {
            float2 size = float2(a[75], a[76]);
            return float3(dyes.eval(clamp((i - float2(a[71], a[72])) / float2(a[73], a[74]) * size, float2(.5), size - .5)).rgb) * 8;
        }
        // A lump of ice: a cube with round edges, clear at its skin and white at its heart, with the far edges showing through.
        // `shape` is how round, how rough, and its seed.
        float box(float3 p, float h, float3 shape) {
            float3 w = sin(p.yzx / h * 2.1 + shape.z) * sin(p.zxy / h * 1.7 + shape.z * 2);
            p *= 1 + mix(.030, .13, shape.y) * w;
            float3 q = abs(p) - h + shape.x;
            return length(max(q, 0.)) + min(max(q.x, max(q.y, q.z)), 0.) - shape.x;
        }
        float3 facing(float3 p, float h, float3 shape) {
            float2 e = float2(h * .03, 0);
            return normalize(float3(box(p + e.xyy, h, shape) - box(p - e.xyy, h, shape), box(p + e.yxy, h, shape) - box(p - e.yxy, h, shape), box(p + e.yyx, h, shape) - box(p - e.yyx, h, shape)));
        }
        // How near a point is to an edge of the cube, 1 on it.
        float edgeOf(float3 p) { p = abs(p); return max(min(p.x, p.y), min(max(p.x, p.y), p.z)); }
        // One of the ellipses a round glass is made of: how far a point is from its line, outside positive, in sides.
        float ring(float2 q, float2 r) { float d = length(q / r); return (d - 1) * d / max(length(q / (r * r)), .001); }
        float froth(float2 p, float n, out float rim) {
            float2 q = p * n, c = floor(q);
            float m = 9;
            for (int y = -1; y < 2; y++) {
                for (int x = -1; x < 2; x++) {
                    float2 g = c + float2(x, y), h = float2(hash(g), hash(g + 7.7));
                    m = min(m, length(q - g - h * .8 - .1) - (.22 + .34 * hash(g + 3.1)));
                }
            }
            rim = exp(-sq(m / .085));
            return smoothstep(.05, -.05, m);
        }
        half4 main(float2 position) {
            float2 origin = float2(a[2], a[3]);
            float side = a[4], unit = a[5], fade = a[6], time = a[7];
            float level = a[8], halfWidth = max(a[9], .001), oval = a[10], axis = a[11], foot = a[12];
            float poured = a[13], gate = a[14], tilt = a[15], scale = a[16];
            float sun = a[17], reach = a[18], night = a[19], noon = a[20];
            float3 sky = float3(a[21], a[22], a[23]), tint = float3(a[24], a[25], a[26]);
            float flood = a[27];                // the drop that ran over the page, and its colour
            float3 dropColor = float3(a[28], a[29], a[30]);
            float middle = a[31], finish = a[32], brim = a[33], loose = a[34]; // of the surface, how near the drink is to its picture, where it ends, how much still moves
            float foam = a[35], fizz = a[36], wash = a[37], damp = a[38], wet = a[39];
            float4 rim = float4(a[40], a[41], max(a[42], .001), max(a[43], .001));
            bool opaque = a[44] > .5, crust = a[45] > .5;
            float2 last = float2(a[46], a[47]);  // where the colour takes first
            float4 bottom = float4(a[48], a[49], max(a[50], .001), max(a[51], .001)); // the bow the drink ends in: x, y, half width, half height
            float marks = a[52], lumps = a[53], pieces = a[54], specks = a[55];
            float tip = a[56], bowl = a[57];     // from how far above it is seen; the widest half of the glass
            // The stream is 58 to 70: x, top, head, how open; width, thick; side x, y0, y1, on; rgb. The water's grid is 71 to 76.
            float3 lid = float3(a[77], a[78], a[79]);
            float climbed = a[80], cold = a[81]; // how far its own colour has come up a cup nobody can see into, and whether it frosts
            float2 shoulder = float2(a[82], a[83]); // the wall at the height of the full drink: half its width, and its middle

            // Past its own end there is no canvas, only the page.
            if (position.y >= fade) { return half4(0); }
            float2 p = position / unit, i = (position - origin) / side;
            float within = inside(i), pixel = 1 / (side * scale);
            float g1 = cloud(i * 4.2 + 3), g2 = cloud(i * 15);
            float fine = hash(floor(position * scale));
            float fibre = grain(p * float2(420, 300)) * .6 + grain(p * float2(190, 240) + 9) * .4;
            float tooth = fibre - .5;
            float3 col = float3(.982, .967, .929) * (1 + tooth * .028 + (fine - .5) * .012);
            col *= mix(float3(1), tint, .035 + .035 * smoothstep(.2, 1.9, p.y));
            float3 clean = col;

            // The surface tips and ripples; in the finished picture the painted one goes along with it.
            float inner = within > .5 ? wall(i) : -1.;
            float2 mouth = i - rim.xy;
            float lip = ring(mouth, rim.zw), arc = sqrt(max(0., 1 - sq(mouth.x / rim.z)));
            float2 j = i;
            j.y -= tilt * (i.x - middle) * (1 - smoothstep(level, level + .30, i.y)) * smoothstep(0., .004, inner) * step(.999, gate);
            float2 edge = min(i, 1 - i);
            float3 whole = mix(float3(1), min(art(j) * 1.012, 1.), smoothstep(0., .05, min(edge.x, edge.y)) * within);

            // What is laid on last. It stands before the glass, so the glass behind it is drawn from its other side.
            float3 cut = within > .5 ? cutAt(i) : float3(0, 0, 0);
            float laid = 0;
            for (int k = 0; k < 4; k++) {
                if (float(k) >= pieces) { break; }
                float4 f = fruit[k * 2];
                laid = max(laid, step(f.x, i.x) * step(i.x, f.z) * step(f.y, i.y) * step(i.y, f.w));
            }
            float crusted = crust ? 1 - smoothstep(.016, .024, abs(lip)) * 1. : 0.;
            // Salt is part of the glass, a slice of fruit that hangs over it is not.
            float gar = cut.b * laid * (1 - crusted * (1 - smoothstep(.35, .65, cut.b)));
            float2 other = float2(2 * axis - i.x, i.y);
            bool mirrored = gar > .02 && inside(other) > .5;
            float2 bare = mirrored ? other : i;
            float3 kept = mirrored ? cutAt(bare) : cut;
            // Heaped ice and leaves over the mouth are no part of the glass.
            float heap = step(i.y, rim.y) * smoothstep(.004, .010, lip) * (1 - crusted);
            float obj = kept.r * (1 - heap);
            if (mirrored) { obj *= (1 - smoothstep(.02, .10, kept.b * laid)) * (1 - crusted); }
            // From the mouth down to where the drink will stand the wall is known only by its two ends.
            float neck = clamp((i.y - rim.y) / max(brim - rim.y, .001), 0., 1.);
            float flank = opaque ? 1. : abs(abs(i.x - mix(rim.x, shoulder.y, neck)) - mix(rim.z, shoulder.x, neck));
            float necked = step(rim.y, i.y) * step(i.y, brim + .006);

            // Once the drink is whole the print comes up entire, its own hand-laid washes included.
            // Colour takes where the last thing landed and spreads from there.
            float s = smoothstep(-.09, .09, gate * 1.34 - g1 * .50 - .46 * smoothstep(0., .62, length(i - last)) - .09);

            // The marks on the sheet are the print's own. They creep out from the glass in the order the drink went in.
            if (within > .5 && wash > .001) {
                float2 from = abs(i - float2(axis, (rim.y + foot) * .5)) - float2(bowl * .82, (foot - rim.y) * .5 - .10);
                float order = clamp((length(max(from, 0.)) + min(max(from.x, from.y), 0.)) / .27 + (g1 - .5) * .55 + (cloud(i * 2.1 + 40) - .5) * .5, .02, 1.02) + (g2 - .5) * .05;
                float front = wash * 1.12, away = 1 - max(cut.r, smoothstep(.02, .3, cut.b)), on = smoothstep(order, order + .045, front) * away;
                float3 taken = -log(max(whole, .02));
                float d = max(taken.r, max(taken.g, taken.b));
                d = min(d, .16 + (d - .16) * .45);
                float3 own = float3(.3); float strength = 0, sum = 0;
                for (int k = 0; k < 12; k++) {
                    if (float(k) >= marks) { break; }
                    float4 m = marked[k * 2];
                    float start = m.x, end = m.y;
                    float w = smoothstep(start - .08, start + .08, order) * (1 - smoothstep(end - .08, end + .08, order));
                    float3 c = -log(max(marked[k * 2 + 1].rgb, .02));
                    own += w * c / max(max(c.r, max(c.g, c.b)), .05); strength += w * m.z; sum += w;
                }
                own = (own - .3) / max(sum, .01); strength /= max(sum, .01);
                float tide = exp(-sq((front - order - .03) / .022)) * damp * .9 * smoothstep(.01, .04, d);
                float3 fresh = exp(-own * (d * strength * (2.5 + .9 * (g1 - .5)) + tide * .05) * (1 + tooth * .5));
                // Dry, they are the print's.
                float3 mark = mix(float3(1), mix(whole, fresh, damp), on);
                col *= mix(float3(1), mark, away * (1 - s));
            }
            // Light through the glass: the shadow carries the colour of the drink.
            float along = (foot - .012 - i.y) / .20;
            if (along > -.12 && along < .95) {
                float b = .005 + .065 * max(along, 0.);
                float2 c = float2(i.x - sun * reach * along + (g2 - .5) * .022, foot - along);
                float2 thrown = float2(0);
                for (int k = 0; k < 8; k++) {
                    float t = float(k) * 2.399;
                    float2 q = c + b * sqrt((float(k) + .5) / 8) * float2(cos(t), sin(t));
                    if (inside(q) > .5) { float3 m = cutAt(q); float gone = m.r * (1 - m.b); thrown += float2(gone, smoothstep(.49, .53, m.g) * gone * smoothstep(level - .01, level + .01, q.y)) / 8; }
                }
                float f = (1 - smoothstep(.05, .88, along)) * (1 - noon * .35);
                float3 shade = mix(float3(.80, .81, .83), float3(1), .18 + .25 * g1);
                // Even a black coffee lets the warmth of the sheet through its shadow.
                float weight = min(1., .60 / max(-log(dot(tint, float3(.3, .59, .11))), .01));
                float core = exp(-sq((c.x - axis) / (halfWidth * .42 + .02)));
                float3 stain = mix(float3(1), deepen(tint, .66 * weight * (1 - .40 * core)), .84);
                float3 t = mix(float3(1), shade, thrown.x * .64);
                t = mix(t, stain, thrown.y * wet * .84);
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
            // What stands in front of the shadow hides it; only the glass lets a little through.
            col = mix(col, clean, smoothstep(.05, .24, 1 - min(whole.r, min(whole.g, whole.b))) * s * .88);
            col = mix(col, clean, max(obj, gar * s) * .86);
            float contact = length((i - float2(axis + sun * .03, foot - .012)) * float2(1, 3.6));
            col *= 1 - .17 * exp(-contact * contact * 26) * (.6 + .8 * g2) * (1 - .6 * s);
            float3 ground = col;

            bool settled = gate >= .9999 && loose < .0005;
            if (settled) {
                col = ground * whole;
            } else {
                // The empty glass is a pencil drawing: its walls, its mouth and its foot, and nothing of what it will hold.
                float room = smoothstep(.0035, .0095, mirrored ? wall(bare) : inner);
                float base = smoothstep(-.007, -.002, ring(i - bottom.xy, bottom.zw)) * step(bottom.y, i.y);
                float over = step(i.y, rim.y + rim.w * arc) * step(abs(mouth.x), rim.z);
                float lines = max(max(1 - max(room, opaque ? over * smoothstep(-.006, -.010, lip) : 0.), 1 - smoothstep(.0035, .0075, abs(lip))), max(max(base, crusted), necked * (1 - smoothstep(.007, .013, flank))));
                float3 plain = art(bare);
                float lum = dot(plain, float3(.3, .59, .11)), soften = max(blurAt(bare), .02), vivid = max(plain.r, max(plain.g, plain.b)) - min(plain.r, min(plain.g, plain.b));
                // What is heaped over a cup hides the far side of its mouth.
                float veiled = opaque && cold > .5 ? 1 - smoothstep(-.35, -.15, mouth.y / rim.w) : 0.;
                float line = (1 - veiled) * clamp((soften - lum) * 6, 0., 1.) * smoothstep(.04, .13, 1 - lum) * (1 - .72 * smoothstep(.15, .40, vivid)) * lines;
                // Where fruit hides both sides of the mouth it is drawn on from what is known of it.
                float unseen = necked * (1 - smoothstep(.2, .6, obj)), hand = (.55 + .9 * g1) * within;
                float drawn = max(line, max((mirrored && (kept.b > .1 || crusted > .5) ? .5 : mix(.16, .5, veiled)) * exp(-sq(lip / .0016)), unseen * .5 * exp(-sq(flank / .0016))) * hand);
                float3 pencil = mix(float3(1), float3(.17, .21, .20), drawn * .80 * max(obj, max(step(abs(lip), .006), unseen * step(flank, .006))));

                // The surface is the mouth seen again lower down: an ellipse from wall to wall, level once the glass is still.
                float shy = .0030 * smoothstep(.42, .74, cloud(i * 7 + 60)) + .0010 * g2;
                float held = opaque ? -lip - .008 : inner - shy;
                float liq = (opaque ? smoothstep(-pixel, pixel * 1.5, -lip - .006) : smoothstep(-pixel * .5, pixel * 1.5, inner)) * smoothstep(-pixel, max(.0014, pixel), held) * within;
                float x = (i.x - middle) / halfWidth, bow = sqrt(max(0., 1 - x * x)), e = oval * halfWidth * bow;
                float ripple = (float(dyes.eval(float2(clamp(x * .5 + .5, 0., 1.) * 63 + .5, a[76] + 1.5)).r) - .5) / 20 * bow;
                float lev = level + ripple + tilt * (i.x - middle), nn = (g2 - .5) * .004 * bow;
                float head = foam * (.86 + .28 * cloud(float2(i.x * 9, 3))) * smoothstep(0., .5, bow + .35), crown = lev - head;
                float front = lev + e, back = crown - e, frothy = step(.001, foam);
                float cover = smoothstep(-.0016, .0016, i.y + nn * .45 - back) * wet;
                float body = smoothstep(-.0022, .0022, i.y + nn * .22 - front - (cloud(i * 38) - .5) * .010 * step(.004, foam)), face = smoothstep(-.002, .002, i.y - (crown + e));
                float ready = finish * smoothstep(0., .35, gate);

                // The ice, from the back of the glass to the front: how it shades what is behind it, how thin it makes the drink, its own
                // light and dark, and what of it is dry.
                float3 lump = float3(1); float bareIce = 1, dry = 0;
                float2 look = i + float2(ripple * .6 * cos(i.y * 60), 0) * body * liq;
                if (inner > -.03 || i.y < rim.y + rim.w || opaque) {
                    float ca = sqrt(1 - tip * tip);
                    for (int k = 0; k < 16; k++) {
                        if (float(k) >= lumps) { break; }
                        float4 c = ice[k * 5], c2 = ice[k * 5 + 1];
                        float2 q = look - c.xy;
                        float h = c.w, seed = c2.y;
                        if (dot(q, q) > h * h * 3.4) { continue; }
                        float3 shape = float3(c2.x, c2.z, seed);
                        float3x3 m = float3x3(ice[k * 5 + 2].xyz, ice[k * 5 + 3].xyz, ice[k * 5 + 4].xyz);
                        float3 ro = float3(q, h * 2) * m, rd = float3(0, 0, -1) * m;
                        float t = 0, near = 9; float3 at = ro;
                        for (int n = 0; n < 22; n++) {
                            at = ro + rd * t;
                            float d = box(at, h, shape);
                            near = min(near, d);
                            if (d < h * .003 || t > h * 4) { break; }
                            t += d * .92;
                        }
                        float cov = (1 - smoothstep(-.1 * pixel, pixel * 1.3, near)) * c2.w;
                        if (cov < .004) { continue; }
                        float3 nf = facing(at, h, shape), nv = m * nf, side3 = abs(nf);
                        float3 into = refract(rd, nf, 1 / 1.31);
                        if (dot(into, into) < .1) { into = rd; }
                        float r = h * .05; float3 far = at;
                        for (int n = 0; n < 14; n++) { far = at + into * r; float d = -box(far, h, shape); if (d < h * .006 || r > h * 4) { break; } r += d * .95; }
                        float2 uv = (side3.x > side3.y && side3.x > side3.z ? at.yz : side3.y > side3.z ? at.xz : at.xy) / h;
                        float n1 = cloud(uv * 2.3 + seed * 3.1), n2 = cloud(uv * 8 + seed);
                        float lit = dot(nv, normalize(float3(-.42, -.78, .46))), turned = 1 - clamp(nv.z, 0., 1.);
                        float tone = mix(.64, .985, smoothstep(-.40, .70, lit)) - (n1 - .47) * .26 - (n2 - .5) * .10;
                        float3 heart = (at + far) * .5 / h;
                        float core = exp(-dot(heart, heart) * 1.5) * (1 - .55 * turned);
                        tone = mix(tone, 1., core * smoothstep(.22, .62, n1 + .25 * (n2 - .4)) * .80);
                        float hidden = smoothstep(.84, .93, edgeOf(far / h)) * smoothstep(.34, .60, cloud(uv * 1.6 + seed * 5) + .08) * (1 - turned);
                        float crest = smoothstep(.80, .93, edgeOf(at / h));
                        tone -= hidden * .085;
                        tone = mix(tone, 1., crest * smoothstep(-.1, .5, lit) * .7 * smoothstep(.30, .55, n2 + .10)) - crest * (1 - smoothstep(-.4, .1, lit)) * .06;
                        // A pencil line round it, lost here and found there.
                        tone -= smoothstep(.62, .90, turned) * smoothstep(.30, .56, cloud(uv * 3 + seed * 7) + .10) * .26;
                        tone = clamp(tone, .30, 1.);
                        float3 there = m * at;
                        float above = smoothstep(-.0012, .0012, (wet > .5 ? lev : 9.) - (c.z + there.y * ca - there.z * tip) + (g2 - .5) * .003);
                        float clear = mix(.86, .40, smoothstep(-.35, .75, lit)) + (n1 - .47) * .55 + (n2 - .5) * .22;
                        clear = mix(clear, .34, core * .55 * smoothstep(.25, .6, n1 + .1));
                        clear = mix(clear, .26, crest * smoothstep(-.2, .5, lit) * smoothstep(.32, .56, n2 + .08) * .8);
                        clear = clamp(mix(clear, .98, smoothstep(.55, .95, turned) * .75 * (1 - crest * .4)) + hidden * .10, .2, 1.);
                        lump = mix(lump, float3(mix(1., tone, .30), clear, tone), cov);
                        bareIce *= 1 - cov;
                        dry = mix(dry, above, cov);
                    }
                }

                // Paint in water: thin here, gathered there, and never one flat tone.
                float2 warp = float2(cloud(i * 9 + time * .02) - .5, cloud(i * 9 + 17 - time * .02) - .5) * .018;
                float3 takes = max(dyeAt(i + warp), 0.);
                float3 gx = dyeAt(i + warp + float2(.006, 0)) - dyeAt(i + warp - float2(.006, 0)), gy = dyeAt(i + warp + float2(0, .006)) - dyeAt(i + warp - float2(0, .006));
                float seam = min(length(float2(length(gx), length(gy))) * .55, 1.);
                float3 mm = exp(-takes);
                float load = .80 + .62 * (g1 - .28) + .26 * (g2 - .5) + .22 * smoothstep(lev, lev + .34, i.y) + seam * .30;
                float3 w = deepen(max(mm, .02), clamp(load, .55, 1.5)) * (1 + tooth * .20);
                w = mix(w, deepen(mm, .62), (1 - body) * .75);
                // The nearer it is to being this drink, the more of the picture's own colour is in it.
                float3 tone = float3(dyes.eval(float2(clamp((i.y - brim) / max(bottom.y - brim, .01), 0., 1.) * 15 + .5, a[76] + .5)).rgb);
                float3 taken = -log(max(tone, .02)) * .92;
                float3 pic = deepen(tone, .84 + .55 * (g1 - .28) + .30 * (g2 - .5)) * exp(-clamp(takes - taken, -.8, .8) * .85 * body * smoothstep(0., .5, loose));
                w = mix(w, deepen(w, 1 - finish) * deepen(pic, finish), body);
                float3 top = deepen(lid, .80 + .5 * (g1 - .28) + .25 * (g2 - .5));
                w = mix(w, top, (1 - body) * max(finish * finish * .8, ready) * (1 - frothy));
                w = mix(w, w * (1.06 + .5 * (x * .12 - (i.y - lev) / max(e, .004) * .10)), (1 - body) * (1 - ready));
                w *= 1 - .20 * exp(-abs(i.y + nn * .22 - front) / .0036) * (1 - .6 * frothy) - .13 * exp(-abs(i.y + nn * .45 - back) / .0034);
                // It dries darker along the wall, more where it stood wettest, and the round of the glass turns away from the light.
                float gathered = exp(-sq((held - .0030) / .0030)) * (.10 + .34 * smoothstep(.34, .62, cloud(i * 5.3 + 17)));
                w = mix(w, w * w, ((.30 * (1 - smoothstep(0., .030, held))) * body + gathered * (.35 + .65 * body)) * (1 - .5 * finish));
                if (fizz > .003) {
                    float up = 0;
                    for (int k = 0; k < 2; k++) {
                        float n = k == 0 ? 46 : 78;
                        float2 q = float2(i.x * n, i.y * n * .55 + time * (k == 0 ? 2.1 : 2.9));
                        q.x += .25 * sin(q.y * 1.7 + float(k));
                        float2 c = floor(q);
                        if (hash(c + float(k) * 9) > 1 - .34 * fizz) {
                            float2 f = (fract(q) - .5 - float2(hash(c + 2) - .5, hash(c + 5) - .5) * .45) * float2(1, 1 / .55);
                            float r = .10 + .14 * hash(c + 1), d = length(f);
                            up += exp(-sq((d - r) / .05)) * (.55 + .45 * smoothstep(.2, -.3, f.x + f.y)) + .25 * smoothstep(r, 0., d) * smoothstep(.1, -.2, f.x + f.y);
                        }
                    }
                    w = mix(w, min(float3(1), w * 1.5 + .34), clamp(up, 0., 1.) * body * .62);
                }
                // Ice takes the place of drink, so there it is paler, and shows its own light and dark.
                float dip = 1 - dry;
                float3 iced = deepen(w, lump.g) * lump.r;
                iced = mix(iced, iced * (1 - (1 - lump.b) * float3(.95, .8, .68) * .26), 1 - smoothstep(.2, 1.3, dot(takes, float3(.33))));
                w = mix(w, iced, max(body, dip * (1 - frothy)));
                if (foam > .001) {
                    float r1, r3;
                    float f1 = froth(i + float2(0, ripple), 52, r1); froth(i * 1.03 + .3, 125, r3);
                    float some = smoothstep(.52, .70, cloud(i * 22));
                    float3 cream = mix(float3(.995, .965, .94), deepen(mm, .45), .16 + .30 * smoothstep(.3, .75, cloud(i * 13 + 4)));
                    float3 fo = cream * (1 - r1 * .13 * some - r3 * .035 + f1 * .02) * (1 - .16 * exp(-sq((i.y - front) / .0035)));
                    fo = mix(fo, cream * (1 - .12 * exp(-abs(i.y - (crown + e)) / .003)), 1 - face);
                    w = mix(w, fo, (1 - body) * .93);
                }

                // Dry ice is bare paper and pencil. Behind copper or clay it is out of sight.
                float seen = opaque ? 1 - smoothstep(-.004, 0., i.y - rim.y - rim.w * arc * .94) * step(abs(mouth.x), rim.z * 1.04) : 1.;
                float keep = mix(1., smoothstep(-.0045, -.001, inner), opaque ? 0. : smoothstep(rim.y + .02, rim.y + .05, i.y)) * seen;
                // What stands out of a drink takes the light of the drink, not the cold of the paper.
                float close = keep * wet * (1 - smoothstep(0., .25, level - i.y));
                float3 dryIce = 1 - (1 - max(lump.b, .40)) * mix(float3(1.02, .82, .68) * mix(.95, .62, wet), float3(.42, .40, .38), close) * keep;
                dryIce = mix(dryIce, dryIce * deepen(max(mm, .06), .26), (1 - bareIce) * close);
                float here = liq * cover;
                float under = here * max(body, dip * (1 - frothy)), lost = here * (1 - body) * frothy * face * .80;
                float3 g = mix(float3(1), w, here);
                g = mix(g, mix(float3(1), deepen(mm, .35), .16), here * (1 - body) * (1 - bareIce) * mix(.97 * dry, .36, frothy));
                g *= 1 - .22 * exp(-sq((dry - .5) / .28)) * here * (1 - body) * (1 - bareIce) * (1 - frothy);
                col = mix(col, clean, here * .72 * (1 - (1 - bareIce) * (1 - under) * (1 - lost)));
                col *= mix(g, g * pencil, .55 * here + 1 - here);
                col *= mix(float3(1), dryIce, (1 - under) * (1 - lost));

                // Copper, silver and clay hide the drink and take on its cold instead: their colour comes up with the level behind an
                // edge of frost, with the drops that stand on them.
                if (opaque && climbed > .001) {
                    float around = (i.x - axis) / max(bowl * 1.12, .001), sag = rim.w * sqrt(max(0., 1 - around * around));
                    float tideline = mix(foot + .015, rim.y - rim.w * 1.2, climbed) + sag + (g1 - .5) * .050 + (g2 - .5) * .022;
                    float metal = max(obj, crusted) * (1 - gar) * smoothstep(-.0050, .0015, lip), beneath = i.y - tideline;
                    float3 itself = min(art(bare) * 1.012, 1.);
                    // Frost is thickest where it has just formed, and fine as salt at its edge.
                    float rime = cold * exp(-max(beneath, 0.) / .045) * smoothstep(-.030, .004, beneath + (grain(i * 210) - .5) * .030);
                    float3 frosted = mix(itself, 1 - (1 - itself) * float3(.34, .26, .22), rime * (.62 + .5 * (g2 - .4)));
                    col = mix(col, ground * frosted, metal * smoothstep(-.004, .014, beneath + (grain(i * 150) - .5) * .012));
                    col *= 1 - rime * metal * float3(.10, .055, .030) * (1 - smoothstep(0., .014, beneath));
                }

                // The pour, one loaded brush stroke. It leaves the bottle broad and thins as it falls.
                if (a[61] > .001) {
                    float sx = a[58], t0 = a[59], hd = a[60], thick = a[63];
                    float3 ink = float3(a[68], a[69], a[70]);
                    float fall = smoothstep(-.5, level, i.y), run = grain(float2(i.y * mix(9., 2., thick) - time * mix(5., 1.6, thick), 1));
                    float sw = a[62] * mix(1., .36, fall) * (1 + thick * .5 * exp(-sq((i.y - hd) / .02))) * (1 + (.48 * run - .22) * (1 - .75 * thick)) * a[61];
                    float xs = sx + .0038 * sin(i.y * 13 - time * 7) * (1 - smoothstep(level - .5, level, i.y)) * (1 - .6 * thick);
                    float ends = smoothstep(t0, t0 + .09, i.y) * (1 - smoothstep(hd - .012, hd, i.y)), dx = abs(i.x - xs), bd = max(sw * (.30 + .70 * ends), pixel * .7);
                    // Pigment, not glass: thin in places, darker where it dries at the edge, and the edge itself unsteady.
                    float bleed = (grain(float2(i.x * 260, i.y * 70 - time * 24)) - .5) * .0016;
                    float body2 = .62 + .55 * grain(float2(i.x * 120, i.y * 11 - time * 9)) + .30 * smoothstep(bd * .45, bd, dx);
                    float3 sc = deepen(max(mix(float3(1), ink, .94), .02), body2) * (1 + tooth * .16);
                    sc = mix(sc, min(float3(1), sc * 1.35 + .1), thick * .55 * exp(-sq(dx / (bd * .35))) * step(i.x, xs));
                    // Into copper or clay it goes over the rim and is not seen again.
                    col = mix(col, clean * sc * mix(1., pencil.g, step(rim.y, i.y) * .8), step(.001, ends) * (1 - smoothstep(bd - .0010, bd + .0012, dx + bleed)) * .96 * seen);
                    float dv = i.y - hd, plume = exp(-sq((i.x - xs) / (a[62] * (.7 + max(dv, 0.) * 22)))) * exp(-max(dv, 0.) / .035) * step(0., dv) * step(hd, level + .03) * step(level - .03, hd);
                    col = mix(col, clean * deepen(ink, .75), plume * .55 * here);
                    // Off a cube it runs down the side.
                    if (a[67] > .5 && i.y > a[65] && i.y < a[66]) {
                        float k = (i.y - a[65]) / max(a[66] - a[65], .001), xx = mix(xs, a[64], smoothstep(0., .62, k)), ww = a[62] * .42 * (.7 + .6 * grain(float2(i.y * 60 - time * 9, 4)));
                        col = mix(col, clean * deepen(ink, .8), (1 - smoothstep(ww - .001, ww + .0014, abs(i.x - xx) * mix(.55, 1., k))) * a[61] * .85 * seen);
                    }
                }
                for (int k = 0; k < 16; k++) {
                    if (float(k) >= specks) { break; }
                    float4 d = flying[k * 2];
                    float2 q = i - d.xy;
                    q.y *= q.y < 0 ? d.w : 1.;
                    float r = length(q);
                    if (r > d.z * 2) { continue; }
                    float m = 1 - smoothstep(d.z - .0009, d.z + .0009, r + (cloud(i * 40 + float(k)) - .5) * d.z * .3);
                    col = mix(col, clean * deepen(max(flying[k * 2 + 1].rgb, .02), .8 + .6 * smoothstep(d.z * .5, d.z, r)), m * .95 * seen);
                }

                // The picture comes up, last of all over what may still move.
                // At the wall the picture's own edge stays, or what is stirred would end in a line of its own.
                float moving = loose * liq * cover * (1 - gar) * mix(1., smoothstep(-.002, .022, held), s);
                col = mix(col, ground * whole, s * mix(1., s, cut.r) * (1 - moving) * within);
                // Fruit comes whole, straight off the print.
                for (int k = 0; k < 4; k++) {
                    if (float(k) >= pieces) { break; }
                    float4 f = fruit[k * 2], g = fruit[k * 2 + 1];
                    if (g.w <= .001) { continue; }
                    float2 m = (f.xy + f.zw) * .5, q = i - m - g.xy;
                    float cs = cos(g.z), sn = sin(g.z);
                    float2 u = float2(cs * q.x + sn * q.y, cs * q.y - sn * q.x) + m;
                    if (u.x < f.x || u.y < f.y || u.x > f.z || u.y > f.w) { continue; }
                    float3 piece = cutAt(u);
                    // Metal and clay hide the drink but not what stands over the rim, which there belongs to the fruit.
                    float2 above = u - rim.xy;
                    float solid = smoothstep(.30, .62, max(piece.b, opaque ? piece.r * step(above.y, -rim.w * sqrt(max(0., 1 - sq(above.x / rim.z)))) : 0.)) * g.w * (crust ? max(smoothstep(.016, .024, abs(ring(u - rim.xy, rim.zw))), smoothstep(.35, .65, piece.b)) : 1.)
                        // What hangs into the drink is not clean enough to fall with the rest.
                        * (1 - smoothstep(.002, .006, wall(u)) * smoothstep(-.006, 0., u.y - level + oval * halfWidth));
                    col = mix(col, clean * min(art(u) * 1.012, 1.), solid);
                }
            }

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
    val DRINK = packed(DRINK_SOURCE)

    /** Four numbers of `a` to one of the shader's own. */
    private fun packed(source: String) = Regex("""\ba\[(\d+)]""").replace(source) { match ->
        val n = match.groupValues[1].toInt()
        if (match.range.first == source.indexOf("a[")) "a[${n / 4}]" else "a[${n / 4}].${"xyzw"[n % 4]}"
    }.replaceFirst("uniform float a", "uniform float4 a")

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

            // Under the finger the sheet swells, so a drop the size of a lentil can be read. The swollen part stands at `lens`,
            // off the fingertip and in from the edges; around it the sheet eases back to where it lies.
            float reach = cell * 5.;
            float2 lens = mix(touch, float2(a[19], a[20]), lift);
            float2 away = position - lens;
            float near = clamp(1 - dot(away, away) / (reach * reach), 0., 1.);
            float swell = 1 + lift * a[21] * near * near;
            float2 sheetPoint = touch + away / swell + (lens - touch) * (1 - near * near * (3 - 2 * near));
            float2 q = (sheetPoint - origin) / cell;
            float pixel = 1 / (cell * swell);
            float ragged = (grain(q * 3.1) - .5) * .10 + (grain(q * 9) - .5) * .035;
            float cloud = grain(q * 2.1 + 40) * .65 + grain(q * 6.3 + 7) * .35;

            float2 base = floor(q - .5);
            for (int k = 0; k < 4; k++) {
                float2 c = base + float2(mod(float(k), 2), floor(float(k) * .5));
                if (c.x < 0 || c.y < 0 || c.x >= columns) { continue; }
                float n = c.y * columns + c.x;
                if (n >= total) { continue; }
                float s = hash(c + 3.1), s2 = hash(c * 1.7 + 11.), s3 = hash(c.yx * 2.3 + 5.);
                float2 center = c + .5 + (float2(s, s2) - .5) * .16;
                float2 v = q - center;
                if (dot(v, v) > .50) { continue; }
                float angle = atan(v.y, v.x);
                float shape = 1 + .05 * sin(angle * 2 + s * 6.28) + .035 * sin(angle * 3 + s2 * 6.28) + .02 * sin(angle * 5 + s3 * 6.28);
                float r = (.411 + .105 * s3) * shape, d = length(v);

                // Pencil, pressed harder on one side.
                float press = .40 + .30 * sin(angle + s2 * 6.28), wide = max(.028, pixel * .62);
                float2 slot = float2(mod(n, 64), floor(n / 64)) + .5;
                float2 state = float2(image.eval(slot + float2(0, rows * 2)).rg);
                float shrink = mine * (1. - state.x);
                float ring = exp(-sq((d - r * (1.02 - .31 * shrink)) / wide)) * press * (.75 + .5 * fibre);
                col *= mix(float3(1), float3(.36, .41, .39), ring * .46);
                // The held one is circled in ink.
                if (abs(n - chosen) < .5) {
                    col *= mix(float3(1), float3(.10, .24, .20), exp(-sq((d - r * 1.13) / .022)) * lift * (1 - bloom) * (.72 + .4 * fibre));
                }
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
                den *= (1 + tooth * .36) * full;
                col *= soak(tone, max(den, 0.));
            }

            // The chosen drop runs until its colour is the page.
            if (bloom > 0 && chosen >= 0) {
                float2 slot = float2(mod(chosen, 64), floor(chosen / 64)) + .5;
                float3 tone = mix(float3(image.eval(slot).rgb), float3(image.eval(slot + float2(0, rows)).rgb), .4);
                float2 from = (position - lens) / unit;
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
