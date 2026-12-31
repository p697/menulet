import CoreGraphics
import Foundation
import Testing
@testable import Ink

/// A finger on the colour card: every drop can be reached, and what it holds is what the glass shows.
struct ColourCardTests {
    /// The card on an iPhone, on a small one, on half an iPhone Duo and on an iPad.
    private let areas = [CGRect(x: 14, y: 64, width: 374, height: 670), CGRect(x: 14, y: 64, width: 292, height: 420),
                         CGRect(x: 14, y: 20, width: 600, height: 260), CGRect(x: 14, y: 64, width: 960, height: 1200)]

    @Test func everyDropAnswersToItsOwnPlace() {
        for area in areas {
            let grid = ColourGrid(count: 393, in: area)
            for index in 0..<393 {
                #expect(grid.drop(at: grid.center(of: index), slack: 44, count: 393) == index)
                #expect(grid.drop(at: grid.center(of: index), holding: index - 1, slack: 44, count: 393) == index)
            }
        }
    }

    /// One more drink never leaves a drop alone in a row of its own.
    @Test func anyNumberMakesAWholeSheet() {
        for area in areas {
            for count in Array(1...40) + Array(385...470) {
                let grid = ColourGrid(count: count, in: area), rows = (0..<grid.rows).map(grid.drops(inRow:))
                #expect(rows.first?.lowerBound == 0 && rows.last?.upperBound == count && zip(rows, rows.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound })
                #expect((rows.map(\.count).max() ?? 0) - (rows.map(\.count).min() ?? 0) <= 1, "\(count) in \(area)")
                #expect(rows.enumerated().allSatisfy { row, drops in drops.allSatisfy { grid.row(of: $0) == row } })
                #expect(area.insetBy(dx: -0.01, dy: -0.01).contains(grid.bounds))
                #expect(ColourGrid(count: count, in: area, rows: grid.rows) == grid)
                let drops = (0..<count).map { ColourDrop(id: "\($0)", colors: [RGB(r: Double($0 % 7) / 7, g: Double($0 % 11) / 11, b: 0.4)], had: true) }
                #expect(Set(ColourDrop.arranged(drops, on: grid)) == Set(drops))
            }
        }
    }

    @Test func cornersAreHeldPastTheEdgeUntilTheFingerLeaves() {
        for area in areas {
            let grid = ColourGrid(count: 393, in: area), card = grid.bounds, last = grid.drops(inRow: 0).upperBound - 1
            #expect(grid.drop(at: CGPoint(x: card.maxX + 30, y: card.minY - 20), slack: 44, over: 24, count: 393) == last)
            #expect(grid.drop(at: CGPoint(x: card.minX - 30, y: card.minY - 20), slack: 44, over: 24, count: 393) == 0)
            #expect(grid.drop(at: CGPoint(x: card.midX, y: card.minY - 30), slack: 44, over: 24, count: 393) == nil)
            #expect(grid.drop(at: CGPoint(x: card.midX, y: card.maxY + 30), slack: 44, over: 24, count: 393) == nil)
            // The ragged end of the last row still belongs to a drop.
            #expect(grid.drop(at: CGPoint(x: card.maxX, y: card.maxY), slack: 44, over: 24, count: 393) != nil)
        }
    }

    /// Whatever stands under the card, its drops keep their row and their column, and the sheet stays inside what is left.
    @Test func theSheetStepsBackAsOne() {
        for area in areas {
            let full = ColourGrid(count: 393, in: area)
            #expect(ColourGrid(count: 393, in: area, rows: full.rows) == full)
            for room in [0.85, 0.5, 0.35] {
                let less = CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height * room)
                let grid = ColourGrid(count: 393, in: less, rows: full.rows)
                #expect(grid.rows == full.rows && grid.cell <= full.cell)
                #expect(less.insetBy(dx: -0.01, dy: -0.01).contains(grid.bounds))
                #expect(abs(grid.bounds.midX - full.bounds.midX) < 0.01)
            }
        }
    }

    /// Folded, two rows are one: as wide as the page, half as tall, no drop crossing another, light to dark along every row.
    @Test func theSheetFoldsTwoRowsIntoOne() {
        let phone = CGRect(x: 14, y: 64, width: 374, height: 560)
        for count in [1, 7, 26, 393, 416, 417, 418, 431, 448] {
            let flat = ColourGrid(count: count, in: phone), folded = ColourGrid(count: count, in: phone, rows: flat.rows, folded: true)
            #expect(phone.insetBy(dx: -0.01, dy: -0.01).contains(folded.bounds))
            if count > 300 {
                #expect(abs(folded.bounds.width - 374) < 0.01 && flat.rows % 2 == 0)
                #expect(folded.bounds.height < flat.bounds.height * 0.56)
                // Every drop goes a short way sideways, and none stands on another when it is there.
                for index in 0..<count { #expect(abs((flat.center(of: index).x - flat.bounds.minX) / flat.bounds.width - (folded.center(of: index).x - 14) / 374) < 0.03) }
            }
            for part in [0.0, 0.3, 0.7, 1] {
                let grid = flat.moved(to: folded, by: part), bounds = grid.bounds.insetBy(dx: -0.01, dy: -0.01)
                #expect((0..<count).allSatisfy { bounds.contains(grid.center(of: $0)) })
                #expect((0..<count).allSatisfy { grid.drop(at: grid.center(of: $0), slack: 14, count: count) == $0 })
            }
            #expect(flat.moved(to: folded, by: 0) == flat)
            for line in 0..<(flat.rows / 2) {
                let drops = Array(flat.drops(inRow: line * 2)) + Array(flat.drops(inRow: line * 2 + 1)), places = drops.map { folded.center(of: $0) }
                #expect(Set(places.map { ($0.y * 100).rounded() }).count == 1)
                let across = places.map(\.x).sorted()
                #expect(zip(across, across.dropFirst()).allSatisfy { $1 - $0 >= folded.cell * 0.99 })
            }
        }
    }

    @Test func onlyLitDropsAreHeld() {
        let grid = ColourGrid(count: 26, in: CGRect(x: 0, y: 0, width: 120, height: 100))
        #expect(grid.rows == 5 && grid.drops(inRow: 4).count == 6)
        func drop(_ index: Int, lit: Set<Int>) -> Int? { grid.drop(at: grid.center(of: index), slack: 6, count: 26) { lit.contains($0) } }
        #expect((0..<26).allSatisfy { drop($0, lit: []) == nil })
        #expect(drop(1, lit: [0, 25]) == 0)
        #expect(drop(16, lit: [0, 25]) == nil)
    }

    @Test func aBorderDoesNotFlicker() {
        let grid = ColourGrid(count: 393, in: areas[0]), border = (grid.center(of: 40).x + grid.center(of: 41).x) / 2, y = grid.center(of: 40).y
        for (held, nudge) in [(40, 1.0), (41, -1.0)] {
            #expect(grid.drop(at: CGPoint(x: border + nudge, y: y), holding: held, slack: 44, count: 393) == held)
        }
        #expect(grid.drop(at: CGPoint(x: border + 3, y: y), holding: 40, slack: 44, count: 393) == 41)
    }

    @Test func theHeldDropOpensInsideTheCardAndUnderTheFinger() {
        for area in areas {
            let grid = ColourGrid(count: 393, in: area), radius = grid.cell * (1 + grid.swell) / 2
            for index in 0..<393 {
                let center = grid.center(of: index), gaze = grid.gaze(center, on: index), lens = grid.lens(for: gaze)
                #expect(gaze == center)
                #expect(lens.x >= grid.bounds.minX + radius - 0.01 && lens.x <= grid.bounds.maxX - radius + 0.01)
                #expect(lens.y >= grid.bounds.minY + radius - 0.01 && lens.y <= grid.bounds.maxY - radius + 0.01)
                #expect(hypot(lens.x - center.x, lens.y - center.y) < radius * 1.25)
            }
        }
    }

    @Test func aRollingFingertipKeepsWhatItHeld() {
        var aim = ColourAim()
        aim.move(to: 7, at: 1)
        #expect(aim.released(at: 1.02) == 7)
        aim.move(to: 8, at: 2)
        #expect(aim.released(at: 2.03) == 7)
        #expect(aim.released(at: 2.2) == 8)
        // Sweeping, there is nothing to go back to.
        aim.move(to: 9, at: 2.05)
        #expect(aim.released(at: 2.06) == 9)
        aim.move(to: nil, at: 3)
        #expect(aim.released(at: 3.01) == nil)
    }
}
