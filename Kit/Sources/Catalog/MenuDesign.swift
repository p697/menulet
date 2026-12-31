import Foundation

/// Presentation only: never mutates recipe snapshots or the original recipe library.
public struct MenuDesign: Codable, Hashable, Sendable {
    /// Bound manual and explicitly requested automatic decorations across the document.
    public static let maximumStickers = 400
    public var showsTitle = true
    public var longImage = false
    /// nil chooses a sensible page count; otherwise exactly this many nonempty pages (clamped after removals).
    public var pageCount: Int?
    public var textScale = 1.0
    public var spacing = 1.0
    public var showsStrength = false
    /// Where the glasses stand in a template that sets drinks one to a row.
    public var layout = Layout.alternating
    public var caption = ""
    public var text: [String: Copy] = [:]
    /// nil starts with a clean composition. Explicit automatic arrangement is saved as manual positions.
    public var stickers: [Sticker]?
    /// Set on the picture of a month that has more drinks than a menu page holds: which month it is. All of them stay on one
    /// sheet. A menu for friends never has it.
    public var month: Int?
    public init() {}

    enum CodingKeys: String, CodingKey { case showsTitle, layout, caption, text, stickers, longImage, pageCount, textScale, spacing, showsStrength, month }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showsTitle = try c.decodeIfPresent(Bool.self, forKey: .showsTitle) ?? true
        longImage = try c.decodeIfPresent(Bool.self, forKey: .longImage) ?? false
        pageCount = try c.decodeIfPresent(Int.self, forKey: .pageCount)
        textScale = try c.decodeIfPresent(Double.self, forKey: .textScale) ?? 1
        spacing = try c.decodeIfPresent(Double.self, forKey: .spacing) ?? 1
        showsStrength = try c.decodeIfPresent(Bool.self, forKey: .showsStrength) ?? false
        layout = Layout(rawValue: try c.decodeIfPresent(String.self, forKey: .layout) ?? "") ?? .alternating
        caption = try c.decodeIfPresent(String.self, forKey: .caption) ?? ""
        text = try c.decodeIfPresent([String: Copy].self, forKey: .text) ?? [:]
        stickers = try c.decodeIfPresent([Sticker].self, forKey: .stickers)
        month = try c.decodeIfPresent(Int.self, forKey: .month)
    }

    public enum Layout: String, Codable, CaseIterable, Sendable {
        case alternating, left, right
        public var name: String {
            switch self {
            case .alternating: L10n.tr("错落排布")
            case .left: L10n.tr("酒杯在左")
            case .right: L10n.tr("酒杯在右")
            }
        }
    }
    public struct Copy: Codable, Hashable, Sendable {
        public var name: String?
        public var note: String?
        public var illustrationOnRight: Bool?
        public init(name: String? = nil, note: String? = nil, illustrationOnRight: Bool? = nil) {
            self.name = name; self.note = note; self.illustrationOnRight = illustrationOnRight
        }
    }
    public struct Sticker: Codable, Hashable, Identifiable, Sendable {
        public var id: UUID
        public var asset: String
        public var page: Int
        /// Normalized page coordinates, independent of preview/export pixel resolution.
        public var x: Double
        public var y: Double
        public var size: Double
        public var rotation: Double
        public init(id: UUID = UUID(), asset: String, page: Int, x: Double, y: Double,
                    size: Double = 0.2, rotation: Double = 0) {
            self.id = id; self.asset = asset; self.page = page; self.x = x; self.y = y
            self.size = size; self.rotation = rotation
        }
    }
    public var isValid: Bool {
        textScale.isFinite && (0.9...1.2).contains(textScale)
        && spacing.isFinite && (0.8...1.3).contains(spacing)
        && (pageCount.map { (1...100).contains($0) } ?? true)
        && caption.count <= 200 && text.count <= 100
        && text.values.allSatisfy { ($0.name?.count ?? 0) <= 120 && ($0.note?.count ?? 0) <= 500 }
        && (stickers?.count ?? 0) <= Self.maximumStickers
        && (stickers.map { Set($0.map(\.id)).count == $0.count } ?? true)
        && (stickers?.allSatisfy {
            $0.asset.count <= 80 && (0..<100).contains($0.page)
            && $0.x.isFinite && $0.y.isFinite && $0.size.isFinite && $0.rotation.isFinite
            && (0...1).contains($0.x) && (0...1).contains($0.y)
            && (0.08...0.5).contains($0.size) && (-180...180).contains($0.rotation)
        } ?? true)
    }
}

public enum MenuStickerAsset: String, CaseIterable, Sendable {
    case lime, orange, lemon, grapefruit, mint, olive, salt, cherry, pineapple, rosemary, cinnamon, coffee, flower, ice, candle, vase
    public var name: String {
        switch self {
        case .lime: L10n.tr("青柠")
        case .orange: L10n.tr("橙子")
        case .lemon: L10n.tr("柠檬")
        case .grapefruit: L10n.tr("西柚")
        case .mint: L10n.tr("薄荷")
        case .olive: L10n.tr("橄榄")
        case .salt: L10n.tr("盐")
        case .cherry: L10n.tr("樱桃")
        case .pineapple: L10n.tr("菠萝")
        case .rosemary: L10n.tr("迷迭香")
        case .cinnamon: L10n.tr("肉桂")
        case .coffee: L10n.tr("咖啡")
        case .flower: L10n.tr("小花")
        case .ice: L10n.tr("冰块")
        case .candle: L10n.tr("烛光")
        case .vase: L10n.tr("花瓶")
        }
    }
}
