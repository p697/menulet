import Catalog
import Foundation

public enum MenuComposition {
    public static func signatureRows(count: Int) -> [Int] {
        guard count > 0 else { return [] }
        if count == 1 { return [1] }
        var rows = Array(repeating: 2, count: count / 2)
        if count % 2 == 1 { rows.insert(1, at: (rows.count + 1) / 2) }
        return rows
    }

    /// A floor, never a clipping rectangle. SwiftUI expands further for actual multiline text.
    public static func minimumHeight(style: DrinkMenu.PosterStyle, count: Int, title: Bool, spacing: Double) -> Double {
        let top = title ? 118.0 : 30
        let body: Double
        switch style {
        // Signature rows size themselves from actual glasses and copy. A count-based floor
        // reintroduces blank space after optical framing, especially for short descriptions.
        case .signature: return 440
        case .signatureList: body = Double(count) * 180 * spacing
        case .handwritten: body = Double((count + 1) / 2) * 150 * spacing
        case .gilded: body = Double((count + 2) / 3) * 190 * spacing
        case .cellar: body = Double((count + 2) / 3) * 235 * spacing
        case .list: body = Double(count) * 150 * spacing
        }
        return max(440, top + body + 60)
    }
}
