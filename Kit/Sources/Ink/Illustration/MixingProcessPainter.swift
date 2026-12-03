import Catalog
import SwiftUI

/// Small process props share the counter's ink and contact scale. Long kitchen waits are shown
/// explicitly as compressed time; they never masquerade as a three-second cooking instruction.
struct MixingProcessPainter {
    let theme: InkTheme
    private func line(_ p: Path, in c: inout GraphicsContext) {
        c.ink(p, pen: Pen(width: 0.9, wobble: 0.25), color: theme.inkSoft, seed: 2520)
    }
    func whisk(in c: inout GraphicsContext) {
        let handle = Path(roundedRect: CGRect(x: -4, y: -99, width: 8, height: 55), cornerRadius: 3)
        c.fill(handle, with: .color(theme.paperShade))
        line(handle, in: &c)
        for i in 0..<4 {
            var loop = Path()
            loop.move(to: CGPoint(x: -2, y: -44))
            loop.addCurve(
                to: CGPoint(x: 2, y: -44), control1: CGPoint(x: -22 + Double(i) * 5, y: 13),
                control2: CGPoint(x: 22 - Double(i) * 5, y: 13))
            line(loop, in: &c)
        }
    }
    func fineStrainer(in c: inout GraphicsContext) {
        var mesh = Path()
        mesh.move(to: CGPoint(x: -23, y: 0))
        mesh.addQuadCurve(to: CGPoint(x: 23, y: 0), control: CGPoint(x: 0, y: 31))
        mesh.closeSubpath()
        c.fill(mesh, with: .color(theme.shine.opacity(0.12)))
        line(mesh, in: &c)
        for i in -3...3 {
            let x = Double(i) * 5
            var wire = Path()
            wire.move(to: CGPoint(x: x, y: 0))
            wire.addLine(to: CGPoint(x: x * 0.52, y: 12))
            line(wire, in: &c)
        }
        for y in [4.0, 8, 12] {
            var wire = Path()
            wire.move(to: CGPoint(x: -18 + y * 0.5, y: y))
            wire.addLine(to: CGPoint(x: 18 - y * 0.5, y: y))
            c.stroke(wire, with: .color(theme.inkSoft.opacity(0.4)), lineWidth: 0.4)
        }
        var handle = Path()
        handle.move(to: CGPoint(x: 23, y: 0))
        handle.addLine(to: CGPoint(x: 60, y: -4))
        handle.addQuadCurve(to: CGPoint(x: 60, y: 1), control: CGPoint(x: 65, y: -1))
        handle.addLine(to: CGPoint(x: 23, y: 4))
        line(handle, in: &c)
    }
    func rimDish(at point: CGPoint, progress: Double, in c: inout GraphicsContext) {
        var local = c
        local.translateBy(x: point.x, y: point.y)
        let dish = Path(ellipseIn: CGRect(x: -49, y: -6, width: 98, height: 12))
        local.fill(dish, with: .color(theme.paperShade.opacity(0.6)))
        line(dish, in: &local)
        for i in 0..<55 {
            let angle = Double(i) * 2.4
            let r = 18 + Double(i % 5) * 5
            let p = CGPoint(x: cos(angle) * r, y: sin(angle) * r * 0.11)
            local.fill(
                Path(ellipseIn: CGRect(x: p.x, y: p.y, width: 1.5, height: 1)),
                with: .color(theme.inkFaint.opacity(0.7)))
        }
    }
    func chill(at center: CGPoint, progress: Double, warm: Bool, in c: inout GraphicsContext) {
        var local = c
        local.opacity *= sin(progress * .pi)
        if warm {
            for i in 0..<3 {
                var p = Path()
                p.move(to: CGPoint(x: center.x + Double(i - 1) * 12, y: center.y))
                p.addQuadCurve(
                    to: CGPoint(x: center.x + Double(i - 1) * 12 + 3, y: center.y - 24),
                    control: CGPoint(x: center.x + Double(i - 1) * 12 - 7, y: center.y - 12))
                line(p, in: &local)
            }
        } else {
            for i in 0..<4 {
                let x = center.x + Double(i % 2 == 0 ? -1 : 1) * 31
                let y = center.y + Double(i / 2) * 22
                var p = Path()
                p.move(to: CGPoint(x: x - 4, y: y))
                p.addLine(to: CGPoint(x: x + 4, y: y))
                p.move(to: CGPoint(x: x, y: y - 4))
                p.addLine(to: CGPoint(x: x, y: y + 4))
                line(p, in: &local)
            }
        }
    }
    func clock(at point: CGPoint, progress: Double, in c: inout GraphicsContext) {
        var local = c
        local.translateBy(x: point.x, y: point.y)
        local.opacity *= min(1, progress * 7) * min(1, (1 - progress) * 7)
        let face = Path(ellipseIn: CGRect(x: -17, y: -17, width: 34, height: 34))
        local.fill(face, with: .color(theme.illustrationPaper.color))
        line(face, in: &local)
        var hands = Path()
        hands.move(to: CGPoint(x: -6, y: -6))
        hands.addLine(to: .zero)
        hands.addLine(to: CGPoint(x: sin(progress * .pi * 4) * 12, y: -cos(progress * .pi * 4) * 12))
        line(hands, in: &local)
        for i in 0..<12 {
            let a = Double(i) * .pi / 6
            local.fill(
                Path(ellipseIn: CGRect(x: sin(a) * 14 - 0.5, y: -cos(a) * 14 - 0.5, width: 1, height: 1)),
                with: .color(theme.inkSoft))
        }
    }
    func preparation(
        _ technique: PreparationProgram.Technique, progress: Double, time: Double, in c: inout GraphicsContext
    ) {
        var local = c
        local.translateBy(x: 178, y: 188)
        local.opacity *= min(1, progress * 7) * min(1, (1 - progress) * 7)
        switch technique {
        case .whipCream, .whipEggWhite:
            var bowl = Path()
            bowl.move(to: CGPoint(x: -29, y: 15))
            bowl.addQuadCurve(to: CGPoint(x: 29, y: 15), control: CGPoint(x: 0, y: 65))
            line(bowl, in: &local)
            local.translateBy(x: sin(time * 18) * 7, y: 20)
            local.scaleBy(x: 0.65, y: 0.65)
            whisk(in: &local)
        case .coffeeFilter, .coffeeDrip:
            let top = Path(roundedRect: CGRect(x: -23, y: -8, width: 46, height: 30), cornerRadius: 3)
            local.fill(top, with: .color(theme.paperShade))
            line(top, in: &local)
            var lip = Path()
            lip.move(to: CGPoint(x: -29, y: 23))
            lip.addLine(to: CGPoint(x: 29, y: 23))
            line(lip, in: &local)
            let dropY = 24 + (time * 40).truncatingRemainder(dividingBy: 25)
            local.fill(
                Path(ellipseIn: CGRect(x: -1.5, y: dropY, width: 3, height: 5)),
                with: .color(theme.illustrationPaper.mix(RGB(hex: "#613A25"), 0.8).color))
        case .simmerSpices, .warmMilk:
            var pot = Path()
            pot.addRoundedRect(in: CGRect(x: -29, y: 3, width: 58, height: 33), cornerSize: CGSize(width: 6, height: 6))
            line(pot, in: &local)
            MixingVesselPainter(vessel: .saucepan, theme: theme).steam(
                from: CGPoint(x: 0, y: 0), amount: 1, time: time, in: &local)
        case .coolAndStrain, .strainSolids:
            var mesh = Path()
            mesh.move(to: CGPoint(x: -30, y: 0))
            mesh.addQuadCurve(to: CGPoint(x: 30, y: 0), control: CGPoint(x: 0, y: 32))
            mesh.closeSubpath()
            line(mesh, in: &local)
            for i in 0..<5 {
                var p = Path()
                p.move(to: CGPoint(x: -20 + Double(i) * 10, y: 0))
                p.addLine(to: CGPoint(x: -13 + Double(i) * 6, y: 12))
                line(p, in: &local)
            }
        case .cutFruit:
            let board = Path(roundedRect: CGRect(x: -50, y: 25, width: 100, height: 8), cornerRadius: 4)
            local.fill(board, with: .color(theme.illustrationPaper.mix(RGB(hex: "#B89467"), 0.4).color))
            line(board, in: &local)
            for i in 0..<3 {
                let fruit = Path(ellipseIn: CGRect(x: -22 + Double(i) * 14, y: 7, width: 17, height: 18))
                local.fill(fruit, with: .color(theme.illustrationPaper.mix(RGB(hex: "#ACBD66"), 0.75).color))
                line(fruit, in: &local)
            }
            var blade = Path()
            let drop = (1 - cos(progress * .pi * 6)) * 8
            blade.move(to: CGPoint(x: -22, y: -12 + drop))
            blade.addLine(to: CGPoint(x: 22, y: -4 + drop))
            blade.addLine(to: CGPoint(x: 22, y: 9 + drop))
            blade.addLine(to: CGPoint(x: -22, y: 4 + drop))
            blade.closeSubpath()
            local.fill(blade, with: .color(theme.paperShade))
            line(blade, in: &local)
            let handle = Path(roundedRect: CGRect(x: 22, y: -4 + drop, width: 26, height: 9), cornerRadius: 3)
            local.fill(handle, with: .color(theme.inkSoft.opacity(0.75)))
        case .peel:
            let fruit = Path(ellipseIn: CGRect(x: -20, y: -8, width: 40, height: 44))
            local.fill(fruit, with: .color(theme.illustrationPaper.mix(RGB(hex: "#DBBD55"), 0.72).color))
            line(fruit, in: &local)
            var peel = Path()
            peel.move(to: CGPoint(x: 17, y: 5))
            for i in 0...45 {
                let t = Double(i) / 45 * progress
                peel.addLine(to: CGPoint(x: 17 + sin(t * .pi * 6) * 12, y: 5 + t * 66))
            }
            local.stroke(
                peel, with: .color(theme.illustrationPaper.mix(RGB(hex: "#DDB74D"), 0.85).color),
                style: StrokeStyle(lineWidth: 5, lineCap: .round))
            line(peel, in: &local)
            var blade = Path()
            blade.move(to: CGPoint(x: 4, y: 5))
            blade.addLine(to: CGPoint(x: 29, y: 5))
            line(blade, in: &local)
        case .clapHerb:
            let approach = sin(progress * .pi)
            for side in [-1.0, 1.0] {
                var palm = local
                palm.translateBy(x: side * (39 - approach * 22), y: 10)
                palm.rotate(by: .degrees(side * 90))
                let hand = Path(roundedRect: CGRect(x: -15, y: -28, width: 30, height: 55), cornerRadius: 13)
                palm.fill(hand, with: .color(theme.illustrationPaper.mix(RGB(hex: "#DBB294"), 0.58).color))
                line(hand, in: &palm)
                for finger in 0..<3 {
                    var crease = Path()
                    crease.move(to: CGPoint(x: -9 + Double(finger) * 6, y: -20))
                    crease.addLine(to: CGPoint(x: -9 + Double(finger) * 6, y: -4))
                    line(crease, in: &palm)
                }
            }
            let herb = Path(ellipseIn: CGRect(x: -6, y: -2, width: 12, height: 22))
            local.fill(herb, with: .color(theme.illustrationPaper.mix(RGB(hex: "#6B934E"), 0.8).color))
            line(herb, in: &local)
        case .straw:
            break  // Inserted into the actual serving glass by the shared choreography.
        case .rinseTool:
            var jar = Path()
            jar.addLines([
                CGPoint(x: -23, y: -15), CGPoint(x: -18, y: 31), CGPoint(x: 18, y: 31), CGPoint(x: 23, y: -15),
            ])
            line(jar, in: &local)
            for i in 0..<5 {
                let y = (time * 45 + Double(i) * 7).truncatingRemainder(dividingBy: 43) - 15
                local.fill(
                    Path(ellipseIn: CGRect(x: Double(i - 2) * 4, y: y, width: 1.7, height: 4)),
                    with: .color(theme.inkFaint))
            }
        case .returnPulp:
            var mesh = local
            mesh.translateBy(x: -15, y: -5)
            mesh.rotate(by: .degrees(progress * 65))
            fineStrainer(in: &mesh)
            for i in 0..<5 {
                let y =
                    MixingStoryboard.ease(
                        MixingStoryboard.unit(progress, from: Double(i) * 0.07, to: 0.6 + Double(i) * 0.07)) * 48
                local.fill(
                    Path(ellipseIn: CGRect(x: Double(i - 2) * 5, y: y, width: 4, height: 3)),
                    with: .color(theme.illustrationPaper.mix(RGB(hex: "#A2B875"), 0.8).color))
            }
        case .swirlGlass, .discardMeltwater:
            break  // The full-size glass performs these clips in MixingMotion.
        case .taste:
            var spoon = Path()
            spoon.move(to: CGPoint(x: 0, y: 30 - progress * 50))
            spoon.addLine(to: CGPoint(x: 0, y: -25 - progress * 50))
            line(spoon, in: &local)
            line(Path(ellipseIn: CGRect(x: -5, y: 24 - progress * 50, width: 10, height: 6)), in: &local)
        case .cool, .refrigerate, .simmer, .soak, .steep, .chillGlass, .warmGlass, .doubleStrain, .alongSpoon, .swizzle,
            .caramelize:
            break  // These modifiers are rendered by their owning action, never by a generic placeholder.
        }
    }
}
