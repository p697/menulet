import Catalog
import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Ink

struct MenuPlateTests {
    @Test func everyPrintedRecipeHasATransparentCutWithItsOwnID() throws {
        let bundle = Bundle.drinkArt
        let recorded = try #require(bundle.urls(forResourcesWithExtension: "webp", subdirectory: "Coast/cuts"))
        let expected = Set(Catalog.shared.recipes.compactMap { FolioPlate.original(for: $0) })
        #expect(!expected.isEmpty)
        #expect(Set(recorded.map { $0.deletingPathExtension().lastPathComponent }) == expected)
        let withAlpha: [CGImageAlphaInfo] = [.premultipliedFirst, .premultipliedLast, .first, .last]
        for url in recorded {
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            #expect(properties[kCGImagePropertyPixelHeight] as? Int == 560, "\(url.lastPathComponent)")
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(withAlpha.contains(image.alphaInfo), "\(url.lastPathComponent)")
        }
    }

    private func film(_ key: String) throws -> (alpha: [UInt8], light: [Double], side: Int) {
        let image = try #require(MenuPlate.print(key, clipped: true)), n = image.width
        let page = try #require(PigmentEasel.canvas(n, n, scale: 1))
        PigmentEasel.put(image, in: CGRect(x: 0, y: 0, width: n, height: n), on: page)
        let pixels = try #require(PigmentEasel.pixels(page)).bytes
        var alpha = [UInt8](repeating: 0, count: n * n), light = [Double](repeating: 0, count: n * n)
        for at in 0..<n * n {
            let red = Double(pixels[at * 4]), green = Double(pixels[at * 4 + 1]), blue = Double(pixels[at * 4 + 2])
            alpha[at] = pixels[at * 4 + 3]
            light[at] = (red * 0.3 + green * 0.59 + blue * 0.11) / 255
        }
        return (alpha, light, n)
    }

    /// The wall shows through a foot and a stem as it does through an empty rim, and never through the drink or through porcelain.
    @Test(arguments: ["espresso_martini", "daiquiri", "dry_martini", "margarita"]) func aStemIsGlass(_ key: String) throws {
        let film = try film(key), cut = try #require(PaintCut.all[key]), n = film.side, floor = try #require(cut.profile.last?.first), surface = try #require(cut.profile.first?.first)
        let unit = Double(n) / 100, left = Int((cut.cx - 0.6) * unit), right = Int((cut.cx + 0.6) * unit)
        func rows(_ from: Double, _ to: Double) -> [UInt8] {
            var found: [UInt8] = []
            for y in Int(from * unit)..<Int(to * unit) { found += film.alpha[(y * n + left)..<(y * n + right)] }
            return found
        }
        let stem = rows(floor + 5, cut.foot - 1), drink = rows((surface + floor) / 2, floor - 2)
        #expect(stem.filter { $0 < 200 }.count * 2 > stem.count)
        #expect(!stem.contains(0), "Glass is thin, but it is there")
        #expect(drink.allSatisfy { $0 == 255 })
    }

    /// Around the bowl the first thing is the line it was drawn with, not the paper it was drawn on.
    @Test(arguments: ["daiquiri", "gin_tonic", "old_fashioned"]) func noPaperIsLeftAroundAGlass(_ key: String) throws {
        let film = try film(key), cut = try #require(PaintCut.all[key]), n = film.side, first = try #require(cut.profile.first?.first), last = try #require(cut.profile.last?.first)
        let unit = Double(n) / 100
        var edges: [Double] = []
        for y in Int((first + 3) * unit)..<Int((last - 6) * unit) {
            let row = y * n
            guard let x = (0..<n).first(where: { film.alpha[row + $0] > 128 }), x + 10 < n, let line = film.light[(row + x)..<(row + x + 10)].min() else { continue }
            edges.append(line)
        }
        #expect(edges.count > 40)
        #expect(edges.filter { $0 < 0.7 }.count * 10 > edges.count * 9)
    }

    /// Between the pineapple, the ice and the umbrella there is nothing, and so no paper either.
    @Test func theAirAmongTheGarnishIsClear() throws {
        let film = try film("blue_hawaii"), unit = Double(film.side) / 100
        func alpha(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>) -> [UInt8] {
            (Int(y.lowerBound * unit)...Int(y.upperBound * unit)).flatMap { row in (Int(x.lowerBound * unit)...Int(x.upperBound * unit)).map { film.alpha[row * film.side + $0] } }
        }
        #expect(alpha(51.5...53, 8...11).allSatisfy { $0 == 0 })
        #expect(alpha(64.4...65.4, 14.6...15.6).allSatisfy { $0 == 0 })
        #expect(alpha(50...53, 14...17).allSatisfy { $0 > 200 }, "The ice stays")
    }

    /// Cream and slush heaped over the rim are as solid as the drink under them, lights and all; the empty rim beside them is glass.
    @Test(arguments: [("pina_colada", 0.0...0.1), ("missionarys_downfall", 0.0...0.02), ("gin_tonic", 0.9...1.0)]) func heapedCreamIsSolid(_ key: String, _ clear: ClosedRange<Double>) throws {
        let film = try film(key), cut = try #require(PaintCut.all[key]), surface = try #require(cut.profile.first), unit = Double(film.side) / 100
        var found: [UInt8] = []
        for y in Int((surface[0] - 7) * unit)..<Int((surface[0] - 4.5) * unit) {
            found += film.alpha[(y * film.side + Int((surface[2] - 5) * unit))..<(y * film.side + Int((surface[2] + 5) * unit))].filter { $0 > 0 }
        }
        #expect(found.count > 500)
        #expect(clear.contains(Double(found.filter { $0 < 230 }.count) / Double(found.count)))
    }

    @Test func porcelainStaysClosed() throws {
        let key = try #require(Catalog.shared.recipes.first { $0.glass == .teacup && FolioPlate.original(for: $0) != nil }?.id)
        let film = try film(key), cut = try #require(PaintCut.all[key]), unit = Double(film.side) / 100
        let middle = Int((cut.top + cut.foot) / 2 * unit) * film.side + Int(cut.cx * unit)
        #expect(film.alpha[(middle - 30)..<(middle + 30)].allSatisfy { $0 == 255 })
    }
}
