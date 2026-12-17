import Catalog
import CoreGraphics
import Engine
import Foundation
import Ink
import Screens

/// Offline only. Keep the twelve full-size covers. Every built-in recipe has
/// its own plate because a variation can change the glass, color and garnish.
@main
private struct Plates {
    enum Failure: Error {
        case missingMetal
        case rendering(String)
        case encoding
        case budget(Int)
    }

    static func main() async throws {
        guard let studio = await AtelierStudio.loading.value else { throw Failure.missingMetal }
        let artwork = URL(fileURLWithPath: CommandLine.arguments[1])
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        // Hand-illustrated side pours, garnishes, vintage glassware and hot drinks
        // keep their own source even as the live renderer learns more techniques.
        let source = URL(fileURLWithPath: CommandLine.arguments[3])
        let special = Set(try String(contentsOf: source, encoding: .utf8).split(whereSeparator: \.isWhitespace).map(String.init))
        let requested = Set(CommandLine.arguments.dropFirst(4))
        let files = FileManager.default
        try files.createDirectory(at: output, withIntermediateDirectories: true)
        let catalog = Catalog.shared
        let matcher = Matcher(catalog: catalog)
        var bytes = 0
        var count = 0
        for recipe in catalog.recipes.sorted(by: { $0.id < $1.id }) {
            let id = recipe.id
            guard !special.contains(id), requested.isEmpty || requested.contains(id),
                !files.fileExists(atPath: artwork.appendingPathComponent(id + ".jpg").path)
            else { continue }

            let lines = matcher.match(recipe, pantry: Pantry()).lines
            let board = MixingPlan(recipe: recipe, lines: lines, catalog: catalog)?.storyboard
            let frame: AtelierUniforms
            let source: String
            if let board, AtelierUniforms(presentation: board.drink) != nil, let sequence = AtelierSequence(board) {
                frame = sequence.frame(at: board.duration)
                source = "film"
            } else if let portrait = portrait(of: recipe, garnishes: board?.drink.garnish) {
                frame = portrait
                source = "still"
            } else {
                continue
            }
            let size = try autoreleasepool {
                guard let image = studio.image(frame, width: 576) else { throw Failure.rendering(id) }
                let mint = frame.decoration & Garnish.mint.atelierBit != 0
                let lift = mint && [.collins, .highball].contains(frame.vessel) ? 22 : 0
                let data = try encode(image, lift: lift)
                try data.write(to: output.appendingPathComponent(id + ".webp"), options: .atomic)
                return data.count
            }
            print("\(id)\t\(source)\t\(size)")
            bytes += size
            count += 1
        }
        guard bytes < 12_000_000 else { throw Failure.budget(bytes) }
        print("\(count) plates, \(bytes) bytes")
    }

    /// For static portraits, require an exact glass, ice
    /// and garnish match. Retain the illustrated fallback for everything else.
    static func portrait(of recipe: Recipe, garnishes: [Garnish]?) -> AtelierUniforms? {
        var drink = DrinkSpec(recipe)
        if let garnishes { drink.garnish = garnishes }
        // Blended ice, separate chasers, floats and visible fruit salads
        // require their own textures or a second vessel.
        guard recipe.method != .blend,
            !recipe.look.layered, !recipe.look.straw,
            var scene = AtelierUniforms(presentation: drink),
            recipe.ice == .none || scene.vessel.acceptsIce else { return nil }
        scene.pigment = .mixture
        scene.develop(Set(recipe.items.map { $0.ingredient.rawValue }))
        scene.ice = recipe.ice
        scene.volume = 1
        scene.time = 9
        scene.bloom = 2.5
        scene.foam = recipe.look.foam ? 1 : 0
        scene.fizz = recipe.look.bubbles ? 1 : 0
        scene.salt = scene.decoration & Garnish.saltRim.atelierBit != 0 ? 1 : 0
        scene.garnish = scene.decoration & Garnish.mint.atelierBit != 0 ? 2 : 1
        return scene
    }

    /// The final frame is 3:4, with a square print area aligned to the base.
    /// Encode from BGRA directly so there's no conversion through JPEG.
    static func encode(_ image: CGImage, lift: Int) throws -> Data {
        guard let data = image.dataProvider?.data,
            let pixels = CFDataGetBytePtr(data), image.bitsPerPixel == 32,
            CFDataGetLength(data) >= image.height * image.bytesPerRow
        else { throw Failure.encoding }
        let width = Int32(image.width)
        let stride = Int32(image.bytesPerRow)
        let origin = pixels.advanced(by: (image.height - image.width - lift) * image.bytesPerRow)
        for quality: Float in [87, 85, 83, 81, 79, 77, 75, 73] {
            var compressed: UnsafeMutablePointer<UInt8>?
            let length = WebPEncodeBGRA(origin, width, width, stride, quality, &compressed)
            guard length > 0, let compressed else { throw Failure.encoding }
            defer { WebPFree(compressed) }
            if length <= 38 * 1024 {
                return Data(bytes: compressed, count: length)
            }
        }
        throw Failure.encoding
    }
}
