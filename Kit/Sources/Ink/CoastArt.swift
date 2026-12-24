import Catalog
import Foundation
import ImageIO
import SwiftUI
#if os(macOS)
import InkPlates
#endif

extension Bundle {
    nonisolated static var drinkArt: Bundle {
        #if os(macOS)
        InkPlates.bundle
        #else
        .main
        #endif
    }
}

/// Small originals for the journal and the bar. The widget intentionally has no gallery.
public struct CoastArt: View {
    private let key: String

    public init(_ key: String) { self.key = key }

    public nonisolated static let available = Bundle.drinkArt.url(forResource: "shore", withExtension: "webp", subdirectory: "Coast") != nil

    /// Single source for both the image lookup and the illustrated daily rotation.
    public nonisolated static let portraitEdition = [
        "gin_tonic", "spritz", "espresso_martini", "margarita", "cuba_libre", "ramos_gin_fizz",
        "whiskey_sour", "tequila_sunrise", "negroni", "mojito", "daiquiri", "boulevardier"
    ]

    private nonisolated static let portraits = Set(portraitEdition)
    // Enumerate the fixed, bundled edition only once, never the user's recipe collection.
    private nonisolated static let plates = Set((Bundle.drinkArt.urls(forResourcesWithExtension: "webp", subdirectory: "Coast/plates") ?? [])
        .map { $0.deletingPathExtension().lastPathComponent })

    public nonisolated static func hasPortrait(_ id: String) -> Bool { available && (portraits.contains(id) || plates.contains(id)) }

    private nonisolated static let motifs = [
        "gin": 0, "whiskey": 1, "brandy": 1, "bourbon": 1, "vodka": 2, "rum": 3, "white_rum": 3,
        "tequila": 4, "sweet_vermouth": 5, "coffee_liqueur": 5, "campari": 6, "aperol": 7, "triple_sec": 7,
        "soda_water": 8, "tonic_water": 8, "simple_syrup": 9, "champagne": 10, "prosecco": 10, "sparkling_wine": 10,
        "grenadine": 11, "lime": 12, "lime_juice": 12, "lemon": 13, "lemon_juice": 13, "orange": 14, "mint": 15,
        "pineapple_juice": 17, "pineapple": 17, "coffee": 18, "espresso": 18, "ice": 19, "milk": 20, "cream": 20,
        "pea_tea": 21, "cola": 22, "angostura_bitters": 23, "orange_bitters": 23, "grapefruit": 24,
        "grapefruit_juice": 24, "cranberry_juice": 25, "white_peach": 26, "peach_puree": 26, "jasmine_tea": 27,
        "oolong_tea": 27, "green_tea": 27, "orange_juice": 28, "honey_syrup": 29, "honey": 29
    ]
    public nonisolated static func motif(_ id: String) -> String? { available ? motifs[id].map { "i\($0)" } : nil }

    /// Keep a bottle or fruit identical on the counter, in the recipe margins
    /// and beside its measure. A missing print never invents a substitute.
    public nonisolated static func ingredient(_ id: IngredientID, in catalog: Catalog) -> String? {
        guard available else { return nil }
        switch id {
        case "egg_white", "dry_vermouth", "maraschino_liqueur", "dark_rum", "green_chartreuse",
             "orgeat", "water", "ginger_beer", "cream_of_coconut", "beer", "espresso", "cream":
            return "tool-" + id.rawValue
        case "tonic_water": return "tool-tonic"
        case "red_wine": return "tool-wine"
        case "angostura_bitters": return "tool-aromatic"
        case "orange_bitters": return "tool-orangeBitters"
        default:
            for key in catalog.lineage(of: id) {
                if let art = motif(key.rawValue) { return art }
            }
            return nil
        }
    }

    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 28 * 1_024 * 1_024
        cache.countLimit = 48
        return cache
    }()

    private static func bitmap(_ name: String) -> CGImage? {
        if let image = cache.object(forKey: name as NSString) { return image }
        guard let image = master(name) else { return nil }
        cache.setObject(image, forKey: name as NSString, cost: image.bytesPerRow * image.height)
        return image
    }

    /// The bundled original, decoded afresh.
    nonisolated static func master(_ name: String) -> CGImage? {
        let ext = portraits.contains(name) ? "jpg" : "webp"
        let folder = plates.contains(name) ? "Coast/plates" : "Coast"
        guard available, !name.contains("/"),
              let url = Bundle.drinkArt.url(forResource: name, withExtension: ext, subdirectory: folder),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    public var body: some View {
        if let image = Self.bitmap(key) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
                .accessibilityHidden(true)
        }
    }
}
