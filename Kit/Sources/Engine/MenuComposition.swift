import Catalog
import Foundation

public enum MenuComposition {
    /// In a centered phone viewer reserve 14% above and 17% below the copy.
    /// The printed coast needs its own depth on short sheets. Stop growing
    /// the margins once a sheet is long enough to scroll.
    public struct Margins {
        public let top: Double
        public let bottom: Double

        public init(content: Double, coast: Bool, cellar: Bool) {
            let body = min(900, content)
            let minimumTop = coast ? 144.0 : cellar ? 120.0 : 76.0
            top = max(minimumTop, ceil(body * 14 / 69))
            bottom = max(coast ? 128 : 78, ceil((top + body) * 17 / 83))
        }
    }

    /// Relative line lengths at the size at which the copy will actually print.
    public struct Caption {
        let lines: [Double]
        let pigment: Int

        public init(name: String, detail: String, scale: Double, color: String) {
            lines = [name, detail].enumerated().flatMap { index, field in
                field.split(separator: "\n", omittingEmptySubsequences: false).map { line in
                    let units = line.unicodeScalars.reduce(0.0) { sum, c in
                        sum + (c.value < 0x2E80 ? 0.55 : 1)
                    }
                    return units * (index == 0 ? 18 : 13) * scale
                }
            }
            pigment = Int(color.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        }

        func height(_ width: Double) -> Double {
            lines.reduce(0) { $0 + ceil($1 / width) }
        }

        // 68 points on either edge leave room for a floating navigation arrow.
        public var fitsSideNotes: Bool { height(96) <= 6 }

        var sunset: Bool {
            let red = pigment >> 16 & 255, green = pigment >> 8 & 255, blue = pigment & 255
            return red > green + 55 || (red < 145 && green < 110 && blue < 110)
        }
    }

    public static func landscape(_ captions: [Caption], paper: DrinkMenu.Paper) -> String {
        if paper == .chalkboard { return "menu-moon" }
        return paper == .kraft || captions.filter(\.sunset).count * 2 > captions.count ? "menu-dusk" : "menu-cove"
    }

    /// Ordered shortest path, at most three candidates per drink. Charge wasted height
    /// beside a long paragraph, a lone tail, and a small penalty for adjacent twins.
    /// Native text layout still gets unlimited height, even for a single unbroken name.
    public static func rows(_ copy: [Caption], columns: Int) -> [Range<Int>] {
        let n = copy.count
        guard n > 0 else { return [] }
        let limit = max(1, min(columns, 3))
        var costs = Array(repeating: Double.infinity, count: n + 1)
        var steps = Array(repeating: 1, count: n)
        costs[n] = 0
        for i in (0..<n).reversed() {
            for size in 1...min(limit, n - i) {
                let row = copy[i..<(i + size)]
                let heights = row.map { $0.height(size == 1 ? 320 : size == 2 ? 180 : 114) }
                let tallest = heights.max() ?? 0
                let waste = tallest - heights.reduce(0, +) / Double(size)
                var cost = costs[i + size] + 9 + tallest + 1.6 * waste
                if size == 1 && n > 1 {
                    cost += 5 + abs(Double(2 * i + 1 - n)) / Double(n)
                    if i + 1 == n && n > 3 { cost += 3 }
                }
                if size == 3 { cost += max(0, tallest - 6) * 2 }
                for (a, b) in zip(row, row.dropFirst()) where a.pigment == b.pigment { cost += 0.5 }
                if cost <= costs[i] {
                    costs[i] = cost
                    steps[i] = size
                }
            }
        }
        var result: [Range<Int>] = [], start = 0
        while start < n {
            result.append(start..<(start + steps[start]))
            start += steps[start]
        }
        return result
    }

    public static func signatureRows(count: Int) -> [Int] {
        let sample = Caption(name: "", detail: "", scale: 1, color: "")
        return rows(Array(repeating: sample, count: max(0, count)), columns: 2).map(\.count)
    }
}
