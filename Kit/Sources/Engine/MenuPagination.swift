import Foundation

/// Ordered, nonempty partitions. Integer counts are secondary to measured content weight.
public enum MenuPagination {
    public static func boundaries(weights: [Double], pages: Int) -> [Int] {
        let n = weights.count
        guard n > 0 else { return [0] }
        let pages = min(n, max(1, pages))
        if pages == 1 { return [0, n] }
        if pages == n { return Array(0...n) }
        var sums = [0.0]
        for weight in weights { sums.append(sums.last! + (weight.isFinite ? max(1, weight) : 1)) }
        let target = sums[n] / Double(pages)
        var cost = Array(repeating: Array(repeating: Double.infinity, count: n + 1), count: pages + 1)
        var previous = Array(repeating: Array(repeating: 0, count: n + 1), count: pages + 1)
        cost[0][0] = 0
        for page in 1...pages {
            for end in page...n {
                // Reverse order gives the earlier page the extra drink when scores tie.
                for start in stride(from: end - 1, through: page - 1, by: -1) {
                    let delta = sums[end] - sums[start] - target
                    let score = cost[page - 1][start] + delta * delta
                    if score < cost[page][end] - 0.000_001 {
                        cost[page][end] = score; previous[page][end] = start
                    }
                }
            }
        }
        var result = [n], end = n
        for page in stride(from: pages, through: 1, by: -1) {
            end = previous[page][end]; result.append(end)
        }
        return result.reversed()
    }
}
