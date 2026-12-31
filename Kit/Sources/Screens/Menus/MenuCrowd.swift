import Catalog
import Engine
import Ink

// A month with more drinks than a menu has room for. They all go on one sheet, in more rows and smaller, and the sheet has to
// stay the same picture from one evening to the next: nothing on it is drawn by lot anew because a glass came along.

extension MenuPigments {
    enum Crowd {
        /// Up to this many, names can still be read under the glasses. After that the page goes without.
        static let named = 12

        /// In how many rows a month of `n` stands. None are counted where it is laid out like any menu.
        static func rows(_ n: Int) -> Int { n <= MonthPage.few ? 0 : turns(n).count }

        /// Rows from the back to the front, and in which of them the next one finds a place. The middle fills first, so that the
        /// rows stand in each other's gaps.
        /// A `tall` picture has more rows and fewer glasses in each, and fills from the ground up.
        private static func turns(_ n: Int, tall: Bool = false) -> [Int] {
            if tall { return n <= 12 ? [3, 1, 2, 0] : n <= 20 ? [4, 2, 3, 1, 0] : [6, 4, 5, 2, 3, 1, 0] }
            return n <= 12 ? [1, 0, 2] : n <= 20 ? [2, 0, 3, 1] : [2, 0, 4, 1, 3]
        }

        /// How many stand in each row.
        static func shape(_ n: Int, tall: Bool = false) -> [Int] {
            let turns = turns(n, tall: tall)
            return turns.indices.map { row in (0..<n).count { turns[$0 % turns.count] == row } }
        }

        /// Whose place each one is, row by row. The month runs from left to right through all rows at once: a new glass goes to the
        /// end of one row, and the others stay where they are.
        static func seats(_ n: Int, tall: Bool = false) -> [Int] {
            let turns = turns(n, tall: tall)
            return turns.indices.flatMap { row in (0..<n).filter { turns[$0 % turns.count] == row } }
        }
    }
}

extension DrinkMenu.PosterStyle {
    /// Stands its glasses in rows, in the order it is given them.
    var standsInRows: Bool { isPicture && self != .ledger || self == .light }

    /// Whether a month of `count` drinks still has their names on the picture. What a page leaves out, the note under it says.
    func names(_ count: Int) -> Bool {
        switch self {
        // A list is its names.
        case .ledger, .poem: true
        // Where a name hangs or leans beside its glass there is no room for a second row of them.
        case .tower, .mobile, .curtain: count <= capacity
        default: count <= MenuPigments.Crowd.named
        }
    }
}

extension MenuPrint {
    /// The same sheet with its drinks numbered as the month has them. `seats` says whose place each one is.
    func numbered(_ seats: [Int]) -> MenuPrint {
        var print = self
        print.marks = marks.map { .init(drink: seats[$0.drink], center: $0.center, size: $0.size, type: $0.type, angle: $0.angle, color: $0.color) }
        if let chosen { print.chosen = chosen.map { seats[$0] } } else if plates.count == seats.count {
            for (place, drink) in seats.enumerated() { print.plates[drink] = plates[place] }
        }
        return print
    }
}
