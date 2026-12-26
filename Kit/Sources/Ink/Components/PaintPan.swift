import Catalog
import ImageIO
import SwiftUI

public extension Ingredient {
    /// Keep the distinguishing part of the Chinese name on the tiny pan.
    /// The full label remains available to VoiceOver and the formula.
    var panName: String {
        let title = name
        guard L10n.isChinese && id == "angostura_bitters" && title.count > 5 else { return title }
        return String(title.prefix(2)) + String(title.suffix(2))
    }
}

/// One porcelain pan, printed twice on the same strip. The transparent pigments
/// have their own pencil sketch under the water. No per-cell render loop.
public struct PaintPan: View {
    private let ingredient: Ingredient
    private let wet: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var print: Print?

    public init(_ ingredient: Ingredient, wet: Bool) {
        self.ingredient = ingredient
        self.wet = wet
    }

    public var body: some View {
        ZStack {
            if let print, print.id == ingredient.id {
                Image(decorative: print.dry, scale: 3).resizable().interpolation(.high)
                Image(decorative: print.wet, scale: 3).resizable().interpolation(.high)
                    .opacity(wet ? 1 : 0)
                if print.unlabelled {
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: g.size.height * 0.08)
                            .fill(Color(hex: ingredient.color).opacity(wet ? 0.8 : 0.64))
                            .padding(.horizontal, g.size.width * 0.142)
                            .padding(.vertical, g.size.height * 0.161)
                            .blendMode(.overlay)
                    }
                }
            } else {
                Color.clear
            }
        }
        .compositingGroup()
        .animation(reduced ? nil : .easeOut(duration: wet ? 0.18 : 0.42), value: wet)
        .accessibilityHidden(true)
        .task(id: ingredient.id) {
            let key = ingredient.id.rawValue as NSString
            if let pair = Self.cache.object(forKey: key) { print = pair }
            else if let pair = await Self.load(ingredient.id), !Task.isCancelled {
                Self.cache.setObject(pair, forKey: key, cost: pair.cost)
                print = pair
            }
        }
    }

    private final class Print: Sendable {
        let id: IngredientID
        let dry: CGImage
        let wet: CGImage
        let cost: Int
        let unlabelled: Bool

        init(id: IngredientID, dry: CGImage, wet: CGImage, cost: Int, unlabelled: Bool) {
            self.id = id
            self.dry = dry
            self.wet = wet
            self.cost = cost
            self.unlabelled = unlabelled
        }
    }

    private static let cache: NSCache<NSString, Print> = {
        let cache = NSCache<NSString, Print>()
        cache.totalCostLimit = 9 * 1_024 * 1_024
        cache.countLimit = 40
        return cache
    }()

    @concurrent private static func load(_ id: IngredientID) async -> Print? {
        guard !Task.isCancelled else { return nil }
        let art = id.isCustom || id.rawValue.contains("/") ? nil :
            Bundle.drinkArt.url(forResource: id.rawValue, withExtension: "webp", subdirectory: "Coast/pans")
        guard let url = art ?? Bundle.drinkArt.url(forResource: "unlabelled", withExtension: "webp", subdirectory: "Coast/pans"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let strip = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        let half = CGRect(x: 0, y: 0, width: strip.width / 2, height: strip.height)
        guard let dry = strip.cropping(to: half), let wet = strip.cropping(to: half.offsetBy(dx: half.width, dy: 0)) else { return nil }
        return Print(id: id, dry: dry, wet: wet, cost: strip.bytesPerRow * strip.height, unlabelled: art == nil)
    }
}
