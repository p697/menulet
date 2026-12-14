import Catalog
import Engine
import Ink
import SwiftUI

/// An illustrated scale for the tasting break. The beam turns on one pin.
/// Both hangers stay vertical as their suspension points follow the beam.
struct TasteBalance: View {
    let taste: FollowPlan.Taste
    let recipe: Recipe
    let verdict: TasteFix.Verdict?
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tilt: Double {
        switch verdict {
        case .tooSour, .tooStrong: -10
        case .tooSweet: 10
        case .justRight, nil: 0
        }
    }

    private var strong: Bool {
        verdict == .tooStrong || !taste.fixes.contains { $0.verdict == .tooSweet }
    }

    private var acid: String {
        for fix in taste.fixes where fix.verdict == .tooSweet {
            if case .add(let id, _) = fix.remedy, let motif = CoastArt.motif(id.rawValue) { return motif }
        }
        return "i13"
    }

    private var sweet: String {
        for fix in taste.fixes where fix.verdict == .tooSour {
            if case .add("honey_syrup", _) = fix.remedy { return "i29" }
        }
        return "tool-sugarCube"
    }

    var body: some View {
        let radians = tilt * .pi / 180
        let dx = 88 * cos(radians)
        let dy = 88 * sin(radians)
        let spirit = recipe.base.flatMap { CoastArt.motif($0.rawValue) } ?? "i1"
        ZStack {
            ColorWash(hex: "#D7AD64", seed: 4502, flecked: true)
                .frame(width: 198, height: 146)
                .scaleEffect(x: 1.24, y: 0.39)
                .opacity(0.50)
                .offset(x: 8, y: 64)
            stand
            beam.rotationEffect(.degrees(tilt), anchor: UnitPoint(x: 0.5, y: 42.0 / 164))
            pivot.position(x: 129, y: 42)
            pan(strong ? L10n.tr("烈") : L10n.tr("酸"), art: strong ? spirit : acid, seed: 53)
                .position(x: 129 - dx, y: 42 - dy + 47)
            pan(strong ? L10n.tr("淡") : L10n.tr("甜"), art: strong ? "i19" : sweet, seed: 54)
                .position(x: 129 + dx, y: 42 + dy + 47)
        }
        .frame(width: 258, height: 164)
        .animation(reduceMotion ? nil : .spring(duration: 0.72, bounce: 0.29), value: verdict)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var brass: Color { Color(hex: theme.isNight ? "#DEB46A" : "#AC7931") }

    private var stand: some View {
        let metal = brass, outline = theme.ink, tick = theme.accent
        return Canvas { ctx, _ in
            func ellipse(_ rect: CGRect, _ color: Color) {
                let shape = Path(ellipseIn: rect)
                ctx.fill(shape, with: .color(color))
                ctx.stroke(shape, with: .color(outline.opacity(0.88)), lineWidth: 1)
            }
            let shadow = Path(ellipseIn: CGRect(x: 86, y: 146, width: 99, height: 13))
            ctx.fill(shadow, with: .color(outline.opacity(0.09)))
            ellipse(.init(x: 90, y: 139, width: 78, height: 14), metal.opacity(0.85))
            ellipse(.init(x: 94, y: 135, width: 70, height: 13), metal.opacity(0.54))
            ellipse(.init(x: 112, y: 135, width: 34, height: 7), metal)
            let stem = Path { p in
                p.move(to: .init(x: 119, y: 138))
                p.addQuadCurve(to: .init(x: 126, y: 53), control: .init(x: 126, y: 109))
                p.addLine(to: .init(x: 132, y: 53))
                p.addQuadCurve(to: .init(x: 139, y: 138), control: .init(x: 132, y: 109))
                p.closeSubpath()
            }
            ctx.fill(stem, with: .linearGradient(.init(colors: [metal, .init(hex: "#FFF0BE"), metal, metal.opacity(0.38)]),
                                               startPoint: .init(x: 121, y: 0), endPoint: .init(x: 138, y: 0)))
            ctx.stroke(stem, with: .color(outline), lineWidth: 1)
            for y: CGFloat in [52, 55, 122, 125] {
                ellipse(.init(x: y < 60 ? 122 : 118, y: y, width: y < 60 ? 14 : 22, height: 3), metal)
            }
            let graduation = Path { p in
                p.addArc(center: .init(x: 129, y: 42), radius: 35,
                         startAngle: .degrees(-119), endAngle: .degrees(-61), clockwise: false)
            }
            ctx.stroke(graduation, with: .color(outline.opacity(0.64)), lineWidth: 0.72)
            for i in -4...4 {
                let a = Double(i) * 0.121
                func point(_ radius: Double) -> CGPoint {
                    .init(x: 129 + sin(a) * radius, y: 42 - cos(a) * radius)
                }
                let line = Path { p in p.move(to: point(35)); p.addLine(to: point(i.isMultiple(of: 2) ? 29 : 32)) }
                ctx.stroke(line, with: .color(i == 0 ? tick : outline.opacity(0.57)), lineWidth: 1)
            }
        }
    }

    private var beam: some View {
        let metal = brass
        return ZStack {
            InkLine(pen: Pen(width: 2.8, wobble: 0.35, wavelength: 44, taper: 3), seed: 51) { _ in
                Path { p in
                    p.move(to: .init(x: 41, y: 42))
                    p.addLine(to: .init(x: 217, y: 42))
                }
            }
            InkLine(seed: 52, color: metal) { _ in
                Path { p in
                    p.move(to: .init(x: 41, y: 41))
                    p.addQuadCurve(to: .init(x: 129, y: 38), control: .init(x: 106, y: 40))
                    p.addQuadCurve(to: .init(x: 217, y: 41), control: .init(x: 152, y: 40))
                }
            }
            Path { p in
                p.move(to: .init(x: 127, y: 39))
                p.addLine(to: .init(x: 129, y: 15))
                p.addLine(to: .init(x: 131, y: 39))
                p.closeSubpath()
            }.fill(theme.accent)
            ForEach([41, 217], id: \.self) { x in
                Circle().fill(metal).overlay(Circle().stroke(theme.ink, lineWidth: 1))
                    .frame(width: 6, height: 6).position(x: CGFloat(x), y: 42)
            }
        }
    }

    private var pivot: some View {
        Circle().fill(brass).overlay(Circle().stroke(theme.ink, lineWidth: 1.2))
            .frame(width: 14, height: 14).overlay(Circle().fill(theme.paper).frame(width: 5))
    }

    private func pan(_ label: String, art: String, seed: UInt64) -> some View {
        let bowl = Path { p in
            p.move(to: .init(x: 4, y: 56))
            p.addQuadCurve(to: .init(x: 76, y: 56), control: .init(x: 40, y: 79))
            p.addQuadCurve(to: .init(x: 4, y: 56), control: .init(x: 40, y: 59))
        }
        return ZStack {
            InkLine(pen: Pen(width: 1, wobble: 0.24, wavelength: 30, taper: 1), seed: seed, color: theme.ink) { _ in
                Path { p in
                    p.move(to: .init(x: 9, y: 57))
                    p.addLine(to: .init(x: 34, y: 6))
                    p.addQuadCurve(to: .init(x: 46, y: 6), control: .init(x: 40, y: -6))
                    p.addLine(to: .init(x: 71, y: 57))
                }
            }
            FolioPlate(art)
                .frame(width: 43, height: 43)
                .position(x: 40, y: art == "tool-sugarCube" ? 40 : 39)
                .id(art)
                .transition(.opacity)
            bowl.fill(.linearGradient(colors: [.init(hex: "#FFF3BC"), brass, .init(hex: "#724421")],
                                           startPoint: .init(x: 0.5, y: 0.59), endPoint: .init(x: 0.5, y: 0.73)))
            InkLine(pen: Pen(width: 0.53, wobble: 0.3, wavelength: 4, taper: 1, overshoot: 0),
                    seed: seed + 8, color: theme.ink.opacity(0.53)) { _ in
                Path { p in
                    for i in -8...8 {
                        let x = CGFloat(i) * 3
                        p.move(to: .init(x: 40 + x, y: 59))
                        p.addLine(to: .init(x: 42 + x, y: 67 - x * x / 105))
                    }
                }
            }
            bowl.stroke(theme.ink, lineWidth: 1.1)
            Text(label).font(InkFont.caption(15))
                .foregroundStyle(theme.inkSoft)
                .lineLimit(1).minimumScaleFactor(0.68)
                .frame(width: 80)
                .position(x: 40, y: 82)
                .contentTransition(.opacity)
        }
        .frame(width: 80, height: 94)
    }
}
