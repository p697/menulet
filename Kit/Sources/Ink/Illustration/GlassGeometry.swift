import Catalog
import SwiftUI

/// An ellipse used for rims, liquid surfaces and feet (glasses are drawn in a gentle three-quarter view).
struct Ellipse {
    var center: CGPoint
    var rx: CGFloat
    var ry: CGFloat

    var path: Path { Path(ellipseIn: CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2)) }

    func point(at angle: CGFloat) -> CGPoint {
        CGPoint(x: center.x + cos(angle) * rx, y: center.y + sin(angle) * ry)
    }
}

/// Line drawing and liquid container for one glass, in a 100 × 140 design space (ground at y ≈ 134).
struct GlassGeometry {
    /// Ink strokes; each is drawn as an independent pen stroke.
    var strokes: [Path]
    /// Closed interior that holds liquid.
    var bowl: Path
    var rim: Ellipse
    /// Lowest and highest y the liquid can occupy.
    var liquidBottom: CGFloat
    var liquidTop: CGFloat
    /// Metal/ceramic vessels hide the liquid; only the surface shows.
    var opaqueBody: (path: Path, color: String)?
    /// Extra decorative strokes drawn lighter (facets, hammered dots, tiki face).
    var details: [Path] = []

    /// Physical interior for preparation. Opaque serving artwork exposes only the mouth;
    /// that shallow visible ellipse must never become the particle container.
    var preparation: GlassGeometry {
        guard let body = opaqueBody else { return self }
        var result = self
        let bounds = body.path.boundingRect
        let bottom = bounds.maxY - 9
        let halfWidth = min(rim.rx - 3, bounds.width * 0.35)
        result.bowl = Path { p in
            p.move(to: CGPoint(x: rim.center.x - rim.rx + 2, y: rim.center.y))
            p.addLine(to: CGPoint(x: rim.center.x - halfWidth, y: bottom - 3))
            p.addQuadCurve(to: CGPoint(x: rim.center.x + halfWidth, y: bottom - 3),
                           control: CGPoint(x: rim.center.x, y: bottom + 3))
            p.addLine(to: CGPoint(x: rim.center.x + rim.rx - 2, y: rim.center.y))
            p.closeSubpath()
        }
        result.liquidBottom = bottom
        result.liquidTop = rim.center.y
        return result
    }

    /// Horizontal extent of the bowl at height `y`, by sampling its outline.
    func width(at y: CGFloat) -> (minX: CGFloat, maxX: CGFloat)? {
        var minX = CGFloat.greatestFiniteMagnitude, maxX = -CGFloat.greatestFiniteMagnitude
        for subpath in InkGeometry.polylines(of: bowl, spacing: 0.5) {
            let points = subpath.points
            for i in 1..<points.count {
                let a = points[i - 1], b = points[i]
                guard (a.y - y) * (b.y - y) <= 0, a.y != b.y else { continue }
                let x = a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)
                minX = min(minX, x)
                maxX = max(maxX, x)
            }
        }
        return minX <= maxX ? (minX, maxX) : nil
    }
}

extension GlassGeometry {
    static func make(_ glass: Glassware) -> GlassGeometry {
        switch glass {
        case .coupe: coupe
        case .martini: martini
        case .nickAndNora: nickAndNora
        case .rocks: rocks
        case .highball: tumbler(rimY: 22, top: 27, bottom: 31, height: 132)
        case .collins: tumbler(rimY: 12, top: 31, bottom: 33, height: 134)
        case .copperMug: copperMug
        case .wine: wine
        case .flute: flute
        case .hurricane: hurricane
        case .tiki: tiki
        case .shot: shot
        case .margarita: margarita
        case .snifter: snifter
        case .irishCoffee: irishCoffee
        case .julep: julep
        case .teacup: teacup
        }
    }

    private static func stem(from top: CGFloat, to bottom: CGFloat, footRx: CGFloat = 21) -> [Path] {
        var left = Path()
        left.move(to: CGPoint(x: 48.4, y: top))
        left.addCurve(to: CGPoint(x: 48.8, y: bottom - 3), control1: CGPoint(x: 49.2, y: top + 14), control2: CGPoint(x: 48.6, y: bottom - 18))
        var right = Path()
        right.move(to: CGPoint(x: 51.6, y: top))
        right.addCurve(to: CGPoint(x: 51.2, y: bottom - 3), control1: CGPoint(x: 50.8, y: top + 14), control2: CGPoint(x: 51.4, y: bottom - 18))
        var foot = Path()
        foot.move(to: CGPoint(x: 48.8, y: bottom - 3))
        foot.addQuadCurve(to: CGPoint(x: 50 - footRx, y: bottom + 1), control: CGPoint(x: 44, y: bottom))
        foot.addQuadCurve(to: CGPoint(x: 50 + footRx, y: bottom + 1), control: CGPoint(x: 50, y: bottom + 6.5))
        foot.addQuadCurve(to: CGPoint(x: 51.2, y: bottom - 3), control: CGPoint(x: 56, y: bottom))
        return [left, right, foot]
    }

    static var coupe: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 34), rx: 37, ry: 4.6)
        var bowl = Path()
        bowl.move(to: CGPoint(x: 13, y: 34))
        bowl.addCurve(to: CGPoint(x: 50, y: 66), control1: CGPoint(x: 15, y: 56), control2: CGPoint(x: 34, y: 66))
        bowl.addCurve(to: CGPoint(x: 87, y: 34), control1: CGPoint(x: 66, y: 66), control2: CGPoint(x: 85, y: 56))
        var inner = bowl
        inner.closeSubpath()
        return GlassGeometry(strokes: [rim.path, bowl] + stem(from: 65.5, to: 128), bowl: inner, rim: rim,
                             liquidBottom: 66, liquidTop: 34)
    }

    static var martini: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 26), rx: 39, ry: 4.4)
        var left = Path()
        left.move(to: CGPoint(x: 11, y: 26))
        left.addLine(to: CGPoint(x: 48.5, y: 74))
        var right = Path()
        right.move(to: CGPoint(x: 89, y: 26))
        right.addLine(to: CGPoint(x: 51.5, y: 74))
        var bowl = Path()
        bowl.move(to: CGPoint(x: 11, y: 26))
        bowl.addLine(to: CGPoint(x: 50, y: 75))
        bowl.addLine(to: CGPoint(x: 89, y: 26))
        bowl.closeSubpath()
        return GlassGeometry(strokes: [rim.path, left, right] + stem(from: 73, to: 128), bowl: bowl, rim: rim,
                             liquidBottom: 74, liquidTop: 26)
    }

    static var nickAndNora: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 28), rx: 25, ry: 3.6)
        var bowl = Path()
        bowl.move(to: CGPoint(x: 25, y: 28))
        bowl.addCurve(to: CGPoint(x: 50, y: 72), control1: CGPoint(x: 22, y: 52), control2: CGPoint(x: 33, y: 72))
        bowl.addCurve(to: CGPoint(x: 75, y: 28), control1: CGPoint(x: 67, y: 72), control2: CGPoint(x: 78, y: 52))
        var inner = bowl
        inner.closeSubpath()
        return GlassGeometry(strokes: [rim.path, bowl] + stem(from: 71.5, to: 128, footRx: 19), bowl: inner, rim: rim,
                             liquidBottom: 72, liquidTop: 28)
    }

    static var rocks: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 60), rx: 31, ry: 4.4)
        var left = Path()
        left.move(to: CGPoint(x: 19, y: 60))
        left.addLine(to: CGPoint(x: 22.5, y: 129))
        var right = Path()
        right.move(to: CGPoint(x: 81, y: 60))
        right.addLine(to: CGPoint(x: 77.5, y: 129))
        var base = Path()
        base.move(to: CGPoint(x: 22.5, y: 129))
        base.addQuadCurve(to: CGPoint(x: 77.5, y: 129), control: CGPoint(x: 50, y: 135))
        var floor = Path()
        floor.move(to: CGPoint(x: 23.5, y: 118))
        floor.addQuadCurve(to: CGPoint(x: 76.5, y: 118), control: CGPoint(x: 50, y: 124))
        var bowl = Path()
        bowl.move(to: CGPoint(x: 19.6, y: 60))
        bowl.addLine(to: CGPoint(x: 23.2, y: 118.5))
        bowl.addQuadCurve(to: CGPoint(x: 76.8, y: 118.5), control: CGPoint(x: 50, y: 124))
        bowl.addLine(to: CGPoint(x: 80.4, y: 60))
        bowl.closeSubpath()
        return GlassGeometry(strokes: [rim.path, left, right, base], bowl: bowl, rim: rim,
                             liquidBottom: 121, liquidTop: 60, details: [floor])
    }

    static func tumbler(rimY: CGFloat, top: CGFloat, bottom: CGFloat, height: CGFloat) -> GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: rimY), rx: 50 - top, ry: 3.8)
        var left = Path()
        left.move(to: CGPoint(x: top, y: rimY))
        left.addLine(to: CGPoint(x: bottom, y: height - 2))
        var right = Path()
        right.move(to: CGPoint(x: 100 - top, y: rimY))
        right.addLine(to: CGPoint(x: 100 - bottom, y: height - 2))
        var base = Path()
        base.move(to: CGPoint(x: bottom, y: height - 2))
        base.addQuadCurve(to: CGPoint(x: 100 - bottom, y: height - 2), control: CGPoint(x: 50, y: height + 4))
        var floor = Path()
        floor.move(to: CGPoint(x: bottom + 0.6, y: height - 12))
        floor.addQuadCurve(to: CGPoint(x: 100 - bottom - 0.6, y: height - 12), control: CGPoint(x: 50, y: height - 7))
        var bowl = Path()
        bowl.move(to: CGPoint(x: top + 0.5, y: rimY))
        bowl.addLine(to: CGPoint(x: bottom + 0.4, y: height - 11.5))
        bowl.addQuadCurve(to: CGPoint(x: 100 - bottom - 0.4, y: height - 11.5), control: CGPoint(x: 50, y: height - 6.5))
        bowl.addLine(to: CGPoint(x: 100 - top - 0.5, y: rimY))
        bowl.closeSubpath()
        return GlassGeometry(strokes: [rim.path, left, right, base], bowl: bowl, rim: rim,
                             liquidBottom: height - 9, liquidTop: rimY, details: [floor])
    }

    static var copperMug: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 46, y: 48), rx: 27, ry: 4.2)
        var body = Path()
        body.move(to: CGPoint(x: 19, y: 48))
        body.addCurve(to: CGPoint(x: 23, y: 128), control1: CGPoint(x: 17, y: 80), control2: CGPoint(x: 19, y: 112))
        body.addQuadCurve(to: CGPoint(x: 69, y: 128), control: CGPoint(x: 46, y: 135))
        body.addCurve(to: CGPoint(x: 73, y: 48), control1: CGPoint(x: 73, y: 112), control2: CGPoint(x: 75, y: 80))
        var handle = Path()
        handle.move(to: CGPoint(x: 73, y: 62))
        handle.addCurve(to: CGPoint(x: 72, y: 108), control1: CGPoint(x: 96, y: 60), control2: CGPoint(x: 96, y: 110))
        var handleInner = Path()
        handleInner.move(to: CGPoint(x: 73.5, y: 70))
        handleInner.addCurve(to: CGPoint(x: 73, y: 100), control1: CGPoint(x: 88, y: 70), control2: CGPoint(x: 88, y: 100))
        var fill = body
        fill.closeSubpath()
        var dents: [Path] = []
        var random = InkRandom(seed: 41)
        for _ in 0..<9 {
            let x = random.value(26...66), y = random.value(62...120)
            var dent = Path()
            dent.move(to: CGPoint(x: x, y: y))
            dent.addQuadCurve(to: CGPoint(x: x + 5, y: y + 0.5), control: CGPoint(x: x + 2.5, y: y - 1.8))
            dents.append(dent)
        }
        let bowl = Ellipse(center: rim.center, rx: rim.rx - 1, ry: rim.ry - 0.6).path
        return GlassGeometry(strokes: [rim.path, body, handle, handleInner], bowl: bowl, rim: rim,
                             liquidBottom: 49, liquidTop: 47, opaqueBody: (fill, "#C4703D"), details: dents)
    }

    static var wine: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 18), rx: 20, ry: 3.2)
        var bowl = Path()
        bowl.move(to: CGPoint(x: 30, y: 18))
        bowl.addCurve(to: CGPoint(x: 50, y: 76), control1: CGPoint(x: 18, y: 48), control2: CGPoint(x: 26, y: 76))
        bowl.addCurve(to: CGPoint(x: 70, y: 18), control1: CGPoint(x: 74, y: 76), control2: CGPoint(x: 82, y: 48))
        var inner = bowl
        inner.closeSubpath()
        return GlassGeometry(strokes: [rim.path, bowl] + stem(from: 75.5, to: 128), bowl: inner, rim: rim,
                             liquidBottom: 76, liquidTop: 18)
    }

    static var flute: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 10), rx: 12.5, ry: 2.4)
        var bowl = Path()
        bowl.move(to: CGPoint(x: 37.5, y: 10))
        bowl.addCurve(to: CGPoint(x: 50, y: 84), control1: CGPoint(x: 35, y: 50), control2: CGPoint(x: 40, y: 84))
        bowl.addCurve(to: CGPoint(x: 62.5, y: 10), control1: CGPoint(x: 60, y: 84), control2: CGPoint(x: 65, y: 50))
        var inner = bowl
        inner.closeSubpath()
        return GlassGeometry(strokes: [rim.path, bowl] + stem(from: 83.5, to: 128, footRx: 17), bowl: inner, rim: rim,
                             liquidBottom: 84, liquidTop: 10)
    }

    static var hurricane: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 10), rx: 21, ry: 3.4)
        var left = Path()
        left.move(to: CGPoint(x: 29, y: 10))
        left.addCurve(to: CGPoint(x: 35, y: 52), control1: CGPoint(x: 26, y: 26), control2: CGPoint(x: 37, y: 38))
        left.addCurve(to: CGPoint(x: 48, y: 104), control1: CGPoint(x: 31, y: 70), control2: CGPoint(x: 26, y: 100))
        var right = Path()
        right.move(to: CGPoint(x: 71, y: 10))
        right.addCurve(to: CGPoint(x: 65, y: 52), control1: CGPoint(x: 74, y: 26), control2: CGPoint(x: 63, y: 38))
        right.addCurve(to: CGPoint(x: 52, y: 104), control1: CGPoint(x: 69, y: 70), control2: CGPoint(x: 74, y: 100))
        var bowl = left
        bowl.addLine(to: CGPoint(x: 52, y: 104))
        bowl.addCurve(to: CGPoint(x: 65, y: 52), control1: CGPoint(x: 74, y: 100), control2: CGPoint(x: 69, y: 70))
        bowl.addCurve(to: CGPoint(x: 71, y: 10), control1: CGPoint(x: 63, y: 38), control2: CGPoint(x: 74, y: 26))
        bowl.closeSubpath()
        return GlassGeometry(strokes: [rim.path, left, right] + stem(from: 103, to: 128, footRx: 18), bowl: bowl, rim: rim,
                             liquidBottom: 103, liquidTop: 10)
    }

    static var tiki: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 22), rx: 25, ry: 4)
        var body = Path()
        body.move(to: CGPoint(x: 25, y: 22))
        body.addCurve(to: CGPoint(x: 28, y: 128), control1: CGPoint(x: 23, y: 60), control2: CGPoint(x: 29, y: 96))
        body.addQuadCurve(to: CGPoint(x: 72, y: 128), control: CGPoint(x: 50, y: 134))
        body.addCurve(to: CGPoint(x: 75, y: 22), control1: CGPoint(x: 71, y: 96), control2: CGPoint(x: 77, y: 60))
        var fill = body
        fill.closeSubpath()
        var brow = Path()
        brow.move(to: CGPoint(x: 31, y: 52))
        brow.addQuadCurve(to: CGPoint(x: 69, y: 52), control: CGPoint(x: 50, y: 44))
        var eyes = Path()
        eyes.addEllipse(in: CGRect(x: 35, y: 58, width: 10, height: 7))
        eyes.addEllipse(in: CGRect(x: 55, y: 58, width: 10, height: 7))
        var nose = Path()
        nose.move(to: CGPoint(x: 50, y: 60))
        nose.addQuadCurve(to: CGPoint(x: 45, y: 84), control: CGPoint(x: 42, y: 78))
        nose.addQuadCurve(to: CGPoint(x: 56, y: 84), control: CGPoint(x: 50, y: 88))
        var mouth = Path()
        mouth.addRoundedRect(in: CGRect(x: 36, y: 94, width: 28, height: 12), cornerSize: CGSize(width: 4, height: 4))
        mouth.move(to: CGPoint(x: 43, y: 94))
        mouth.addLine(to: CGPoint(x: 43, y: 106))
        mouth.move(to: CGPoint(x: 50, y: 94))
        mouth.addLine(to: CGPoint(x: 50, y: 106))
        mouth.move(to: CGPoint(x: 57, y: 94))
        mouth.addLine(to: CGPoint(x: 57, y: 106))
        // Carved bands round the mug, above the brow and below the mouth, curving with the body.
        func band(_ y: CGFloat, inset: CGFloat) -> Path {
            Path { p in
                p.move(to: CGPoint(x: 25 + inset, y: y))
                p.addQuadCurve(to: CGPoint(x: 75 - inset, y: y), control: CGPoint(x: 50, y: y + 5))
            }
        }
        let bowl = Ellipse(center: rim.center, rx: rim.rx - 1, ry: rim.ry - 0.6).path
        return GlassGeometry(strokes: [rim.path, body], bowl: bowl, rim: rim, liquidBottom: 23, liquidTop: 21,
                             opaqueBody: (fill, "#3E8E7E"),
                             details: [band(31, inset: 0.5), band(35, inset: 0.6), brow, eyes, nose, mouth,
                                       band(114, inset: 2.6), band(118, inset: 2.9)])
    }

    static var shot: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 80), rx: 15, ry: 2.6)
        var left = Path()
        left.move(to: CGPoint(x: 35, y: 80))
        left.addLine(to: CGPoint(x: 38, y: 129))
        var right = Path()
        right.move(to: CGPoint(x: 65, y: 80))
        right.addLine(to: CGPoint(x: 62, y: 129))
        var base = Path()
        base.move(to: CGPoint(x: 38, y: 129))
        base.addQuadCurve(to: CGPoint(x: 62, y: 129), control: CGPoint(x: 50, y: 133))
        var bowl = Path()
        bowl.move(to: CGPoint(x: 35.5, y: 80))
        bowl.addLine(to: CGPoint(x: 37.8, y: 117))
        bowl.addQuadCurve(to: CGPoint(x: 62.2, y: 117), control: CGPoint(x: 50, y: 121))
        bowl.addLine(to: CGPoint(x: 64.5, y: 80))
        bowl.closeSubpath()
        var floor = Path()
        floor.move(to: CGPoint(x: 38, y: 117))
        floor.addQuadCurve(to: CGPoint(x: 62, y: 117), control: CGPoint(x: 50, y: 121))
        return GlassGeometry(strokes: [rim.path, left, right, base], bowl: bowl, rim: rim,
                             liquidBottom: 119, liquidTop: 80, details: [floor])
    }

    static var margarita: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 30), rx: 41, ry: 4.6)
        var bowl = Path()
        bowl.move(to: CGPoint(x: 9, y: 30))
        bowl.addCurve(to: CGPoint(x: 36, y: 48), control1: CGPoint(x: 12, y: 42), control2: CGPoint(x: 24, y: 47))
        bowl.addCurve(to: CGPoint(x: 50, y: 70), control1: CGPoint(x: 34, y: 60), control2: CGPoint(x: 42, y: 70))
        bowl.addCurve(to: CGPoint(x: 64, y: 48), control1: CGPoint(x: 58, y: 70), control2: CGPoint(x: 66, y: 60))
        bowl.addCurve(to: CGPoint(x: 91, y: 30), control1: CGPoint(x: 76, y: 47), control2: CGPoint(x: 88, y: 42))
        var inner = bowl
        inner.closeSubpath()
        return GlassGeometry(strokes: [rim.path, bowl] + stem(from: 69.5, to: 128), bowl: inner, rim: rim,
                             liquidBottom: 70, liquidTop: 30)
    }

    static var snifter: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 46), rx: 16, ry: 2.8)
        var bowl = Path()
        bowl.move(to: CGPoint(x: 34, y: 46))
        bowl.addCurve(to: CGPoint(x: 50, y: 108), control1: CGPoint(x: 14, y: 70), control2: CGPoint(x: 20, y: 108))
        bowl.addCurve(to: CGPoint(x: 66, y: 46), control1: CGPoint(x: 80, y: 108), control2: CGPoint(x: 86, y: 70))
        var inner = bowl
        inner.closeSubpath()
        return GlassGeometry(strokes: [rim.path, bowl] + stem(from: 107.5, to: 128, footRx: 20), bowl: inner, rim: rim,
                             liquidBottom: 108, liquidTop: 46)
    }

    static var irishCoffee: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 47, y: 18), rx: 21, ry: 3.4)
        var body = Path()
        body.move(to: CGPoint(x: 26, y: 18))
        body.addCurve(to: CGPoint(x: 47, y: 96), control1: CGPoint(x: 25, y: 70), control2: CGPoint(x: 30, y: 96))
        body.addCurve(to: CGPoint(x: 68, y: 18), control1: CGPoint(x: 64, y: 96), control2: CGPoint(x: 69, y: 70))
        var handle = Path()
        handle.move(to: CGPoint(x: 68, y: 30))
        handle.addCurve(to: CGPoint(x: 66, y: 70), control1: CGPoint(x: 88, y: 30), control2: CGPoint(x: 86, y: 70))
        var inner = body
        inner.closeSubpath()
        var stemPaths = stem(from: 95.5, to: 128, footRx: 18)
        stemPaths = stemPaths.map { $0.applying(CGAffineTransform(translationX: -3, y: 0)) }
        return GlassGeometry(strokes: [rim.path, body, handle] + stemPaths, bowl: inner, rim: rim,
                             liquidBottom: 96, liquidTop: 18)
    }

    static var julep: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 45), rx: 29, ry: 5)
        let body = Path { p in
            p.move(to: CGPoint(x: 21, y: 45))
            p.addCurve(to: CGPoint(x: 30, y: 119), control1: CGPoint(x: 23, y: 76), control2: CGPoint(x: 26, y: 106))
            p.addQuadCurve(to: CGPoint(x: 70, y: 119), control: CGPoint(x: 50, y: 126))
            p.addCurve(to: CGPoint(x: 79, y: 45), control1: CGPoint(x: 74, y: 106), control2: CGPoint(x: 77, y: 76))
        }
        var fill = body; fill.closeSubpath()
        let foot = Path { p in
            p.move(to: CGPoint(x: 30, y: 118))
            p.addQuadCurve(to: CGPoint(x: 27, y: 125), control: CGPoint(x: 30, y: 122))
            p.addQuadCurve(to: CGPoint(x: 73, y: 125), control: CGPoint(x: 50, y: 133))
            p.addQuadCurve(to: CGPoint(x: 70, y: 118), control: CGPoint(x: 70, y: 122))
        }
        let lip = Path { p in
            p.move(to: CGPoint(x: 21, y: 47))
            p.addCurve(to: CGPoint(x: 79, y: 47), control1: CGPoint(x: 25, y: 54), control2: CGPoint(x: 75, y: 54))
        }
        let bowl = Ellipse(center: rim.center, rx: rim.rx - 1, ry: rim.ry - 0.6).path
        return GlassGeometry(strokes: [rim.path, body, foot], bowl: bowl, rim: rim,
                             liquidBottom: 46, liquidTop: 44,
                             opaqueBody: (fill, "#CCD0CB"), details: [lip])
    }

    /// A small tea bowl: wider than it is deep, on a low, narrow foot ring.
    static var teacup: GlassGeometry {
        let rim = Ellipse(center: CGPoint(x: 50, y: 88), rx: 31, ry: 4.6)
        var bowl = Path()
        bowl.move(to: CGPoint(x: 19, y: 88))
        bowl.addCurve(to: CGPoint(x: 40, y: 127), control1: CGPoint(x: 19.5, y: 106), control2: CGPoint(x: 26, y: 124.5))
        bowl.addLine(to: CGPoint(x: 60, y: 127))
        bowl.addCurve(to: CGPoint(x: 81, y: 88), control1: CGPoint(x: 74, y: 124.5), control2: CGPoint(x: 80.5, y: 106))
        var foot = Path()
        foot.move(to: CGPoint(x: 40.5, y: 127))
        foot.addLine(to: CGPoint(x: 41.2, y: 130))
        foot.addQuadCurve(to: CGPoint(x: 58.8, y: 130), control: CGPoint(x: 50, y: 131.6))
        foot.addLine(to: CGPoint(x: 59.5, y: 127))
        var fill = bowl
        fill.closeSubpath()
        // The porcelain's thickness at the near lip, not a band painted across the bowl.
        var lip = Path()
        lip.move(to: CGPoint(x: 21.5, y: 89))
        lip.addCurve(to: CGPoint(x: 78.5, y: 89), control1: CGPoint(x: 27, y: 94.3), control2: CGPoint(x: 73, y: 94.3))
        let surface = Ellipse(center: rim.center, rx: rim.rx - 1, ry: rim.ry - 0.6).path
        return GlassGeometry(strokes: [rim.path, bowl, foot], bowl: surface, rim: rim, liquidBottom: 89, liquidTop: 87,
                             opaqueBody: (fill, "#F4F1EA"), details: [lip])
    }
}
