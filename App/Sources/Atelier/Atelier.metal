// Menulet • ink and pigment on paper. Analytic glass, refracted
// liquid and tool intersections are projected with a fixed camera. The
// second pass applies a stationary paper substrate, hatch and wet edges.
#include <metal_stdlib>
using namespace metal;
typedef float3 V;
typedef float2 P;
constant float pi = 3.14159265;
inline float sq(float x) {
    return x * x;
}
float hash(P p) {
    V v = fract(p.xyx * V(.1031, .1030, .0973));
    v += dot(v, v.yzx + 33.33);
    return fract((v.x + v.y) * v.z);
}
float ns(P p) {
    P i = floor(p), a = fract(p);
    a = a * a * (3 - 2 * a);
    return mix(mix(hash(i), hash(i + P(1, 0)), a.x), mix(hash(i + P(0, 1)), hash(i + 1), a.x), a.y);
}
float fBm(P p) {
    return .54 * ns(p) + .28 * ns(p * 2.04) + .13 * ns(p * 4.15) + .05 * ns(p * 8.43);
}
P rot(P v, float a) {
    float c = cos(a), s = sin(a);
    return P(c * v.x - s * v.y, s * v.x + c * v.y);
}
V rz(V v, float a) {
    v.xy = rot(v.xy, a);
    return v;
}
V ry(V v, float a) {
    v.xz = rot(v.xz, a);
    return v;
}
V rx(V v, float a) {
    v.yz = rot(v.yz, a);
    return v;
}
float band(float x, float a, float b, float e) {
    return smoothstep(a - e, a + e, x) * (1 - smoothstep(b - e, b + e, x));
}
float S(float t, float a, float b) {
    return smoothstep(a, b, t);
}
float drop(float t, float a, float h, float b) {
    float k = saturate((t - a) / b);
    float dt = max(0.f, t - a - b);
    return h * (1 - k * k) + .12 * abs(sin(dt * 17)) * exp(-dt * 7);
}

#pragma mark - Program and camera-space actions

// Swift counterpart: AtelierVessel and AtelierPigment in AtelierFrame.swift.
// Wire values are shared by film playback, the interactive bar and the press.
enum Vessel : int {
    Rocks, Highball, Coupe, Margarita, Wine, MixingGlass, Shaker,
    Collins, EspressoCup, Martini, NickAndNora, Flute, Shot
};
enum Pigment : int {
    Clear, Rosso, Cola, Espresso, Spritz, Sunrise, Fizz, Bourbon, Mint, Citrus, Mixture
};

struct Scene {
    constant float *motion;
    device const uchar *plates;
    int form, action, label, labelSide, ice, decor, cap, mat;
    float u, local, amount, fruit, layer, fizz, pigment, acid, herb, salt, rise;
    bool fromGlass, stem, tall, squeeze, straw;
    V light;
    int profile;
    float handPour, aim, handStir, handMint;
    int activeDecoration;
    V baseColor, lowerColor;
    bool release, interactive, fineStrainer, night, alongSpoon, fromPan;
    int zest;
    float sugar, stained, suspension, iceTop;
    V root, strawTip;
    P contact;
    float press, crush, twist, inclination, insert, strawTilt, contactWeight, layerAge, dock;
    bool reuseBell, keepBell;
    float clock, t, R, H, B, L, spin, stir, foam, jet, jetX, jetZ, start, dur, impact, garnish, shake, lean, travel, wet;
    V absorb, glow, flow;
    bool tin, transfer;
    V pivot;
    P slope;
    float tilt, roll, beat, prep;
};
// Define the last bead once for both its trajectory and its landing.
constant float beadLead = .062, beadSpeed = 1.93;
float flight(float dy);
float heightAt(float f, thread Scene &s);
float jetAxis(float age, float dt, thread Scene &s);
// The first sugar contact is shared by the pipette, the wooden foot and
// the crystals. A flute tapers sharply near the base, so the cube settles
// on its shoulders, slightly higher than on the floor of a rocks glass.
float spoons(thread Scene &s) { return s.motion[353 - 40]; }
float brokenSugar(thread Scene &s) { return s.motion[354 - 40]; }
float dampSugar(thread Scene &s) { return s.motion[355 - 40]; }
float sugarSize(thread Scene &s) {
    return (s.form == Flute ? .123 : .153) * pow(s.sugar, .3333);
}
V sugarSeat(thread Scene &s) {
    float lift = s.form == Flute ? .115 * s.sugar : 0.;
    return V(s.form == Flute ? -.012 : -.066, s.B + lift, s.form == Flute ? .017 : .068);
}
float sugarHeight(thread Scene &s) {
    float squeeze = 1. - .822 * brokenSugar(s);
    if (spoons(s) > 0.) return (.148 + .071 * (spoons(s) - 1.)) * squeeze * s.sugar;
    return 2. * sugarSize(s) * squeeze;
}
// Integral of a trapezoidal velocity profile. Equal speed through both laps.
float spinEase(float x) {
    float a = .144;
    x = saturate(x);
    return (x < a ? .5 * x * x / a : x > 1. - a ? 1. - a - .5 * sq(1. - x) / a : x - .5 * a) / (1. - a);
}
// Uniform layout is packed by AtelierUniforms.packed. All shape, liquid and action
// selection is independent of the recipe name and of the absolute film time.
// Shared state for tool, crushed greens, displacement and travelling rings.
void pressMint(thread Scene &s) {
    float u = s.u;
    float enter = S(u, .025, .227), withdraw = S(u, .745, .934);
    float phase = 3. * saturate((u - .199) / .561);
    float down = sq(sin(pi * phase));
    float press = down * down;
    float drift = S(u, .26, .676);
    float side = mix(-.148, .178, drift);
    float x = side + .048 * sin(2. * pi * phase) * down;
    float z = .019 + .105 * cos(1.95 * phase + .44);
    s.root = V(x, .575 + 5.20 * (1. - enter + withdraw) - .373 * down, z);
    s.inclination = .038 - .105 * side + .024 * sin(2. * pi * phase);
    s.twist = 1.86 * phase - .181 * sin(2. * pi * phase);
    s.press = press;
    s.L += .024 * S(.56 - s.root.y, .04, .347);
    s.crush = max(s.crush, S(phase, .08, 2.96));
}
// Travel above the rim takes most of the gesture. The lower third is a
// much shorter press and a small roll, so the user can feel the contact.
void handPress(thread Scene &s) {
    float depth = s.handMint;
    float lift = 1. - S(depth, .0, .679);
    float push = S(depth, .585, .994);
    float side = -.085 + .101 * push;
    s.root = V(side - .222 * lift, s.B + .042 + (s.H + 3.5) * lift + .37 * (1. - push),
               .038 + .049 * sin(pi * push));
    s.inclination = .031 + .065 * lift - .067 * push;
    s.twist = .629 * depth + 1.37 * push;
    s.press = push * push;
    s.crush = max(s.crush, S(push, .485, .986));
    s.L += .024 * push;
}
// A cup fills first. The cap is driven by soda that has actually reached the
// foam. It peaks before the lip retracts. The straw has its own clock.
void fizzHead(thread Scene &s, float vol) {
    int k = s.action;
    float u = s.u;

    float progress = k == 2 ? saturate((s.local - .67 - .172) / s.dur) : 0.;
    // Integrate the fast initial inflow and the taper near the last drops.
    float delivered = (k == 19 || k == 0) ? 1. : spinEase(progress);
    float lift = S(delivered, .086, .908);
    float base = s.H - .003;
    if (k == 3)
        s.L = s.B + (s.H - s.B) * min(vol, .86666667f);
    else if (k == 18)
        s.L = mix(s.B + (s.H - s.B) * .86666667, base - .089, S(u, 0., 1.));
    else
        s.L = base - .089 * (1. - S(delivered, 0., .089));
    s.rise = .917 * lift;
    s.insert = k == 19 ? S(u, .049, .874) : k == 0 ? 1. : 0.;
    if (s.interactive) {
        // During a live pour the dose and insertion are controlled by the
        // player. The shutter clock only animates bubbles and reflections.
        s.L = s.motion[326 - 40];
        s.rise = s.motion[327 - 40];
        s.insert = s.motion[328 - 40];
    }
    float angle = .094 * s.insert;
    s.strawTilt = angle;
    // The contact stays at a fixed point on the near half of the foam. The
    // lower end continues inside the drink, with both ends clipped by depth.
    s.contact = P(-.082, .177);
    float shift = s.interactive ? s.rise - .917 : 0.;
    s.strawTip = V(s.contact.x, 5.772 + shift - 3.84 * s.insert, s.contact.y);
    s.strawTip.x += tan(angle) * (s.H + .894 + shift - s.strawTip.y);
    s.contactWeight = S(s.H + .897 + shift - s.strawTip.y, -.064, .055);
}

// Paper and cold glass lighten translucent orange pigments. Restore their
// chroma optically; never change the mixer's ingredient or volume ledger.
V printedPigment(V tint) {
    float high = max(tint.x, max(tint.y, tint.z));
    float low = min(tint.x, min(tint.y, tint.z));
    float strength = S(high, .59, .95) * S(high - low, .086, .416);
    V saturated = max(.38 * tint, 1. - (1. - tint) * 1.57);
    return mix(tint, saturated, strength);
}

Scene setup(constant float *a, float elapsed) {
    Scene s = {};
    s.motion = a + 40;
    s.zest = int(a[43]);
    s.sugar = a[44];
    s.stained = a[45];
    s.iceTop = a[321];
    s.suspension = a[315] * S(a[11], .29, .91);
    s.form = int(a[2]);
    s.interactive = a[3] > .5;
    s.fromPan = a[3] > 1.5;
    s.night = a[320] > .5;
    s.fineStrainer = a[313] > .5;
    s.alongSpoon = a[322] > .5;
    s.handMint = a[323];
    s.crush = a[324];
    s.lowerColor = V(a[305], a[306], a[307]);
    s.handPour = a[308];
    s.aim = a[309];
    s.release = a[310] > .5;
    s.handStir = a[311];
    s.activeDecoration = int(a[312]);
    s.reuseBell = a[6] > .5;
    s.keepBell = a[7] > .5;
    s.action = int(a[8]);
    s.u = a[9];
    s.local = a[10];
    s.stem = (s.form >= Coupe && s.form <= Wine) || (s.form >= Martini && s.form <= Flute);
    s.tin = s.form == Shaker;
    s.tall = s.form == Highball || s.form == Collins;
    s.profile = s.tin || s.stem ? 2 : s.tall ? 1 : 0;
    int k = s.action;
    float u = s.u;
    s.transfer = k == 3 || k == 15;
    s.label = int(a[15]);
    s.fromGlass = a[32] > .5;
    s.ice = int(a[19]);
    s.decor = int(a[20]);
    s.fruit = a[21];
    s.cap = int(a[22]);
    s.layer = a[23];
    s.layerAge = a[39];
    s.dock = a[38];
    s.fizz = a[24];
    s.pigment = a[25];
    s.acid = a[26];
    s.mat = int(a[27]);
    s.herb = a[28];
    s.salt = a[29];
    s.squeeze = a[31] > .5;
    s.straw = a[34] > .5;
    s.flow = V(a[16], a[17], a[18]);
    s.amount = a[13];
    s.dur = a[14];
    s.clock = elapsed;
    s.t = elapsed;
    s.prep = k == 1 ? s.local : -2.;
    s.start = s.clock - s.local + (k == 1 ? 2.76 : .67);
    s.spin = a[30];
    s.stir = 0.;
    // One set of dimensions for the renderer, contacts and pour aims.
    s.R = a[316];
    s.H = a[317];
    s.B = a[318];
    s.labelSide = int(a[319]);
    float vol = a[11], fill = a[12];
    float fraction = s.stem ? pow(max(0.f, vol), .58) * fill : vol * fill;
    if (s.form == Coupe) fraction += .047 * vol;
    if (s.form == Martini) fraction = pow(max(0.f, vol), .368) * min(fill + .068, .934f);
    if (s.form == NickAndNora) fraction = pow(max(0.f, vol), .71) * fill;
    if (s.form == Flute) fraction = pow(max(0.f, vol), .89) * fill;
    if (s.form == Margarita) fraction = (s.interactive ? .925 : .789) * pow(vol, .41);
    if (s.form == Wine) fraction = (s.interactive ? .92 : .786) * pow(vol, .78);
    if (s.form == MixingGlass || s.tin) fraction = vol * .71;
    float cold = s.ice == 0 ? 0. : k == 5 ? S(u, .05, .85) : 1.;
    if (s.ice > 0 && (s.form == Rocks || s.tall)) fraction = vol * fill * (.71 + .29 * cold);
    if (s.mat == Mint && s.tall) fraction = vol * fill * (.462 + .538 * cold);
    if (s.tin || s.form == MixingGlass) fraction += .117 * cold * S(vol, 0., .125);
    s.L = s.B + (s.H - s.B) * clamp(fraction, 0.f, .963f);
    if (a[47] > 0.) s.L = a[47];  // resolved ice, flute or recipe illustration surface
    if (k == 10 && s.mat != Mint) {
        if (s.handMint >= 0.) {
            handPress(s);
        } else {
            pressMint(s);
            s.root.y += s.B - .154;
            if (!s.interactive) {
                s.root.x *= .273;
                s.root.z *= .31;
            }
        }
        if (vol == 0.) s.L = s.B;
    }
    if (s.mat == Mint && s.tall) {
        s.crush = k == 5 || k == 2 || s.ice != 0 ? 1. : 0.;
        if (k == 10) pressMint(s);
    }
    if (k == 10 && s.sugar > .001) {
        V seat = sugarSeat(s);
        float firm = 1. - brokenSugar(s);
        s.root.xz = mix(s.root.xz, seat.xz, .72 * firm);
        s.root.y = max(s.root.y, seat.y + sugarHeight(s) - .008);
        if (vol == 0.) s.L = s.B;
    }
    s.wet = k == 17 ? S(u, 0., 1.) : saturate(vol * 1.65 + .32 * cold);
    s.garnish = S(s.fruit, .6, .9);
    s.jetZ = s.alongSpoon ? .021 : s.form == Wine && s.action == 1 ? -.338 : s.tall ? -.107 : .04;
    s.foam = s.cap == 0 ? 0. : a[33];
    if (s.transfer) s.foam *= S(u, .16, .62);
    if (k == 7) s.foam = max(s.foam, s.cap != 0 ? S(u, .12, .63) : 0.);
    if (s.cap == 2 && s.tall && (k == 3 || vol > 0.)) fizzHead(s, vol);
    V base = V(a[35], a[36], a[37]);
    float red = saturate(s.pigment / 30.);
    s.absorb = V(.18, .11, .09);
    s.glow = V(.009, .033, .04);
    s.light = V(.66, .86, .42);
    if (s.mat == Rosso) {
        float power = s.pigment / 30.;
        s.absorb =
            mix(V(.084, .043, .025), V(.93, 4.93, 8.7), red) * (.78 + .22 * power) + V(.48, .58, .49) * S(vol, .69, .99);
        s.glow = mix(V(.01, .018, .023), V(.101, .0013, .00021), red);
        s.light = mix(V(.96, .36, .05), V(1, .046, .002), red);
        if (s.form == Coupe) {
            s.glow = V(.63, .035, .003);
            s.absorb = V(1.14, 5.4, 9.);
        }
    } else if (s.mat == Cola) {
        float cola = saturate(s.pigment / 120.);
        s.absorb += V(2.2, 5.96, 9.6) * cola;
        s.glow = mix(s.glow, V(.139, .026, .004), cola);
        s.light = V(.96, .23, .043);
    } else if (s.mat == Espresso) {
        s.absorb = V(4., 9., 14.) * saturate(s.pigment / 44.) + .12;
        s.glow = V(.034, .008, .002);
        s.light = V(.69, .285, .08);
    } else if (s.mat == Spritz) {
        float ruby = saturate(s.pigment / 60.);
        s.absorb = mix(V(.18, .24, .62), V(.59, 2.88, 6.24), ruby);
        s.glow = mix(V(.14, .102, .02), V(1.05, .136, .012), ruby);
        s.light = V(1., .254, .012);
    } else if (s.mat == Sunrise) {
        float juice = saturate(s.acid / 83.);
        s.absorb += V(1.55, 2.98, 8.42) * juice;
        s.glow = mix(s.glow, V(1.46, .518, .014), juice);
        s.light = mix(V(1., .54, .02), V(1., .055, .003), saturate(s.layer / 15.));
    } else if (s.mat == Fizz) {
        // A live head is already emulsified when it leaves the strainer.
        // In a film the cream still has to be added to the shaker.
        float cream = s.interactive ? .97 : S(s.acid, 32., 80.);
        if (s.interactive) s.baseColor = base;
        s.absorb += V(5., 5.2, 6.) * cream;
        s.glow = mix(s.glow, V(.957, .793, .55), cream);
        s.light = V(.97, .81, .56);
    } else if (s.mat == Bourbon) {
        float rye = saturate(s.acid / 45.);
        s.absorb += V(1.7, 3.2, 6.94) * rye;
        s.glow = mix(s.glow, V(.91, .35, .034), rye);
        s.light = V(1., .39, .042);
    } else if (s.mat == Mint) {
        float mint = .18 * s.crush + .82 * S(vol, .32, .975);
        s.absorb = mix(V(.164, .133, .327), V(.478, .307, 1.04), mint);
        s.glow = mix(V(.073, .083, .045), V(.162, .264, .032), mint);
        s.light = mix(V(.768, .833, .63), V(.46, .66, .099), mint);
    } else if (s.mat == Citrus) {
        s.absorb += V(1.9, 1.8, 2.94) * S(s.acid, 0., 13.);
        s.glow = pow(base, V(2.2)) * .74 * V(.92, 1.04, .88);
        s.light = base;
    }
    if (s.mat == Mixture) {
        // Approximate Beer-Lambert transmission plus coloured scattering. A
        // colourless soda should retain its ice and the opposite wall.
        base = printedPigment(base);
        if (s.interactive && s.herb > 0. && vol > 0.) {
            // A faint yellow-green wash belongs to a light citrus drink
            // with bruised mint. Never paint a puddle under dry leaves.
            float pale = S(min(base.r, min(base.g, base.b)), .49, .823);
            float acid = S(min(base.r, base.g) - base.b, .012, .049);
            float wash = pale * s.crush * (.13 + .87 * acid) * S(vol, .0, .054);
            base *= mix(V(1.), V(.891, .939, .527), wash);
        }
        s.baseColor = base;
        s.lowerColor = printedPigment(s.lowerColor);
        if (s.interactive && s.layer > 0.) {
            // Yellow light through a ruby syrup warms the lower band.
            // Keep coffee, dairy and blue tea on their own palette.
            float amber = S(min(base.r, base.g) - base.b, .136, .438);
            float ruby = S(s.lowerColor.r - max(s.lowerColor.g, s.lowerColor.b), .233, .471);
            s.lowerColor = mix(s.lowerColor, V(.84, .068, .034), .682 * amber * ruby);
        }
        s.absorb = V(.095, .068, .051) + 4.04 * pow(1. - base, V(1.24));
        s.glow = pow(base, V(2.27)) * (1.08 - .58 * min(base.x, min(base.y, base.z)));
        s.light = base;
    }
    if (s.transfer) s.flow = s.mat == Espresso ? V(.48, .166, .041) : s.glow * 1.34;
    if (k == 4) {
        s.stir = S(u, .19, .305) * (1. - S(u, .704, .823));
        if (s.handStir >= 0.)
            s.stir = S(s.handStir, .734, .991);
        else
            s.spin += (s.form == Wine || s.interactive ? 2. : 4.) * pi * spinEase((u - .232) / .543);
    }
    if (s.tin) {
        float t = k == 5      ? 5.54 + .79 * u
                  : k == 6    ? 6.33 + .73 * u
                  : k == 7    ? 7.06 + 3.41 * u
                  : k == 8    ? 10.47 + .675 * u
                  : s.ice > 0 ? 6.3
                              : 3.;
        s.t = t;
        s.pivot = V(0, 1.4, 0);
        s.travel = S(t, 10.93, 11.34);
        if ((k == 6 || k == 7) && s.motion[344 - 40] > .5) {
            // The shell tracks a damped wrist. Gravity sets the resting plane
            // inside it, while the liquid and cubes lag changes in direction.
            constant float *hand = s.motion + (345 - 40);
            s.lean = hand[0];
            s.pivot = V(hand[1], hand[2], hand[3]);
            s.tilt = hand[4];
            s.roll = hand[5];
            P speed = P(hand[6], hand[7]);
            s.shake = saturate(length(speed));
            s.beat = atan2(-speed.y, speed.x + .000001);
            s.slope = P(min(1.94f, -tan(s.tilt)) - .36 * speed.x + .18 * speed.y,
                        -.37 * speed.y - .12 * speed.x);
            s.L += -.117 * speed.x + .081 * speed.y - .067 * s.lean;
        } else if (k == 7 || k == 8) {
            float u = k == 7 ? s.u : 1.;
            float cycles = (s.interactive ? 3. : 15.) * (u - .096 * sin(2. * pi * u) - .008 * sin(4. * pi * u));
            float a = 2. * pi * (cycles + .031 * sin(2. * pi * cycles));
            s.beat = a;
            float tier = cos(cycles * 2. * pi / 3. - 1.94);
            float lift = S(u, .0, .078) * (1. - S(u, .87, .958));
            s.shake = S(u, .044, .134) * (1. - S(u, .839, .911));
            s.lean = lift;
            float reach = -cos(a), flick = sin(a - .79) + .23 * sin(2. * a - .29), stop = exp(-sq((u - .94) * 41.));
            s.tilt = -lift * 1.045 + s.shake * (.172 * flick + .166 * tier) - .071 * stop - s.travel * .28;
            s.roll = s.shake * (.46 * sin(a - .49) + .22 * tier);
            s.pivot = V(s.shake * (.381 * reach - .052 * sin(a * 2.)) - .235 * lift + .61 * s.travel,
                        1.4 + .61 * lift + s.shake * (.365 * tier + .208 * sin(a - .52) + .128 * reach) + s.travel * .68,
                        s.shake * (.31 * sin(a - .7) + .14 * tier));
            float lag = s.shake * sin(a - 1.19);
            s.slope = P(lift * 1.14 + .53 * lag + .17 * s.shake * tier, -.51 * s.shake * cos(a - .48));
            s.L += s.shake * (.247 * sin(a - 1.11) + .055 * sin(2. * a)) - .071 * lift + .053 * stop;
        }
    }

    if (k == 1 || k == 2 || s.transfer) {
        float p = s.clock - s.start;
        float delay = flight(heightAt(p, s) - s.L - (s.interactive ? s.rise : 0.));
        s.jet = S(p, -.01, .01) * (1. - S(p, s.dur + .42, s.dur + .62));
        if (s.handPour >= 0. && !s.release) s.jet *= S(s.handPour, .48, .70);
        s.jetX = jetAxis(p - delay, delay, s);
        s.impact = S(p, delay, delay + .084) * (1 - S(p, s.dur + delay - .176, s.dur + delay + .31));
        if (s.handPour >= 0.) s.impact *= s.release ? S(s.handPour, .0, .68) : S(s.handPour, .65, .975);
        if (k == 1) {
            float end = p - s.dur;
            float distance = max(0.f, heightAt(s.dur - beadLead, s) - s.L);
            float last = (sqrt(sq(beadSpeed) + 64.8 * distance) - beadSpeed) / 32.4 - beadLead;
            s.impact *= 1. - S(end - delay, -.398, -.117);
            s.impact += .188 * S(end, last - .018, last + .036) * (1. - S(end, last + .036, last + .185));
        }
    }
    return s;
}

#pragma mark - Analytical vessel surfaces and ice

struct Hit {
    float d;
    V n;
    int m;
    V uv;
};
constant int PORCELAIN = 18, OUT = 1, IN = 2, LIQ = 3, ICE = 4, BOTTLE = 5, CITRUS = 6, JET = 7, BEAN = 8, FOAM = 9,
             TIN = 10, DROP = 11, JIGGER = 12, TRIM = 13, BOWL = 15, SHAFT = 16, DECANT = 17, POOL = 19;
inline void hit(thread Hit &h, float d, V n, int m, V uv = V(0)) {
    if (d > .00065 && d < h.d) {
        h.d = d;
        h.n = n;
        h.m = m;
        h.uv = uv;
    }
}
inline P roots(float a, float b, float c) {
    float k = b * b - a * c;
    if (k <= 0) return P(-1);
    float l = sqrt(k);
    return P(-b - l, -b + l) / a;
}
void disc(thread Hit &h, V o, V d, float y, float r0, float r1, float sign, int m) {
    float u = (y - o.y) / d.y;
    V v = o + d * u;
    float r = length(v.xz);
    if (r >= r0 && r <= r1) hit(h, u, V(0, sign, 0), m, v);
}
void cyl(thread Hit &h, V o, V d, float r, float y0, float y1, int m, float sign, float slope = 0.f) {
    float rr = r + slope * o.y;
    P q = roots(dot(d.xz, d.xz) - sq(slope * d.y), dot(o.xz, d.xz) - rr * slope * d.y, dot(o.xz, o.xz) - rr * rr);
    for (int i = 0; i < 2; i++) {
        V v = o + d * q[i];
        if (v.y < y0 || v.y > y1) continue;
        V n = V(v.x, -slope * (r + slope * v.y), v.z);
        if (m == OUT || m == IN || m == TIN) {
            n.y += r * (.56 * exp(-abs(v.y - y1) * 144) - .48 * exp(-abs(v.y - y0) * 110));
        }
        hit(h, q[i], normalize(n) * sign, m, v);
    }
}
void ell(thread Hit &h, V o, V d, V c, V r, float minY, float maxY, int m, float sign = 1.f) {
    V a = (o - c) / r, b = d / r;
    P q = roots(dot(b, b), dot(a, b), dot(a, a) - 1);
    for (int i = 0; i < 2; i++) {
        V x = o + q[i] * d;
        if (x.y < minY || x.y > maxY) continue;
        hit(h, q[i], normalize((x - c) / (r * r)) * sign, m, (x - c) / r);
    }
}
float wave(V v, thread Scene &s) {
    float r = length(v.xz - P(s.jetX, s.jetZ)), t = s.t;
    if (s.interactive && s.action == 10) {
        float d = length(v.xz - s.root.xz);
        float displaced = s.press * (.033 * exp(-sq((d - .232) * 14.)) - .016 * exp(-sq(d * 6.)));
        float ripple = .022 * sin(27. * d - 18. * t) * exp(-1.71 * d) * s.press;
        return (displaced + ripple) * S(s.L - s.B, .0, .061);
    }
    if (s.mat == Mint && s.ice == 0) {
        float wall = length(v.xz);
        float men = .0067 * exp(-max(0.f, s.R - .027 - wall) * 24.);
        float w = s.impact * (.019 * sin(24. * r - 18. * t) * exp(-1.46 * r) - .029 * exp(-32. * r * r));
        if (s.action == 10) {
            float d = length(v.xz - s.root.xz);
            w += .019 * s.press * exp(-sq((d - .216) * 14.));
            for (int j = 0; j < 3; j++) {
                float x = float(j);
                float age = s.local - 4.6 * (.199 + .187 * (.193 + x));
                P origin = P(mix(-.148, .178, S(.2925 + .187 * x, .26, .676)), .019 + .105 * cos((x + .5) * 1.95 + .44));
                float radi = length(v.xz - origin);
                float arrival = age - .407 * max(0.f, radi - .19);
                float pulse = S(arrival, .0, .123) * exp(-max(0.f, arrival) * 2.65);
                w += .049 * pulse * sin(16.7 * arrival - .63) * (1. - .29 * radi);
                w += .014 * sin(10.9 * age - .89) * S(age, .0, .19) * exp(-max(age, 0.f) * 1.86) * (v.x - .66 * v.z);
            }
            w *= 1. - S(s.u, .844, 1.);
        }
        return (w + men) * S(s.L - s.B, .0, .071);
    }
    if (s.tall && s.cap == 2) {
        return min(s.H - .001 - s.L, s.impact * (.006 * sin(23. * r - 14. * t) - .021 * exp(-18. * r * r)));
    }
    if (s.mat == Mixture && s.stir > 0.) {
        P q = rot(v.xz, -s.spin);
        float rad = length(q) / s.R;
        return .015 * exp(-abs(length(q) - s.R + .032) * 53.) +
               s.stir * (.084 * (rad * rad - .46) + .027 * q.y + .013 * sin(8. * q.x - 4. * q.y));
    }
    if (s.tall && s.mat == Mint) {
        P q = rot(v.xz, -s.spin);
        return .023 * exp(-abs(length(q) - .65) * 53.) + .009 * sin(t * 3. + q.y * 4.) +
               s.impact * (.021 * sin(26. * r - t * 21.) * exp(-1.31 * r) - .038 * exp(-28. * r * r)) +
               s.stir * (.093 * (dot(q, q) - .233) + .036 * q.y + .013 * sin(8. * q.x - 4. * q.y));
    }
    if (s.transfer)
        return s.impact * (.009 * sin(29 * r - 17. * t) * exp(-1.73 * r) - .015 * exp(-19. * r * r)) +
               .003 * sin(v.x * 7. + t * 4.) * sin(5. * v.z) + .012 * exp(-abs(length(v.xz) - s.R + .036) * 39.);
    return s.impact * (.031 * sin(28 * r - 22 * t) * exp(-r * 1.5) - .06 * exp(-r * r * 33)) +
           s.stir * (.065 * (dot(v.xz, v.xz) - .52) + .021 * sin(v.x * 6. + v.z * 2. - t * 12)) +
           .012 * s.wet * sin(t * 3.2 + v.z * 4) * cos(v.x * 3.2 + t * 2.1) +
           .026 * exp(-abs(length(v.xz) - s.R + .027) * 51);
}
constant int SALT = 24, LEAF = 25, ORANGE = 26, LIME = 27, CHERRY = 28, WOOD = 29, STRAW = 30, CROWN = 31, LEMON = 32,
             WEDGE = 33, MESH = 34, PICK = 35, BERRY = 36, SUGAR = 37, SKEWER = 38, GINGER = 39, PINEAPPLE = 40;
void lathe(thread Hit &h, V p, V v, float y0, float r0, float y1, float r1, int mat, float sign);
float margarita(float y) {
    if (y < 1.865) return .493 * sqrt(saturate(1. - sq((y - 1.865) / .672)));
    if (y < 2.) return .493 + .44 * (y - 1.865);
    if (y < 2.415) return .5524 + 1.61 * (y - 2.);
    return 1.22055 + .22 * (y - 2.415);
}
// Tangent rounded shoulder and broad, gently convex aerated top.
float capDistance(V p, thread Scene &s) {
    float h = s.rise;
    float y = p.y - s.H;
    float r = length(p.xz);
    float a = atan2(p.x, p.z);
    float indent = length(p.xz - s.contact);
    float dent = s.contactWeight * (.046 * exp(-sq(indent / .089)) - .011 * exp(-sq((indent - .088) / .039)));
    if (s.interactive && s.impact > 0.)
        dent += .032 * s.impact * exp(-sq(length(p.xz - P(s.jetX, s.jetZ)) / .143));
    float rnd = min(.248f, h * .67 + .006);
    float belt = S(y, 0., .184) * (.006 * sin(3. * a + .62) + .004 * sin(7. * a + y * 3.) + .005 * sin(2. * a - 5. * y));
    float top = y - h + S(h, .0, .378) * (.138 * sq(r / .65) - .039 * p.x - .009 * sin(7. * p.x) * sin(6. * p.z) + dent);
    P d = P(r - s.R + .016 - belt + .011 * sin(5. * y) * S(y, 0., .2), top) + rnd;
    return length(max(d, 0.f)) + min(max(d.x, d.y), 0.f) - rnd;
}
void crown(thread Hit &h, V o, V d, thread Scene &s) {
    if (s.rise < .002) return;
    V a = (V(-.73, s.H - .003, -.73) - o) / d, b = (V(.73, s.H + s.rise + .099, .73) - o) / d;
    V lo = min(a, b), hi = max(a, b);
    float t = max(.0004f, max(lo.x, max(lo.y, lo.z))), end = min(h.d, min(hi.x, min(hi.y, hi.z)));
    if (t >= end) return;
    for (int j = 0; j < 25 && t < end; j++) {
        V p = o + d * t;
        float dist = capDistance(p, s);
        if (dist < .00058) {
            V e = V(.001, 0, 0);
            V n = normalize(
                V(capDistance(p + e, s) - dist, capDistance(p + e.yxz, s) - dist, capDistance(p + e.yzx, s) - dist));
            hit(h, t, n, CROWN, p);
            return;
        }
        t += dist * .75;
    }
}

// On a shallow viewing ray a height fixed-point iteration diverges near a
// raised meniscus. Intersect a bounded slab and bracket the first crossing.
float liquidFn(V p, thread Scene &s) {
    return p.y - s.L - wave(p, s);
}
void straightLiquid(thread Hit &h, V o, V d, thread Scene &s) {
    float r = s.R - .0266;
    P range = roots(dot(d.xz, d.xz), dot(d.xz, o.xz), dot(o.xz, o.xz) - r * r);
    if (range.y < .00065) return;
    float a = max(.00066f, range.x), b = min(range.y, h.d + .00045);
    if (abs(d.y) > .00001) {
        float lo = (max(s.B + .00005, s.L - .123) - o.y) / d.y;
        float hi = (min(s.H, s.L + .123) - o.y) / d.y;
        a = max(a, min(lo, hi));
        b = min(b, max(lo, hi));
    }
    if (a >= b) return;
    float va = liquidFn(o + d * a, s), vb = liquidFn(o + d * b, s);
    if (va * vb > 0.) {
        if (s.action != 10 && s.impact < .005 && s.stir < .001) return;
        float start = a;
        bool found = false;
        for (int i = 1; i < 6; i++) {
            float z = mix(start, b, float(i) / 6.);
            float v = liquidFn(o + d * z, s);
            if (va * v <= 0.) {
                b = z;
                vb = v;
                found = true;
                break;
            }
            a = z;
            va = v;
        }
        if (!found) return;
    }
    for (int i = 0; i < 9; i++) {
        float z = .5 * (a + b);
        float v = liquidFn(o + d * z, s);
        if (va * v <= 0.) {
            b = z;
            vb = v;
        } else {
            a = z;
            va = v;
        }
    }
    float u = mix(a, b, saturate(abs(va) / (abs(va) + abs(vb) + .0000001)));
    V p = o + d * u;
    V dx = V(.004, 0, 0);
    V n = normalize(V(wave(p - dx, s) - wave(p + dx, s), .008, wave(p - dx.zyx, s) - wave(p + dx.zyx, s)));
    hit(h, u, n, s.cap && s.foam > (s.interactive ? .29 : .04) ? FOAM : LIQ, p);
}

// Straight-sided Martini, curved Nick & Nora and champagne flute.
// Both the moving liquid and the rim accessories use the inner surfaces.
float tulipRadius(float y, thread Scene &s) {
    bool champagne = s.form == Flute;
    float base = champagne ? 2.52 : 2.546;
    float radius = s.R - .024;
    if (y < base) return radius * sqrt(saturate(1. - sq((y - base) / (base - s.B))));
    return radius - mix(0.f, champagne ? .047f : .071f, saturate((y - base) / (s.H - base)));
}
float innerRadius(float y, thread Scene &s) {
    if (s.form == Martini) return mix(.102, s.R - .022, saturate((y - s.B) / (s.H - s.B)));
    if (s.form == NickAndNora || s.form == Flute) return tulipRadius(y, s);
    if (s.form == Coupe) return (s.R - .019) * sqrt(saturate(1. - sq((y - s.H) / 1.05)));
    if (s.form == Margarita) return margarita(y) - .023;
    if (s.form == Wine) return (s.R - .021) * sqrt(saturate(1. - sq((y - 2.464) / 1.174)));
    return s.R - .027;
}
// Keep the glass and garnish programs out of the inline refraction loop.
// These two bulky branches otherwise expand the main pipeline's live state.
__attribute__((noinline)) void glass(thread Hit &h, V o, V d, thread Scene &s) {
    float R = s.R, H = s.H, B = s.B;
    if (!s.stem) {
        cyl(h, o, d, R, .012, H, OUT, 1);
        cyl(h, o, d, R - .027, B, H, IN, -1);
        disc(h, o, d, .012, 0, R, -1, OUT);
        disc(h, o, d, B, 0, R - .027, 1, IN);
        disc(h, o, d, H, R - .027, R, 1, OUT);
    } else {
        if (s.form == Coupe) {
            ell(h, o, d, V(0, H, 0), V(R, 1.103, R), 1.557, H, OUT);
            ell(h, o, d, V(0, H, 0), V(R - .019, 1.05, R - .019), B, H, IN, -1);
        }
        if (s.form == Margarita) {
            ell(h, o, d, V(0, 1.865, 0), V(.493, .672, .493), 1.193, 1.865, OUT);
            ell(h, o, d, V(0, 1.865, 0), V(.47, .625, .47), 1.24, 1.865, IN, -1);
            float y = 1.865;
            for (int i = 0; i < 3; i++) {
                float z = i == 0 ? 2. : i == 1 ? 2.415 : H;
                lathe(h, o, d, y, margarita(y), z, margarita(z), OUT, 1.);
                lathe(h, o, d, y, margarita(y) - .023, z, margarita(z) - .023, IN, -1.);
                y = z;
            }
        }
        if (s.form == Wine) {
            ell(h, o, d, V(0, 2.464, 0), V(R, 1.23, R), 1.234, H, OUT);
            ell(h, o, d, V(0, 2.464, 0), V(R - .021, 1.174, R - .021), B, H, IN, -1);
            R *= sqrt(1. - sq((H - 2.464) / 1.23));
        }
        if (s.form == Martini) {
            lathe(h, o, d, B - .056, .108, H, R, OUT, 1.);
            lathe(h, o, d, B, .102, H, R - .022, IN, -1.);
            disc(h, o, d, B, 0., .102, 1., IN);
        }
        if (s.form == NickAndNora || s.form == Flute) {
            float base = s.form == Flute ? 2.52 : 2.546;
            float height = base - B;
            float bevel = s.form == Flute ? .047 : .071;
            ell(h, o, d, V(0, base, 0), V(R, height + .051, R), B - .051, base, OUT);
            ell(h, o, d, V(0, base, 0), V(R - .024, height, R - .024), B, base, IN, -1.);
            lathe(h, o, d, base, R, H, R - bevel, OUT, 1.);
            lathe(h, o, d, base, R - .024, H, R - bevel - .024, IN, -1.);
            R -= bevel;
        }
        disc(h, o, d, H, R - (s.form == Wine ? .051 : .024), R, 1, OUT);
        float heel = B - .042;
        float waist = .048;
        lathe(h, o, d, .075, .137, .177, .064, OUT, 1.);
        lathe(h, o, d, .177, .064, .316, waist, OUT, 1.);
        cyl(h, o, d, waist, .316, heel - .211, OUT, 1);
        lathe(h, o, d, heel - .211, waist, heel - .103, .069, OUT, 1.);
        lathe(h, o, d, heel - .103, .069, heel + .043, .137, OUT, 1.);
        ell(h, o, d, V(0, .048, 0), V(.754, .044, .754), .004, .092, OUT);
    }
    if (s.salt > 0.) {
        Hit e = {h.d, V(0), 0, V(0)};
        cyl(e, o, d, R + .021, H - .087, H + .026, SALT, 1.);
        disc(e, o, d, H + .008, R - .026, R + .022, 1, SALT);
        float a = atan2(e.uv.x, e.uv.z);
        float span = pi * s.salt;
        if (s.interactive && (s.zest & 32)) {
            span *= 2.;
            if (a < -.53) a += 2. * pi;
        }
        if (e.m && a > -.53 && a < -.53 + span && e.uv.y > H - .029 - .058 * ns(e.uv.xz * 59.))
            hit(h, e.d, e.n, SALT, e.uv);
    }
    if (!s.stem && s.L > B + .0003) {
        straightLiquid(h, o, d, s);
        if (s.cap == 2 && s.tall) crown(h, o, d, s);
        return;
    }
    if (s.L > B + .0003) {
        float u = (s.L - o.y) / d.y;
        if (u > -.8 && u < h.d + 1.4) {
            for (int j = 0; j < 3; j++) {
                V v = o + d * u;
                u = (s.L + wave(v, s) - o.y) / d.y;
            }
            V v = o + d * u;
            float r = innerRadius(v.y, s);
            if (length(v.xz) < r + .001 && v.y > B - .001 && abs(v.y - s.L - wave(v, s)) < .025) {
                V n = normalize(V(wave(v - V(.005, 0, 0), s) - wave(v + V(.005, 0, 0), s), .01,
                                  wave(v - V(0, 0, .005), s) - wave(v + V(0, 0, .005), s)));
                hit(h, u, n, s.cap > 0 && s.foam > (s.interactive ? .29 : .04) ? FOAM : LIQ, v);
            }
        }
    }
}

V qrot(float4 q, V p) {
    return p + 2. * cross(q.xyz, cross(q.xyz, p) + q.w * p);
}
void cube(thread Hit &h, V o, V d, V c, float turn, float tilt, float sc, int k, float4 rotQ = float4(0)) {
    V p, a;
    bool baked = dot(rotQ, rotQ) > .5;
    if (baked) {
        float4 inv = float4(-rotQ.xyz, rotQ.w);
        p = qrot(inv, o - c);
        a = qrot(inv, d);
    } else {
        p = rx(rz(ry(o - c, turn), tilt), -.068);
        a = rx(rz(ry(d, turn), tilt), -.068);
    }
    V lo = (-sc - p) / a, hi = (sc - p) / a, ab = min(lo, hi), cd = max(lo, hi);
    float u = max(ab.x, max(ab.y, ab.z)), v = min(cd.x, min(cd.y, cd.z));
    if (v <= max(.00065f, u) || u >= h.d) return;
    bool ext = u > .00065;
    u = ext ? u : v;
    V x = (p + u * a) / sc;
    float br = .127 + .063 * sin(3.7 * k + .622);
    for (int j = 0; j < 4; j++) {
        V b = x - clamp(x, br - 1, 1 - br);
        float l = length(b);
        float sd = l - br;
        if (sd < .0002) break;
        float advance = sd * sc / max(.135f, abs(dot(b / l, a)));
        u += advance * (ext ? 1. : -1.);
        x = (p + u * a) / sc;
    }
    V w = x - clamp(x, br - 1, 1 - br);
    if (length(w) > br + .004 || length(w) < .02 || dot(w, a) * (ext ? -1. : 1.) < 0) return;
    V n = normalize(w);
    n = baked ? qrot(rotQ, n) : ry(rz(rx(n, .068), -tilt), -turn);
    hit(h, u, n, ICE, x);
}
bool crosses(float limit, V o, V d, float radius, float low, float high) {
    V a = (V(-radius, low, -radius) - o) / d;
    V b = (V(radius, high, radius) - o) / d;
    V lo = min(a, b), hi = max(a, b);
    return max(max(lo.x, lo.y), max(lo.z, 0.f)) < min(min(hi.x, hi.y), min(hi.z, limit));
}
void ice(thread Hit &h, V o, V d, thread Scene &s) {
    if (s.ice == 0) return;
    if (s.motion[7] > 0.) {
        uint candidates = 0;
        for (int j = 0; j < 32; j++) {
            constant float *data = s.motion + 8 + j * 8;
            float sc = data[3];
            if (sc == 0.) break;
            V c = V(data[0], data[1], data[2]);
            float proj = dot(c - o, d);
            if (proj < -1.74 * sc || proj > h.d + 1.74 * sc) continue;
            V delta = c - o - d * proj;
            if (dot(delta, delta) > 3.001 * sc * sc) continue;
            candidates |= 1u << j;
        }
        // Separate cheap bounds from the rounded intersection. Each ray can visit
        // at most 32 active cubes. Compact the jobs to avoid divergent SIMDs.
        while (candidates) {
            uint j = ctz(candidates);
            candidates &= candidates - 1;
            constant float *data = s.motion + 8 + j * 8;
            V c = V(data[0], data[1], data[2]);
            if (s.ice == 4)
                ell(h, o, d, c, V(data[3]), c.y - data[3], c.y + data[3], ICE);
            else
                cube(h, o, d, c, 0., 0., data[3], int(j), float4(data[4], data[5], data[6], data[7]));
        }
        return;
    }
}

// A radial cut through an ellipsoid with a rounded, folded cut edge.
// UVs are material coordinates, so squeezing does not make the pulp slide.

#pragma mark - Garnish geometry

float shape(V p, bool lime, float press, float bend, thread V &uv) {
    // A longitudinal cut. Bend about a neutral fibre just under the peel.
    // The inner pulp shortens more than the skin. Invert the circular arc
    // to recover the original material coordinates, including near zero load.
    if (lime) {
        float k = 2.036 * press;
        float vertical = p.y - .162 - .063 * press;
        P v = P(k * p.x, 1. + k * vertical);
        float x = (k > .002 ? atan2(v.x, v.y) / k : p.x) / .529;
        float py = (2. * vertical + k * (p.x * p.x + vertical * vertical)) / (1. + length(v)) + .162;
        float join = exp(-sq((x - .03) * 2.28));
        float load = press * (.19 + .81 * join);
        float y = (py + .172) / .405;
        float shear = .031 * press * sin(x * 4.1);
        float z = (p.z - shear) / .411;
        float wrinkle = .008 * sin(x * 26. + y * 9.) + .004 * sin(x * 57. - y * 4.);
        float rib = .101 + .019 * sin(x * 6.) + .011 * cos(x * 19.) +
                    press * (.048 * join + .022 * sin(x * 13.) + .013 * sin(24. * x + 1.));
        float halfAngle = .515 + .05 * x;
        float sz = 1. + .14 * load;
        z /= sz;
        y += .022 * load * smoothstep(.41, .97, y);
        float q = length(V(x, y, z));
        float w = length(P(y, z));
        float rind = q - .993 + .0075 * sin(10 * x + 3 * z) * cos(y * 7.) + .006 * sin(x * 17. + y) + .011 * x;
        float skin = S(w, .72, .92);
        float bruise = load * (.033 * sin(18 * x + 2 * z) + .022 * cos(11. * x - 3. * z));
        float face = abs(z) * cos(halfAngle) - y * sin(halfAngle) + .015;
        face += (wrinkle + bruise) * (1. - skin);
        float cut = max(face, rib - y + wrinkle);
        float d = mix(.027, .062, skin);
        float j = saturate(.5 + .5 * (rind - cut) / d);
        float dist = mix(cut, rind, j) + d * j * (1. - j);
        // Flatten the ends just where the stem and blossom were trimmed.
        dist = max(dist, abs(x + .011 * y) - .949);
        uv = V(x, w, z);
        return dist * mix(.326, .172, press);
    }
    // Taper, cupping and torsion of the orange flavedo.
    float x = p.x / (.692 - .105 * press);
    float theta = -.15 + (.86 + press * 1.24 + bend * .40) * x + .54 * sin(3.36 * x + .46);
    float rise = .028 + .122 * sin(3.69 * x + .64) * bend + .148 * press * (1. - x * x);
    float depth = .104 * (x * x - .41) + .108 * cos(3.7 * x + 1.) * bend;
    P q = rot(p.yz - P(rise, depth), -theta);
    float halfW = .154 * (1. - .243 * x * x) + .009 * sin(7 * x) + .004 * sin(16 * x + 1.);
    float w = q.x / halfW;
    float z = q.y + .032 * sq(w) + .005 * sin(6. * x + 2. * w);
    float a = abs(x + .045 * w) - .984 + .09 * sq(w);
    V box = V(a * .6, abs(q.x) - halfW, abs(z) - .020);
    uv = V(x, w, z / .020);
    return length(max(box + .009, 0.f)) + min(max(box.x, max(box.y, box.z)) + .009, 0.f) - .009;
}
bool hasCherrySeat(thread Scene &s) { return s.motion[357 - 40] > 0.; }
// The expressed oils and the curl share one clock. Leave time for a
// separate cherry to follow after the peel touches the ice.
float twistTime(thread Scene &s) {
    float progress = !s.interactive && (s.decor & 64) ? S(s.fruit, .0, .708) : s.fruit;
    return 10.43 + progress * 3.7;
}
void citrus(thread Hit &h, V o, V d, thread Scene &s, bool lime) {
    float t = lime ? (s.squeeze ? 7.63 + s.fruit * 3.64 : 10.05 + 1.22 * s.fruit) : twistTime(s);
    if (t < (lime ? 7.63 : 10.43)) return;
    float load = S(t, 8.64, 9.19);
    float relax = S(t, 9.38, 9.96);
    float press = lime ? load - .665 * relax + .041 * S(t, 9.92, 10.12) * (1. - S(t, 10.12, 10.33))
                       : S(t, 11.42, 11.98) * (1. - S(t, 12.22, 12.77));
    float settle = lime ? S(t, 10.24, 10.87) : S(t, 12.53, 13.25);
    float along = lime ? S(t, 7.73, 8.47) : S(t, 10.56, 11.31);
    float age = t - (lime ? 10.88 : 13.23);
    float settleWobble = age > 0 ? sin(17. * age) * exp(-5. * age) : 0.f;
    float y = (lime ? 3.66 : 2.76) + max(0.f, s.H - (lime ? 2.92 : 2.66)) * (1. - settle);
    y += (lime ? 2.18 : 2.31) * (1. - along);
    y -= settle * settle * (lime ? 1.012 : .805);
    y += .075 * settleWobble + .013 * sin(4. * t) + (lime ? -.048 : .038) * press;
    float roll = lime ? mix(-.066 + .092 * load - .081 * relax, 1.032, settle) + .12 * settleWobble
                      : mix(.05, .24, settle) - .12 * press;
    float turn = lime ? mix(-.15 + .122 * press, -.35, settle) : -.133 + .427 * settle - .128 * press;
    float pitch = lime ? mix(.03 - .09 * load + .147 * relax + .029 * sin(3.1 * t), .034, settle) : -.16 + .285 * press;
    V center = V(lime ? -.013 + .016 * load - .222 * settle : -.028 - .061 * settle, y,
                 lime ? .08 + .22 * settle : .113 + .348 * settle);
    float follow = .142 * band(s.prep, .45, 1.51, .42);
    if (lime && s.action == 4) {
        follow = s.spin + .13 * s.stir * sin(s.spin * .61);
        center.y += .048 * s.stir * sin(1.21 * s.spin + .4);
        roll += s.stir * (.062 * sin(s.spin + .4) + .142);
        o = ry(o, -follow);
        d = ry(d, -follow);
    }
    if (!lime)
        center.y += (s.L - 1.674 - .122) * settle;
    else
        center.y += (s.L - 2.57) * settle;
    if (lime && s.ice > 0.) {
        center.y += .071 * settle;
        center.x += .054 * settle;
        center.z += .033 * settle;
        roll -= .16 * settle;
    }
    if (!s.interactive && (s.form == Flute || s.form == Shot)) {
        center.x *= .46;
        center.z *= .42;
    }
    if (s.tall && !lime) {
        center.x += .191 * settle;
        center.z -= .253 * settle;
    }
    float resize = s.form == Flute ? 2.16 : s.form == Shot ? 1.68 : s.tall && !lime ? 1.28 : 1.;
    if (s.interactive || hasCherrySeat(s)) {
        // A wedge floats flatter on a shallow pour. Check the bowl at its
        // submerged tip, so it also seats inside the taper of a Martini.
        float depth = s.L - s.B;
        float seat = max(s.B + .081, s.L - min(.174f, .326 * depth));
        float room = min(innerRadius(seat, s), innerRadius(s.H - .011, s));
        float scale = clamp(room / (lime ? .659 : .814), .284f, 1.f);
        if (lime) {
            float standing = S(depth, .154, .518) * S(room, .19, .721);
            roll = mix(roll, .224 + .801 * standing, settle);
            center.y = max(center.y, s.B + (.264 + .193 * standing) * scale);
            if (s.iceTop > 0.) center.y += max(0.f, s.iceTop - s.L + .126 * scale) * settle;
        } else {
            center.y = max(center.y, s.B + .207 * scale);
            if (s.iceTop > 0.) {
                // Rest the curled ribbon on the exposed ice, even when
                // the drink itself reaches only halfway up the cube.
                float contact = s.ice == 1 ? .215 : s.ice == 4 ? .116 : .136;
                center.y += (s.iceTop - s.L + contact * scale - .159) * settle;
                center.xz = mix(center.xz, P(.041, .113) * scale, settle);
                roll = mix(roll, .157, settle);
            }
        }
        float radial = (lime ? .419 : .708) * scale;
        float reach = max(.013f, room - radial);
        center.xz *= min(1.f, reach / max(.001f, length(center.xz)));
        if (s.decor & (4 | 2048)) center.z = min(reach, max(center.z, .302 * scale));
        resize = 1. / scale;
    }
    V p = rx(ry(rz(o - center, -roll), -turn), -pitch) * resize;
    V v = rx(ry(rz(d, -roll), -turn), -pitch) * resize;
    V rad = lime ? V(.576, .372, .351) : V(.764, .487, .351);
    V lo = (-rad - p) / v, hi = (rad - p) / v, a = min(lo, hi), b = max(lo, hi);
    float q = max(.001f, max(a.x, max(a.y, a.z))), end = min(h.d, min(b.x, min(b.y, b.z)));
    if (q >= end) return;
    float bend = .16 + .84 * settle;
    for (int j = 0; j < 54 && q <= end; j++) {
        V coord, x = p + q * v;
        float sd = shape(x, lime, press, bend, coord);
        if (sd < .00069) {
            V tmp;
            float k = .00051;
            V n = V(shape(x + V(k, 0, 0), lime, press, bend, tmp) - sd, shape(x + V(0, k, 0), lime, press, bend, tmp) - sd,
                    shape(x + V(0, 0, k), lime, press, bend, tmp) - sd);
            hit(h, q, ry(rz(ry(rx(normalize(n), pitch), turn), roll), follow), lime ? WEDGE : CITRUS, coord);
            break;
        }
        q += sd * (lime ? .87 : .645) / resize;
    }
}

// A cut is an irregular elliptical cylinder. The height and rind share
// polar coordinates so the pulp stays in the peel when the wheel turns.
float peel(float a) {
    return .991 + .012 * cos(3. * a + .61) + .008 * sin(5. * a + 1.23) + .003 * sin(13. * a + .9) +
           .0016 * sin(23. * a - .17);
}
// Placed decorations have two near positions and a shallower rear one.
// A zero mask preserves the original automatic composition and film poses.
int placedSide(int bit, thread Scene &s) {
    if (int(s.motion[338 - 40]) & bit) return -1;
    return (int(s.motion[339 - 40]) & bit) ? 1 : 0;
}
bool behindRim(int bit, thread Scene &s) {
    return (int(s.motion[340 - 40]) & bit) != 0;
}
// A third arrival uses the remaining arc. Earlier objects must keep the
// same pose, even when the new fruit is still above the rim.
int frontDecor(thread Scene &s) { return s.decor & ~int(s.motion[340 - 40]); }
float backHeading(int side, thread Scene &s) {
    int mint = placedSide(8, s) > 0 ? 1 : -1;
    return (s.decor & 8) && side == mint ? 3.083 : 2.928;
}
V settleFromHand(V seat, V overhead, int bit, float t, thread Scene &s) {
    if (int(s.motion[343 - 40]) != bit) return seat + overhead;
    V start = V(s.motion[341 - 40], s.motion[342 - 40], 0.);
    if (bit == 8) start.y -= .137;
    if (bit == 8192) start.xy -= P(.123 * placedSide(8192, s), .163);
    float u = saturate(t / (bit == 8 ? .559 : bit == 64 ? .708 : .672));
    // Clear the lip before sinking a fruit into a shallow drink.
    float arc = .076 + .085 * abs(start.x - seat.x) + .33 * max(0.f, s.H - start.y);
    return mix(start, seat, u * u * (2. - u)) + V(0., arc * sin(pi * u), 0.);
}
bool cutOrange(thread Scene &s) {
    return s.interactive || placedSide(32, s) != 0 ? !(s.zest & 16) : s.tall || s.form == Rocks;
}
constant float orangeNotch = .253, wheelAspect = 1.057;
void wheel(thread Hit &h, V o, V d, V ctr, float radius, float az, float lean, bool lime, thread Scene &s,
           bool lemon = false) {
    V p = rx(ry(o - ctr, az), lean) / radius, v = rx(ry(d, az), lean) / radius;
    bool halfWheel = !lime && !lemon && cutOrange(s);
    float tilt = halfWheel ? (s.tall ? .326 : -.295) : 0.;
    if (halfWheel && placedSide(32, s)) tilt = (behindRim(32, s) ? -.038 : -.305) * placedSide(32, s);
    p.xz = rot(p.xz, tilt);
    v.xz = rot(v.xz, tilt);
    p.z *= wheelAspect;
    v.z *= wheelAspect;
    if (abs(p.x * v.z - p.z * v.x) > 1.1 * length(v.xz)) return;
    for (int j = 0; j < (halfWheel ? 5 : 4); j++) {
        float sign = j % 2 == 0 ? 1. : -1.;
        float t = 0.;
        V norm, q;
        if (j == 4) {
            t = -p.z / v.z;
            q = p + t * v;
            if (abs(q.x) > .99 || abs(q.y) > .133) continue;
            norm = V(0, 0, -1);
        } else if (j < 2) {
            t = (sign * .116 - p.y) / v.y;
            if (t <= .0002 || t > h.d + .055) continue;
            for (int m = 0; m < 3; m++) {
                q = p + t * v;
                float y = sign * (.132 + .005 * q.z - .004 * q.x) + .009 * q.x * q.z + .003 * sin(6. * q.x + q.z);
                t = (y - p.y) / v.y;
            }
            q = p + t * v;
            if (length(q.xz) > peel(atan2(q.z, q.x)) + .001) continue;
            norm = normalize(V(-.009 * q.z - .018 * cos(6. * q.x + q.z), sign, -.005 - .009 * q.x));
        } else {
            float rr = 1.;
            for (int m = 0; m < 4; m++) {
                P sol = roots(dot(v.xz, v.xz), dot(p.xz, v.xz), dot(p.xz, p.xz) - rr * rr);
                t = sol[j - 2];
                q = p + t * v;
                rr = peel(atan2(q.z, q.x));
            }
            if (abs(q.y - .009 * q.x * q.z - .003 * sin(6. * q.x + q.z)) > .135 + .005 * q.z - .004 * q.x) continue;
            norm = normalize(V(q.x, .04, q.z));
        }
        if (t < .0005 || t >= h.d) continue;

        if (halfWheel && (q.z < -.0001 || (abs(q.x) < .03 && q.z < orangeNotch))) continue;
        if (!halfWheel && ctr.y >= s.H - .017 && abs(q.x) < .043 && q.z < .09) continue;
        norm.xz = rot(norm.xz, -tilt);
        q.xz /= peel(atan2(q.z, q.x));
        q.y = j == 4 ? .14 : j >= 2 ? 1. : 0.;
        hit(h, t, ry(rx(norm, -lean), -az), lemon ? LEMON : lime ? LIME : ORANGE, q);
    }
}
// A hand-cut section with two faces, two cuts and a curved skin. The
// raised points sit on the outer arc, not on a flat card in front of it.
float pineappleEdge(float angle) {
    float u = 4.21 * angle + .067 * sin(18. * angle + .61);
    float point = max(0.f, 1. - 6.5 * abs(fract(u) - .52));
    return .996 + .014 * sin(25. * angle) + .008 * cos(51. * angle) + .047 * sq(point);
}

__attribute__((noinline)) void pineapple(thread Hit &h, V o, V d, thread Scene &s, float t) {
    int side = placedSide(8192, s);
    if (side == 0) {
        bool orangeRight = (frontDecor(s) & 32) && (!s.tall || !cutOrange(s));
        side = ((frontDecor(s) & 272) || orangeRight) ? -1 : 1;
    }
    bool crowded = behindRim(8192, s);
    float lip = innerRadius(s.H - .009, s) + .013;
    float span = (.635 + .439 * S(lip, .39, 1.06)) * (crowded ? .8 : 1.);
    float free = 1. - sq(saturate((t - .107) / .566));
    float age = max(0.f, t - .673);
    float bounce = .071 * sin(23. * age) * exp(-9.3 * age);
    // On narrow rims use the far arc to leave room for a pick and lime.
    // When both sides are taken, tuck the smaller cut into the front gap
    // where the sprig won't hide it.
    float heading = lip < .64 ? pi - .872 : .872;
    float position = side * (crowded ? .231 : heading);
    V seat = V(sin(position) * lip, s.H + .015 + bounce, cos(position) * lip);
    V ctr = settleFromHand(seat, V(.38 * side, 3.47, -.135) * free, 8192, t, s);
    float roll = -side * (.441 + .28 * free - .87 * bounce);
    float turn = .277 * side + .25 * free;
    float lean = .271 - .238 * free;
    V p = rz(rx(ry(o - ctr, -turn), -lean), -roll) / span + V(0., .319, 0.);
    V v = rz(rx(ry(d, -turn), -lean), -roll) / span;
    V a = (V(-.552, .018, -.169) - p) / v, b = (V(.552, 1.09, .169) - p) / v;
    V lo = min(a, b), hi = max(a, b);
    if (max(0.f, max(lo.x, max(lo.y, lo.z))) > min(h.d, min(hi.x, min(hi.y, hi.z)))) return;
    for (int j = 0; j < 6; j++) {
        float sign = j % 2 == 0 ? 1. : -1.;
        float dist;
        V normal;
        if (j < 2) {
            dist = (.125 * sign - p.z) / v.z;
            normal = V(0., 0., sign);
        } else if (j < 4) {
            dist = (.561 * p.y - sign * p.x) / (sign * v.x - .561 * v.y);
            normal = normalize(V(sign, -.561, 0.));
        } else {
            float r = 1.;
            for (int i = 0; i < 3; i++) {
                P solutions = roots(dot(v.xy, v.xy), dot(p.xy, v.xy), dot(p.xy, p.xy) - r * r);
                dist = solutions[j - 4];
                P q = p.xy + v.xy * dist;
                r = pineappleEdge(atan2(q.x, q.y));
            }
            normal = normalize(V(p.xy + v.xy * dist, .023));
        }
        if (dist <= .0004 || dist >= h.d) continue;
        V q = p + v * dist;
        if (q.y < .024 || abs(q.x) > .561 * q.y + .001 || abs(q.z) > .126) continue;
        if (q.y < .333 && abs(q.x) < .019) continue;
        if (j < 4 && length(q.xy) > pineappleEdge(atan2(q.x, q.y))) continue;
        hit(h, dist, ry(rx(rz(normal, roll), lean), turn), PINEAPPLE, q);
    }
}


// Curled lamina with a central fold and a scalloped, tapered silhouette.
float mintZ(P q, float seed) {
    return .037 * q.y * q.y + .033 * q.x * q.x - .026 * exp(-sq(q.x * 5.)) + .056 * q.x * q.y +
           .021 * sin(3.4 * q.y + seed) + .014 * sin(16. * q.y - 4. * abs(q.x) + seed) * sq(q.x);
}
void leaf(thread Hit &h, V o, V d, V ctr, float turn, float tilt, float az, float size) {
    V p = rx(rz(ry(o - ctr, az), turn), tilt) / size, v = rx(rz(ry(d, az), turn), tilt) / size;
    float seed = 11.27 * size + 1.85 * tilt;
    if (abs(v.z) < .045) return;
    float t = -p.z / v.z;
    V q = p + v * t;
    if (abs(q.x) > .28 + .13 * abs(v.x / v.z) || abs(q.y) > .47 + .13 * abs(v.y / v.z)) return;
    for (int j = 0; j < 4; j++) {
        P st = clamp(q.xy / P(.177, .363), -1.12, 1.12);
        t = (mintZ(st, seed) - p.z) / v.z;
        q = p + v * t;
    }
    if (t <= .0002 || t >= h.d) return;
    P st = q.xy / P(.177, .363);
    if (abs(st.y) >= 1. || abs(st.x) > 1.15 || abs(mintZ(st, seed) - q.z) > .012) return;
    float y = .5 + .5 * st.y;
    float scallop = fract(12. * y + .06 * sin(21. * y) + .18 * sign(st.x));
    float w = pow(max(0.f, 1. - sq(st.y)), .757) * (1. - .36 * st.y) * (.913 + .084 * scallop - .042 * sin(9. * y + seed));
    float x = st.x - .175 * sin(3. * y + seed) * y;
    if (abs(x) > w) return;
    P delta = P(.01, 0);
    V normal = normalize(V((q.z - mintZ(st + delta, seed)) / .177, (q.z - mintZ(st + delta.yx, seed)) / .363, .01));
    hit(h, t, ry(rz(rx(normal, -tilt), -turn), -az), LEAF, V(x, st.y, seed));
}
void stalk(thread Hit &h, V o, V d, V a, V b, float r, bool wood = false) {
    V axis = b - a;
    float spin = atan2(axis.z, axis.x);
    float rise = atan2(length(axis.xz), axis.y);
    V p = rz(ry(o - a, -spin), rise), v = rz(ry(d, -spin), rise);
    Hit e = {h.d, V(0), 0, V(0)};
    cyl(e, p, v, r, 0., length(axis), LEAF, 1.);
    if (e.m) hit(h, e.d, ry(rz(e.n, -rise), spin), wood ? SKEWER : LEAF, V(.06, -.64, 4.));
}
// Shared crema contact positions. Each bean lands separately, displaces
// a small ring of foam and gradually settles into a slightly uneven triangle.
float beanAge(float f, float i) {
    return 2.5 * f - .654 - .554 * i - .038 * sin(4. * i);
}
float beanScale(thread Scene &s) {
    if (!s.interactive) return 1.;
    float room = innerRadius(max(s.B + .071, s.L), s);
    return clamp(room / (s.decor & 2048 ? .79 : .458), .399f, 1.f);
}
P beanPos(float age, float i, thread Scene &s) {
    float a = 2.094 * i + .182 + .127 * S(age, -.19, .73);
    P spot = P(.032 + .253 * cos(a), .024 + .229 * sin(a));
    // A low coupe needs the beans on the far half of its foam. Keep
    // their contact ripples attached to the very same surface coordinates.
    if (s.interactive && s.form == Coupe)
        spot.y -= .395 * S(s.H - s.L, .228, .512) * S(s.L - s.B, .11, .32);
    float buoy = max(0.f, age);
    spot += P(.047 * cos(i * 2.3), .029 * sin(i * 2.6)) * sin(14. * buoy) * exp(-4.7 * buoy);
    if (s.interactive && (s.decor & 2048)) spot.x -= .348;
    return spot * beanScale(s);
}
void beans(thread Hit &h, V o, V d, thread Scene &s) {
    float scale = beanScale(s);
    for (int j = 0; j < 3; j++) {
        float i = float(j), age = beanAge(s.fruit, i);
        if (age < -.492) continue;
        float drop = 1. - sq(saturate(1. + age / .492));
        float bounce = max(0.f, age);
        P spot = beanPos(age, i, s) + P(.313 * cos(2.4 * i), -.163) * drop;
        float y = s.L + .037 + 3.04 * drop - .044 * sin(22. * bounce) * exp(-7.7 * bounce);
        float az = .19 + i * 1.97 + .143 * sin(2.55 * i) + 1.1 * drop + .144 * S(age, 0., .75);
        float tilt = .189 + .15 * sin(4. * i) + drop * 3.46 + .136 * sin(14. * bounce) * exp(-5.7 * bounce);
        V c = V(spot.x, y, spot.y);
        V p = rx(ry(o - c, az), tilt), v = rx(ry(d, az), tilt);
        V r = V(.151 - .008 * i, .064, .094 + .006 * sin(4. * i)) * scale;
        Hit e = {h.d, V(0), 0, V(0)};
        ell(e, p, v, V(0), r, -.1, .1, BEAN);
        if (e.m) hit(h, e.d, ry(rx(e.n, -tilt), -az), BEAN, e.uv);
    }
}

// Settled mint occupies only the heel of a glass. Reject a ray before
// testing six veined leaves, including secondary rays through crushed ice.
bool seesMint(float limit, V o, V d, thread Scene &s) {
    if (s.herb < .911) return true;
    float rise = s.interactive ? 1. - .938 * s.crush : 1.;
    float top = s.B + .804 + 1.79 * rise;
    return crosses(limit, o, d, .994, s.B - .295, top);
}
__attribute__((noinline)) void garnish(thread Hit &h, V o, V d, thread Scene &s) {
    float f = s.fruit;
    if (s.herb > 0. && seesMint(h.d, o, d, s)) {
        int count = s.interactive ? clamp(int(s.motion[325 - 40]), 1, 16) : 6;
        for (int i = 0; i < count; i++) {
            float k = float(i), seed = hash(P(k, 1.23));
            float rank = s.interactive ? 5. * k / float(max(1, count - 1)) : k;
            float fall = saturate((s.herb - .084 * rank) / .49);
            // Drag slows the leaves as they flutter onto the base.
            fall = sqrt(S(fall, 0., 1.));
            float floorY = (s.interactive ? s.B + .077 : .205) + .011 * rank;
            float spin = s.interactive ? .157 * s.stir * sin(s.spin) : s.spin;
            float phi = 2.399 * k + .44 * sin(6. * fall + k) + spin - .133 * s.crush;
            float afloat = S(s.L, .22, .59);
            float bob = S(s.L, .64, 2.54);
            if (s.interactive) {
                afloat *= 1. - .767 * s.crush;
                bob *= 1. - .938 * s.crush;
            }
            float dist = .264 + .069 * sin(k * 2.6) + .121 * bob;
            if (s.interactive) {
                // A pressed leaf stays flattened and displaced even after
                // the wooden foot is lifted, instead of springing upright.
                float crease = s.crush * (.764 + .236 * seed);
                dist += .113 * crease;
                phi += .421 * sin(3.14 * k + .724) * crease;
                floorY += .074 * (1. - s.crush) * seed;
            }
            P pos = P(cos(phi), sin(phi)) * dist;
            float contact = 0.;
            if (s.action == 10) {
                P delta = pos - s.root.xz;
                float r = length(delta);
                float reach = s.interactive ? s.B + .418 : .56;
                contact = (1. - S(r, .102, .398)) * S(reach - s.root.y, .042, .318);
                pos += normalize(delta + P(.001, .0007)) * (.139 * contact);
                pos += .042 * P(sin(2. * s.twist + k), cos(2. * s.twist + k)) * s.press;
            }
            float y = floorY + .106 * afloat + bob * (.318 * rank + .164 * sin(k * 7.1)) - .033 * s.crush;
            y += 5.54 * (1. - fall * fall) + .035 * sin(17. * fall + seed) * (1. - fall);
            y += .42 * wave(V(pos.x, y, pos.y), s) * afloat;
            float contactY = s.interactive ? s.B + .031f : .182f;
            y = mix(y, max(contactY, s.root.y - .048), contact);
            if (s.interactive) {
                float radius = max(.01f, length(pos));
                pos *= min(1.f, (s.R - .291) / radius);
            }
            V c = V(pos.x + .112 * sin(8. * fall + k) * (1. - fall), y, pos.y);
            float roll = phi + sin(9. * fall + 2.7 * k) * (1. - fall) * 2.3 + .17 * contact * sin(s.twist);
            float lean = mix(1.49 + .14 * sin(k * 3.73), .63 * sin(k * 7.21 + 4.1), bob);
            lean += .29 * afloat * cos(k) * (.91 - .76 * contact) + 1.14 * sin(k + fall * 8.) * (1. - fall);
            // Rotate the nearly flat blades about their vertical axis before landing.
            float tilt = mix(.066 * sin(k + s.twist) * contact, roll, bob) + .72 * (1. - fall);
            float size = .639 + .149 * seed;
            if (s.interactive) {
                size += .073 - .108 * s.crush - .118 * S(float(count), 6., 16.);
                lean += .315 * (1. - s.crush) * sin(3.5 * k);
            }
            leaf(h, o, d, c, tilt, lean, phi + .21 * contact, size);
        }
    }

    if (s.straw && s.tall && s.insert > 0.) {
        V q = rz(o - s.strawTip, -s.strawTilt), ray = rz(d, -s.strawTilt);
        Hit e = {h.d, V(0), 0, V(0)};
        cyl(e, q, ray, .036, 0., 2.558, STRAW, 1.);
        cyl(e, q, ray, .024, 2.516, 2.558, STRAW, -1.);
        disc(e, q, ray, 2.558, .024, .036, 1, STRAW);
        disc(e, q, ray, .0, 0., .036, -1., STRAW);
        float surface = s.interactive ? s.L : s.H;
        if (e.m && (o + e.d * d).y >= surface - .002) hit(h, e.d, rz(e.n, s.strawTilt), STRAW, e.uv);
    }

    if (f <= 0. && s.activeDecoration == 0) return;
    bool manual = s.interactive;
    float small = !manual ? 1. : s.form == Flute ? .67 : s.form == Shot ? .774 : s.form == NickAndNora ? .92 : 1.;
    if (s.decor & 5632) {
        float t = manual && !(s.activeDecoration & 5632) ? 1. : saturate(f);
        float free = 1. - S(t, .069, .739);
        float age = max(0.f, t - .739);
        float wobble = .081 * sin(19. * age) * exp(-7.2 * age);
        float angle = -.251 + free * .729 - wobble;
        float radius = innerRadius(s.H - .021, s);
        V center = V(.083 * radius + .411 * free, s.H + .037 + 3.01 * free + .36 * wobble, .113);
        V stick = ry(V(radius + .235, .013, 0), angle);
        stalk(h, o, d, center - stick * 1.13, center + stick, .015, true);
        V p = ry(o - center, -angle), v = ry(d, -angle);
        if (s.decor & 4096) {
            // Two irregular cuts on a shared bamboo pick. They have
            // different thicknesses and twists around the wooden spindle.
            float size = min(1.14f, .75 + .39 * radius);
            for (int i = 0; i < 2; ++i) {
                V center = V((i ? .143 : -.204) * size, i ? .012 : -.017, 0.);
                V scale = i ? V(.162, .113, .127) : V(.143, .147, .117);
                V shape = scale * size;
                Hit piece = {h.d, V(0), 0, V(0)};
                cube(piece, (p - center) / shape, v / shape, V(0), i ? -.192 : .196, i ? -.226 : .176, 1., i + 4);
                if (piece.m) hit(h, piece.d, ry(normalize(piece.n / shape), angle), GINGER,
                                 piece.uv + V(0., 0., i * 4.));
            }
        } else {
            bool pearl = (s.decor & 1024) != 0;
            Hit fruit = {h.d, V(0), 0, V(0)};
            V scale = pearl ? V(.203, .198, .189) : V(.226, .154, .158);
            ell(fruit, p, v, V(0), scale * (.37 + .63 * small), -.207, .207, PICK);
            if (fruit.m) hit(h, fruit.d, ry(fruit.n, angle), PICK, fruit.uv);
        }
    }
    if (s.decor & 8192) {
        float t = manual && s.activeDecoration != 8192 ? 1. : saturate(f);
        if (!manual && (s.decor & (2 | 8 | 64))) t = S(t, .287, .992);
        pineapple(h, o, d, s, t);
    }
    if (s.decor & 2048) {
        float t = manual && !(s.activeDecoration & 2048) ? 1. : f;
        float space = manual ? innerRadius(max(s.B + .086, s.L), s) : 1.;
        float scale = clamp(space / (s.decor & 4 ? .694 : .378), .47f, 1.f);
        float seat = manual ? max(s.B + .141 * scale, s.L + .057 * scale) : s.L + .057;
        for (int j = 0; j < 3; j++) {
            float age = t - .468 - .172 * j;
            float slide = 1. - sq(saturate(1. + age / .461));
            float bob = -.057 * sin(38. * max(0.f, age)) * exp(-13. * max(0.f, age));
            float phi = 2.095 * j + .32;
            V c = V(.177 * scale * cos(phi) + .068 * slide, seat + 3.51 * slide + bob, .182 * scale * sin(phi));
            if (manual && (s.decor & 4)) c.x += .332 * scale;
            ell(h, o, d, c, V(.138, .147, .137) * scale, c.y - .146, c.y + .148, BERRY);
        }
    }
    float arriving = f;
    // In the sandbox the player can add mint before or after the fruit.
    if (s.decor & 1) {
        s.fruit = manual && s.activeDecoration != 1 ? 1. : arriving;
        if (s.fruit > 0.) citrus(h, o, d, s, false);
    }
    if (s.decor & 2) {
        s.fruit = manual && s.activeDecoration != 2 ? 1. : arriving;
        if (s.fruit > 0.) citrus(h, o, d, s, true);
    }
    if (manual) s.fruit = s.activeDecoration & 4 ? arriving : 1.;
    if (s.decor & 4) beans(h, o, d, s);
    if (manual) f = (s.activeDecoration & 8 ? arriving : 1.) + ((s.decor & 16) ? 1. : 0.);
    if ((s.decor & 8) && (!(s.decor & 16) || f > 1. || int(s.motion[343 - 40]) == 8)) {
        float t = saturate(f - ((s.decor & 16) ? 1. : 0.));
        float drift = saturate((t - .032) / .527);
        float land = drift * drift * (2. - drift);
        float rock = max(0.f, t - .559);
        float spring = .133 * sin(26. * rock) * exp(-8. * rock);
        float rim = innerRadius(s.H - .025, s);
        // In a short pour a garnish cannot perch in mid-air. Let a small
        // sprig settle on the liquid, where it can lean against the wall.
        float seat = max(s.L, s.iceTop - .11);
        float loose = manual ? S(s.H - seat, .29, .71) : 0.;
        float aperture = innerRadius(max(s.B + .066, seat), s);
        float scale = mix(1., clamp(aperture * .966, .348f, .798f), loose);
        float anchor = manual ? rim * (1. - .857 * loose) : .334;
        float restY = mix(s.H - .072, seat + .058 * scale, loose);
        float reach = .331 * (1. - .9 * loose);
        V root = V(-.571 * anchor - reach * (1. - land) + .44 * spring, restY + 3.28 * (1. - land) - .467 * spring,
                   -.52 * anchor + .187 * (1. - land));
        int side = placedSide(8, s);
        if (side != 0) {
            bool rear = behindRim(8, s);
            if (frontDecor(s) & 304) scale *= min(1.f, .416 + .72 * aperture);
            V seat = V(side * (rear ? .287 : .615) * anchor + .44 * spring,
                       restY - .467 * spring, (rear ? -.85 : -.515) * anchor);
            root = settleFromHand(seat, V(side * reach, 3.28, .187) * (1. - land), 8, t, s);
        }
        if (manual) {
            float length = min(.49 * scale, max(.031f, root.y - s.B - .025));
            stalk(h, o, d, root, root + V(.102, -length, .076), .016 * scale);
        }
        for (int i = 0; i < 7; i++) {
            float j = float(i);
            float a = i == 0   ? -1.52
                      : i == 1 ? -.76
                      : i == 2 ? .72
                      : i == 3 ? 1.49
                      : i == 4 ? -2.16
                      : i == 5 ? .091
                      : i == 6 ? -.48
                               : 1.04;
            a += spring * (.84 + .57 * cos(2. * j)) - .281 * (1. - land) + .044 * sin(11. * drift + j) * (1. - land);
            float size = i == 0 ? 1.09 : i == 1 ? 1.23 : i == 2 ? .88 : i == 3 ? .81 : i == 4 ? .61 : i == 5 ? 1.11 : .71;
            float z = i < 3 ? -.12 : i < 6 ? .087 : .24;
            V c = root + scale * V(sin(a) * (.32 * size + .082), (.32 * size + .082) * cos(a) + .065 + .065 * sin(j * 1.74),
                           z + .073 * cos(j));
            float tilt = i == 0 ? .46 : i == 3 ? -.61 : i == 5 ? -.54 : .43 * sin(3.9 * j + 1.5) - .27;
            float az = .69 * cos(2.76 * j + .13);
            size *= scale;
            tilt += loose * (.43 + .22 * sin(j * 2.98));
            V b = c + ry(rz(rx(V(0, -.342 * size, 0), -tilt), -a), -az);
            stalk(h, o, d, root - V(.0, .246 * scale, .0), b, .011 * scale);
            leaf(h, o, d, c, a, tilt, az, size);
        }
    }

    if (s.decor & 64) {
        float t = manual && !(s.activeDecoration & 64) ? 1. : arriving;
        if (!manual && (s.decor & 32)) t = S(t, .31, 1.);
        if (!manual && (s.decor & 1)) t = S(t, .48, 1.);
        float drop = 1. - sq(saturate((t - .18) / .528));
        float age = max(0.f, t - .708);
        float bounce = .116 * sin(26. * age) * exp(-11. * age);
        float y = max(s.B + .18, s.L + .037);
        bool fitted = manual || s.form == Flute || hasCherrySeat(s);
        float room = fitted ? saturate((innerRadius(y, s) - .176) / .324) : 1.;
        V center = V(-.26 * room - .23 * drop, y + 3.65 * drop + bounce, .184 * room - .154 * drop);
        int side = placedSide(64, s);
        if (hasCherrySeat(s)) {
            V seat = V(s.motion[356 - 40], s.motion[357 - 40], s.motion[358 - 40]);
            seat.y += bounce;
            center = settleFromHand(seat, V(seat.x < 0. ? -.23 : .23, 3.65, -.154) * drop, 64, t, s);
        } else if (side != 0) {
            float radius = max(0.f, innerRadius(min(s.H, y), s) - .19);
            bool rear = behindRim(64, s);
            V seat = V(side * (rear ? .325 : .655) * radius, y + bounce, (rear ? -.55 : .262) * radius);
            center = settleFromHand(seat, V(side * .23, 3.65, -.154) * drop, 64, t, s);
        }
        Hit pit = {h.d, V(0), 0, V(0)};
        ell(pit, o, d, center, V(.174, .163, .168),
            center.y - (fitted ? .164 : .156), center.y + (fitted ? .164 : .151), CHERRY);
        if (pit.m) hit(h, pit.d, pit.n, CHERRY, pit.uv);
        V a = center + V(.0, .127, .0);
        for (int j = 1; j <= 5; j++) {
            float ratio = .2 * j;
            V b = center + V(-.168 * ratio + .18 * ratio * ratio, .128 + .372 * ratio, .113 * ratio);
            stalk(h, o, d, a, b, .009);
            a = b;
        }
    }
    if ((s.decor & 32) && cutOrange(s)) {
        float t = manual && !(s.activeDecoration & 32) ? 1. : arriving;
        float land = 1. - sq(saturate((t - .092) / .581));
        float after = max(0.f, t - .673);
        float wobble = .047 * sin(23. * after) * exp(-11. * after);
        float az = frontDecor(s) & 272 ? -2.4 : s.tall ? -.633 : .68;
        float lip = manual ? innerRadius(s.H - .006, s) + .013 : s.R;
        V ctr = V(lip * sin(az) - .27 * land, s.H - .076 * small + 3.41 * land + wobble, lip * cos(az));
        int side = placedSide(32, s);
        if (side != 0) {
            bool rear = behindRim(32, s);
            float angle = side * (rear ? backHeading(side, s) : .741);
            float radius = small * (rear ? (s.tall ? .568 : .538) : (s.tall ? .521 : .604));
            // Follow the tangent of the far lip. Seat most of the cut over
            // the glass, leaving room for the fruit to rock on contact.
            float grip = rear ? .78 * radius * orangeNotch / wheelAspect : .061 * small;
            float swivel = rear ? angle - side * (pi + .081) : -.389 * side;
            V seat = V(lip * sin(angle), s.H - grip + wobble * (rear ? .42 : 1.), lip * cos(angle));
            ctr = settleFromHand(seat, V(.27 * side, 3.41, 0.) * land, 32, t, s);
            wheel(h, o, d, ctr, radius, swivel + .238 * side * land,
                  (rear ? 1.51 : 1.438) - .55 * land - .75 * wobble, false, s);
        } else {
            wheel(h, o, d, ctr, small * (s.tall ? .521 : .604), az + (s.tall ? 1.068 : -1.02) + .395 * land,
                  1.438 - .55 * land - .75 * wobble, false, s);
        }
    }
    if (s.decor & 304) {
        for (int j = 0; j < 3; j++) {
            int bit = j == 0 ? 16 : j == 1 ? 256 : 32;
            if (!(s.decor & bit) || (j == 2 && (cutOrange(s) || (!manual && !s.stem && placedSide(32, s) == 0)))) continue;
            bool lime = j == 0, lemon = j == 1;
            float t = manual && s.activeDecoration != bit ? 1. : min(1.f, arriving);
            float drift = 1. - S(t, .14, .68), age = max(0.f, t - .671);
            float free = 1. - sq(saturate((t - .139) / .532));
            float recoil = .117 * sin(23. * age) * exp(-10. * age);
            float az = (lime ? .32 : .56) + .48 * drift - recoil;
            float lean = (lime ? 1.26 : 1.12) - .47 * drift + .64 * recoil;
            float x = s.form == Wine ? .25 : .174;
            float y = s.H - (s.tall ? .201 : s.stem ? .226 : .105);
            float z = .243;
            if (manual || s.ice == 0 || placedSide(bit, s) != 0) {
                // A radial slit sits on the rim, at separate azimuths for each fruit.
                float heading = j == 0 ? .849 : j == 1 ? -.67 : -1.92;
                if (j == 1 && !(frontDecor(s) & 16)) heading = .824;
                if (j == 2 && !(frontDecor(s) & 272)) heading = .714;
                if (manual && j == 2 && (frontDecor(s) & 272) == 272) heading = 3.082;
                float lip = innerRadius(s.H - .006, s) + .013;
                x = sin(heading) * lip;
                z = cos(heading) * lip;
                y = s.H + .053;
                az = (heading > 0. ? -.428 : .356) + .28 * drift - .334 * recoil;
                lean += .181;
            }
            V ctr = V(x - .243 * free, y + 3.48 * free + .089 * recoil, z - .141 * free);
            float radius = small * (lime || lemon ? .427 : s.tall ? .436 : .574);
            int side = placedSide(bit, s);
            if (side != 0) {
                bool rear = behindRim(bit, s);
                float heading = side * (rear ? backHeading(side, s) : .848);
                float lip = innerRadius(s.H - .006, s) + .013;
                V seat = V(lip * sin(heading), y + .089 * recoil, lip * cos(heading));
                ctr = settleFromHand(seat, V(-side * .243, 3.48, -.141) * free, bit, t, s);
                az = side * ((rear ? -.129 : -.423) + .217 * drift - .334 * recoil);
                if (rear) radius *= .81;
            }
            wheel(h, o, d, ctr, radius, az, lean, lime, s, lemon);
        }
    }
    s.fruit = arriving;
}

#pragma mark - Utensils and transfer physics

// The pipette can leave once a drop is airborne. Each drop travels from
// the fixed release point to the actual surface or the top of the cube.
__attribute__((noinline)) void pipette(thread Hit &h, V o, V d, thread Scene &s) {
    V contact = s.sugar > .001 ? sugarSeat(s) : V(0., s.B, 0.);
    V origin = V(contact.x, s.H + .56, contact.z);
    V q = o - origin;
    if (abs(q.x * d.z - q.z * d.x) > .18 * length(d.xz)) return;
    V p = q;
    float lift = 3.94 * (s.handPour >= 0. ? 1. - s.handPour : 1. - S(s.u, .0, .204) + S(s.u, .803, 1.));
    p.y -= lift;
    lathe(h, p, d, 0., .034, .257, .077, OUT, 1.);
    lathe(h, p, d, 0., .019, .257, .059, IN, -1.);
    disc(h, p, d, 0., .019, .034, -1., OUT);
    cyl(h, p, d, .077, .257, 1.095, OUT, 1.);
    cyl(h, p, d, .059, .257, 1.095, IN, -1.);
    cyl(h, p, d, .127, 1.09, 1.241, TRIM, 1.);
    disc(h, p, d, 1.09, .077, .127, -1., TRIM);
    ell(h, p, d, V(0., 1.415, 0.), V(.148, .328, .148), 1.24, 1.75, TIN);
    float reserve = .872 * s.motion[6];
    if (reserve > .005) {
        float cone = min(.257f, reserve);
        lathe(h, p, d, .0, .016, cone, .016 + .154 * cone, DROP, 1.);
        if (reserve > .257) cyl(h, p, d, .056, .257, reserve, DROP, 1.);
        disc(h, p, d, reserve, 0., .016 + .154 * cone, 1., DROP);
    }
    float surface = max(s.L, contact.y + sugarHeight(s));
    for (int i = 0; i < 3; ++i) {
        float age = s.motion[i];
        float impact = S(age, 1., 1.346);
        float radius = .043 * sqrt(S(age, -.3, 0.) * (1. - impact));
        if (radius < .002) continue;
        float width = radius * (1. + .81 * impact);
        float height = radius * (1.53 + .18 * sin(pi * age) - impact);
        V center = origin;
        center.y = mix(origin.y - .86 * height, surface + .94 * height, sq(saturate(age)));
        if (age < 0.) center.y += lift;
        ell(h, o, d, center, V(width, height, width), surface, origin.y + lift + .01, DROP);
    }
}

void bowl(thread Hit &h, V p, V v);
// A spoon is carried flat, tips about its shaft and rises empty. With two
// measures the second trip starts only after the first has cleared the rim.
__attribute__((noinline)) float sugarSpoon(thread Hit &h, V o, V d, thread Scene &s, V seat) {
    bool pair = spoons(s) > 1.;
    float span = pair ? .443 : .692;
    float t = (s.u - .012) / span;
    if (pair && t >= 1.) t -= 1.;
    float away = 1. - S(t, .01, .296) + S(t, .695, .997);
    float tip = S(t, .327, .611);
    V c = V(.028 + .976 * away, s.H + .497 + 2.34 * away, -.091);
    if (away < .99) {
        float roll = pi - .34 - 1.47 * tip + .127 * S(t, .626, .776);
        const float yaw = -1.173, tilt = -1.292;
        V p = ry(rx(ry(o - c, -yaw), -tilt), -roll) / 1.54;
        V v = ry(rx(ry(d, -yaw), -tilt), -roll) / 1.54;
        if (abs(p.x * v.z - p.z * v.x) < .208 * length(v.xz)) {
            Hit spoon = {h.d, V(0), 0, V(0)};
            bowl(spoon, p, v);
            lathe(spoon, p, v, .198, .045, .352, .021, SHAFT, 1.);
            cyl(spoon, p, v, .021, .35, 1.079, SHAFT, 1.);
            lathe(spoon, p, v, 1.075, .021, 1.263, .046, SHAFT, 1.);
            ell(spoon, p, v, V(0., 1.263, 0.), V(.046, .077, .046), 1.26, 1.35, SHAFT);
            float load = 1. - S(t, .391, .658);
            if (load > .02) {
                V mound = V(.057 * tip, -.011, -.016);
                ell(spoon, p, v, mound, V(.121, .206, .084) * sqrt(load), -.14, .056, SUGAR);
            }
            if (spoon.m)
                hit(h, spoon.d, ry(rx(ry(spoon.n, roll), tilt), yaw), spoon.m, spoon.uv);
        }
    }

    // Independent trajectories keep the stream granular at phone scale.
    // Reject rays outside the stream before tracing individual flecks.
    float pile = 0.;
    for (int i = 0; i < (pair ? 2 : 1); i++) {
        float start = .012 + (i + .386) * span;
        float flight = pair ? .173 : .248;
        float elapsed = s.u - start;
        pile += S(elapsed, flight, flight + .277 * span);
        if (elapsed < 0. || elapsed > flight + .277 * span ||
            !crosses(h.d, o, d, .341, seat.y, s.H + .721)) continue;
        for (int j = 0; j < 32; ++j) {
            float seed = hash(P(j, i + 1.84));
            float age = (elapsed - .277 * span * (j + .77 * seed) / 32.) / flight;
            if (age <= 0. || age >= 1.) continue;
            float drift = hash(P(j + 3, i)) - .5;
            V from = V(.013 + .245 * drift, s.H + .458 - .143 * seed, -.084 + .139 * seed);
            V landing = seat + V(.392 * drift, .077, -.12 + .234 * seed);
            V g = mix(from, landing, V(age, age * age, age));
            float r = .008 + .013 * seed;
            ell(h, o, d, g, V(r, r * (1.19 + 2.03 * age), r), seat.y, from.y + .08, SUGAR);
        }
    }
    return pair ? .5 * pile : pile;
}

__attribute__((noinline)) void sugarCrystals(thread Hit &h, V o, V d, thread Scene &s) {
    float pressed = brokenSugar(s);
    V seat = sugarSeat(s);
    bool loose = spoons(s) > 0.;
    float t = s.action == 23 ? s.u : 1.;
    float portion = loose && t < 1. ? sugarSpoon(h, o, d, s, seat) : 1.;
    float fall = loose ? 0. : 1. - sq(saturate((t + .102) / .777));
    float bounce = .066 * abs(sin(36. * max(t - .675, 0.f))) * exp(-11. * max(t - .675, 0.f));
    float up = (s.H + 2.93 - seat.y) * fall + bounce;
    if (portion < .003 || !crosses(h.d, o, d, .589, seat.y - .11 + up, seat.y + .561 + up)) return;

    if (!loose && pressed < .86) {
        float size = sugarSize(s) * (1. - S(pressed, .313, .865));
        if (size > .001) {
            V shape = V(size, .5 * sugarHeight(s), size);
            V center = seat + V(.119 * fall, shape.y + up, .023 * fall);
            Hit block = {h.d, V(0), 0, V(0)};
            cube(block, (o - center) / shape, d / shape, V(0), .63 + 2.711 * fall + .72 * bounce,
                 -.377 * fall + .243 * pressed, 1., 0);
            if (block.m) hit(h, block.d, normalize(block.n / shape), SUGAR, block.uv);
        }
    }
    if (!loose && pressed < .002) return;
    // The first blow separates angular pieces. Further compression spreads
    // the remaining wet sugar into a thin uneven bed around the foot.
    float bed = loose ? portion : S(pressed, .16, .87);
    float extent = (.184 + .074 * spoons(s) + .057 * pressed) * sqrt(bed * s.sugar);
    if (extent > .006) {
        float depth = loose ? sugarHeight(s) : (.025 + .046 * (1. - pressed)) * s.sugar;
        ell(h, o, d, seat, V(extent, depth * sqrt(bed), extent * .84), seat.y, seat.y + depth, SUGAR);
    }
    float scatter = loose ? portion : S(pressed, .013, .429);
    if (scatter < .008) return;
    for (int i = 0; i < 11; i++) {
        float seed = hash(P(i, 1.447));
        float a = i * 2.399 + .91 * seed + .29 * pressed;
        float r = (.067 + (.127 + .231 * pressed) * hash(P(i, 6.113))) * sqrt(scatter);
        float scale = (.024 + .063 * seed) * sqrt(scatter * s.sugar);
        V shape = V(scale, scale * (.811 - .342 * pressed), scale * (.571 + .433 * seed));
        V c = seat + V(cos(a) * r, shape.y, sin(a) * r);
        Hit chip = {h.d, V(0), 0, V(0)};
        cube(chip, (o - c) / shape, d / shape, V(0), a, .431 * (seed - .5), 1., i);
        if (chip.m) hit(h, chip.d, normalize(chip.n / shape), SUGAR, chip.uv + V(0., 0., i * .613));
    }
}

void tools(thread Hit &h, V o, V d, thread Scene &s) {
    if (s.sugar > .001) sugarCrystals(h, o, d, s);
    float u = s.u;
    if (s.action == 10) {
        float lean = s.inclination, turn = s.twist;
        V p = ry(rz(o - s.root, lean), turn), v = ry(rz(d, lean), turn);
        if (abs(p.x * v.z - p.z * v.x) > .216 * length(v.xz)) return;
        float handle = s.interactive && s.tall ? 1.176 : 1.;
        p.y /= handle;
        v.y /= handle;
        Hit e = {h.d, V(0), 0, V(0)};
        float y = .005, r = .186;
        disc(e, p, v, y, 0., r, -1, WOOD);
        for (int j = 0; j < 13; j++) {
            float z = j == 0    ? .028
                      : j == 1  ? .099
                      : j == 2  ? .266
                      : j == 3  ? .312
                      : j == 4  ? .388
                      : j == 5  ? .544
                      : j == 6  ? .79
                      : j == 7  ? 1.47
                      : j == 8  ? 2.57
                      : j == 9  ? 2.93
                      : j == 10 ? 3.07
                      : j == 11 ? 3.165
                                : 3.221;
            float rr = j == 0    ? .207
                       : j == 1  ? .212
                       : j == 2  ? .199
                       : j == 3  ? .179
                       : j == 4  ? .15
                       : j == 5  ? .122
                       : j == 6  ? .098
                       : j == 7  ? .09
                       : j == 8  ? .137
                       : j == 9  ? .159
                       : j == 10 ? .183
                       : j == 11 ? .178
                                 : .153;
            lathe(e, p, v, y, r, z, rr, WOOD, 1.);
            y = z;
            r = rr;
        }
        ell(e, p, v, V(0, y, 0), V(r, .086, r), y, y + .089, WOOD);
        if (e.m) {
            e.n.y /= handle;
            hit(h, e.d, rz(ry(normalize(e.n), -turn), -lean), WOOD, e.uv);
        }
    }

    if (s.action == 12) pipette(h, o, d, s);
    if (s.action == 14) {
        float y = s.H + .013 + 2.23 * (1. - S(u, .025, .79));
        cyl(h, o, d, .756, y, y + .072, TRIM, 1.);
        disc(h, o, d, y + .072, .13, .756, 1., TRIM);
        for (int j = 0; j < 24; j++) {
            float a = j * .2618;
            ell(h, o, d, V(.711 * cos(a), y, .711 * sin(a)), V(.068), 0, 6, TRIM);
        }
    }
}

// Shallow pressed bowl: two offset paraboloids and the actual rolled edge.
// +Z points radially outwards. The convex face glides against the glass.
void bowl(thread Hit &h, V p, V v) {
    const float width = .139, lengthY = .230, depth = .056, wall = .0094;
    P a = p.xy / P(width, lengthY), b = v.xy / P(width, lengthY);
    float aa = dot(b, b), ab = dot(a, b);
    for (int j = 0; j < 2; j++) {
        P us = roots(aa, ab + .5 * v.z / depth, dot(a, a) - 1. + (p.z + j * wall) / depth);
        for (int i = 0; i < 2; i++) {
            float t = us[i];
            if (t < .0006 || t >= h.d) continue;
            P uv = a + b * t;
            float r = length(uv);
            if (r > 1.) continue;
            V n = normalize(V(2. * depth * uv / P(width, lengthY), 1.));
            n = normalize(n + V(uv, 0) * S(r, .953, 1.) * .79);
            hit(h, t, j == 0 ? n : -n, BOWL, V(uv, j));
        }
    }
    P ends = roots(aa, ab, dot(a, a) - 1.);
    for (int i = 0; i < 2; i++) {
        float t = ends[i], z = p.z + t * v.z;
        if (z < -wall || z > 0.) continue;
        P uv = a + t * b;
        hit(h, t, normalize(V(uv / P(width, lengthY), 0.)), BOWL, V(uv, 2.));
    }
}
// Line of contact for guided pours. The liquid, shaft and bottle share
// this incline rather than three independent screen-space positions.
constant float guideSlope = .156;
float guideX(float y, thread Scene &s) {
    return s.R - .119 - guideSlope * (y - .52);
}
void spoon(thread Hit &h, V o, V d, thread Scene &s) {
    if (s.action != 4 && !s.alongSpoon) return;
    // Local +Z faces the wall. Pitch the rigid spoon *inwards* about
    // its tangent, then roll the back along the wall as the azimuth advances.
    V center = V(s.motion[0], s.motion[1], s.motion[2]);
    float lean = s.motion[6];
    if (s.alongSpoon) {
        float out = 1. - S(s.local, .01, .55) + S(s.local - s.dur, .91, 1.416);
        center = V(guideX(.52, s) - .325 * out, .52 + (s.H + 2.75) * out, 0.);
        lean = atan(guideSlope);
    }
    float az = atan2(center.z, center.x) - .5 * pi;
    V p = rx(ry(o - center, -az), lean), v = rx(ry(d, -az), lean);
    if (abs(p.x * v.z - p.z * v.x) > .21) return;
    Hit e = {h.d, V(0), 0, V(0)};
    bowl(e, p, v);

    // Chamfered neck, bead and long helical handle.
    cyl(e, p, v, .076, .203, .348, SHAFT, 1, -.166);
    float shortSpoon = s.motion[359 - 40];
    float lengthY = s.alongSpoon ? s.H + .809 : shortSpoon > 0. ? shortSpoon : 5.62;
    cyl(e, p, v, s.alongSpoon ? .029 : .022, .334, lengthY, SHAFT, 1);
    if (s.alongSpoon || shortSpoon > 0.) {
        cyl(e, p, v, .038, lengthY - .161, lengthY - .132, TRIM, 1);
        ell(e, p, v, V(0, lengthY, 0), V(.073, .122, .073), lengthY - .122, lengthY + .122, TRIM);
    }
    cyl(e, p, v, .027, .342, .364, SHAFT, 1);
    cyl(e, p, v, .026, .380, .390, SHAFT, 1);
    if (e.m) {
        if (e.m == SHAFT) {
            float height = e.uv.y;
            float phase = height * 26.2 + atan2(e.n.x, e.n.z) * 2.;
            float w = S(height, .385, .453);
            e.n = normalize(ry(e.n, .39 * w * sin(phase)) + V(0, .162 * w * cos(phase), 0));
            e.uv = V(phase, height, w);
        }
        hit(h, e.d, ry(rx(e.n, -lean), az), e.m, e.uv);
    }
}
// One source of truth for the pouring lip, projected stream and impact.
// Time runs in demonstration seconds, length in the drink's stage units.
// From the rotating mouth to the falling jet. Negative travel continues
// inside the bell. No plane or cap cuts the visible stream at the lip.
// Finish through one continuous arc. The last part of the roll overlaps
// the small downward motion, and the bell rises without a reverse flick.
float finishRoll(float f, thread Scene &s) {
    return S(f - s.dur, -.241, -.026);
}
float recovery(float f, thread Scene &s) {
    return S(f - s.dur, .015, .675);
}
float charge(float f, thread Scene &s) {
    if (s.handPour >= 0.) return S(f, 0., .076) * (1. - S(f, max(.003f, s.dur - .083), s.dur + .003));
    if (s.action == 1) {
        float syrup = s.label == 6 ? 1. : 0.;
        float body = S(f, 0., .112) * (1. - S(f, s.dur * .39, s.dur - .204 + .044 * syrup));
        return body * (1.39 - .32 * saturate(f / s.dur));
    }
    float u = saturate(f / s.dur);
    return S(u, 0., .146) * (1. - S(u, .62, 1.)) * (1.16 - .42 * u);
}
float headY(thread Scene &s) {
    return s.H + (s.tin || s.transfer ? .76
                  : s.action == 2     ? (s.cap == 2 && s.tall ? .796 + .514 * S(s.local, .986, 2.683) : .49)
                                      : .55);
}
float dose(thread Scene &s);
float pouringAngle(float f, thread Scene &s) {
    if (s.handPour >= 0.) return 1.777 + .041 * sin(f * 1.72) - .357 * S(f, s.dur + .026, s.dur + .265);
    float inc = s.tin ? .48 : s.transfer ? .59 : .36;
    float retreat = s.tin ? .436 : s.transfer ? .62 : .562;
    float a = s.transfer ? 1.78 : 1.356;
    float u = saturate(f / s.dur);
    float swing = (s.transfer ? .42 : s.alongSpoon ? .463 : .854) * (.43 * u + .57 * S(u, -.05, 1.09));
    if (!s.transfer && !(s.action == 2)) {
        float leading = atan2(.73 - .68 * pow(dose(s), .57), .349);
        float gravity = leading * S(f, -inc, .0) + (1.64 - leading) * S(f, -.001, .326);
        float roll = .618 * S(f, .177, s.dur - .075);
        float close = (s.label == 6 ? .478 : .441) * finishRoll(f, s);
        return (gravity + roll + close) * (1. - recovery(f, s));
    }
    return mix(s.transfer ? 1.42 : .095, a + swing, S(f, -inc, .114)) -
           (s.transfer ? .53 : .98) * S(f, s.dur + .03, s.dur + retreat);
}
float bottleScale(thread Scene &s);
bool directPour(thread Scene &s) {
    return s.action == 2;
}
float pourOrigin(float f, thread Scene &s) {
    if (s.alongSpoon) {
        // Keep the upper rim clear of the spoon as the bottle rolls.
        float a = pouringAngle(f, s) + .28;
        float reach = .219 * bottleScale(s) * (-cos(a) - guideSlope * sin(a));
        return guideX(heightAt(f, s), s) + max(.142f, .046 + reach);
    }
    if (s.interactive && s.transfer && (s.form == Flute || s.form == Shot))
        return .122 + .886 * flight(heightAt(f, s) - s.L);
    if (s.handPour >= 0.) {
        float aperture = innerRadius(s.H - .012, s);
        float x = s.aim * (.489 * aperture) + .137;
        if (s.cap == 2) x = .513 + s.aim * (s.aim < 0. ? .806 : .103);
        return x + .021 * sin(3.18 * f);
    }
    if (s.action == 1) {
        float x = s.form == Flute ? .312 : s.form == Shot ? .369 : s.form == Wine ? .476 : .546;
        return x - .175 * S(f, .024, s.dur - .296) - .071 * finishRoll(f, s);
    }
    float u = saturate(f / s.dur);
    float x = s.tin                          ? .217
              : s.transfer                   ? .212
              : s.form == Flute                 ? .233
              : s.form == Shot                 ? .376
              : s.cap == 2 && s.tall        ? .542
              : s.label == 18                ? .552
              : s.form == Wine && s.action == 1 ? .404
              : s.form == Rocks                  ? .754
              : s.tall && directPour(s)        ? .619
                                             : .48;
    return x + (directPour(s) ? .015 : .103) * cos(pi * u) - .017 * sin(2. * pi * u);
}
float heightAt(float f, thread Scene &s) {
    if (s.handPour >= 0.) return s.H + .648 + .025 * sin(3.19 * f) + .855 * s.rise;
    if (s.action == 1) {
        float edge = 1.29 - .666 * S(f, -.062, s.dur - .367);
        float load = .045 * S(f - s.dur, -.41, -.217);
        float settle = (s.label == 6 ? .224 : .266) * finishRoll(f, s);
        return s.H + edge + load - settle;
    }
    float u = saturate(f / s.dur);
    return headY(s) + ((!s.transfer && !directPour(s)) ? .74 - .395 * S(f, .125, s.dur + .04) : 0.) +
           (s.transfer ? .126 : .082) * sin(pi * u) - .044 * u;
}
float bore(thread Scene &s) {
    return s.transfer ? .074 : clamp(.052 * sqrt(s.amount / (26. * s.dur)), .018, .072);
}
float pourYaw(float f, thread Scene &s) {
    if (s.action == 1) return (.29 * S(f, -.36, .12) - .134 * finishRoll(f, s)) * (1. - recovery(f, s));
    return s.transfer ? .49 + .14 * saturate(f / s.dur) : 0.;
}
float flight(float y) {
    return max(0.f, (sqrt(.87 * .87 + 64.8 * max(y, 0.f)) - .87) / 32.4);
}
P parcel(float f, float u, thread Scene &s) {
    float flux = charge(f, s);
    float angle = pouringAngle(f, s);
    float size = bore(s) * sqrt(flux + .021);
    P edge = P(pourOrigin(f, s), heightAt(f, s));
    bool bottle = directPour(s) && s.label != 7;
    // An open glass bottle has a .023-thick lip. The stream emerges
    // against its lower edge, in the same local basis as the rolled rim.
    float exitAngle = angle + (bottle ? .28 : .16);
    float lip = bottle ? .023 * bottleScale(s) : .037;
    P mouth = rot(P(lip + .914 * size, .004), exitAngle);
    if (s.action == 1) {
        mouth = rot(P(.027 + .93 * size, .032 + .73 * size), angle);
        mouth.x *= cos(pourYaw(f, s));
    }
    if (s.transfer) {
        mouth = rot(P(.017 + .90 * size, .040), angle);
        mouth.x *= cos(pourYaw(f, s));
    }
    float initial = (s.transfer ? 1.38 : s.tin ? 1.56 : directPour(s) ? .412 : .76) * (.56 + .44 * flux);
    float vy = .345 + .82 * max(-.19f, -cos(angle));
    if (s.action == 1) {
        initial = .51 + .281 * flux;
        vy += .498 * S(f, .0, .304);
    }
    float lead = u;
    // Continue upstream in the local axis of the bell so the first visible
    // cross-section lies in the aperture even at the start of the tilt.
    P back = rot(P(.38, -1.69), directPour(s) ? exitAngle : angle) * (-lead);
    if (s.transfer) {
        // Bend back from the pouring edge to the recessed strainer. The upstream
        // end is wider than the free jet, with one continuous surface normal.
        back = rot(P(.58 + .12 * flux, -1.51), angle) * (-lead);
        back.x *= cos(pourYaw(f, s));
    }
    float t = u;
    P travel = P(-initial * t, -vy * t - 16.2 * t * t);
    travel.x += sin(21. * f + 1.6 * t) * .009 * S(t, .049, .26);
    if (s.transfer) {
        // Smoothly turn the flow over the rolled edge. Match the tangent and
        // speed at takeoff so the highlights do not jump when the stream thins.
        P speed = P(-initial, -vy);
        float blend = clamp(-u / .093, 0., 1.);
        P inside = mix(speed * u, back, blend * (1. - .45 * blend));
        return edge + mouth + (u < 0. ? inside : travel);
    }
    if (s.action == 1) {
        float turn = S(-u, .0, .106);
        P entry = mix(P(-initial, -vy) * u, back, turn);
        return edge + mouth + (u < 0. ? entry : travel);
    }
    P pos = edge + mouth + mix(back, travel, S(u, -.052, .021));
    if (s.alongSpoon) {
        float adhesion = S(u, .011, .108);
        pos.x = mix(pos.x, guideX(pos.y, s) + .042 + .004 * sin(21. * f), adhesion);
    }
    return pos;
}
float jetAxis(float birth, float age, thread Scene &s) {
    return parcel(birth, age, s).x;
}
void stream(thread Hit &h, V o, V d, thread Scene &s) {
    if (s.jet <= 0. || abs(d.z) < .08) return;
    float now = s.clock - s.start, plane = (s.jetZ - o.z) / d.z;
    if (plane < 0. || plane > h.d + .29) return;
    V p = o + plane * d;
    if (p.y > headY(s) + 1.12 || p.y < s.L - .2 || abs(p.x - s.jetX) > .92) return;
    float width = bore(s);
    if (s.action == 1 && now > 0. && now < s.dur && abs(p.y - heightAt(now, s)) < .38) {
        float rad = width * sqrt(charge(now, s));
        V root = V(pourOrigin(now, s), heightAt(now, s), s.jetZ);
        float a = pouringAngle(now, s), yaw = pourYaw(now, s);
        V first = root + ry(rz(V(.123, -.103 * S(a, .741, 1.32), 0.), a), -yaw);
        V inner = root + ry(rz(V(.084, .019, 0.), a), -yaw);
        P xy = parcel(now, .044, s);
        V last = V(xy, s.jetZ);
        V ctrl = V(parcel(now, .008, s), s.jetZ);
        if (rad > .001)
            for (int j = 0; j < 17; j++) {
                float z = float(j) / 16., v = 1. - z;
                V loc = first * v * v * v + 3. * inner * v * v * z + 3. * ctrl * v * z * z + last * z * z * z;
                float rr = rad * (.61 + .23 * z + .112 * sin(pi * z));
                Hit e = {h.d, V(0), 0, V(0)};
                ell(e, o, d, loc, V(rr, rr, rr * (1.16 - .17 * z)), loc.y - rr, loc.y + rr, JET);
                if (e.m) hit(h, e.d, e.n, JET, V(e.n.x, now * 18. + 1.4 * z, .044 * z));
            }
    }
    float u = flight(heightAt(now, s) + .055 - p.y);
    P center = P(0), v = P(0);
    float start = max(s.transfer || s.action == 1 ? -.128f : -.069f, now - s.dur);
    float end = min(.53f, now);
    if (start < end) {
        // Project onto a smooth trajectory, accounting for the moving source.
        // Finite differences are along the stream, not across screen-space pixels.
        u = clamp(u, start, end);
        for (int j = 0; j < 4; j++) {
            float b = now - max(0.f, u);
            center = parcel(b, u, s);
            v = (parcel(now - max(0.f, u + .002), u + .002, s) - parcel(now - max(0.f, u - .002), u - .002, s)) * 250.;
            u = clamp(u + clamp(dot(p.xy - center, v) / max(.25f, dot(v, v)), -.082, .082), start, end);
        }
        float birth = now - max(u, 0.f);
        center = parcel(birth, u, s);
        float phase = birth * 18. + .9 * u;
        float q = charge(birth, s) + .26 * S(birth, .0, .011) * (1. - S(birth, .014, .148)) * S(u, .0, .063);
        float flutter = (.052 * sin(phase) + .022 * sin(phase * 2.64)) * S(u, .021, .163);
        float r = width * sqrt(q) * sqrt(1.51 / (1.51 + 23. * max(u, 0.f))) * (1. + flutter);
        r *= 1. + .052 * exp(-sq((u + .022) * 20.));
        if (s.transfer) {
            r *= 1. + .28 * S(-u, .0, .078);
            r *= 1. - S(-u, .054, .111);
        } else if (s.action == 1) {
            r *= 1. + .113 * S(-u, 0., .051);
            r *= S(u, -.003, .047);
        } else
            r *= 1. - S(-u, .005, .055);
        P tangent = normalize(v + P(0, -.0001));
        P across = P(-tangent.y, tangent.x);
        P off = p.xy - center;
        P slope = d.xy / d.z;
        float k = dot(slope, across);
        float z = dot(off, across);
        float along = dot(off, tangent);
        float flat = 1. + (s.transfer ? .29 : .238) * (1. - S(u, 0., .08));
        float A = k * k + 1. / sq(flat);
        float g = z * k;
        float disc = g * g - A * (z * z + along * along - r * r);
        if (disc > 0. && r > .0006 && p.y > s.L - .079) {
            float dz = (-g + sqrt(disc)) / A;
            float edge = (z + k * dz) / r;
            V normal =
                normalize(V(across * edge + tangent * (.051 + .091 * sin(phase) * S(u, .03, .2)), dz / (r * sq(flat))));
            hit(h, plane + dz / d.z, normal, JET, V(edge, phase, u));
        }
    }
    if (s.action == 1) {
        // A bead separates just before the bell levels out. The smaller
        // satellite trails the main drop as the jigger starts to turn back.
        for (int j = 0; j < 2; j++) {
            float f = s.dur - (j == 0 ? beadLead : .018);
            float age = now - f;
            if (age < -.044 || age > .48) continue;
            float a = max(0.f, age);
            float rad = (j == 0 ? .033 : .015) * (s.label == 6 ? 1.14 : .958) * S(age, -.044, .003);
            if (rad < .001) continue;
            float release = min(f, now);
            V tip = V(pourOrigin(release, s), heightAt(release, s), s.jetZ);
            float tilt = pouringAngle(release, s);
            V at = tip + ry(rz(V(.046, .017, 0), tilt), -pourYaw(release, s));
            at.x -= (j == 0 ? .305 : .156) * a;
            at.y -= (j == 0 ? beadSpeed : 1.14) * a + 16.2 * a * a;
            if (at.y > s.L)
                ell(h, o, d, at, V(rad, rad * (1.24 + .82 * exp(-sq((age - .026) * 23.))), rad), s.L, s.H + 1., JET);
        }
        return;
    }
    for (int j = 0; j < 3; j++) {
        float f = s.dur - .031 + .038 * j, a = now - f;
        if (a < 0. || a > .48) continue;
        float r = width * (.32 - .062 * j) * S(a, .0, .032);
        P pos = parcel(f, a, s);
        if (pos.y > s.L && r > .001)
            ell(h, o, d, V(pos, s.jetZ), V(r, r * (1.46 + .32 * cos(46. * a)), r), s.L, headY(s) + .2, JET);
    }
}
// Geometry, liquid level and ice share a local frame. The shell follows the
// wrist. The free surface lags the stroke and returns to world horizontal.
V flaskPoint(V p, thread Scene &s) {
    return rz(p - s.pivot, -s.tilt) + V(0, 1.4, 0);
}
float fluidHeight(P q, thread Scene &s) {
    float r = length(q - P(s.jetX, s.jetZ));
    float ring = s.impact * (.018 * sin(28. * r - 19. * s.clock + .98 * sin(8. * q.x + 3. * q.y)) * exp(-r * 2.9) -
                             .038 * exp(-r * r * 34.));
    float ripple = .017 * sin(20. * length(q) - 17. * s.t) * s.garnish;
    float curl = .05 * s.shake * sin(6. * q.y + 4. * q.x - s.beat);
    return s.L + s.slope.x * q.x + s.slope.y * q.y + ring + ripple + curl;
}
void lathe(thread Hit &h, V p, V v, float y0, float r0, float y1, float r1, int mat, float sign);
void bead(thread Hit &h, V p, V v, float y, float r, float thick);
// Heights measured from the band seat. The same profile is used upright,
// rolling, uncapped and at the coupe. The rim's low point is the pour pivot.
constant float seat = 2.22, lipY = 1.198, lipR = .318;
constant int STEEL = 20, ROLLED = 21, BORE = 22, SIEVE = 23;
void cobbler(thread Hit &e, V p, V v, float lift, bool capped) {
    // Reject rays outside the band and shoulder, including secondary glass rays.
    V inv = 1. / v;
    V a = (V(-.75, -.018, -.75) - p) * inv, b = (V(.75, capped ? 1.48 + lift : lipY + .01, .75) - p) * inv;
    V l = min(a, b), u = max(a, b);
    if (max(0.f, max(l.x, max(l.y, l.z))) > min(e.d, min(u.x, min(u.y, u.z)))) return;
    disc(e, p, v, -.01, 0, .734, -1, TIN);
    lathe(e, p, v, -.01, .734, .012, .743, ROLLED, 1.);
    lathe(e, p, v, .012, .743, .268, .735, STEEL, 1.);
    lathe(e, p, v, .268, .735, .305, .724, STEEL, 1.);
    lathe(e, p, v, .305, .724, .348, .683, ROLLED, 1.);
    // Dome rises into a short recessed waist below the rolled neck.
    ell(e, p, v, V(0, .235, 0), V(.695, .672, .695), .347, .804, STEEL);
    lathe(e, p, v, .804, .371, .829, .35, STEEL, 1.);
    cyl(e, p, v, .35, .829, .859, STEEL, 1.);
    lathe(e, p, v, .859, .350, .891, .375, ROLLED, 1.);
    cyl(e, p, v, .375, .891, .927, STEEL, 1.);
    lathe(e, p, v, .927, .375, .961, .344, ROLLED, 1.);
    disc(e, p, v, .961, .307, .344, 1, STEEL);
    if (capped && lift < .0001) {
        disc(e, p, v, .962, 0, .345, 1, TIN);
    } else {
        // A return on the steel lip catches a thin highlight on either edge.
        cyl(e, p, v, .308, .96, lipY - .032, STEEL, 1.);
        lathe(e, p, v, lipY - .032, .308, lipY - .013, lipR, ROLLED, 1.);
        lathe(e, p, v, lipY - .013, lipR, lipY, .309, ROLLED, 1.);
        disc(e, p, v, lipY, .286, .309, 1, ROLLED);
        lathe(e, p, v, lipY - .014, .278, lipY, .286, STEEL, -1.);
        cyl(e, p, v, .278, lipY - .103, lipY - .014, BORE, -1.);
        disc(e, p, v, lipY - .103, 0, .279, 1, SIEVE);
    }
    if (!capped) return;
    // Straight-sided top cup, two fine spinning lines and a softly turned crown.
    p.y -= lift;
    disc(e, p, v, .964, 0, .344, -1, TIN);
    lathe(e, p, v, .964, .344, .982, .35, STEEL, 1.);
    cyl(e, p, v, .35, .982, 1.092, STEEL, 1.);
    lathe(e, p, v, 1.092, .35, 1.099, .357, ROLLED, 1.);
    lathe(e, p, v, 1.099, .357, 1.367, .338, STEEL, 1.);
    ell(e, p, v, V(0, 1.364, 0), V(.338, .106, .338), 1.367, 1.471, STEEL);
}
void barrel(thread Hit &e, V p, V v, int material) {
    ell(e, p, v, V(0, 1.57, 0), V(.732, 2.01, .732), .022, 1.57, material);
    ell(e, p, v, V(0, 1.57, 0), V(.732, 3.82, .732), 1.57, 2.306, material);
    if (e.m == material) e.uv = p + v * e.d;
}
void tin(thread Hit &h, V o, V d, thread Scene &s) {
    V p = flaskPoint(o, s), v = rz(d, -s.tilt);
    if (abs(p.x * v.z - p.z * v.x) > .94) return;
    Hit e = {h.d, V(0), 0, V(0)};
    // A barrel with a thick heel and almost parallel walls at the shoulder.
    barrel(e, p, v, OUT);
    ell(e, p, v, V(0, 1.57, 0), V(.691, 1.915, .691), .13, 1.57, IN, -1.);
    ell(e, p, v, V(0, 1.57, 0), V(.691, 3.61, .691), 1.57, 2.306, IN, -1.);
    lathe(e, p, v, 2.306, .719, 2.316, .708, OUT, 1.);
    disc(e, p, v, 2.316, .676, .708, 1, OUT);
    disc(e, p, v, .022, 0, .469, -1, OUT);
    disc(e, p, v, .13, 0, .457, 1, IN);
    if (s.L > .1305) {
        float projection = v.y - dot(s.slope, v.xz);
        if (abs(projection) > .0001) {
            float t = (s.L + dot(s.slope, p.xz) - p.y) / projection;
            if (t > -.45 && t < e.d + .57) {
                for (int j = 0; j < 3; j++) {
                    V b = p + v * t;
                    t += (fluidHeight(b.xz, s) - b.y) / projection;
                }
                V q = p + t * v;
                if (q.y > .128 && q.y < 2.314 &&
                    length(q.xz) < (q.y < 1.57 ? .692 * sqrt(1. - sq((q.y - 1.57) / 1.915)) : .723 - .02 * q.y) &&
                    abs(q.y - fluidHeight(q.xz, s)) < .017) {
                    P x = P(.005, 0);
                    V n = V(fluidHeight(q.xz - x, s) - fluidHeight(q.xz + x, s), .01,
                            fluidHeight(q.xz - x.yx, s) - fluidHeight(q.xz + x.yx, s));
                    hit(e, t, normalize(n), LIQ, q);
                }
            }
        }
    }
    if (s.t >= 5.54 && s.ice > 0) {
        for (int k = 0; k < 4; k++) {
            float i = float(k), f = s.t - 5.54 - .154 * i;
            if (f < 0.) continue;
            float phase = s.beat + .35 * i;
            float drift = .12 * sin(f * 3.) * exp(-f * 1.4) + .44 * S(s.t, 7.3, 10.81);
            float phi = .47 + 1.57 * i + drift + .29 * s.shake * cos(phase - .39) + s.roll * .32;
            float impulse = s.shake * (.377 * sin(phase - 1.57) + .076 * cos(phase * 2.));
            float y = clamp(s.L - .074 + .075 * sin(i * 4.18) + impulse + s.lean * .228 * cos(phi), .478, 1.9);
            if (s.motion[344 - 40] > .5) {
                // Compress the excursion near the conical heel. The
                // upper cubes rebound from the closed shoulder.
                float surface = dot(s.slope, .337 * P(cos(phi), sin(phi)));
                float travel = s.L + surface - .057 + .086 * sin(i * 4.18) + impulse;
                float stop = clamp(travel, .48f, 1.916f);
                y = mix(y, stop - .22 * (travel - stop), s.lean);
            }
            float fall = drop(f, 0, 4.69, .256);
            y += fall - .182 * exp(-sq((f - .443) * 14.));
            float sc = .211 + .009 * cos(i * 3.);
            float turn = -phi - .233 - .17 * sin(i) + .57 * s.shake * sin(phase);
            float tilt = .18 * sin(i * 2.28) + .25 * S(f, 0., .63) + .81 * s.shake * sin(phase - .752);
            float radius = .337;
            if (s.motion[344 - 40] > .5) {
                // Keep the rounded corners inside the taper near the heel.
                radius -= .117 * (1. - S(y, .48, .99)) * s.lean;
            }
            V c = V(radius * cos(phi), y, radius * sin(phi));
            cube(e, p, v, c, turn, tilt, sc, k);
        }
    }
    if (s.t > 6.14) {
        p.y -= seat + 3.87 * (1. - S(s.t, 6.33, 7.06));
        cobbler(e, p, v, 3.24 * S(s.t, 10.47, 10.876), true);
    }
    if (e.m) hit(h, e.d, rz(e.n, s.tilt), e.m, e.uv);
}

#pragma mark - Studio lighting and materials

V sky(V d, V p, thread Scene &s) {
    float a = atan2(d.x, d.z) + .063 * p.x;
    V col = V(.31, .364, .406);
    col += V(.669, .592, .422) * S(d.y, -.48, .52);
    col += V(.089, .133, .17) * S(d.y, .1, .82);
    float l = band(a, -1.43, -1.29, .019) * band(d.y, -.21, .78, .032);
    float b = band(a, 1.14, 1.214, .014) * band(d.y, -.54, .91, .045);
    col += V(.94, 1.82, 3.34) * l * (.051 + .949 * S(p.y, .75, 2.25)) +
           V(2.1, 1.33, .66) * b * (.13 + .87 * S(p.y, .38, 2.24));
    col += V(1.6, 1.6, 1.39) * band(a, -.62, -.612, .004) * band(d.y, -.75, .42, .12) * S(p.y, .35, 1.7);
    col += V(.29, .51, .62) * band(a, -2.54, -2.47, .028) * S(p.y, .38, 1.24);
    col += V(7, 6, 4.2) * smoothstep(.9, .997, d.y) + V(2.43, .89, .38) * band(d.y, .10, .127, .008);
    col *= 1 - .95 * band(a, .51, .78, .06);
    col += V(2.3, 3.8, 5.1) * band(a, 2.3, 2.317, .003);
    col += V(1.37, 1.76, 2.07) * exp(-sq((a + .922) * 8.) - sq((d.y - .52) * 4.));
    col += V(1.91, 1.33, .66) * exp(-sq((a - 1.8) * 6.) - sq((d.y + .07) * 5.7));
    col += V(1.8, .68, .14) * exp(-sq((a - .382) * 6.) - sq((d.y - .39) * 2.8));
    float window = band(a, -1.17, -.251, .038) * band(d.y, -.366, .623, .026);
    float mullion = 1. - .96 * band(a, -.582, -.524, .01) - .85 * band(d.y, .15, .18, .012);
    col += V(1.65, 2.12, 2.39) * window * saturate(mullion) * (.42 + .58 * ns(P(a, d.y) * 4.));
    col += V(1.13, .79, .53) * band(a, 1.53, 1.94, .01) * band(d.y, -.12, .28, .013);
    return col;
}
V ground(V p, V d, thread Scene &s) {

    P q = p.xz;
    float r = length(q * P(1, .76));
    V base = V(1.59, 1.42, 1.18);
    {
        float pool = fBm(q * P(3.17, 6.45) + ns(q * 8.));
        float sweep = exp(-sq((q.y - .28 * q.x - .28 + .44 * pool) * 2.1) - sq((q.x + .31) * .537));
        float dry = ns(rot(q, .124) * P(5., 176.));
        base *= 1. - sweep * (.46 + .48 * pool + .09 * dry);
        base *= 1. - .048 * ns(q * 1.2);
    }
    base *= 1 - .79 * exp(-2.13 * r * r);
    float r0 = s.stem ? .746 : s.tin ? .51 : s.R;
    float contact = s.tin ? 1. - .9 * s.lean : 1.;
    base *= 1. - .85 * exp(-sq((length(q) - r0) * 13)) * contact;
    base *= 1. - .27 * exp(-sq((q.x - q.y * .88) * 1.63)) * S(q.y, -.35, .65) * contact;
    base *= 1 - .28 * exp(-1.3 * sq(q.x - q.y * .57)) * S(q.y, -1., 1.);
    float beam = saturate(q.x + .16);
    float energy = s.wet;
    // The curved bands are a projected pool of transmitted light, not a repeated grid.
    float mass = s.tin ? s.wet * .39 * contact : energy * (s.stem ? .72 : 1.);
    float wobble = .043 * sin(s.t * 2.1) * s.impact + .042 * s.stir * sin(s.t * 7.);
    P c = rot(P(q.x, q.y * .78), -.566);
    float v = c.y + .036 * ns(q * 4.) + wobble;
    float x = c.x;
    float tail = exp(-sq((x - 1.23) * .9));
    float pen = tail * beam * exp(-sq(v * 2.11));
    V glow = s.light;
    {
        base *= 1. - mass * pen * V(.28, .77, .83);
    }
    float ridge = 0;
    for (int i = 0; i < 5; i++) {
        float z = float(i);
        float p = .24 * (z - 2.) + .16 * sin(3.1 * x + z * 1.12) + .158 * sin(x * 5.6 + z * 8.3) + .052 * ns(q * 5.) +
                  .011 * ns(q * 17.);
        float d = abs(v - p);
        ridge += exp(-d * (20. + 21. * sin(x * 5. + z) * sin(x * 5. + z))) * (.35 + .65 * abs(cos(z + 1.9 * x)));
    }
    base += mass * glow * (pen * (.168 + .317 * ridge) + .063 * exp(-2. * sq(r)));
    base += mass * V(1, .52, .13) * pen * ridge * ridge * .07;
    base += contact * V(.55, .81, 1.) * .059 * exp(-sq((length(q) - r0 - .016) * 42)) * max(0.f, cos(atan2(q.x, q.y) * 7));
    return base;
}
// Flesh is a set of tapered juice vesicles. The membrane and pith have separate boundaries.
V rindColor(V uv, V n, thread Scene &s) {
    P q = uv.xy;
    float bump = ns(q * P(102., 24.));
    float pith = ns(q * P(76, 39)) * ns(q * P(19, 62));
    float l = dot(n, normalize(V(-.4, .68, .62)));
    float wax =
        pow(saturate(dot(normalize(n + V(.16 * (bump - .5), .11 * (pith - .3), 0.)), normalize(V(.08, .81, .59)))), 18.);
    V c = mix(V(1.32, .208, .003), V(.814, .062, .001), .73 - .5 * bump + .21 * sin(q.x * 6.));
    c *= .46 + .61 * saturate(l) + .26 * bump;
    c += V(.85, .53, .14) * wax * (.28 + .76 * bump);
    c += V(.97, .47, .11) * S(bump, .742, .949) * S(l, .06, .98);
    if ((s.zest & 3) == 1) c = mix(c, c * V(1.05, 3.48, 2.12) + V(.074, .134, .002), .93);
    if ((s.zest & 3) == 2) c = c * V(.141, 1.48, .364) + V(.012, .071, .006);
    if ((s.zest & 3) == 3) c = c * V(1.14, .64, 2.28) + V(.032, .026, .064);
    V pale = V(.98, .661, .273) * (.57 + .53 * pith) * (.71 + .35 * saturate(l));
    return mix(pale, c, S(uv.z + .33 * (pith - .42), -.027, .29));
}

V fruit(V uv, V n, thread Scene &s) {

    P p = uv.xy;
    float x = p.x, y = p.y, r = length(p);
    float vein = ns(p * P(21, 53));
    float grain = ns(p * P(118, 116));
    float boundary = r + .029 * (ns(p * 16.) - .5) + .014 * (grain - .52);
    float core = .134 + .018 * sin(x * 6.) + .014 * cos(19. * x) + .016 * vein;
    // Juice sacs grow from the rind towards the long axis, with a slight fan
    // near the ends. Adjacent columns have different heights, widths and glints.
    float across = x / (1. + .36 * y) + .026 * sin(y * 4.4 + x * 3.6) + .007 * (vein - .5);
    float radial = y + .31 * x * x + .032 * ns(p * 7.);
    P st = P(across * 43., radial * 5.6);
    float track = floor(st.x);
    st.y += hash(P(track, 9.)) + .87 * ns(P(track, radial * 5.));
    P cell = fract(st) - .5;
    float id = hash(floor(st));
    float line = length(cell * P(1.95, 1.97));
    float plump = 1. - S(line, .38, 1.08);
    float tissue = .3 * ns(p * P(37., 6.)) + .22 * id + .22 * plump + .15 * grain + .24 * ns(p * 9.);
    float l = saturate(dot(n, normalize(V(-.52, .56, .72))));
    float high = S(y, .12, .73);
    float pulp = (.21 + .79 * high) * (.31 + .87 * tissue);
    V c = mix(V(.092, .181, .019), V(.885, 1.17, .233), pulp);
    c *= .64 + .45 * l + .19 * (vein - .5);
    c *= .77 + .51 * ns(p * P(14., 4.));
    float strand = 1. - S(abs(cell.x + .26), .02, .095);
    c += V(.34, .32, .154) * strand * plump;
    c += V(.87, .84, .56) * exp(-sq((cell.x + .19) * 7.) - sq((cell.y - .21) * 6.)) * S(id, .43, .85);
    float inner = 1. - S(y, core - .018, core + .014);
    float pith = max(inner, S(boundary, .812, .849));
    V white = V(1.18, 1.03, .574) * (.8 + .29 * vein + .12 * grain);
    c = mix(c, white, pith);
    float skin = S(boundary, .89, .903);
    float angle = atan2(uv.z, y);
    P g = P(1.72 * x, angle) * 46.;
    float bump = ns(g);
    float pore = (1. - S(length(fract(g) - .5), .071, .263)) * S(hash(floor(g)), .46, .82);
    float light = saturate(.39 + .58 * n.y - .34 * x + .17 * sin(x * 5.) + .22 * (bump - .5));
    V emerald = mix(V(.003, .042, .0008), V(.159, .382, .005), pow(light, 1.86));
    emerald *= .61 + .45 * bump + .22 * ns(g * .22) - .43 * pore;
    emerald += V(.68, .79, .149) * exp(-sq((boundary - .926) * 36.)) * .46;
    emerald += V(1.18, 1.14, .593) * S(bump, .62, .96) * pow(saturate(dot(n, normalize(V(-.43, .84, .39)))), 10.) * .62;
    emerald += V(.176, .259, .022) * (1. - S(r, .93, .98));
    if (s.zest & 4) {
        emerald = V(.97, .546, .012) * (.56 + .75 * bump - .31 * pore);
        c = mix(c, V(1.21, .855, .152), .42);
    }
    c = mix(c, emerald, skin);
    return c;
}
V bubble(P p, float scale, float rate, float t, float chance, float radius) {
    P st = p * scale;
    float off = hash(P(floor(st.x), 2.6));
    st.y -= t * rate * (.4 + off * .8) + off * 13.;
    P g = floor(st);
    float r = hash(g + 79.73);
    if (r < chance) return V(0);
    P j = fract(st) - .5 + (P(hash(g - 4.2), hash(g + 6.8)) - .5) * .48;
    j.x += .044 * sin(t * 4 + st.y * .42 + off * 6.);
    float size = (.38 + .62 * hash(g + 19.2)) * radius;
    P z = j / size;
    float l = length(z);
    return V(exp(-sq((l - .87) * 5.2)) * .5 + exp(-sq(length(z - P(-.33, .52)) * 3.3)) * 1.4, 1. - S(l, .50, 1.),
             exp(-sq(length(z - P(.22, -.62)) * 3.)));
}
// Irregular streams of tiny beads form on flaws near the cube, then
// ascend at different speeds. Evaluate only the nearest bead per stream.
__attribute__((noinline)) V champagneThreads(P coord, thread Scene &s) {
    float y = coord.y - sugarSeat(s).y - sugarHeight(s);
    if (y < -.024 || abs(coord.x) > .348) return V(0.);
    V result = V(0.);
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float pitch = .092 + .016 * k;
        float drift = (.277 + .056 * k) * s.clock;
        float slot = floor((y - drift) / pitch);
        float seed = hash(P(slot, k + .886));
        float ring = (slot + .236 + .571 * seed) * pitch + drift;
        float x = (k - 1.) * (.074 + .046 * ring) + .019 * sin(ring * 5.7 + k * 2.37 - s.clock)
                  + .047 * (hash(P(k + .18, slot)) - .5);
        float r = (.009 + .014 * seed) * (.84 + .25 * S(ring, .13, 1.49));
        P uv = P(coord.x - x, y - ring) / r;
        float edge = length(uv);
        if (edge > 1.35 || seed < .154) continue;
        float glint = exp(-sq(length(uv - P(-.287, .418)) * 2.61));
        float sheen = exp(-sq((edge - .935) * 4.4));
        result += S(ring, -.026, .073) * V(.33 * sheen + 2.33 * glint, 1.73 * (1. - S(edge, .55, 1.)),
                                               .38 * exp(-sq(length(uv - P(.257, -.616)) * 1.96)));
    }
    return result;
}
// Profile of a turned vessel. Radii are specified at the ends of each section.
void lathe(thread Hit &h, V p, V v, float y0, float r0, float y1, float r1, int mat, float sign = 1.f) {
    float k = (r1 - r0) / (y1 - y0);
    cyl(h, p, v, r0 - y0 * k, y0, y1, mat, sign, k);
}
void bead(thread Hit &h, V p, V v, float y, float r, float thick) {
    lathe(h, p, v, y - thick, r, y - .38 * thick, r + .91 * thick, TRIM);
    cyl(h, p, v, r + thick, y - .38 * thick, y + .39 * thick, TRIM, 1.);
    lathe(h, p, v, y + .39 * thick, r + .91 * thick, y + thick, r, TRIM);
}
// At straining distance the camera can only see the first few centimetres
// of the body. Intersect the taper and clip its chord to the falling level.
V drainingGlass(V p, V v, V n, float angle, float phase, thread Scene &s) {
    float u = atan2(p.x, p.z + .00001);
    float ca = dot(n, -v);
    float edge = pow(1. - saturate(ca), 3.);
    float film = ns(P(u * 11., p.y * 14.));
    V reflected = sky(ry(rz(reflect(v, n), angle), -pourYaw(s.clock - s.start, s)), p, s);
    V bg = V(1.34, 1.21, .96);
    float gleam = exp(-sq((u + .67) * 19.)) + .61 * exp(-sq((u - .44) * 37.)) + .26 * band(u, -1.22, -.97, .036);
    V r = refract(v, n, 1. / 1.347);

    float path = max(0.f, -2. * dot(p.xz, r.xz) / max(.03f, dot(r.xz, r.xz)));
    float y = rz(p, angle).y;
    float slope = rz(r, angle).y;
    float surface =
        .89 - .67 * S(phase, .0, .935) - .37 * S(phase, .856, 1.) + .019 * sin(11. * p.y + s.clock * 4.) + .011 * film;
    float depth = surface - y;
    float f = saturate(depth / (abs(path * slope) + .001));
    float inside = slope > 0 ? f : 1. - saturate(-depth / (abs(path * slope) + .001));
    float froth = 1. - S(abs(depth), .023, .061 + film * .064);
    V tr = exp(-s.absorb * path * inside);
    // The cubes remain behind the strainer as the drink drains.
    Hit block = {path, V(0), 0, V(0)};
    if (s.action != 15 && !(s.cap == 2 && s.tall))
        for (int i = 0; i < 4; i++) {
            float angle0 = .71 + i * 1.57;
            V center = V(.304 * cos(angle0) - .08, -.27 - .19 * (i % 2) - .075 * (1. - phase), .328 * sin(angle0));
            cube(block, p, r, center, -angle0 + .24 * phase, .12 + .21 * i, .19, i);
        }
    if (block.m == ICE) {
        V uv = block.uv;
        P q = P(uv.x + uv.z * .57, uv.y + uv.z * .42);
        float frost = ns(q * P(12, 21));
        float border = abs(uv.x) + abs(uv.y) + abs(uv.z) - max(abs(uv.x), max(abs(uv.y), abs(uv.z))) -
                       min(abs(uv.x), min(abs(uv.y), abs(uv.z)));
        float edge = S(border, .77, 1.);
        float low = saturate(.57 + .35 * block.n.x - .4 * block.n.y);
        V lit = sky(ry(rz(reflect(r, block.n), angle), -pourYaw(s.clock - s.start, s)), p, s);
        bg = mix(bg, V(.13, .12, .117) * low + .12 * lit + V(.046, .079, .13) * frost, .41 + .31 * low);
        bg += V(.67, .708, .799) * (edge * (.22 + .36 * frost) + .119 * S(frost, .56, .87));
        tr = sqrt(tr) * (.88 + .12 * edge);
    }
    V roast = s.glow * (.59 + .62 * film + .37 * p.x);
    V c = mix(roast, bg, tr);
    c = mix(c, s.flow * (.54 + .96 * film), froth);
    c += V(.49, .21, .075) * exp(-sq((depth - .058) * 64.));
    c += V(.046, .021, .007) * S(film, .68, .9);
    V drops = bubble(P(u * .74, p.y), 19., .42, s.clock, .58, .287);
    c *= 1. - .51 * edge - .26 * drops.y;
    c += reflected * (.09 + .5 * edge) + V(.67, .81, .96) * (.44 * gleam + .31 * drops.x);
    return c;
}
// Bottle to jigger to glass. The jet follows the lower lip at each tilt.

#pragma mark - Glass and bottle construction

float measureSize(thread Scene &s) {
    return s.tin ? .324 : .29;
}
float dose(thread Scene &s) {
    return clamp(s.amount / 60., .022, 1.);
}
void bottle(thread Hit &h, V o, V d, V lip, float angle, float scale, thread Scene &s) {
    int id = s.label;
    bool longneck = id == 2 || id == 3 || id == 4 || id == 8 || id == 10 || id == 12 || id == 19;
    bool squat = id == 5 || id == 7;
    float neck = squat ? .376 : longneck ? .635 : .543;
    float radius = squat ? .443 : longneck ? .338 : .394;
    float base = squat ? 1.88 : id == 3 ? 1.956 : longneck ? 2.37 : 2.25;
    float sh = neck + (longneck ? .36 : .248);
    V p = rz(o - lip, -angle) / scale - V(.101, 0, 0), v = rz(d, -angle) / scale;
    if (abs(p.x * v.z - p.z * v.x) > (radius + .012) / scale) return;
    Hit e = {h.d, V(0), 0, V(0)};
    cyl(e, p, v, .103, -neck, 0., BOTTLE, 1.);
    disc(e, p, v, 0., .078, .105, 1, BOTTLE);
    disc(e, p, v, -.038, 0, .08, 1, TIN);
    lathe(e, p, v, -.115, .104, -.086, .128, BOTTLE);
    cyl(e, p, v, .128, -.087, -.018, BOTTLE, 1.);
    lathe(e, p, v, -.018, .128, 0., .104, BOTTLE);
    float drop = sh - neck;
    lathe(e, p, v, -neck - .12 * drop, .131, -neck, .103, BOTTLE);
    lathe(e, p, v, -neck - .35 * drop, radius * .69, -neck - .12 * drop, .131, BOTTLE);
    lathe(e, p, v, -neck - .59 * drop, radius * .893, -neck - .35 * drop, radius * .69, BOTTLE);
    lathe(e, p, v, -neck - .81 * drop, radius * .975, -neck - .59 * drop, radius * .893, BOTTLE);
    lathe(e, p, v, -sh, radius, -neck - .81 * drop, radius * .975, BOTTLE);
    cyl(e, p, v, radius, -base + .055, -sh, BOTTLE, 1.);
    lathe(e, p, v, -base + .017, radius - .015, -base + .055, radius, BOTTLE);
    lathe(e, p, v, -base, radius - .047, -base + .017, radius - .015, BOTTLE);
    disc(e, p, v, -base, 0, radius - .047, -1, BOTTLE);
    if (!e.m) return;
    if (e.m == TIN) {
        hit(h, e.d, rz(e.n, angle), TIN, e.uv);
        return;
    }
    V q = e.uv, n = e.n;
    float y = -q.y, u = atan2(q.x, q.z + .00001);
    float co = saturate(-dot(v * scale, n));
    float edge = pow(1. - co, 3.);
    float ratio = (y - sh) / (base - sh);
    float a = atan2(n.x, n.z + .001);
    float paint = ns(P(u * 15., y * 4.)) - .5;
    float fibre = ns(P(u * 105., y * 97.)) - .5;

    V sun = sky(rz(reflect(v * scale, n), angle), q, s);
    V bg = V(1.21, 1.056, .88);
    V dye = id == 0   ? V(.013, .103, .088)
            : id == 1 ? V(.315, .008, .003)
            : id == 2 ? V(.069, .031, .012)
            : id == 3 ? V(.097, .207, .227)
            : id == 4 ? V(.091, .126, .178)
            : id == 5 ? V(.052, .014, .006)
            : id == 6 ? V(.29, .133, .023)
                      : V(.085, .021, .007);
    V beer = id == 1              ? V(.49, 6.7, 11.3)
             : id == 0            ? V(5.3, 1.63, 2.55)
             : id == 3 || id == 4 ? V(.53, .21, .11)
             : id == 6            ? V(.64, 2.03, 6.19)
                                  : V(2.01, 6.9, 9.3);
    if (id >= 8) {
        dye = s.flow * .215 + V(.017, .027, .021);
        beer = V(.21) + 2.84 * (1. - s.flow);
        if (id == 19 || id == 12) {
            dye = V(.018, .14, .061);
            beer = V(4., 1.4, 4.);
        }
    }
    // Refract a short chord through the bottle. The free surface remains level
    // as the neck rotates down. Extra thickness at the heel and rolled collar.
    V ray = refract(v * scale, n, 1. / 1.46);
    float path = max(0.f, -2. * dot(q.xz, ray.xz) / max(.08f, dot(ray.xz, ray.xz)));
    float level = .31 - .14 * S(s.prep, .51, 1.59) + .023 * sin(9. * s.prep + q.z * 4.);
    float depth = level - rz(q + V(0, base * .56, 0), angle).y;
    float below = saturate(.5 + (depth - .5 * path * rz(ray, angle).y) / (.01 + path * abs(rz(ray, angle).y)));
    float heel = S(y, base - .155, base - .061);
    float rim = exp(-sq((y - base + .07) * 147.)) + .35 * exp(-sq((y - base + .139) * 111.));
    float glint =
        exp(-sq((a + .88 + .026 * paint) * 46.)) + .52 * band(a, .68, .79, .023) + .37 * exp(-sq((a - 1.17) * 71.));
    V trans = exp(-beer * path * (.29 + 1.72 * below) - V(.5, .39, .27) * heel);
    V c = mix(dye * (.32 + .51 * below + .38 * paint), bg, trans);
    c += dye * (.28 + .62 * band(u, .41, .82, .044) + .77 * rim + .47 * exp(-sq(depth * 49.)));
    c += sun * (.048 + .46 * edge) + V(.43, .65, .78) * (.24 * edge + .31 * rim + .083 * heel + .027);
    c += V(.78, .89, 1.) * (glint * .64 + .191 * band(a, -1.39, -1.17, .025) + .21 * exp(-sq((y - .074) * 116.)));
    c += V(.54, .66, .71) * exp(-sq(depth * 125.)) * .27;
    c *= 1. - .54 * band(y, base - .038, base - .015, .009);
    c *= 1. - .73 * band(a, .99, 1.23, .034) - .61 * band(a, -.99, -.89, .026);
    c *= 1. - .51 * band(y, base - .136, base - .078, .009);
    {
        c *= 1. - .91 * S(abs(u), 1.12, 1.51) - .34 * band(u, -.65, -.534, .04);
        c *= 1. - .52 * exp(-sq((y - .08) * 147.)) - .29 * exp(-sq((y - neck) * 80.));
    }
    float cool = band(y, .072, base - .09, .05) * S(u, .11, 1.11);
    c += V(.45, .73, .85) * cool * .091 * S(ns(P(u * 28., y * 51.)), .74, .88);
    if (y > .137 && y < neck * .83) {
        float t = (y - .137) / (neck * .83 - .137);
        float pin = band(t, .085, .109, .006) + band(t, .871, .903, .012);
        c = mix(dye * .32 + V(.009, .014, .019), V(.65, .6, .475), pin);
        c *= .54 + .62 * co + .106 * fibre;
        c += .066 * glint;
        c += dye * band(t, .31, .70, .02) * (.5 + .34 * cos(u * 41.));
    }
    // Type is etched into the paper in cylindrical coordinates.
    P z = P((u + .19 + .026 * sin(2. * s.prep)) / 2.27, (ratio - .466) / .697);
    if (max(abs(z.x), abs(z.y)) < .5) {
        int side = s.labelSide;
        int2 tex = clamp(int2((z + .5) * float(side)), int2(0), int2(side - 1));
        float ink = float(s.plates[(id * side + tex.y) * side + tex.x]) / 255.;
        float emboss = band(abs(z.x), .459, .465, .002) + band(abs(z.y), .453, .46, .002);
        float hue = .45 + .44 * co + .084 * fibre + .06 * paint;
        V paper = V(.964, .876, .689);
        V color = id == 1 ? V(.318, .014, .004) : id == 4 ? V(.014, .049, .137) : dye * .41;
        bool reverse = id == 1 || id == 5 || id == 3;
        float br = band(abs(z.y), .476, .49, .003);
        float cut = id == 2 || id == 7 ? 1. - S(length(z * P(1., .88)), .459, .465) : 1.;
        V label = mix(reverse ? color : paper, reverse ? paper : color, saturate(ink + .75 * emboss + .9 * br));
        c = mix(c, label * hue * (1. - .76 * pow(1. - co, 1.4)) + .018 * glint, cut);
    }
    hit(h, e.d, rz(n, angle), BOTTLE, c);
}
float bottleScale(thread Scene &s) {
    return s.label == 12 ? 1.86 : s.label == 6 || s.label == 9 ? 1.862 : s.label == 19 ? 2.32 : 2.042;
}
bool speedTip(thread Scene &s) {
    return s.label == 8 || s.label == 20 || s.label == 0 || s.label == 1 || s.label == 4 || s.label == 5 || s.label == 15;
}
float stationX(thread Scene &s) {
    return s.form == Wine || s.form == Rocks ? -1.422 : s.tin ? -1.29 : -1.185;
}
V restLip(thread Scene &s) {
    float arrive = s.reuseBell ? 1. : S(s.prep, .005, .595);
    return V(stationX(s) - measureSize(s) - 1.43 * (1. - arrive), headY(s) + .232 + .048 * (1. - arrive), s.jetZ);
}
// Bottle hand. Position the mouth before rotating the heel up. The cut
// rotates the heel down at a nearly stationary tip, then the arm departs.
float meterTime(thread Scene &s) {
    return s.label == 6 ? .973 : .701 + .0072 * s.amount;
}
float jiggerFill(thread Scene &s) {
    return S(s.prep, .895, .856 + meterTime(s)) * dose(s);
}
float bottlePitch(float t, thread Scene &s) {
    float duration = meterTime(s), end = t - duration;
    bool metal = speedTip(s);
    float aim = metal ? 2.157 : 1.827, peak = metal ? 2.331 : s.label == 6 ? 2.128 : 1.998;
    float angle = mix(.85, aim, S(t, -.583, .057)) + (peak - aim) * S(t, .019, .56 * duration);
    angle -= .089 * S(end, -.278, -.078);
    angle -= ((peak - .089) - 1.536) * S(end, -.079, .146);
    return angle + .029 * S(end, .146, .251) - .692 * S(end, .258, .673);
}
V tipAt(float t, thread Scene &s) {
    float span = meterTime(s), end = t - span;
    float approach = 1. - S(t, -.696, -.048);
    float leave = S(end, .105, .728);
    float lift = S(t, .035, .48 * span);
    float close = S(end, -.339, -.061);
    float check = S(end, -.034, .091);
    float aim = stationX(s) + (speedTip(s) ? .123 : .086);
    float x = aim + .021 * lift - .024 * close + .046 * check + 3.82 * approach + 4.03 * leave;
    float gap = .344 + .194 * lift - .122 * close + .177 * check + .55 * approach + .766 * leave;
    return V(x, headY(s) + .232 + gap, s.jetZ);
}
// Brushed steel tapered spout, gasket, open bore and rolled edge.
// Local +Y is the bottle's axis. The tip is also the liquid source.
void pourer(thread Hit &h, V o, V d, V tip, float turn) {
    V p = rz(o - tip, -turn), v = rz(d, -turn);
    Hit e = {h.d, V(0), 0, V(0)};
    cyl(e, p, v, .177, -.427, -.377, TIN, 1.);
    lathe(e, p, v, -.381, .178, -.342, .109, TRIM);
    lathe(e, p, v, -.344, .106, -.312, .079, JIGGER);
    lathe(e, p, v, -.313, .079, -.037, .045, JIGGER);
    cyl(e, p, v, .048, -.037, .0, TRIM, 1.);
    disc(e, p, v, 0., .033, .048, 1, TRIM);
    disc(e, p, v, -.009, 0., .034, 1, TIN);
    if (e.m) hit(h, e.d, rz(e.n, turn), e.m, e.uv);
}
// Solve the emission time of each point in the jet. Once released,
// neither the stream nor its trailing bead follows a withdrawing bottle.
void feed(thread Hit &h, V o, V d, float now, float floorY, thread Scene &s) {
    float span = meterTime(s);
    if (abs(d.z) < .06 || now < 0. || now > span + .34) return;
    float t = (s.jetZ - o.z) / d.z;
    if (t < 0. || t > h.d + .084) return;
    V q = o + t * d;
    if (q.y < floorY - .019 || q.y > headY(s) + .935 || abs(q.x - stationX(s)) > .38) return;
    bool tip = speedTip(s);
    float speed = tip ? 1.14 : s.label == 6 ? .62 : .86;
    float vx = tip ? .92 : s.label == 6 ? .32 : .47;
    float lo = max(0.f, now - span), hi = min(now, .37f);
    if (hi <= lo) return;
    for (int i = 0; i < 9; i++) {
        float a = .5 * (lo + hi);
        float y = tipAt(now - a, s).y - speed * a - 16.2 * a * a;
        if (y > q.y)
            lo = a;
        else
            hi = a;
    }
    float age = .5 * (lo + hi), born = now - age;
    V lip = tipAt(born, s);
    float x = lip.x - vx * age + .004 * sin(22. * born) * S(age, 0., .15);
    float y = lip.y - speed * age - 16.2 * age * age;
    float ramp = S(born, -.01, .077) * (1. - S(born, span - (tip ? .07 : .132), span + .004));
    float width = tip ? .041 : s.label == 6 ? .043 : .038;
    float w = width * sqrt(ramp * speed / (speed + 19. * age));
    w *= 1. + .027 * sin(born * 31.) + .109 * exp(-sq(age * 43.));
    float last = span - born;
    w = max(w, width * .49 * exp(-sq((last - .009) / .015)));
    float a = (q.x - x) / max(.0001f, w);
    float b = (q.y - y) / max(.0001f, 1.33 * w);
    float z = 1. - a * a - b * b;
    if (z > 0. && w > .0005) {
        z = sqrt(z);
        hit(h, t + w * z / d.z, normalize(V(a, b - .55 * a * vx / (speed + 32.4 * age), z)), JET, V(a, 21. * born, age));
    }
    if (now < span && age < .091) {
        V tipPos = tipAt(now, s);
        float r = width * sqrt(S(now, .0, .079) * (1. - S(now, span - .076, span)));
        if (r > .001) {
            Hit e = {h.d, V(0), 0, V(0)};
            ell(e, o, d, tipPos, V(r, 1.39 * r, r), floorY, tipPos.y + .042, JET);
            if (e.m) hit(h, e.d, e.n, JET, V(e.uv.x, 21. * now, 0));
        }
    }
}
void fillBell(thread Hit &h, V o, V d, thread Scene &s) {
    float t = s.prep - .697;
    if (t > meterTime(s) + .74) return;
    V tip = tipAt(t, s);
    float scale = bottleScale(s), turn = bottlePitch(t, s);
    bool metal = speedTip(s);
    V lip = tip;
    if (metal) {
        lip -= rz(V(.101 * scale, .406, 0), turn);
        pourer(h, o, d, tip, turn);
    }
    bottle(h, o, d, lip, turn, scale, s);
    float surface = restLip(s).y + measureSize(s) / .349 * (-.73 + .68 * pow(jiggerFill(s), .57));
    feed(h, o, d, t, surface, s);
}

// A prepared, cooled shot is already measured. Its porcelain cup pivots
// about the same pouring lip that supplies the ballistic stream.
void demitasse(thread Hit &h, V o, V d, V lip, float turn, float f, thread Scene &s) {
    V p = rz(o - lip, -turn) - V(.386, 0, 0), v = rz(d, -turn);
    if (abs(p.x * v.z - p.z * v.x) > .89) return;
    Hit e = {h.d, V(0), 0, V(0)};
    lathe(e, p, v, -.092, .374, 0., .386, PORCELAIN);
    lathe(e, p, v, -.339, .329, -.092, .374, PORCELAIN);
    lathe(e, p, v, -.427, .286, -.339, .329, PORCELAIN);
    lathe(e, p, v, -.498, .207, -.427, .286, PORCELAIN);
    cyl(e, p, v, .21, -.539, -.498, PORCELAIN, 1.);
    disc(e, p, v, -.539, 0., .21, -1, PORCELAIN);
    lathe(e, p, v, -.431, .204, 0., .349, PORCELAIN, -1.);
    disc(e, p, v, -.431, 0., .204, 1, PORCELAIN);
    disc(e, p, v, 0., .348, .386, 1, PORCELAIN);
    // A small loop handle in the plane of the silhouette.
    for (int j = 0; j < 21; j++) {
        float u = mix(-2.55, 2.429, j / 20.);
        V c = V(.427 + .159 * cos(u), -.216 + .137 * sin(u), 0);
        ell(e, p, v, c, V(.039, .042, .043), -.5, .02, PORCELAIN);
    }
    float dy = min(0.f, (.386 * sin(turn) - .131 * cos(turn)));
    if (s.form == EspressoCup) dy = mix(-.431, -.071, s.action == 21 ? S(s.u, .177, .828) : s.action == 22 ? 1. : 0.);
    float t = (lip.y + dy - o.y) / d.y;
    V q = p + v * t;
    if (f < s.dur * .936 && q.y < 0. && q.y > -.431 && length(q.xz) < .35 + .34 * q.y)
        hit(e, t, rz(V(0, 1, 0), -turn), POOL, V(q.x, q.z, f));
    if (e.m) hit(h, e.d, rz(e.n, turn), e.m, e.uv);
}

void pouringVessel(thread Hit &h, V o, V d, thread Scene &s) {
    float f = s.clock - s.start;
    bool measure = !s.transfer && !directPour(s);
    if (measure) fillBell(h, o, d, s);
    if (measure) f = max(f, s.tin ? -.48f : -.36f);
    if (f < -.59 || (!s.keepBell && f > s.dur + (measure ? .75 : .69))) return;
    float incoming = s.tin ? .48 : .59;
    float retreat = s.tin ? .436 : s.transfer ? .62 : .562;
    float entry = S(f, -incoming, -.055);
    float exit = S(f, s.dur + .072, s.dur + retreat);
    float up = 1. - entry + exit;
    float phase = saturate(f / s.dur);
    float angle = pouringAngle(f, s);
    float rr = s.transfer ? lipR : measureSize(s);
    V pivot = V(pourOrigin(f, s) + 2.36 * up, heightAt(f, s) + 2.08 * up, s.jetZ);
    if (directPour(s)) {
        if (s.handPour >= 0.) {
            float out = 1. - S(s.handPour, .0, s.release ? .772 : .576);
            pivot = V(pourOrigin(f, s) + 2.78 * out, heightAt(f, s) + (s.release ? 1.24 : .947) * out, s.jetZ);
            angle -= .886 * out;
        }
        if (s.label == 7)
            demitasse(h, o, d, pivot, angle + .16, f, s);
        else
            bottle(h, o, d, pivot, angle + .28, bottleScale(s), s);
        return;
    }
    float load = jiggerFill(s);
    if (measure && f < .001) {
        float move = S(s.prep, 1.993, 2.76);
        V waiting = restLip(s);
        angle *= S(s.prep, 2.21, 2.39);
        pivot = mix(waiting, V(pourOrigin(f, s), heightAt(f, s), s.jetZ), move);
        // Lift the lower bell clear of the rim before crossing it.
        pivot.x = mix(waiting.x, pourOrigin(f, s), S(s.prep, 2.128, 2.76));
        pivot.y += .596 * sin(pi * pow(move, .76));
    }
    // Swing the mouth toward the viewer about the low edge, never about the centre.
    float yaw = pourYaw(f, s);
    if (measure && f >= s.dur) {
        // Lift on the pitching axis before any sideways motion.
        float t = f - s.dur;
        float lift = S(t, .003, .498);
        float back = S(t, .151, .642);
        float seat = S(t, (s.tin || s.form == Rocks) ? .536 : .477, .762);
        float peak = s.H + (s.tin ? 1.531 : 1.441);
        pivot = V(pourOrigin(f, s), mix(heightAt(f, s), peak, lift), s.jetZ);
        if (s.keepBell) {
            pivot.x = mix(pivot.x, restLip(s).x, back);
            pivot.y = mix(pivot.y, restLip(s).y, seat);
        } else {
            // Return across the rim, along the same side as the approach.
            pivot.x -= 3.51 * S(t, .097, .738);
            pivot.y -= .498 * S(t, .484, .738);
        }
    }
    V p = rz(ry(o - pivot, yaw), -angle), v = rz(ry(d, yaw), -angle);
    p.x -= rr;
    // Cull outside the enclosing profile before testing rolled rims and the hollow bells.
    float k = s.fromGlass ? 1.67 : s.transfer ? .91 : .402;
    V lim = V(k, s.transfer ? 3.47 : 1.704, k);
    V a = (-lim - p) / v, b = (lim - p) / v, l = min(a, b), u = max(a, b);
    if (max(l.x, max(l.y, l.z)) > min(h.d, min(u.x, min(u.y, u.z)))) return;
    Hit e = {h.d, V(0), 0, V(0)};
    if (s.transfer && s.fromGlass) {
        p.x += rr - .79;
        cyl(e, p, v, .79, -2.33, 0., DECANT, 1.);
        disc(e, p, v, 0., .754, .79, 1, TRIM);
        if (s.action == 3) {
            disc(e, p, v, -.018, 0., .749, 1, SIEVE);
            for (int j = 0; j < 3; j++) {
                float y = .184 * (j - 1);
                cyl(e, p - V(0, 0, y), v, .041, -.09, .004, BORE, 1.);
            }
            for (int j = 0; j < 30; j++) {
                float a = j * .20944;
                ell(e, p, v, V(.713 * cos(a), -.016, .713 * sin(a)), V(.068), -.1, .1, TRIM);
            }
        }
        if (e.m == DECANT) e.uv = drainingGlass(e.uv, v, e.n, angle, phase, s);
    } else if (s.transfer) {
        p.y += lipY;
        cobbler(e, p, v, 0., false);
        barrel(e, p + V(0, seat, 0), v, DECANT);
        if (e.m == DECANT) e.uv = drainingGlass(e.uv - V(0, seat, 0), v, e.n, angle, phase, s);
    } else {
        float sc = rr / .349;
        p /= sc;
        v /= sc;
        // Two straight, spun steel cones. Hollow rims, flat waist and a hairline join.
        lathe(e, p, v, -.8, .097, 0., .349, JIGGER);
        lathe(e, p, v, -.76, .091, 0., .336, JIGGER, -1.);
        disc(e, p, v, 0., .335, .35, 1, TRIM);
        disc(e, p, v, -.759, 0, .098, 1, JIGGER);
        bead(e, p, v, -.007, .347, .007);
        cyl(e, p, v, .113, -.859, -.792, JIGGER, 1.);
        bead(e, p, v, -.81, .113, .006);
        bead(e, p, v, -.847, .113, .006);
        lathe(e, p, v, -1.428, .292, -.853, .098, JIGGER);
        lathe(e, p, v, -1.428, .277, -.86, .088, JIGGER, -1.);
        bead(e, p, v, -1.425, .29, .007);
        disc(e, p, v, -1.428, .277, .294, -1, TRIM);
        disc(e, p, v, -.86, 0, .094, -1, JIGGER);
        float fullY = -.73 + .68 * pow(load, .57);
        float dy =
            min(.012f, sc * (rr / sc * sin(angle) + fullY * cos(angle))) + .013 * charge(f, s) - .064 * S(phase, .72, 1.);
        float t = (pivot.y + dy - o.y) / d.y;
        V z = p + v * t;
        if (load > 0. && z.y > -.756 && z.y < 0. && length(z.xz) < .33 + .301 * z.y && exit < .01 && phase < .975)
            hit(e, t, rz(V(0, 1, 0), -angle), POOL, V(z.x, z.z, s.prep));
    }
    if (e.m) hit(h, e.d, ry(rz(e.n, angle), -yaw), e.m, e.uv);
}

void accent(thread Hit &h, V o, V d, thread Scene &s) {
    if (s.impact > .01 && s.L > s.B + .03 && s.tin == false) {
        float u = (s.jetZ - o.z) / d.z;
        V v = o + u * d;
        if (abs(v.x - s.jetX) < .38 && v.y > s.L && v.y < s.L + .42) {
            for (int j = 0; j < 10; j++) {
                float f = fract(s.clock * 3.5 + .319 * j);
                P axis = P(cos(j * 2.4), sin(j * 2.4));
                P c = P(s.jetX, s.jetZ) + axis * (.041 + .22 * f);
                float ht = s.L + .032 + s.impact * f * (1. - f) * (.41 + .52 * hash(P(j, 2)));
                float ra = (1. - f) * .018 * s.impact;
                if (ra > .002 && length(c) < s.R - .046)
                    ell(h, o, d, V(c.x, ht, c.y), V(ra, ra * 1.22, ra), s.L, s.L + .4, JET);
            }
        }
    }
    if (s.action == 9 && (s.decor & 3) && (!s.interactive || (s.activeDecoration & 3))) {
        bool lime = ((s.interactive ? s.activeDecoration : s.decor) & 2) != 0;
        float now = lime ? (s.squeeze ? 7.63 + s.fruit * 3.64 : 11.27) : twistTime(s);
        if (lime && now > 8.66 && now < 10.34) {
            // Each burst has a short emission window. The tail follows the
            // moving cut edge. The head travels independently once released.
            float u = (-.045 - o.z) / d.z;
            V sample = o + u * d;
            if (sample.y < 3.77 && sample.y > 2.52 && abs(sample.x) < .61) {
                for (int j = 0; j < 3; j++) {
                    float start = j == 0 ? 8.774 : j == 1 ? 8.922 : 9.16;
                    float duration = j == 0 ? .163 : j == 1 ? .133 : .086;
                    float speed = j == 0 ? 2.18 : j == 1 ? 1.51 : 1.34;
                    float vx = j == 0 ? -.35 : j == 1 ? .414 : -.08;
                    float x0 = j == 0 ? -.073 : j == 1 ? .058 : -.033;
                    float age = now - start;
                    if (age <= 0. || age > duration + .293) continue;
                    float origin = j == 0 ? 3.623 : j == 1 ? 3.62 : 3.631;
                    float travel = (sqrt(speed * speed + 53. * max(origin - sample.y, 0.f)) - speed) / 26.5;
                    float b = (age - travel) / duration;
                    if (b < 0. || b > 1.) continue;
                    float x = x0 + vx * travel + .013 * sin(6. * b + 2. * j) + .007 * sin(13. * b) * S(travel, .02, .18);
                    float r = (.012 - .0014 * j) * sqrt(S(b, .0, .09) * (1. - S(b, .52, 1.))) *
                              (.36 + .86 * speed / (speed + 26.5 * travel));
                    r *= 1. + .23 * sin(17. * b + 2. * j) + .24 * sin(31. * b);
                    float diff = sample.x - x;
                    if (abs(diff) < r && sample.y > s.L) {
                        float depth = sqrt(r * r - diff * diff);
                        hit(h, u - depth / abs(d.z), normalize(V(diff, .32 * diff + .15 * r * sin(28. * b), depth)), DROP);
                    }
                }
                for (int j = 0; j < 38; j++) {
                    float k = float(j);
                    bool late = j >= 35;
                    float seed = hash(P(k, 11));
                    float onset = late ? 9.39 + .185 * (k - 35.) : 8.774 + .45 * hash(P(k, 28));
                    float t = now - onset;
                    if (t < 0. || t > .37) continue;
                    float x = mix(-.158, .094, seed);
                    if (late) x = -.065 + .047 * (k - 36.);
                    float vx = late ? -.047 : (seed - .58) * 2.21;
                    float vy = late ? .04 : .41 + 2.43 * hash(P(k, 3));
                    float y =
                        3.568 - .099 * x + .011 * S(onset, 8.86, 9.16) - .047 * S(onset, 9.4, 9.7) - vy * t - 13.25 * t * t;
                    float r = late ? .016 - .003 * (k - 35.) : .0026 + .0073 * hash(P(k, 24));
                    float elong = late ? 1.18 + 1.38 * exp(-sq((t - .046) * 22.)) : 1.19 + .5 * seed;
                    V center = V(x + vx * t, y, -.04 + .31 * t * sin(12. * k));
                    float a = atan2(vx, vy + 26.5 * t);
                    Hit e = {h.d, V(0), 0, V(0)};
                    if (y > s.L) ell(e, rz(o - center, -a), rz(d, -a), V(0), V(r, r * elong, r), -.09, .09, DROP);
                    if (e.m) hit(h, e.d, rz(e.n, a), DROP);
                }
            }
        } else if (!lime && now > 11.65 && now < 12.65) {
            for (int j = 0; j < 42; j++) {
                float dt = now - 11.69 - .32 * hash(P(j, 27));
                if (dt <= 0. || dt > .57) continue;
                float f = hash(P(j, 1.4)) - .5;
                V c = V(.33 * f + f * 3.41 * dt, 2.78 - dt * (.51 + 2. * hash(P(j, 33))) - 3.69 * dt * dt,
                        .142 + .51 * dt * sin(j * 2.7));
                float r = .0023 + .006 * hash(P(j, 9));
                ell(h, o, d, c, V(r, 1.3 * r, r), 1.844, 2.81, DROP);
            }
        }
    }
    // A visible paint pan supplies the stroke down to the liquid.
    if (!s.fromPan && abs(s.dock) < .01 && (s.action == 1 || s.action == 2 || s.transfer)) pouringVessel(h, o, d, s);
}

// Ceramic cup, travelling brew head and the two converging crema threads.
// The same demitasse returns later at the mouth of the shaker.
void extract(thread Hit &h, V o, V d, thread Scene &s) {
    float t = s.u;
    float body = 1.70;
    demitasse(h, o / body, d / body, V(-.386, .539, 0), 0., 0., s);
    // A narrow porcelain saucer sits just outside the loop handle.
    disc(h, o, d, .029, .385, .891, 1., PORCELAIN);
    lathe(h, o, d, .019, .662, .058, .893, PORCELAIN);
    if (s.action != 21) return;
    float lift = 1. - S(t, .0, .153) + S(t, .843, 1.);
    float nozzle = 1.884 + 1.731 * lift;
    lathe(h, o, d, nozzle + .172, .307, nozzle + .338, .494, TIN);
    cyl(h, o, d, .502, nozzle + .322, nozzle + .54, TIN, 1.);
    lathe(h, o, d, nozzle + .49, .546, nozzle + .553, .616, TRIM);
    cyl(h, o, d, .61, nozzle + .544, nozzle + 1.5, TIN, 1.);
    disc(h, o, d, nozzle + .172, 0., .31, -1, TIN);
    float surface = mix(.184, .79, S(t, .177, .828));
    for (int j = 0; j < 2; j++) {
        float side = j == 0 ? 1. : -1.;
        V spout = V(side * .101, 0, 0);
        lathe(h, o - spout, d, nozzle, .049, nozzle + .182, .093, TRIM);
        disc(h, o - spout, d, nozzle, .029, .05, -1, TIN);
        float start = .125 + .023 * j;
        float length = S(t, start, start + .101);
        float top = mix(nozzle + .015, surface, S(t, .744 + .031 * j, .855 + .031 * j));
        float bottom = mix(nozzle, surface - .014, length);
        if (top > bottom + .01) {
            float flow = (.013 + .004 * sin(43. * t + side)) * (1. - .59 * S(t, .66, .81));
            Hit sip = {h.d, V(0), 0, V(0)};
            lathe(sip, o - spout, d, bottom, flow, top, flow * 1.35, BOTTLE);
            if (sip.m) {
                float shade = saturate(.84 + sin(33. * t + 9. * sip.uv.y) * .33 + .4 * sip.n.x);
                V coffee = mix(V(.046, .009, .002), V(.445, .127, .027), shade);
                hit(h, sip.d, sip.n, BOTTLE, coffee);
            }
        }
    }
}

// The cut edge actually touches a coarse salt bed. A half turn in the
// dish leaves a broken, uneven crust on the outer half of the rim.
void rimDish(thread Hit &h, V o, V d, thread Scene &s) {
    float t = s.u;
    float flip = S(t, .056, .344) - S(t, .66, .943);
    float turn = pi * flip;
    float lift = .183 * flip + .822 * sin(turn) + .146 * (S(t, 0., .147) - S(t, .184, .372)) +
                 .152 * (S(t, .611, .768) - S(t, .839, 1.));
    float roll = .347 * sin(2. * pi * S(t, .342, .66));
    V pivot = V(.092 * sin(turn), .5 * s.H + lift, 0);
    V p = ry(rz(o - pivot, -turn), roll) + V(0, .5 * s.H, 0);
    V v = ry(rz(d, -turn), roll);
    Hit e = {h.d, V(0), 0, V(0)};
    glass(e, p, v, s);
    if (e.m) hit(h, e.d, rz(ry(e.n, -roll), turn), e.m, e.uv);
    float slide = 1. - S(t, .051, .302) + S(t, .722, .954);
    float r = s.R + .207;
    V tray = V(-4.2 * slide, 0., 0);
    lathe(h, o - tray, d, .031, r - .109, .164, r, PORCELAIN);
    lathe(h, o - tray, d, .139, r - .048, .164, r, PORCELAIN, -1.);
    disc(h, o - tray, d, .151, 0., r - .044, 1., SALT);
    disc(h, o - tray, d, .168, r - .033, r, 1., PORCELAIN);
}

// A fine mesh filter for the second straining step. It sits above the
// glass and beneath the pouring lip and follows the jet only at entry.
void fineFilter(thread Hit &h, V o, V d, thread Scene &s) {
    float slide = 1. - S(s.u, .007, .136) + S(s.u, .903, .998);
    V center = V(.019 - 2.95 * slide, s.H + .309 + .56 * slide, .044);
    V p = o - center;
    float radius = min(s.R - .123, .485);

    lathe(h, p, d, -.24, .063, -.018, radius, MESH);
    disc(h, p, d, -.241, 0., .064, -1, MESH);
    cyl(h, p, d, radius, -.034, .012, TRIM, 1.);
    disc(h, p, d, .009, radius - .028, radius + .008, 1., TRIM);
    V a = V(-radius + .009, 0, 0);
    V q = rz(p - a, 1.52), w = rz(d, 1.52);
    Hit e = {h.d, V(0), 0, V(0)};
    cyl(e, q, w, .037, -1.33, .025, TIN, 1.);
    cyl(e, q, w, .058, -1.31, -.443, TRIM, 1.);
    if (e.m) hit(h, e.d, rz(e.n, -1.52), e.m, e.uv);
}

#pragma mark - Optics

// Pale, flaring fibres radiate out from the core. The irregular eyes
// and the ridges share the same angle as the fruit's outer silhouette.
__attribute__((noinline)) V pineappleTint(V q, V n) {
    float a = atan2(q.x, q.y), r = length(q.xy);
    float z = q.z;
    float grain = ns(q.xy * P(54., 34.) + .66 * z);
    float cord = ns(P(38. * a + .61 * sin(7. * r), 3.28 * r));
    float path = 9.23 * a + .065 * sin(11. * r + 4. * a) + .067 * grain;
    float threads = exp(-sq((fract(path) - .51) * 7.6));
    float fan = S(r, .22, .49) * (1. - S(r + .063 * cord, .698, .912));
    float fleck = .28 * grain + .72 * cord;
    V tint = mix(V(1.08, .442, .021), V(1.59, 1.09, .158), fleck);
    tint += V(.471, .715, .377) * (.91 * fan * threads + .27 * grain + .36 * (1. - S(r, .194, .42)));
    tint *= 1. - .41 * S(abs(q.x) - .561 * q.y, -.027, 0.);
    float row = 4.21 * a + .067 * sin(18. * a + .61);
    float tooth = abs(fract(row + .078 * z) - .52);
    float eye = 1. - S(2.48 * tooth + 9.7 * abs(r - .905 + .012 * grain), .29, .74);
    tint = mix(tint, V(.251, .074, .009), eye);
    float edge = S(r + .028 * grain + .043 * tooth, .953, .987);
    float scale = abs(fract(z * 5.73 + .47 * floor(row)) - .5) + tooth;
    V skin = mix(V(.067, .056, .014), V(.558, .296, .039), S(scale + .19 * grain, .12, .79));
    skin = mix(skin, V(.187, .23, .031), S(fleck, .41, .79));
    skin *= .75 + .53 * grain;
    tint = mix(tint, skin, edge);
    float light = saturate(dot(n, normalize(V(-.46, .656, .71))));
    return tint * (.646 + .481 * light) + V(.294, .214, .111) * S(grain, .796, .95);
}


// Colour starts at the stream, divides around the cold facets, then
// diffuses to the measured pigment. A point in the liquid and a point on
// the ice share this field, so the facets never change ahead of the wash.
__attribute__((noinline)) V teaWash(V dye, V p, thread Scene &s) {
    constant float *ink = s.motion + (332 - 40);
    V blue = printedPigment(V(ink[0], ink[1], ink[2]));
    float t = ink[3], settle = ink[4], dose = ink[5];
    float strength = (1. - settle) * (1. - S(t, .84, 1.44)) * S(blue.b - max(blue.r, blue.g), .062, .229);
    float fall = saturate((s.L - p.y) / max(.05f, s.L - s.B));
    float x = (p.x - s.jetX) / max(.3f, s.R);
    // A fork and curl behind the jet. Coherent, low-frequency contours
    // keep the pigment moving down rather than boiling in place.
    float grain = ns(P(3.7 * x + 1.5 * p.z, 5.3 * fall - 3.29 * t)) - .5;
    float shoulder = S(fall, .02, .32);
    float bend = sin(9.4 * fall - 4.2 * t + p.z * 1.9);
    float root = x + shoulder * (.13 * bend + .20 * grain) + .061 * p.z;
    float width = .143 + .21 * fall + .176 * t;
    float twig = shoulder * (.22 + .12 * cos(13. * fall - 5. * t));
    float folds = max(exp(-sq((root - twig) / width)), .76 * exp(-sq((root + twig) / (.74 * width))));
    float contact = t - .55 * fall - .075 * abs(x) + .112 * grain;
    float plume = S(contact, -.015, .147) * folds;
    float local = S(contact, .023 + .32 * abs(root), .547 + .28 * abs(root));
    float stir = saturate(plume + local * (1. - plume));
    V violet = saturate(dye + V(.214, -.096, .059) * S(dose, .0, .19) * (1. - .64 * dose));
    V patch = mix(blue, mix(dye, violet, plume), stir);
    return mix(dye, patch, strength);
}

V trace(V o, V d, thread Scene &s, thread float &groundCount) {
    V energy = V(1), result = V(0);
    int medium = 0;
    bool inIce = false, throughSurface = false;
    // Track rays crossing only glass. The night paper must show through
    // an empty vessel, while foam, garnish and liquid keep their pigment.
    bool clearGlass = s.night || s.interactive;
    for (int k = 0; k < 11; k++) {
        Hit h = {10000, V(0), 0, V(0)};
        if (s.form == EspressoCup)
            extract(h, o, d, s);
        else if (s.tin) {
            tin(h, o, d, s);
            if (s.action == 12) tools(h, o, d, s);
            if (s.herb > 0.) {
                Hit leaf = {h.d, V(0), 0, V(0)};
                garnish(leaf, flaskPoint(o, s), rz(d, -s.tilt), s);
                if (leaf.m) hit(h, leaf.d, rz(leaf.n, s.tilt), leaf.m, leaf.uv);
            }
        } else if (s.action == 11)
            rimDish(h, o, d, s);
        else {
            glass(h, o, d, s);
            if (s.fineStrainer) fineFilter(h, o, d, s);
            ice(h, o, d, s);
            spoon(h, o, d, s);
            tools(h, o, d, s);
            garnish(h, o, d, s);
        }
        if (s.jet > 0 && !s.fromPan) stream(h, o, d, s);
        if (k < 3) accent(h, o, d, s);
        float plane = -o.y / d.y;
        if (h.m == 0 || (plane > .0001 && plane < h.d)) {
            if (k == 0)
                groundCount += 1.;
            else
                groundCount += clearGlass ? .63 : .065;
            if (plane > 0) {
                V p = o + d * plane;
                V color = ground(p, d, s);
                if (k > 0) {
                    float a = atan2(d.x, -d.z);
                    float br = .12 + .78 * S(abs(d.x), .06, .83) + 2.5 * exp(-sq((a - .5) * 10.));
                    color += V(.56, .48, .41) * br * exp(-.54 * abs(p.x)) * .07 * S(-p.z, .28, 2.1);
                    color += V(.59, .75, .89) * exp(-sq((abs(p.x) - 1.4) * 3.)) * .24;
                }
                result += energy * color;
            } else
                result +=
                    energy * ((k == 0) ? V(1.59, 1.42, 1.18) : (k == 0 && s.tin ? V(.0034, .012, .013) : sky(d, o, s)));
            break;
        }
        if ((h.m != OUT && h.m != IN) || medium == 2) clearGlass = false;
        V p = o + d * h.d, n = h.n;
        if (!s.tin && (h.m == OUT || h.m == IN)) {
            P f = P(atan2(p.x, p.z), p.y);
            float amp = .0012 + .023 * (1. - S(p.y, .0, .216));
            n = normalize(n + V(amp * (ns(f * P(22, 4)) - .5), amp * (ns(f * P(28, 8) + 3) - .5), 0));
        }
        float u = dot(n, d);
        bool entering = u < 0;
        if (u > 0) n = -n;
        float co = saturate(abs(u));
        V local = s.tin ? flaskPoint(p, s) : p;
        // The turned-over glass in a salt dish is dry. Its world-space
        // interior is below the upright floor and cannot contain liquid.
        float signedDepth = s.tin ? fluidHeight(local.xz, s) - local.y :
                            s.L > s.B + .0003 ? s.L + wave(p, s) - p.y : -1.;
        bool wet = signedDepth >= 0.;

        if (s.tin && s.mat != Espresso && medium == 2 && !inIce) {
            V tr = exp(-s.absorb * h.d);
            if (s.cap == 2 && s.tall) {
                float pt = .5 * (o.y + p.y);
                V cream = mix(V(.582, .324, .154), V(.889, .713, .516), S(pt, .17, 2.76));
                if (s.interactive) {
                    V tint = s.baseColor;
                    float dye = max(tint.r, max(tint.g, tint.b)) - min(tint.r, min(tint.g, tint.b));
                    cream = mix(cream, tint * tint, .638 * S(dye, .17, .48));
                }
                cream *= .48 + .51 * sq(sin(3.4 * p.x - 1.2)) - .164 * p.x;
                cream += .061 * ns(P(pt * 146., p.x * 157.));
                result += energy * cream * (1. - tr);
                tr = V(1.);
                energy *= exp(-s.absorb * h.d);
            }
            result += energy * s.glow * (1. - tr) * (.74 + .35 * local.x);
            energy *= tr;
        }
        if (s.tin) {
            float t = 2. + 2.6 * S(s.pigment, 0., 30.) + 1.31 * S(s.L, .789, .819) + 3.23 * S(s.pigment, 30., 60.) +
                      1.51 * saturate(s.t - 5.54);
            float coffee = S(t, 7.77, 9.15);
            float brown = S(t, 3.31, 4.48);
            float chill = S(s.t, 5.59, 6.64);
            float level = local.y;
            float az = atan2(local.x, local.z) - s.roll;
            if (s.mat == Espresso && medium == 2 && !inIce) {
                // Evaluate the coffee and syrup trails in the liquid, before the
                // next refractive interface. Four bounded Beer-Lambert steps.
                float dx = h.d * .25;
                V ray = rz(d, -s.tilt);
                for (int sample = 0; sample < 4; sample++) {
                    V pt = local - ray * ((sample + .5) * dx);
                    float depth = s.L - pt.y;
                    float fallTime = t - .68 * depth;
                    float r = length(pt.xz);
                    float eddy = .61 * sin(depth * 9. - 3.1 * t) + 1.51 * r + .76 * t;
                    P b = rot(pt.xz, eddy);
                    P uv = P(b.x + .15 * sin(11. * pt.y + 2. * t), pt.y - .09 * sin(7. * b.y - 3. * t));
                    float tendril = ns(uv * P(6.3, 7.5) + P(.53 * t, 1.4 * t));
                    float rope = exp(-sq((b.x + .19 * (tendril - .5)) / .178) - sq((b.y + .05) / .27));
                    float pool = S(fallTime, 3.29, 4.61);
                    float swirl = (1. - S(t, 4.05, 5.64)) * S(t, 3.25, 3.53);
                    float dye =
                        saturate(.83 * pool + swirl * (.87 * rope + 1.51 * (tendril - .37)) + .29 * S(t, 3.83, 4.83));
                    float syrup = S(t, 5.53, 5.8) * (1. - S(t, 6.39, 7.91));
                    float plume = S(t, 7.72, 7.96) * (1. - S(t, 8.57, 10.11)) * (.96 * rope + .85 * tendril);
                    V absorb = mix(V(.155, .083, .061), V(1.64, 5.4, 8.74), dye);
                    absorb += V(2.02, 2.53, 2.61) * (coffee + plume);
                    V tr = exp(-absorb * dx);
                    float edge = .53 + .61 * saturate(.45 + pt.x) + .25 * sin(2. * az + pt.y);
                    V trans = mix(V(.074, .163, .184), V(.154, .034, .007), dye);
                    trans = mix(trans, V(.063, .015, .003), saturate(coffee + .79 * plume));
                    trans += V(.156, .077, .018) * syrup * (1.3 * rope + .81 * sq(tendril));
                    trans += V(.113, .037, .009) * s.foam * (.34 + .68 * tendril);
                    trans += V(.288, .061, .012) * dye * (1. - coffee * .76) * exp(-sq((pt.y - .185 - .17 * pt.x) * 11.));
                    result += energy * trans * edge * (1. - tr);
                    energy *= tr;
                }
            }
            if (s.mat == Espresso && h.m == LIQ && !inIce) {
                float rr = length(local.xz);
                float spark = ns(local.xz * 19. + t * .72);
                float cap = ns(rot(local.xz, .54 * rr - t * .58) * 9. + s.shake * .6 * sin(s.beat));
                float froth = S(s.foam + .35 * cap + .19 * spark + .27 * rr, .61, .81) * S(t, 7.74, 8.09);
                V crema = V(.51, .213, .062) * (.54 + .76 * cap + .19 * spark + .32 * local.x);
                V fizz = bubble(local.xz, 43., 0., 0., .37, .257);
                crema += V(.57, .37, .165) * fizz.x;
                V surface = mix(V(.13, .031, .006), V(.053, .012, .002), coffee);
                surface *= .62 + .28 * cap + .39 * spark + .32 * local.x;
                float shine = pow(saturate(1. - co), 4.) * .79 + .036;
                result += energy * (froth * crema + (1. - froth) * (shine * sky(reflect(d, n), p, s) + surface * brown));
                energy *= (1. - froth) * (1. - .83 * brown);
            }
            if (s.mat == Espresso && h.m == IN && s.L > .132) {
                float rim = exp(-sq((signedDepth + .009) * 84.));
                result += energy * V(.88, .53, .24) * (.23 + .56 * brown) * rim;
                float wetLine = .088 * s.foam + .035 * ns(P(az * 21., level * 24.));
                float aerated = S(s.foam, .01, .19) * (1. - S(abs(signedDepth - .008), wetLine * .43, wetLine + .014));
                V foamTint = V(.57, .261, .089) * (.58 + .73 * ns(P(az * 91., level * 218.)));
                result += energy * foamTint * aerated;
                energy *= 1. - aerated * .97;
            }
            if (h.m == OUT && k == 0) {
                float foot = 1. - S(level, .086, .178);
                float lip = exp(-sq((level - 2.316) * 129.));
                float flute = pow(.5 + .5 * cos(16. * az), 11.) * foot;
                float sheen = exp(-sq((az + .77 - .05 * level) * 58.)) + .51 * exp(-sq((az - .93 + .041 * level) * 41.));
                float strip = .051 * band(az, -1.08, -.78, .035) + .12 * band(az, .53, .72, .008);
                float glint = exp(-sq((az + .25) * 9.));
                result += energy * (V(.81, .94, 1.) * (.29 * sheen + strip + .084 * flute + .35 * lip) +
                                    V(.57, .83, .93) *
                                        (.23 * foot * sq(sin(7 * az)) + .83 * exp(-sq((level - .08) * 116.)) * glint));
                result += energy * V(.84, .87, .92) * exp(-sq((level - .117) * 114.)) * .37;
                energy *= 1. - .14 * foot - .75 * pow(1. - co, 2.4);
                if (chill > 0.) {
                    V dew = bubble(P(az * .75, level), 21., .037, s.t, .75, .312);
                    result += energy * V(.74, .86, .926) * dew.x * chill * .51;
                    energy *= 1. - dew.y * .29 * chill;
                }
            }
        }
        if (!s.tin && medium == 2 && !inIce) {
            V tr = exp(-s.absorb * h.d);
            if (s.cap == 2 && s.tall) {
                float pt = .5 * (o.y + p.y);
                V cream = mix(V(.582, .324, .154), V(.889, .713, .516), S(pt, .17, 2.76));
                if (s.interactive) {
                    V tint = s.baseColor;
                    float dye = max(tint.r, max(tint.g, tint.b)) - min(tint.r, min(tint.g, tint.b));
                    cream = mix(cream, tint * tint, .638 * S(dye, .17, .48));
                }
                cream *= .48 + .51 * sq(sin(3.4 * p.x - 1.2)) - .164 * p.x;
                cream += .061 * ns(P(pt * 146., p.x * 157.));
                result += energy * cream * (1. - tr);
                tr = V(1.);
                energy *= exp(-s.absorb * h.d);
            }
            V glow = s.glow * ((s.mat == Fizz   ? .72
                                : s.mat >= Spritz ? .337
                                             : .10) +
                               1.22 * S(p.x - .87 * p.y, -1.12, .48) + .69 * exp(-sq((p.y - .45) * 5)) +
                               .17 * sin(p.x * 5 + p.y * 3 + s.t * .15));
            if (s.mat == Mixture) {
                V pt = mix(p, o, .55);
                float depth = max(.001f, s.L - s.B);
                float wavelet = ns(P(5. * pt.x + 1.7 * pt.y, 5. * pt.y - .49 * s.t));
                float lo = s.B + s.layer * depth;
                float diffusion = s.interactive ? .069 * S(s.baseColor.g - s.lowerColor.g, .213, .517) : 0.;
                float seam = .027 + (.071 + diffusion) * depth + .214 * s.stir;
                float ripple = (wavelet - .5) * (.087 + .347 * s.stir) + .019 * pt.x;
                float pigment = (1. - S(pt.y + ripple, lo - seam, lo + seam)) * S(s.layer, 0., .044);
                float fall = s.L - pt.y;
                float dx = pt.x - s.jetX + .039 * sin(5. * pt.y + 2. * s.t) + .115 * (wavelet - .5);
                if (s.label == 18 && s.handPour >= 0.) {
                    float fan = .148 + .149 * wavelet;
                    float down = s.impact * exp(-sq(dx / fan)) * S(s.layer, .001, .105);
                    pigment = saturate(pigment + .833 * down);
                }
                float plume = s.impact * exp(-sq(dx / (.066 + .053 * fall + .054 * wavelet))) * exp(-.853 * fall);
                V dye = mix(s.baseColor, s.lowerColor, pigment);
                if (s.motion[337 - 40] > 0.) dye = teaWash(dye, pt, s);
                dye = mix(dye, s.flow, .37 * plume);
                V density = V(.095, .068, .051) + 4.04 * pow(1. - dye, V(1.24));
                tr = exp(-density * h.d);
                float paper = .77 + .25 * wavelet + .175 * pt.x - .082 * pt.y;
                float glint = exp(-sq((pt.x - .19 - .13 * pt.y) * 2.51) - sq((pt.y - s.B - .217) * 2.92));
                float clear = min(dye.x, min(dye.y, dye.z));
                glow = pow(dye, V(2.27)) * (1.08 - .58 * clear) * (paper + .74 * glint + .57 * plume);
                glow += .094 * plume * V(.43, .60, .68);
                float shaken = S(s.foam, .055, .157) * (1. - S(s.foam, .22, .42));
                tr *= exp(-(1.32 * shaken + 2.42 * s.suspension) * h.d);
                glow = mix(glow, pow(dye, V(2.26)) * V(.564, .617, .371) * paper, shaken);
                glow = mix(glow, pow(dye, V(2.2)) * V(.96, .95, .88) * paper, s.suspension);
            }
            if (s.mat == Sunrise) {
                V pt = mix(p, o, .55);
                float t = s.layerAge;
                float cloud = fBm(P(pt.x * 4.2 + .31 * sin(t * 1.7 + pt.y * 3.1), pt.y * 3.9 + .234 * t));
                float level = pt.y + .186 * (cloud - .5) + .09 * pt.x;
                float settling = S(t, .16, 1.51);
                float ruby = saturate(s.layer / 13.);
                float edge = .247 + .543 * settling;
                float bottom = 1. - S(level, edge - .298, edge + .871);
                // A narrow ribbon reaches the base first and then fans out.
                float dx = pt.x - .459 - .115 * sin(4.1 * pt.y + .53 * t) - .15 * (cloud - .5);
                float plume =
                    exp(-sq(dx / (.074 + .089 * cloud))) * S(t + (level - s.L) * .29, 0., .213) * (1. - S(t, .95, 2.59));
                float pigment = saturate(bottom * ruby * settling + plume * .94);
                float pathLen = min(h.d, 1.79f);
                tr *= exp(-V(.27, 4.3, 3.41) * pigment * pathLen);
                V scarlet = V(.871, .028, .003) * (.61 + .57 * cloud + .47 * S(pt.x, -.26, .73));
                glow = mix(glow * (1. + .21 * (cloud - .5)), scarlet, pow(pigment, .926));
                glow += V(.62, .106, .002) * sin(pi * pigment);
            }
            if (s.mat == Spritz || s.mat == Cola) {
                float fire = exp(-sq((p.y - s.B - .39) * 3.) - sq((p.x - .31) * 2.21));
                glow += s.light * (.046 + .51 * fire) * saturate(s.pigment / 55.);
            }
            if (s.mat == Rosso && s.form == Rocks) {
                float swirl = fBm(P(p.x * 4. + p.y * 1.12 + .44 * sin(3. * s.t + p.y * 4), p.y * 3.75 + s.t * 1.1));
                float mixing = S(s.pigment, 0., 6.) * (1. - S(s.pigment, 19., 30.)) + .43 * s.stir;
                tr = pow(tr, V(1. + 1.45 * (swirl - .5) * mixing));
                glow *= 1. + 1.62 * (swirl - .5) * mixing;
                float fire = exp(-sq((p.x - .32 - .28 * p.y) * 2.51) - sq((p.y - .74) * 2.92));
                float caustic = exp(-sq((p.y - .572 - .51 * p.x + .083 * sin(8. * p.x)) * 15.));
                glow += V(.52, .054, .001) * caustic * fire * saturate(s.pigment / 30.);
                glow += V(1.178, .051, .0024) * fire * saturate(s.pigment / 30.);
                glow +=
                    V(.23, .004, .001) * saturate(s.pigment / 30.) * exp(-sq((p.x + .69) * 5.31) - sq((p.y - 1.31) * 2.02));
            }
            result += energy * glow * (1. - tr);
            energy *= tr;
            if (s.fizz > 0. && k < 6) {
                P bcoord = (o + d * h.d * .36).xy;
                bcoord.x += s.stir * .161 * sin(s.spin + 1.83 * bcoord.y);
                bcoord.x += .037 * sin(4.6 * bcoord.y + 6.7 * bcoord.x + 1.6 * s.t);
                V fizz = bubble(bcoord, 11., 7.5, s.clock, .762, .184) +
                         bubble(bcoord + P(1.1, 4.56), 28., 11., s.clock, .791, .202);
                if (s.sugar > .1 && s.form == Flute) {
                    P section = (o + .51 * d * h.d).xy;
                    fizz = .28 * fizz + champagneThreads(section, s);
                }
                float fac = s.fizz * min(1.f, 1.9 * h.d) * (1. - S(abs(p.x), .553, .685));
                result += energy * (fizz.x * V(.68, .94, 1) + fizz.z * V(1.4, 1.2, .6)) * fac;
                energy *= 1. - fizz.y * fac * .46;
            }
        }
        // Pigment pools at the rear contact line. The normal and local
        // radius already come from the visible, moving surface intersection.
        if (!s.tin && s.cap == 0 && p.z < 0. && !inIce && s.L > s.B + .0003) {
            if (h.m == LIQ && entering && medium == 0) {
                float radius = max(.001f, innerRadius(p.y, s));
                float gap = max(0.f, radius - length(p.xz));
                float back = S(-p.z, .02, .38 * radius + .02) * S(s.L - s.B, .005, .094);
                float edge = exp(-sq(gap / .008));
                float load = back * (1. - S(gap / radius, .016, .18));
                energy *= 1. - load * (.095 + .36 * edge);
            }
            // At the back wall very short paths can transmit paper white or
            // flip into internal reflection. Diffuse this light through the
            // surrounding liquid, leaving direct ice and fruit hits untouched.
            if (throughSurface && h.m == IN && medium == 2 && entering && wet) {
                float rear = S(-p.z / s.R, .06, .36);
                float pool = rear * (1. - S(h.d / s.R, .13, .77)) * S(s.L - s.B, .005, .094);
                V transmitted = exp(-s.absorb * .465);
                V scatter = V(.066, .067, .074) + transmitted * V(.47, .50, .51) + s.glow * .18;
                float load = .93 * pool;
                result += energy * load * scatter * (.90 + .20 * ns(p.xz * 21. + p.y));
                energy *= 1. - load;
            }
        }
        // Suppress the second, refracted floor contour at the back edge of
        // shallow liquid. Keep the ink line on the moving liquid itself.
        if (s.mat == Mint && s.ice == 0 && h.m == LIQ && entering) {
            float r = length(p.xz);
            float rear = S(-p.z, .129, .419);
            float wash = rear * S(r, .242, .438) * S(s.L - s.B, .004, .075);
            float edge = exp(-sq((r - s.R + .039) * 57.));
            V tint = V(.603, .681, .521) * (.644 + .27 * ns(19. * p.xz) - .43 * edge);
            result += energy * tint * wash;
            energy *= 1. - .91 * wash;
            float slope = dot(n.xz, P(.943, -.332));
            float ring = S(abs(slope), .029, .25);
            if (s.action == 10) {
                float ripple = 0.;
                float az = atan2(p.x - s.root.x, p.z - s.root.z);
                for (int j = 0; j < 3; j++) {
                    float x = float(j);
                    float age = s.local - 4.6 * (.199 + .187 * (.193 + x));
                    P origin =
                        P(mix(-.148, .178, S(.2925 + .187 * x, .26, .676)), .019 + .105 * cos((x + .5) * 1.95 + .44));
                    float rho = length(p.xz - origin);
                    float delta =
                        rho - .182 - 1.54 * (age - .093) + .009 * sin(4. * az + 2.7 * x) + .006 * sin(8. * az - .83 * x);
                    float tap = S(age, .083, .19) * (1. - S(age, .293, .64)) * S(rho, .202, .268);
                    float stroke = .42 + .263 * sin(az * 3. + x) + .157 * sin(az * 7. + .4);
                    ripple += tap * stroke * (exp(-sq(delta * 47.)) - .67 * exp(-sq((delta - .018) * 67.)));
                }
                result += energy * V(1.56, 1.65, 1.31) * max(0.f, ripple);
                energy *= 1. + .863 * min(0.f, ripple);
            }
            result += energy * V(1.37, 1.52, 1.33) * ring * S(slope, 0., .207);
            energy *= 1. - .48 * ring * (1. - S(slope, -.198, 0.));
        }
        if (h.m == DECANT) {
            result += energy * h.uv;
            break;
        }
        if (h.m == SHAFT || h.m == BOWL) {
            V rr = reflect(d, n);
            float az = atan2(rr.x, rr.z);
            float studio = .051 + .58 * sq(sin(az * 1.64 - .38 + rr.y)) + .73 * exp(-sq((rr.x + .31) * 6.));
            V c = V(.78, .368, .094) * studio;
            c += sky(rr, p, s) * V(.82, .55, .225);
            if (h.m == BOWL) {
                float r = length(h.uv.xy);
                float glint = exp(-sq((r - .963) * 64.)) + .52 * exp(-sq((r - .89) * 91.));
                float tip = exp(-sq((h.uv.y + .76) * 8.));
                c *= .47 + .45 * co;
                c += V(1., .71, .39) * exp(-sq((r - .91) * 25.)) * (.45 + .42 * h.uv.x);
                if (h.uv.z > .5) c *= .76 + .39 * (1. - h.uv.y);
                c += V(1.39, .88, .335) * (glint * (.67 + .39 * h.uv.x) + .29 * tip);
                c += V(.809, .708, .491) * exp(-sq((rr.x - .46 + .533 * rr.y) * 14.));
                c += V(.48, .61, .65) * exp(-sq((rr.z - .55) * 7.));
                c *= .891 + .109 * ns(h.uv.xy * P(79., 359.));
            } else {
                float groove = sq(.5 + .5 * cos(h.uv.x));
                c *= .94 - .71 * groove * h.uv.z;
                c += V(1., .768, .404) * pow(.5 + .5 * sin(h.uv.x - .38), 6.) * .83 * h.uv.z;
                c += V(1., .75, .39) * band(h.uv.y, .342, .36, .004);
            }
            if (wet) {
                c *= V(.78, .85, .93);
                c += V(.068, .103, .139) * (.36 + .64 * co);
            }
            result += energy * c;
            break;
        }
        if (h.m == PORCELAIN) {
            float y = h.uv.y;
            float shade = .65 + .26 * dot(n, normalize(V(-.39, .81, .31))) + .13 * ns(p.xy * 87.);
            float band = exp(-sq((y + .066) * 97.)) + .72 * exp(-sq((y + .087) * 177.));
            V clay = mix(V(.92, .851, .691) * shade, V(.046, .136, .182), saturate(band));
            clay += V(.23, .39, .42) * pow(1. - co, 3.);
            result += energy * clay;
            break;
        }
        if (h.m == BOTTLE) {
            result += energy * h.uv;
            break;
        }
        if (h.m == POOL) {
            float r = length(h.uv.xy);
            float ripple = sin(71. * r - 20. * h.uv.z) * .45;
            V dye = s.flow * (.45 + .14 * ripple);
            result += energy * (dye + V(.76, .86, .87) * (.068 + .53 * pow(1. - co, 4.) + .3 * exp(-sq((r - .306) * 61.))));
            break;
        }
        if (h.m == LEAF) {
            float x = h.uv.x, y = h.uv.y, seed = h.uv.z;
            float dx = abs(x), u = y - .51 * dx - .15 * dx * dx + .04 * sin(6. * y + seed);
            float rib = fract(3.96 * u + .163 * sign(x));
            float side = exp(-sq((rib - .5) * 14.)) * (1. - S(dx, .43, 1.)) * .83;
            float spine = exp(-sq(x * 34.)) * (1. - S(y, .55, 1.));
            float fine = exp(-sq((fract(13. * u + 2.4 * x) - .5) * 20.));
            float emboss = sin(rib * 6.28) * (.17 + .06 * cos(17. * x)) + .063 * sin(69. * u + seed + 3. * x);
            float mottling = fBm(P(x, y) * P(6, 9) + seed);
            float fac = .21 + .47 * mottling + .14 * sin(seed * 7.2) + .21 * n.y - .11 * n.x + .18 * x + .13 * y + emboss;
            V dark = V(.008, .026, .016), bright = V(.231, .481, .027);
            V body = mix(dark, bright, pow(saturate(fac), 1.7));
            body += V(.478, .642, .179) * (.62 * spine + .26 * side + .061 * fine);
            body += V(.154, .321, .116) * pow(1. - co, 3.) + .087 * ns(h.uv.xy * 145.);
            body *= .78 + .29 * S(y, -.69, .92);
            if (s.interactive && s.crush > 0. && p.y < s.B + .46) {
                float bruise = S(mottling, .28, .618) * s.crush;
                body = mix(body, body * V(.302, .523, .337), bruise);
                if (s.action == 10) body *= 1. - .47 * s.press * (1. - S(length(p.xz - s.root.xz), .077, .336));
            }
            result += energy * body * (wet ? .66 : 1.);
            break;
        }
        if (h.m == SKEWER) {
            result += energy * V(.428, .218, .075) * (.76 + .39 * n.y + .18 * ns(p.xy * 112.));
            break;
        }
        if (h.m == PICK) {
            bool pearl = (s.decor & 1024) != 0;
            float vein = ns(P(atan2(n.x, n.z) * 36., n.y * 2.51));
            float scatter = .49 + .29 * vein + .37 * n.y - .133 * n.x;
            V body = (pearl ? V(1.07, .838, .552) : V(.296, .374, .052)) * scatter * (.68 + .34 * co);
            if (!pearl) body = mix(body, V(.549, .041, .016), S(n.x, .819, .893));
            float gloss = pow(saturate(dot(n, normalize(V(-.441, .731, .471)))), 27.);
            result += energy * (body + V(1, .833, .741) * gloss + .119 * pow(1. - co, 3.));
            break;
        }
        if (h.m == PINEAPPLE) {
            result += energy * pineappleTint(h.uv, n);
            break;
        }
        if (h.m == GINGER) {
            P q = h.uv.xy + P(.681, .336) * h.uv.z;
            float fiber = ns(P(q.x * 2.9, q.y * 7.2 + 1.43 * sin(q.x + .45 * q.y)));
            float grain = hash(floor(q * 12.));
            float crystal = S(grain, .79, .978) * (.43 + .54 * ns(q * 31.));
            V syrup = mix(V(.584, .182, .027), V(.973, .539, .122), .23 + .65 * fiber);
            syrup *= .65 + .22 * n.y + .17 * co - .15 * n.x + .061 * grain;
            float rim = pow(1. - co, 2.);
            result += energy * mix(syrup, V(1.41, 1.16, .786), saturate(crystal + .174 * rim + .054 * n.y));
            break;
        }
        if (h.m == BERRY) {
            float bead = ns(h.uv.xy * 6.7 + .28 * ns(h.uv.zy * 13.));
            V juice = mix(V(.108, .002, .007), V(.81, .013, .058), bead) * (.65 + .34 * n.y);
            result += energy * (juice + .34 * S(bead, .777, .958));
            break;
        }
        if (h.m == SUGAR) {
            float sparkle = hash(floor((h.uv.xy + h.uv.z * .123) * 34.));
            float stain = S(s.stained + .26 * h.uv.y + .27 * ns(h.uv.xz * 4.71), .119, .948);
            stain *= S(s.stained, 0., .221);
            float wet = dampSugar(s);
            // Amber first darkens the ridges. As the liquid rises the
            // pigment leaches away and the pale, rough centre shows.
            float rinse = S(s.L - s.B, .11, .84) * (1. - .45 * brokenSugar(s));
            float grain = ns(h.uv.xz * 9.3 + h.uv.y * 4.11);
            stain *= (1. - .59 * rinse) * (.817 + .173 * grain);
            float face = S(n.x + .13 * grain, -.62, .51);
            V dry = mix(V(.397, .435, .688), V(1.16, .814, .516), face);
            dry = mix(dry, V(1.328, 1.068, .729), S(n.y, .18, .84));
            if (spoons(s) > 0.) dry = mix(dry, V(1.13, 1.045, .862), .79);
            V crystal = mix(dry * (.86 + .26 * grain), V(.436, .111, .021), stain);
            crystal *= 1. - wet * (.067 + .164 * (1. - n.y));
            float frost = .53 + .29 * n.y + .371 * sparkle;
            float glint = (.54 - .18 * wet) * S(sparkle, .889, .991) + .181 * sq(1. - co);
            result += energy * (crystal * frost + glint);
            break;
        }
        if (h.m == SALT) {
            float angle = atan2(h.uv.x, h.uv.z);
            bool candied = s.interactive && (s.zest & 32);
            P q = P(angle * 103., h.uv.y * 112.) * (candied ? .71 : 1.);
            float salt = .42 + .39 * hash(floor(q)) + .22 * ns(q * .63) + .18 * n.y;
            V crust = V(.899, .865, .751) * salt;
            crust += V(.087, .164, .17) * S(ns(q * 2.16), .57, .85);
            crust += V(.81, .77, .73) * S(salt, .911, 1.079);
            crust *= .92 - .26 * exp(-sq((h.uv.y - s.H + .046) * 41.));
            if (candied) {
                float grain = hash(floor(q) + P(.18, 3.21));
                crust *= mix(V(1.13, .764, .31), V(1.22, 1.06, .937), grain);
                crust += V(1.18, .98, .59) * S(grain, .871, .963);
            }
            result += energy * crust;
            break;
        }
        if (h.m == MESH) {
            float az = atan2(h.uv.x, h.uv.z);
            float weft = abs(sin(az * 37. + 1.11 * sin(94. * h.uv.y)));
            float warp = abs(sin(h.uv.y * 137. + .21 * az));
            float weight = .11 + .54 * (1. - S(min(weft, warp), .17, .46));
            V wire = mix(V(.15, .17, .19), V(.91, .95, .982), S(n.x, -.1, .67));
            result += energy * wire * weight;
            energy *= 1. - weight;
            o = p + d * .002;
            continue;
        }
        if (h.m == CHERRY) {
            float glint = pow(saturate(dot(n, normalize(V(-.59, .728, .314)))), 31.);
            float surface = .74 + .35 * n.y - .18 * n.x + .08 * ns(h.uv.xy * 123.);
            float fold = 1. - .49 * exp(-sq(length(h.uv.xz) * 4.8));
            V body = mix(V(.186, .002, .009), V(.745, .013, .028), surface * .784);
            body *= fold * (.64 + .36 * co);
            if ((s.interactive || s.form == Flute || hasCherrySeat(s)) && k > 0 && !wet) {
                // Keep the rim glint, but glaze the centre with a deeper
                // red where the paper's reflection washes out the fruit.
                result *= mix(V(1.), V(.823, .236, .335), S(co, .089, .531));
                body *= V(1.044, .791, .824);
            }
            body += V(1.110, .71, .429) * (glint + .13 * pow(1. - co, 3.));
            result += energy * body;
            break;
        }
        if (h.m == LIME || h.m == ORANGE || h.m == LEMON) {
            bool lime = h.m == LIME;
            P q = h.uv.xz - P(.032, -.022);
            float radius = length(h.uv.xz), r = length(q);
            float a = atan2(q.x, q.y);
            float wobble = fBm(q * 8.) - .5;
            float w = .009 * sin(4. * a - .67) + .006 * sin(7. * a) + .004 * sin(11. * a + .73);
            float cortex = radius + w + .013 * wobble;
            float angle = (a + .123 * sin(2. * a + .18) + .085 * sin(3. * a + 1.) + .026 * sin(6. * a) +
                           .035 * sin(4. * r + a * 5.) + .026 * wobble) *
                          (lime ? 9. : 11.) / (2. * pi);
            float sector = floor(angle);
            float edge = min(fract(angle), 1. - fract(angle)) * r;
            float pith = (1. - S(edge, .006, .016 + .016 * ns(q * 18.))) + .75 * (1. - S(r, .046, .126));
            float shoulder = cortex - .024 * S(edge, 0., .12);
            float white = S(shoulder, .79, .832) - S(cortex, .871, .92);
            float hue = hash(P(sector, 5.));
            P cells = P(angle * 9., r * 18. + ns(q * 19.) * 2.);
            float pulp = ns(cells * P(1., .47)) + .36 * ns(cells * 2.6) + .21 * ns(q * 103.);
            float glow = pow(saturate(.59 * pulp + .28 * hue + .23 * r), 1.3);
            V body = lime ? mix(V(.19, .394, .018), V(1.24, 1.34, .335), glow)
                          : mix(V(.636, .054, .003), V(1.84, .628, .036), glow);
            if (h.m == LEMON) body = mix(V(.79, .437, .021), V(1.72, 1.426, .263), glow);
            body *= .65 + .39 * S(r, 0., .56) + .093 * sin(10. * a);
            body += V(1.5, 1.19, .68) * (.64 * S(pulp, .98, 1.32) + .36 * S(ns(cells * P(2.6, 1.1)), .74, .97));
            body = mix(body, V(1.39, 1.22, .709) * (.76 + .38 * ns(q * 69.)), saturate(.91 * white + .83 * pith));
            float skin = .457 + .51 * fBm(h.uv.xz * 23.) + .43 * ns(h.uv.xz * 152.);
            V peel = (lime ? V(.074, .242, .011) : V(1.03, .196, .003)) * skin;
            if (h.m == LEMON) peel = V(1.17, .639, .007) * skin;
            peel += V(.4, .42, .055) * S(skin, 1., 1.25);
            body = mix(body, peel, max(S(cortex, .882, .907), h.uv.y));
            body *= .85 + .28 * n.y - .23 * n.x;
            if (h.m == ORANGE && (s.zest & 8)) body = mix(body, body * V(1.17, .511, 1.53) + V(.13, .018, .079), .83);
            result += energy * body * (wet ? .77 : 1.);
            break;
        }
        if (h.m == WOOD) {
            float a = atan2(h.uv.x, h.uv.z), y = h.uv.y;
            float b = a + .35 * sin(y * 1.8 + a) + .12 * ns(P(a * 4., y * 1.4));
            float grain = .49 * ns(P(b * 25., y * 1.2)) + .31 * ns(P(b * 72., y * 4.4)) + .2 * ns(P(b * 155., y * 9.1));
            float ring = band(y, .335, .358, .004) + band(y, .411, .431, .004) + band(y, 2.93, 2.95, .004);
            float diffuse = saturate(dot(n, normalize(V(-.59, .74, .32))));
            V wood = mix(V(.096, .028, .011), V(.628, .268, .074), grain) * (.49 + 1.06 * diffuse);
            wood *= 1. - .66 * ring;
            wood +=
                V(.572, .397, .234) * (.13 * pow(co, 4.) + .39 * pow(saturate(dot(n, normalize(V(-.56, .16, .78)))), 22.));
            wood += V(.87, .578, .32) * .22 * exp(-sq((a - .79) * 17.));
            result += energy * wood;
            break;
        }
        if (h.m == STRAW) {
            float edge = exp(-sq((n.x + .481) * 8.7));
            V c = V(.018, .046, .043) * (.6 + .56 * co) + V(.061, .083, .074) * edge;
            if (h.uv.y > 2.557) c = V(.301, .419, .359);
            result += energy * c;
            break;
        }
        if (h.m == CROWN) {
            float az = atan2(p.x, p.z);
            float z = (p.y - s.H) / max(.012f, s.rise);
            P q = mix(P(az * .68, p.y - s.rise), p.xz, S(n.y, .19, .86));
            float diffuse = dot(n, normalize(V(-.54, .826, .19)));
            float rim = pow(1. - co, 3.);
            float cells = fBm(q * 78.);
            V beads = bubble(q, 46., 0., 0., .27, .256) + .76 * bubble(q, 128., 0., 0., .31, .286);
            float pits = S(ns(q * 97.), .762, .978);
            float scatter = .741 + .238 * diffuse + .16 * S(z, -.23, .61) + .032 * sin(5. * az + .78);
            V c = mix(V(.123, .111, .103), V(1.53, 1.47, 1.31), saturate(scatter - .42));
            c *= .84 + .47 * cells + .24 * rim - .32 * pits - .44 * beads.y + .27 * beads.x;
            c *= 1. - .26 * exp(-sq((p.y - s.H) * 38.));
            c += V(.49, .46, .37) * pow(saturate(n.y), 4.);
            c += V(.021, .044, .083) * S(az, .1, 1.68);
            c *= 1. - .44 * sq(S(az, -.18, 1.39)) - .29 * (1. - S(az, -1.39, -.97));
            c *= 1. - .32 * rim;
            c += .22 * S(ns(q * 179.), .704, .93);
            float large = ns(q * 47.);
            c *= 1. - .25 * S(large, .69, .971) * (.25 + .75 * ns(q * 152.));
            c *= .56 + .44 * S(z, 0., .298);
            float seat = length(p.xz - s.contact);
            c *= 1. - s.contactWeight *
                          (.52 * exp(-sq(seat / .078)) + .27 * exp(-sq(length(p.xz - s.contact - P(.078, -.029)) / .113)));
            c += .176 * s.contactWeight * exp(-sq((seat - .104) * 81.));
            c += .089 * exp(-sq((z - .163) * 53.)) * (.3 + .7 * ns(P(az * 19., z)));
            result += energy * c;
            break;
        }

        if (h.m >= STEEL && h.m <= SIEVE) {
            V q = h.uv;
            V r = reflect(d, n);
            float a = atan2(r.x, r.z), y = q.y, u = atan2(q.x, q.z);
            float grain = ns(P(u * 6., y * 811.)) - .5;
            // Tall studio panels and a dark flag down the centre of polished steel.
            float side = abs(a + .045);
            float light = .043 + .052 * (1. + r.y) + .52 * band(side, .27, 1.88, .21);
            light += .48 * exp(-sq((side - 1.13) * 2.2)) + .23 * exp(-sq((side - 2.57) * 4.));
            light *= 1. - .78 * band(a, -.338, .106, .104);
            light += .062 + .18 * exp(-sq((a + .423) * 18.)) + .40 * exp(-sq((a - 1.92) * 18.));
            light = mix(light, .49 + .27 * r.x + .26 * r.y, S(abs(r.y), .65, .99));
            light *= 1. - .24 * S(y, .335, .68) * (1. - S(y, .7, .81));
            light += .42 * pow(1. - co, 4.);
            V c = mix(V(.54, .68, .81), V(.96, .93, .86), S(r.y + .18 * sin(a), -.68, .75)) * light;
            c *= 1. + .102 * grain + .046 * (ns(P(11. * u, 25. * y)) - .5);
            if (h.m == STEEL) {
                float score = exp(-sq((y - 1.266) * 212.)) + exp(-sq((y - 1.098) * 224.));
                c *= 1. - .53 * score - .41 * exp(-sq((y - .972) * 61.));
                c += .122 * exp(-sq((y - 1.273) * 302.));
            }
            if (h.m == ROLLED) c = c * 1.05 + .067;
            if (h.m == BORE) {
                c = .023 + .18 * c;
                if (s.transfer && s.mat == Espresso) {
                    float wet = charge(s.clock - s.start, s);
                    float bounce = exp(-sq((q.x + .26) * 11.) - sq(q.z * 5.));
                    c = mix(c, V(.143, .046, .014), bounce * sqrt(wet));
                }
            }
            if (h.m == SIEVE) {
                // Two concentric rows on the recessed filter plate.
                float rho = length(q.xz);
                float ring = rho < .151 ? .101 : .202;
                float pitch = 2. * pi / (rho < .151 ? 7. : 14.);
                float phi = u - pitch * round(u / pitch);
                float rad = min(rho, length(P(rho * cos(phi) - ring, rho * sin(phi))));
                float hole = 1. - S(rad, .023, .027);
                c = (V(.083, .094, .108) + .23 * c) * (1. - .953 * hole);
                c += .14 * exp(-sq((rad - .029) * 432.)) * (.46 + .39 * sin(phi * 21.));
                c *= 1. - .79 * S(rho, .213, .282);
            }
            result += energy * c;
            break;
        }
        if (h.m == JIGGER || h.m == TRIM || h.m == TIN) {
            V v = reflect(d, n);
            float a = atan2(v.x, v.z + .00001), y = h.uv.y;
            float u = atan2(h.uv.x, h.uv.z + .00001);
            float brush = ns(P(6. * u, 711. * y)) - .5;
            float gloss = exp(-sq((a + .81) * 2.81)) + .55 * exp(-sq((a - 1.54) * 2.5));
            float window = band(a, -1.13, -.56, .084) + .63 * band(a, 1.26, 1.47, .067);
            float sheen = .041 + .12 * (1. + v.y) + .61 * gloss + .52 * window + .54 * exp(-sq((a + .441) * 34.));
            sheen *= 1. - .80 * band(a, .18, .56, .13) - .68 * band(a, -2.58, -1.82, .09);
            sheen += .54 * pow(1. - co, 4.) + .10 * sq(sin(3. * a));
            sheen = mix(sheen, .62 + .25 * v.x, S(abs(v.y), s.tin ? .79 : .908, s.tin ? .994 : .999));
            V steel = mix(V(.57, .69, .81), V(.98, .959, .894), S(v.y - .23 * sin(a), -.7, .42));
            V c = steel * sheen * (1. + .158 * brush + .037 * (ns(P(8. * u, 31. * y)) - .5));
            if (h.m == TIN) c = V(.014, .022, .024) + .075 * c;
            if (h.m == TRIM) c = c * 1.24 + .17;
            if (abs(n.y) > .96) c *= .68 + .58 * S(h.uv.x, -.31, .31);
            result += energy * c;
            break;
        }
        if (h.m == DROP) {
            float g = pow(saturate(dot(n, normalize(V(-.36, .54, .72)))), 13.);
            V color = s.profile == 0 ? V(1.86, .83, .13) : V(.79, .96, .54);
            V light = color * (.185 + 1.61 * pow(1. - co, 2.)) + V(2.9, 3., 2.7) * g;
            if (s.action == 12)
                light = pow(s.flow, V(3.7)) * (.37 + 1.74 * sq(1. - co)) + V(2.9, 3., 2.7) * g;
            else if (s.profile == 1)
                light = V(.81, .94, .46) * (.117 + .49 * sq(n.x)) +
                        V(1., 1., .86) * (g * 3. + 1.4 * pow(1. - co, 4.) + .47 * exp(-sq((n.x - .27) * 5.)));
            result += energy * light;
            break;
        }
        if (h.m == CITRUS || h.m == WEDGE) {
            V pigment = h.m == CITRUS ? rindColor(h.uv, n, s) : fruit(h.uv, n, s);
            if (s.profile == 1 && s.garnish > 0.) {
                float dipped = 1. - S(p.y, s.L - .025, s.L + .035);
                pigment *= mix(V(1.), V(.54, .72, .83), dipped);
                pigment += V(.68, .82, .67) * s.garnish * exp(-sq((p.y - s.L) * 81.));
                pigment += V(.93, 1., .77) * bubble(h.uv.xy, 21., 0., 0., .581, .228).x * dipped;
            }
            result += energy * pigment;
            break;
        }
        if (h.m == BEAN) {
            float seam = abs(h.uv.z + .1 * sin(h.uv.x * 4) + .044 * ns(h.uv.xz * 13.));
            float spec = pow(saturate(dot(n, normalize(V(-.45, 1, .14)))), 13.);
            float grain = ns(h.uv.xz * P(8, 24));
            float ridge = S(seam + grain * .038, .068, .198);
            V c =
                (V(.048, .009, .001) + V(.074, .017, .005) * n.y * grain + spec * V(1.7, .78, .27) * (.18 + 1.08 * grain)) *
                ridge;
            c += V(.18, .065, .008) * exp(-sq((seam - .198) * 19)) * grain;
            result += energy * c;
            break;
        }
        if (h.m == LIQ && s.interactive && s.foam > 0. && s.foam <= .29 && medium == 0) {
            float radial = length(p.xz) / max(.01f, innerRadius(p.y, s));
            V bead = bubble(p.xz, 30., 0., s.clock, .175, .226);
            float mist = s.foam * S(radial, .43, .99) * (.58 + .61 * bead.y);
            result += energy * (V(1.23, 1.07, .89) * mist + .22 * bead.x);
            energy *= 1. - mist;
        }
        if (h.m == FOAM) {
            V speck = bubble(p.xz, 13, 0, s.t * .03, .55, .253) * S(length(p.xz), .64, 1.15) +
                      bubble(p.xz + 6, 47, 0, 0., .23, .249);
            V crema = mix(V(.18, .05, .016), V(.82, .386, .134), s.foam * .7 + ns(p.xz * 9. + s.t * .08) * .28);
            float ro = length(p.xz);
            float milk = fBm(rot(p.xz, .54 * ro) * 8. + .019 * s.t);
            crema *= .45 + .128 * ns(p.xz * 167.) + .61 * milk + .281 * p.x;
            crema *= 1. - .21 * S(ro, .87, 1.2);
            crema += V(.28, .129, .033) * exp(-sq((ro - 1.157) * 57.)) * (.55 + milk);
            if (s.decor & 4)
                for (int j = 0; j < 3; j++) {
                    float age = beanAge(s.fruit, float(j));
                    float dist = length(p.xz - beanPos(age, float(j), s));
                    float wake = S(age, -.002, .05) * exp(-6.1 * max(0.f, age));
                    crema *= 1. - .78 * S(age, -.035, .056) * exp(-sq(dist / .135));
                    crema += V(.691, .44, .215) * wake * exp(-sq((dist - .128 - 1.14 * age) / .026));
                }
            crema *= 1 - .71 * speck.y;
            crema += V(.52, .29, .088) * speck.x;
            P pool = p.xz - P(s.jetX, s.jetZ);
            float radius = length(pool);
            float swirl = ns(rot(pool, 2.4 * radius - 1.3 * s.clock) * 13. + s.clock * .42);
            radius += .078 * (swirl - .52);
            float rings = sin(38. * radius - s.clock * 16. + ns(pool * 7.));
            crema *= 1. + s.impact * (.32 * rings * exp(-radius * 2.1) - .81 * exp(-sq(radius * 7.6)));
            crema += s.impact * V(.301, .166, .071) * exp(-sq((radius - .139) * 16.)) * (.18 + 1.54 * swirl);
            if (s.mat != Espresso && !(s.interactive && s.mat == Mixture && s.baseColor.r < .49 && s.foam > .36)) {
                V micro = bubble(p.xy + p.zz, 39., 0., 0., .12, .276);
                crema = V(1.14, 1.03, .85) * (.59 + .39 * milk + .17 * n.y + .21 * p.x - .41 * speck.y + .29 * speck.x -
                                              .35 * micro.y + .22 * micro.x);
            }
            result += energy * crema;
            break;
        }
        if (h.m == JET) {
            float z = h.uv.x, ph = h.uv.y, age = h.uv.z;
            float viscous = s.label == 6 ? 1. : 0.;
            float ripple = (sin(ph + .27 * sin(3. * ph)) + .55 * sin(1.97 * ph)) * (.18 - .142 * viscous);
            float k1 = z + .51 + ripple + .077 * sin(ph * 1.45);
            float k2 = z - .76 - .048 * sin(ph * 1.74);
            float rim =
                exp(-sq(k1 * 9.)) * (.5 + .51 * sin(ph * .83)) + .64 * exp(-sq(k2 * 14.)) * (.57 + .52 * cos(ph * .64));
            rim += .31 * exp(-sq((z - .15 + .2 * cos(ph)) * 15.)) * (1. + sin(ph * .73));
            float transmission = .51 + .328 * sq(z) + .232 * cos(4.3 * z + 2.74 * ripple) + .18 * cos(1.4 * ph + z * 3.);
            V c = s.flow * transmission;
            if (s.transfer && s.mat == Espresso) {

                c = mix(V(.245, .059, .006), V(.604, .228, .076),
                        .42 + .28 * sin(ph * .44) + .11 * sin(ph * 2. + z * 17.) + .1 * S(age, .12, .34));
                c *= .61 + .27 * z + .135 * sin(7. * z + ph * .23);
                c += V(.77, .396, .163) * rim * .81;
                c += V(.28, .128, .039) * S(ns(P(z * 8., ph * .4)), .57, .92);
                c *= .87 + .18 * sin(z * 7. + ph * .57) + .09 * sin(ph * 1.7 + 4. * z);
                c *= 1. - .78 * S(-age, .0, .088);
            } else {
                c += V(1.12, .93, .68) * rim * .25 + V(.47, .66, .71) * pow(1. - co, 5.);
                c += sky(reflect(d, n), p, s) * .019;
                if (s.label == 5) c += V(.093, .018, .002) * (.56 + .45 * sin(z * 4.1 + .7 * ph));
            }
            if (s.transfer && s.mat == Fizz) {
                float velvet = .67 + .18 * cos(ph * .67 + z * 3.48) + .61 * rim - .21 * z * z;
                c = V(1.07, .826, .567) * velvet;
            } else if (s.flow.b > .7 && k == 0 && s.label != 21 && s.label != 26 && s.label != 24 && s.label != 27) {
                float edge = S(abs(z), .45, .88);
                c = mix(V(.272, .368, .427), V(.037, .061, .078), edge) + V(.81, .88, .87) * rim;
            }
            if (k == 0 && s.tin && s.label == 4 && s.prep > 3.6) {
                result += energy * c * (.26 + .44 * sq(z));
                energy *= .39 - .28 * sq(z);
                o = p + d * .233;
                continue;
            }
            result += energy * c;
            break;
        }
        int next = medium;
        if (h.m == OUT) next = entering ? 1 : 0;
        if (h.m == IN) next = entering ? 1 : (wet ? 2 : 0);
        if (h.m == LIQ) next = entering ? 2 : 0;
        if (h.m == LIQ && inIce) {
            o = p + d * .001;
            continue;
        }
        float ior = medium == 1 ? 1.52 : medium == 2 ? 1.347 : 1.;
        float to = next == 1 ? 1.52 : next == 2 ? 1.347 : 1.;
        V refl = sky(reflect(d, n), p, s);
        if (h.m == ICE) {
            ior = entering ? (wet ? 1.347 : 1.) : 1.311;
            to = entering ? 1.311 : (wet ? 1.347 : 1.);
            next = entering ? medium : (wet ? 2 : 0);
            V uv = h.uv;
            P q = P(uv.x + .59 * uv.z, uv.y - .24 * uv.z);
            float f = fBm(q * 3.7);
            float edge = abs(uv.x) + abs(uv.y) + abs(uv.z) - min(abs(uv.x), min(abs(uv.y), abs(uv.z))) - 1.;
            float border = S(edge, .808, .983);
            P r = rot(q, .47);
            float slope = .018 * (ns(q * 19.) - .5) + .085 * (ns(q * 4.) - .5);
            float cleft = abs(r.y - .34 * r.x - .47 + slope);
            float vein = exp(-123. * cleft) * S(ns(q * 2.8), .35, .59);
            vein += exp(-177. * abs(r.x + .105 * r.y - .36 + slope * .5)) * S(r.y, .19, .53);
            vein += exp(-156. * abs(r.x + .44 * r.y - 1.19 + slope)) * S(r.y, -.15, .48);
            float striae = ns(r * P(20., 147.)) * .21 + ns(r * P(6., 61.)) * .27;
            float cloud = S(f, .381, .66) * (.064 + striae * .23);
            float chip = S(ns(q * 106), .858, .998) * .92;
            float frost = .004 + cloud * .41 + vein * .54 + chip + border * (.026 + .19 * striae);
            n = normalize(n + V(slope, .056 * (f - .5), .04 * (ns(q * 8) - .5)));
            V ray = reflect(d, n);
            V shine = sky(ray, p, s);
            float soft = exp(-sq((r.x + .36 + .27 * r.y) * 4.3));
            float jagged = ns(q * P(8, 17)) - .5;
            float caustic = exp(-sq((edge - .894 - .02 * jagged) * 61.)) * S(ns(q * 7.), .32, .83);
            if (s.profile == 1) shine *= V(.82, 1.12, 1.21);
            shine += V(.27, .49, .64) * soft;
            V clear = V(.67, .851, 1.);
            float v = s.mat == Rosso ? saturate(s.pigment / 30.) : 0.;
            float angle = saturate(dot(n, V(-.45, .83, .32)));
            float above = 1. - S(s.L - p.y, -.02, .064);
            V col = mix(clear, V(1.17, .36, .16), v * (1. - above));
            // Water fills the fissures in submerged chips. Let more of the
            // drink through them, leaving the exposed, colder facets frosty.
            float thaw = s.interactive && s.ice == 3 ? 1. - above : 0.;
            frost *= 1. - .52 * thaw;
            if (s.mat == Mixture && wet) {
                float w = 1. - S(p.y, s.B + (s.L - s.B) * s.layer - .126, s.B + (s.L - s.B) * s.layer + .126);
                if (s.interactive && s.layer == 0.) w = 0.;
                V tint = mix(s.baseColor, s.lowerColor, w);
                if (s.motion[337 - 40] > 0.) tint = teaWash(tint, p, s);
                float concentration = S(max(tint.x, max(tint.y, tint.z)) - min(tint.x, min(tint.y, tint.z)), .04, .44);
                col = mix(col, .11 + 1.09 * tint, max(.79 * concentration, .81 * thaw));
                energy *= mix(V(1.), .36 + .72 * tint, .25 * concentration);
                result += energy * col * .053 * concentration * (.43 + .54 * f);
            }
            float grain = fBm(P(r.x * 5.5, r.y * 9.) + slope);
            float whiteFade = smoothstep(.39, .69, grain);
            result += energy * col * (.059 * whiteFade + .46 * caustic + .039 * soft) * (.48 + .54 * above);
            if (s.profile == 1) {
                V side = mix(V(.056, .098, .131), V(.014, .036, .046), saturate(1. - n.y));
                result += energy * side * (.31 + .34 * grain + .59 * border) * (1. - .613 * thaw);
                energy *= mix(.82 + .12 * whiteFade, .899 + .072 * whiteFade, thaw);
            }
            V indirect = V(.09, .19, .39) * sq(angle) * (.046 + .27 * S(r.y, -.9, .92));
            indirect += .141 * V(1., .62, .36) * S(edge, .81, .886) * S(r.x, .12, .95);
            result += energy * (col * frost + indirect + shine * (.024 + .194 * border)) * (wet ? .58 : 1.);
            if (s.mat == Rosso && s.form == Rocks) {
                float focus = exp(-sq((p.y - .73 + .42 * p.x) * 7.));
                float rim = exp(-sq((edge - .93) * 16));
                float sheet = S(ns(q * 2.1), .22, .83);
                result += energy * v * V(1.46, .226, .021) * (.08 + sheet * .98) *
                          (rim * .34 + focus * .49 + border * .13 + (.145 * vein));
                if (wet && entering) energy *= V(.61, .36, .16) + (.29 * f);
            }
            energy *= 1. - min(.68f, frost * .75);
            energy *= 1. - (.36 - .161 * thaw) * saturate(.54 - n.y);
        } else if (!s.tin && h.m == OUT && k == 0) {
            if (p.y > .18 && p.y < s.H - .04 && (!s.stem || p.y > 1.78)) {
                P st = p.xy;
                float moves = S(s.t, 5.8, 6.7) * .061 + S(s.t, 10.7, 12.32) * .052;
                if (s.profile < 2)
                    for (int b = 0; b < 3; b++) {
                        float a = float(b);
                        P dest = P(s.R * (-.854 + .717 * a + .149 * sin(a * 2.6)),
                                   s.H * (.529 + .183 * sin(4.3 * a)) - (1. - .18 * a) * moves);
                        P delta = st - dest;
                        delta.x += .0019 * sin(28. * st.y) + .003 * sin(16. * st.y);
                        float crest = smoothstep(.0, .031, delta.y);
                        P off = delta / P(.017 - .014 * crest, .024 + .012 * crest) * (.87 + .34 * sin(a * 7.));
                        float radius = length(off);
                        float tail = exp(-sq(delta.x / .004)) * band(delta.y, .01, moves * (1. + .52 * a), .02);
                        energy *= 1. - s.wet * .53 * (1. - S(radius, .69, 1.01));
                        result += energy * s.wet *
                                  (.019 * tail + exp(-sq((radius - .88) * 8.)) * .22 +
                                   1.64 * exp(-sq(length(off - P(-.24, -.56)) / .29)) +
                                   .62 * exp(-sq(length(off - P(.39, .40)) / .26)));
                    }
                float chill = .046 + .61 * S(abs(p.x) / s.R, .39, .98) + .63 * exp(-sq((p.y - s.L) * 8.));
                V dew = (bubble(p.xy, 14, 0, s.t * .028, .865, .248) + bubble(p.xy + 2.3, 41, 0, 0., .917, .254)) * chill;
                result += energy * (dew.x * V(.98, .84, .63) + dew.z) * s.wet * .69;
                energy *= 1. - dew.y * s.wet * .47;
            }
        }
        if (!s.tin && h.m == OUT && entering && k == 0 && p.y > s.B && p.y < s.H) {
            float q = atan2(p.x, p.z);
            float hardness = exp(-sq((q + .698) * 233.)) + exp(-sq((q + .673) * 90.)) * .12;
            result += energy * V(.54, .78, 1.) * hardness * band(p.y, s.H * .794, s.H * .913, .067);
            float gleam = exp(-sq((q - .86) * 36.)) * exp(-sq((p.y - .35) * 4.5));
            result += energy * V(1.2, .62, .22) * gleam;
        }
        if (!s.tin && h.m == IN && p.y < s.H) {
            float men = exp(-sq(signedDepth * 171));
            if (s.mat == Mint && s.ice == 0 && s.L > s.B + .003 && p.z < 0. && p.y > s.B + .002) {
                float rim = exp(-sq(signedDepth * 103.));
                float border = exp(-sq((signedDepth - .012) * 79.));
                float weight = S(s.L - s.B, 0., .064);
                energy *= 1. - weight * (.59 * rim + .19 * border);
                result += energy * V(.84, .92, .69) * weight * .31 * exp(-sq((signedDepth + .013) * 166.));
            }
            if (!s.stem && s.L > s.B + .03)
                result += energy * V(1, .63, .29) * men * (.14 + .55 * pow(abs(sin(p.x * 7. + .26)), 11.));
        }
        if (h.m == IN && s.tall && s.cap == 2 && s.foam > 0. && signedDepth >= -.006 && signedDepth < .246) {
            // Rising foam pulls the edge of the cream up the inside of the glass.
            float a = .59 * atan2(p.x, p.z);
            float lift = s.rise / .917;
            float flow = .226 * lift + .031 * s.clock;
            float cloud = fBm(P(9. * a - .52 * flow, 10. * (p.y - flow)));
            float width = (.128 - .068 * lift + .033 * sin(2.6 * lift) + .071 * (cloud - .48)) * s.foam;
            float cover = 1. - S(signedDepth, width * .28, width + .041);
            P q = P(a + .013 * sin(32. * p.y - 17. * flow), p.y - flow);
            q += .013 * V(ns(q * 24.), ns(q * 13. + 5.), 0).xy;
            float pore = S(ns(q * 87.), .708, .986);
            float froth = .885 + .13 * cloud + .057 * ns(q * 202.) - .123 * pore;
            V milk = mix(V(.717, .659, .548), V(1.16, 1.11, 1.033), froth - .23);
            result += energy * milk * cover;
            energy *= 1. - cover;
            if (cover > .997) break;
        } else if (h.m == IN && !s.tin && s.cap != 2 && s.foam > 0. && p.y < s.L + .013 &&
                   p.y > s.L - ((s.mat == Espresso ? .074 : .132) + .022 * ns(p.xz * 12.)) * s.foam) {
            V f = bubble(p.xy, 33, 0, 0., .12, .384) + bubble(p.xy + 3, 76, 0, 0., .36, .21);
            result +=
                energy * (((s.mat == Espresso || (s.interactive && s.mat == Mixture && s.baseColor.r < .49 && s.foam > .36)) ? V(.466, .204, .051)
                                                                                                  : V(1.14, 1.03, .88)) *
                              (.88 - .39 * f.y) * (.72 + .32 * ns(p.xy * 207)) +
                          .18 * f.x);
            break;
        }
        if (!s.tin && h.m == OUT && k == 0) {
            float r = atan2(p.x, p.z);
            float line = r + .013 * sin(4. * p.y + .71 * r) + .006 * sin(8. * p.y);
            float block = band(line, -1.017, -.676, .004) * (.59 + .41 * ns(P(r * 17., p.y * 3.)));
            float window =
                block * (band(p.y, s.H * .528, s.H * .824, .014) + .58 * band(p.y, s.H * .841, s.H * .935, .005));
            float reflection = exp(-sq((line + .895) * 211.)) * band(p.y, s.H * .26, s.H * .92, .043);
            float ridge = exp(-sq((line - 1.193) * 119.)) * band(p.y, .31, s.H * .674, .092);
            float glint = exp(-sq((line + .523) * 94.)) * band(p.y, s.H * .718, s.H * .892, .038);
            float strip = band(line, .719, .841, .012) * (.71 + .29 * sin(3. * p.y));
            energy *= 1. - .26 * strip - .49 * band(line, -1.121, -1.071, .018);
            result += energy * V(.92, 1.14, 1.37) * (.078 * window + 1.62 * reflection + .81 * ridge + .53 * glint);
            float slit = band(line, -.733, -.691, .008) * band(p.y, s.H * .443, s.H * .734, .045);
            float facet = band(line, .985, 1.034, .009) * band(p.y, s.H * .77, s.H * .957, .031);
            float flash = band(line, -1.176, -1.078, .012) * band(p.y, s.H * .671, s.H * .761, .004);
            result += energy * V(2.14, 2.18, 2.27) * (slit + facet + flash);
            if (s.stem && p.y < s.B - .031) {
                float wa = atan2(p.x, p.z);
                result +=
                    energy * V(1.32, 1.42, 1.69) * (.19 + .79 * exp(-sq((wa + .354) * 8.8))) * band(p.y, .15, 1.26, .027);
                result += energy * V(.621, .776, .872) * exp(-sq((r + .43) * 10.));
                energy *= 1. - .64 * band(r, .15, .56, .021);
            }
            if (p.y > s.B && p.y < s.H) {
                float edge = exp(-sq((abs(r) - 1.32) * 37));
                result += energy * edge * V(.76, .615, .425) * (.05 + .28 * saturate(sin(p.y * 9.)));
                energy *= 1. - .24 * exp(-sq((abs(r) - 1.154) * 12.));
            }
            float lit = pow(abs(sin(4 * r + .27)), 16.);
            float lip = exp(-sq((s.H - p.y) * 206));
            float a0 = exp(-sq((r + .88 + .002 * sin(6 * p.y)) * 149.));
            float a1 = exp(-sq((r - 1.21) * 96.));
            float face = saturate((.75 - .36 * p.y) + .47 * cos(4.3 * p.y + r * 2.));
            result += energy * (V(1.23, .64, .22) * a1 * face + V(.37, .77, 1.39) * a0 * pow(1.02 - face, 4.f));
            if (s.stem && p.y > 1.56 && s.mat == Espresso) {
                result += energy * V(.076, .016, .001) * exp(-sq((p.y - 1.77) * 6.7)) * (.6 + .4 * cos(5 * r));
                result += energy * V(.412, .154, .008) * exp(-sq((p.y - s.L + .087) * 67.)) * .7;
            }
            if (s.stem && p.y < 1.60 && s.mat == Espresso) result += energy * V(1, .44, .13) * .24 * exp(-sq((p.y - 1.53) * 24));
            {
                energy *= 1. - .82 * pow(1. - co, 1.55);
                if (s.stem && p.y < 1.58 && p.y > .13) energy *= .22 + .53 * co;
                if (p.y < s.H - .02 && p.y > .15 && co < .35) energy *= .70;
                if (s.profile == 1 && p.y < s.L)
                    energy *= s.interactive && s.ice == 3 ? V(.994, .999, .971) : V(.83, .95, 1.);
            }
            if (!s.stem && p.y > .13 && p.y < s.B + .023)
                result += energy * V(.17, .176, .149) * sq(sin(14 * r)) * exp(-sq((p.y - s.B) * 86.));

            if (p.y < .26 && !s.stem) {
                float gy = saturate(p.y / .26);
                float red = s.mat == Rosso ? saturate(s.pigment / 30.) : 0.;
                float z = abs(r);
                float flute = exp(-sq((p.y - .063 + .024 * cos(4.9 * r)) * 167.));
                result += energy * V(1.12, .701, .34) * flute * (.27 + .61 * sq(sin(9.9 * r + .032)));
                result += energy * V(.44, .36, .231) * exp(-sq((p.y - .096 + .061 * cos(r * 2.84)) * 92.)) *
                          exp(-sq((abs(r) - .937) * 8.6));
                float foot = exp(-sq((p.y - .042 - .032 * sin(r * 2. + .5)) * 134));
                float banding = exp(-sq((p.y - .082 - .058 * sq(sin(r * 1.12))) * 46));
                float windows = S(sin(8. * r + 2.8 * gy), -.51, .59);
                V transmitted = mix(V(.087, .135, .157), V(.81, .028, .002), red);
                float arc = exp(-sq((p.y - .168 + .055 * cos(r * 2.89)) * 83));
                float mask = (1. - S(p.y, .162, .222)) * (1. - S(z, 1.11, 1.40));
                result += energy *
                          (transmitted * (.14 + .68 * windows) * (.2 + .48 * arc + .58 * gy) +
                           V(.75, .56, .285) * (foot * (.19 + .76 * windows) + .36 * banding * sq(sin(4. * r))) +
                           V(.28, .38, .52) * exp(-sq((z - .85) * 18.)) * .39) *
                          mask;
                energy *= 1. - .59 * mask;
            }
            result += energy * V(1, .83, .56) * lip * (.035 + 1.67 * lit);
        }
        if (h.m == ICE && s.form == Rocks && s.mat == Rosso) {
            float v = saturate(s.pigment / 30.);
            result += energy * v * V(1.69, .26, .014) * (.046 + .48 * pow(1. - co, 3.f)) * exp(-sq((p.y - .85) * 3.3)) *
                      (.63 + .47 * cos(6 * p.x));
        }
        float fr = sq((ior - to) / (ior + to));
        fr += (1. - fr) * pow(1. - co, 5.f);
        V nd = refract(d, n, ior / to);
        if (dot(nd, nd) < .01) {
            d = reflect(d, n);
            result += energy * .039 * refl;
            energy *= .95;
        } else {
            result += energy * fr * refl;
            energy *= 1. - fr;
            if (h.m == ICE) inIce = entering;
            if (h.m == OUT || h.m == IN) inIce = false;
            medium = next;
            d = normalize(nd);
        }
        throughSurface = h.m == LIQ && entering && medium == 2;
        if (max(energy.x, max(energy.y, energy.z)) < .008) break;
        o = p + .00044 * d;
    }
    return result;
}
// The tripod is selected once per vessel. No action, clock or shot is
// allowed to change its projection, including the finished illustration.

#pragma mark - Exposure

V tripod(constant float *par) {
    // The workbench shares its camera with the finger hit test. The film
    // and press retain their own constant-folded optics, including the
    // narrow Collins shot used to leave room for a raised foam head.
    if (par[3] > .5) return V(par[329], par[330], par[331]);
    int form = int(par[2]), cap = int(par[22]);
    if (form == Martini) return V(4.53, 2.495, .385);
    if (form == NickAndNora) return V(4.15, 2.414, .337);
    if (form == Flute) return V(4.41, 2.527, .234);
    if (form == Shot) return V(3.46, 1.93, .354);
    if (form == EspressoCup) return V(2.68, 1.486, .345);
    if (form == Rocks) return V(3.67, 2.065, .333);
    if (form == Coupe || form == Shaker) return V(4.54, 2.43, .394);
    if (form == Wine) return V(4.37, 2.51, .279);
    if (form == Highball && cap == 2) return V(3.99, 2.28, .365);
    return V(4.11, 2.365, .294);
}
V render(P uv, thread Scene &s, thread float &groundCount) {
    V rig = tripod(s.motion - 40);
    float scale = rig.x, high = rig.y, view = rig.z, follow = -s.dock;
    V o = V(follow, high + view * 14, 14), target = V(follow, high, 0);
    V f = normalize(target - o);
    V d = normalize(14. * f + V(uv.x, -f.z * uv.y, f.y * uv.y) * scale);
    V col = trace(o, d, s, groundCount);
    col = max(0.f, col);
    col = col * (2.51 * col + .03) / (col * (2.43 * col + .59) + .14);
    return pow(saturate(col), V(.54));
}
kernel void atelierTrace(device uchar4 *out [[buffer(0)]], constant float *par [[buffer(1)]],
                         device const uchar *plates [[buffer(2)]], uint2 id [[thread_position_in_grid]]) {
    float w = par[0], h = par[1], t = par[4];
    int ss = clamp(int(par[5]), 1, 2);
    P pix = P(id);
    // Open the sides on shorter films. A fixed height keeps tools and
    // glasses on the same tripod while the bottle enters from offscreen.
    float frame = min(w, .75 * h);
    P uv = (pix + .5 - .5 * P(w, h)) / frame;
    uv.y = -uv.y;
    V sum = V(0);
    float groundCount = 0.;
    for (int i = 0; i < ss; i++)
        for (int j = 0; j < ss; j++) {
            float motion = ((i * ss + j + .5) / float(ss * ss) - .5) * .004;
            Scene instant = setup(par, max(0.f, t + motion));
            instant.plates = plates;
            sum += render(uv + ((P(i, j) + .5) / float(ss) - .5) / frame, instant, groundCount);
        }
    V c = sum / float(ss * ss);
    uint n = id.x + id.y * uint(w);
    out[n] = uchar4(uchar3(saturate(c.bgr) * 255. + .5), uchar(255. * groundCount / float(ss * ss) + .5));
}

#pragma mark - Paper and wash

V px(device uchar4 *image, P p, int w, int h) {
    int2 ix = clamp(int2(p), int2(0), int2(w - 1, h - 1));
    return float3(image[ix.y * w + ix.x].bgr) / 255.;
}
float lum(V c) {
    return dot(c, V(.24, .64, .12));
}
// Wet-in-wet underpainting. Pigment separation follows large correlated
// patches. Grain, pen pressure and the broken edge are anchored to the paper.
float toothAt(P v) {
    return .5 * ns(rot(v, .14) * P(548, 166)) + .32 * ns(rot(v, -.075) * P(206, 840)) + .18 * ns(v * 928.);
}
float splashes(P uv, float seed, float r) {
    P cell = floor(uv * r);
    P center = P(hash(cell + seed), hash(cell + seed + 42.)) * .67 + .15;
    P d = (fract(uv * r) - center);
    float size = .021 + .144 * pow(hash(cell + 53. + seed), 3.);
    float l = length(d * P(1.21, 1.)) * (.83 + .29 * ns(uv * 370.));
    return (1. - S(l, size - .011, size + .012)) * S(hash(cell + 118. + seed), .62, .93);
}
float pigmentPool(P p, float density, float tooth) {
    float d = length(p) + .48 * (fBm(p * 2.51) - .51) + .184 * (ns(p * 13.5) - .57) + .079 * (tooth - .48);
    float edge = exp(-sq((d - .88) * 34.));
    return saturate((1. - S(d, .822, 1.03)) * (.52 + .38 * density) + .25 * edge);
}
kernel void atelierPaint(texture2d<float, access::write> dest [[texture(0)]], constant float *par [[buffer(1)]],
                         device uchar4 *raw [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
    float w = par[0], h = par[1];
    int mat = int(par[27]);

    float frame = min(w, .75 * h);
    P pix = P(id), uv = (pix + .5 - .5 * P(w, h)) / frame;
    uv.y = -uv.y;
    P paper = uv + P(.17 * mat, .63);
    float fibre = toothAt(paper), fleck = hash(pix);
    float wash = fBm(paper * 12.4);
    float drag = ns(rot(paper, .41) * P(37., 564.) + wash * 1.7);
    float tide = ns(paper * 38. + .63 * wash + fibre * .18);
    float scale = frame / 900.;
    float damp = 1.75;
    P tremor = P(fBm(paper * 29.), fBm(paper * 33. + 7.1)) - .5;
    P bend = P(ns(paper * 104. + 12.), ns(paper * 96.)) - .5;
    P offset = scale * damp * (3.1 * tremor + .79 * bend + .63 * (fibre - .5));
    P q = pix + .5 + offset;
    V original = px(raw, pix + .5, w, h);
    V c = mix(original, px(raw, q, w, h), .69);
    float lum0 = lum(c);
    float ground = float(raw[id.y * uint(w) + id.x].a) / 255.;
    float width = max(1.f, scale * 1.38);
    P dx = P(width, 0), dy = dx.yx;
    V a = px(raw, q + dx, w, h), b = px(raw, q - dx, w, h), e = px(raw, q + dy, w, h), f = px(raw, q - dy, w, h);
    P grad = P(lum(a - b), lum(e - f));
    float edge = length(grad);
    P tangent = normalize(P(grad.y, -grad.x) + .002);
    P across = tangent.yx * P(-1, 1);
    V bleed = V(0), wet = V(0);
    float mass = 0.;
    for (int j = 0; j < 11; j++) {
        float step = float(j - 5);
        P ofs = (tangent * step + across * (hash(P(j, 2.1)) - .5) * 3.6) * scale * damp;
        V t = px(raw, q + ofs, w, h);
        float k = 1. / (1. + dot(t - c, t - c) * 13.);
        wet += t * k;
        mass += k;
        bleed += t;
    }
    wet /= mass;
    bleed /= 11.;
    float lobes = .57 * wash + .31 * tide + .12 * fibre;
    float spread = (.28 + lobes * .64);
    c = mix(c, wet, spread);
    float chroma = max(c.x, max(c.y, c.z)) - min(c.x, min(c.y, c.z));
    float grain = (fibre - .5) * .124 + (fleck - .5) * .035 + .046 * (drag - .5);
    float soft = lum(bleed) - lum0;
    float pooled = abs(lum(wet) - lum0);
    float tooth = ns(paper * 138. + wash * 2.8);
    float carbon = S(.91 * fibre + .46 * wash + .32 * tooth, .52, 1.19);
    float brush = ns(rot(paper, .56) * P(35., 257.) + 1.06 * wash);
    float crust = exp(-sq((wash + .086 * tide + .037 * fibre - .57) * 39.));
    float halo = saturate((.91 * edge + 1.27 * max(0.f, soft) + .52 * pooled - .048) * 1.61);
    float value = lum(c);
    float banded = (floor(7. * value) + S(fract(value * 7.), .29, .71)) / 7.;
    c += .41 * (banded - value);
    float pen = saturate(halo * (.09 + 1.71 * carbon + .29 * tooth));
    P penPt = q + scale * (1.6 * tremor + .92 * bend);
    P dpen = P(max(.84f, scale * 1.19), 0);
    int2 border = int2(w - 1, h - 1);
    int2 left = clamp(int2(penPt - dpen), int2(0), border), right = clamp(int2(penPt + dpen), int2(0), border);
    int2 up = clamp(int2(penPt - dpen.yx), int2(0), border), down = clamp(int2(penPt + dpen.yx), int2(0), border);
    float outline = length(P(float(raw[left.y * uint(w) + left.x].a) - float(raw[right.y * uint(w) + right.x].a),
                             float(raw[up.y * uint(w) + up.x].a) - float(raw[down.y * uint(w) + down.x].a))) /
                    255.;
    float stroke = saturate(outline) * S(.54 * tooth + .48 * wash + .47 * brush, .472, .991);
    pen = max(pen, stroke * .63);
    P penDrift = scale * (7. * tremor + 2.5 * bend + P(1.1, -.3));
    P point = q + penDrift;
    float loose = abs(lum(px(raw, point + dx, w, h) - px(raw, point - dx, w, h))) +
                  abs(lum(px(raw, point + dy, w, h) - px(raw, point - dy, w, h)));
    float ghost = S(loose, .17, .6) * (.22 + .47 * tide) * S(drag, .36, .81);
    float hatch = ns(rot(paper, .74) * P(9, 449) + wash * 1.17);
    float shine = S(lum0, .727, .94) * S(edge + pooled, .039, .32);
    V stock = V(.989, .98, .948);
    V ink = V(.095, .162, .149);
    V color = mat == Spritz ? V(.909, .283, .066) : mat == Mint ? V(.248, .514, .254) : V(.27, .545, .56);
    V contrast = mat == Spritz ? V(.256, .468, .444) : mat == Mint ? V(.765, .648, .105) : V(.822, .533, .216);
    if (mat == Rosso) {
        color = V(.77, .202, .075);
        contrast = V(.902, .418, .117);
    }
    if (mat == Sunrise) {
        color = V(1.0, .641, .038);
        contrast = V(.856, .153, .093);
    }
    if (mat == Mixture) {
        V tint = mix(V(par[35], par[36], par[37]), V(par[305], par[306], par[307]), .46 * S(par[23], 0., .15));
        color = mix(tint, V(.251, .598, .589), S(lum(tint), .66, .95));
        contrast = mix(V(.841, .421, .115), V(.379, .536, .417), S(tint.r - tint.b, -.15, .39));
        if (par[3] > .5) {
            float split = S(par[23], .0, .086);
            color = mix(color, V(par[35], par[36], par[37]), .92 * split);
            contrast = mix(contrast, V(par[305], par[306], par[307]), .901 * split);
            color = mix(color, V(.359, .616, .247), .614 * par[28] * par[324] * S(lum(tint), .661, .911));
        }
    }
    if (mat == Espresso) {
        color = V(.524, .292, .142);
        contrast = V(.394, .566, .517);
    }
    // A repeatable brush posture belongs to each recipe. It must never be
    // tied to the ticking clock or ingredients that change during a pour.
    float variation = mat == Mixture ? par[314] : 0.;
    float seed = float(mat) * .167 + variation * 4.38;
    P space = uv;
    if (mat == Rosso || variation > .5) space.x = -space.x;
    if (variation > .0) {
        space.xy += P(.063, .076) * sin(P(23.1, 13.8) * variation);
        space = rot(space, .427 * sin(variation * 25.13));
    }
    V rig = tripod(par);
    float base = -rig.y / (sqrt(1. + sq(rig.z)) * rig.x);
    base /= 1. - base * rig.z * rig.x / 14.;
    // Time from the start of the final resting shot. Advance across shot
    // boundaries in seconds, never reset on a new pose. Fibres stay still.
    float age = par[304] + .42;
    float framed = S(age, .0, 1.9);
    float reach = length((space - P(.015, base + .044)) * P(.94, .78));
    float arrival = 1.54 * reach + .126 * (tide - .46) + .12 * (tooth - .5);
    float poolAge = age - arrival;
    float bloom = S(poolAge, 0., .94);
    float front = S(poolAge, .025, .213) * (1. - S(poolAge, .24, .76));
    float accent = S(poolAge, .25, 1.18);
    float beads = S(poolAge, .44 + .34 * brush, .82 + .34 * brush);
    float p1 = pigmentPool(rot(space - P(mat == Spritz ? -.231 : -.159, mat == Fizz   ? .179
                                                                   : mat == Mint ? -.119
                                                                   : mat == Rosso ? -.251
                                                                   : mat == Sunrise ? -.052
                                                                              : -.113),
                               mat == Mint ? -.83 : .31) *
                               P(mat == Spritz ? 4.92 : 3.47, mat == Fizz ? 2.4 : 3.87),
                           wash, tooth);
    float p2 = pigmentPool(rot(space - P(.19, mat == Spritz ? -.136 : -.372), -.43) * P(4.69, 5.38), tide, brush);
    float p3 = pigmentPool(rot(space - P(mat == Fizz ? .074 : .184, mat == Fizz   ? .303
                                                                 : mat == Mint ? .153
                                                                 : mat == Rosso ? -.014
                                                                            : .061),
                               .84) *
                               P(mat == Fizz ? 4.23 : 6.83, mat == Fizz ? 2.99 : 3.99),
                           wash, fibre);
    float splash = splashes(paper, seed, 9.8) + splashes(paper + .038, seed + 1., 24.6) +
                   .87 * splashes(paper, seed + 9., 48.1) + .95 * splashes(paper.yx, seed + 6., 17.2);
    float side = exp(-sq((space.x + .266) * 6.) - sq((space.y + .261) * 3.76)) +
                 .7 * exp(-sq((space.x - .274) * 9.) - sq((space.y - .13) * 3.96));
    float mist = (bloom + front * .39) * (.614 + .51 * tide);
    V page = stock;
    {
        page -= mist * (p1 * (1. - color) * .286 + p2 * (1. - contrast) * (.10 + .22 * accent) +
                        p3 * (1. - color) * (.116 + .139 * beads));
        page -= side * splash * beads * mix(1. - color, 1. - ink, brush) * .68;
        float glow = exp(-sq((reach - .39) * 5.5)) * (.44 * bloom + .56 * front);
        page += V(.052, .021, -.069) * glow;
        // Two brief glints at the dry edge. Never touch the glass silhouette.
        for (int j = 0; j < 2; j++) {
            float blink = age - (j == 0 ? 1.26 : 1.78);
            P star = abs(space - P(j == 0 ? -.328 : .289, base + (j == 0 ? .465 : .295)));
            float u = exp(-sq(blink * 3.94));
            float trace =
                exp(-53. * length(star)) + .82 * exp(-410. * min(star.x, star.y) - 47. * length(star) / (u + .024));
            page += u * V(.34, .20, -.165) * trace;
        }
        page += grain * .57 + (wash - .5) * .034;
    }
    // Painterly cast shadow and short table strokes.
    space = uv - P(par[38] / rig.x, 0.);
    P g = rot(P(space.x - .046, space.y - base), -.086);
    float d0 = length(g * P(3.03, 17.2)) + .43 * (wash - .52) + .23 * (tide - .48) + .094 * (tooth - .51);
    float puddle = (1. - S(d0, .56, 1.21)) * (.54 + .52 * hatch) + .32 * exp(-sq((d0 - .964) * 18.));
    float under = exp(-sq((space.y - base) * 88.) - sq(space.x * 5.43));
    float shadow = (int(par[8]) == 7 ? .04 : .46 + .54 * framed) * (.38 * puddle + .28 * under);
    page = mix(page, ink, saturate(shadow));
    {
        V dye = mix(V(lum(c)), c, 1.09);
        dye = mix(dye, dye * V(1.04, .994, .927), .15);
        float water = clamp(.384 + .82 * (lobes - .52) + .134 * brush - .29 * chroma, .011, .69);
        dye = mix(dye, stock, water);
        dye -= max(0.f, soft) * .32 * (1. - color);
        dye -= (1. - dye) * ((.189 + .138 * chroma) * crust + .32 * (.47 - wash) + .074 * (.46 - hatch));
        dye += grain * (.57 + .49 * (1. - value));
        float fog = ground * S(value, .13, .74);
        c = mix(dye, page, saturate(fog * 1.08));
        c = mix(c, stock, shine * .75);
        c = mix(c, ink, saturate(pen * .78 + ghost * .36) * (1. - shine * .51));
        c += S(lum0, .83, .97) * .078 * brush;
        float stain = pow(1. - saturate(value), .68);
        float scratch = ns(rot(paper, .71) * P(10., 433.) + wash * 6.);
        c = mix(c, ink, stain * S(scratch, .71, .96) * .19 * (1. - ground));
        c = mix(c, ink, ghost * .32 + pen * .135);
        c = mix(c, ink, stroke * (mat == Fizz ? .51 : .65));
        c = mix(c, stock, S(lum0, .856, .98) * S(brush, .33, .74) * (.51 + .48 * S(halo, .04, .35)) * (1. - ground));
    }
#if defined(ATELIER_PLATE)
    // Offline menu portraits retain the same warm, textured stock as the
    // original twelve. The live stage and shares use transparent pigment.
    bool tallMint = (int(par[20]) & 8) && (int(par[2]) == Highball || int(par[2]) == Collins);
    float centerY = -.167 + (tallMint ? 22. / w : 0.);
    float margin = (1. - S(abs(uv.x), .38, .49)) * (1. - S(abs(uv.y - centerY), .408, .49));
    dest.write(float4(saturate(mix(stock, c, max(1.f - ground, margin))), 1.), id);
#else
    // The pigment pool is cut by the grain, never by a rectangular decal.
    float fade = (1. - S(abs(uv.x), .391, .498)) * (1. - S(abs(uv.y), .575, .66));
    float effect = fade * (saturate(shadow) + .34 * mist * (p1 + p2 + p3) + .72 * side * splash * beads);
    float alpha = saturate(1. - ground + effect + .91 * stroke + .48 * pen + .34 * ghost);
    float4 tint = float4(clamp(c - stock * (1. - alpha), 0.f, alpha), alpha);
    if (par[320] > .5 || par[3] > .5) {
        // The coverage channel distinguishes transmitted dry glass (.63)
        // from paint, liquid and ice (.065) or untouched paper (1).
        float glass = S(ground, .2, .55) * (1. - S(ground, .74, .936));
        float graze = S(edge, .08, .53);
        float toothColor = S(1. - lum0, .12, .56);
        float gleam = .7 * shine + .33 * graze + .51 * stroke + .16 * ghost;
        float clearAlpha = saturate(.089 + .42 * toothColor + .01 * hatch + .049 * brush + gleam);
        V cold = mix(V(.701, .811, .838), V(1., .968, .866), saturate(gleam * .87 + .36 * toothColor + .3 * wash));
        float4 transmission = float4(cold * clearAlpha, clearAlpha);
        if (par[320] < .5) {
            // The illustrated shoreline is drawn behind the Metal canvas.
            // Retain its horizon between ink edges and white streaks.
            float opacity = saturate(.17 + .89 * toothColor + .095 * brush + .028 * hatch + .72 * gleam);
            transmission = float4(clamp(c - stock * (1. - opacity), 0.f, opacity), opacity);
        }
        tint = mix(tint, transmission, glass);
    }
    // In an embedded film a tall tool can pass behind the title. Only
    // soften ink that actually crosses the upper edge. A nearby, intact
    // spoon tip, leaf or straw keeps its full silhouette.
    if ((par[3] < .5 || w > frame + 1.) && pix.y < frame * .099 && tint.a > .0) {
        float contact = 0.;
        for (int i = -4; i <= 4; i++) {
            float reach = float(i) * (.475 * pix.y + .55);
            int x = clamp(int(pix.x + reach), 0, int(w) - 1);
            float coverage = 1. - float(raw[x].a) / 255.;
            contact = max(contact, coverage * (1. - .043 * abs(float(i))));
        }
        float brushEnd = .065 + .033 * (tide - .5) + .019 * (fibre - .5) + .014 * (brush - .5);
        float opacity = S(pix.y / frame, .002, brushEnd);
        tint *= mix(1., opacity, S(contact, .063, .739));
    }
    dest.write(tint, id);
#endif
}
