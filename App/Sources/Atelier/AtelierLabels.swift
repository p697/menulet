import CoreGraphics
import CoreText
import Foundation
import Metal

/// Etched on the bottle's cylindrical surface. These are marks on fictional
/// packaging; the ingredient and measure shown to the user use Catalog's locale.
enum AtelierLabels {
    // The first 24 indices also select bottle profiles in the shader.
    private static let plates = [
        ("gin", "Gin", "LONDON DRY"), ("campari", "Bitter", "APERITIVO"),
        ("sweet_vermouth", "Vermouth", "ROSSO"), ("tonic_water", "Tonic", "INDIAN"),
        ("vodka", "Vodka", "ORIGINAL"), ("coffee_liqueur", "Caffè", "LIQUEUR"),
        ("simple_syrup", "Sirop", "SIMPLE"), ("espresso", "Espresso", "ARABICA"),
        ("white_rum", "Rum", "BLANCO"), ("lime_juice", "Lime", "FRESH"),
        ("cola", "Cola", "CLASSIC"), ("bourbon", "Bourbon", "KENTUCKY"),
        ("soda_water", "Soda", "SPARKLING"), ("lemon_juice", "Lemon", "FRESH"),
        ("egg_white", "Albumen", "BLANC"), ("tequila", "Agave", "TEQUILA"),
        ("triple_sec", "Orange", "TRIPLE SEC"), ("orange_juice", "Orange", "FRESH"),
        ("grenadine", "Grenade", "SIROP"), ("prosecco", "Brut", "PROSECCO"),
        ("aperol", "Aperitivo", "ITALIANO"), ("cream", "Cream", "DAIRY"),
        ("orange_flower_water", "Fleur", "ORANGE"), ("vanilla_extract", "Vanille", "EXTRACT"),
        ("pea_tea", "Tisane", "BLUE PEA"), ("whiskey", "Whisky", "MALT"),
        ("milk", "Milk", "DAIRY"), ("blue_curacao", "Curaçao", "BLEU"),
        ("honey_syrup", "Honey", "SIROP"), ("pineapple_juice", "Ananas", "FRESH"),
        ("grapefruit_juice", "Pomelo", "FRESH"), ("green_tea", "Tea", "GREEN"),
        ("ginger_beer", "Ginger", "BEER"), ("apple_juice", "Pomme", "FRESH"),
        ("white_peach", "Pêche", "BLANCHE"), ("cranberry_juice", "Berries", "FRESH"),
        ("angostura_bitters", "Bitters", "AROMATIC"), ("dry_vermouth", "Vermouth", "DRY"),
        ("dark_rum", "Rum", "AMBRÉ"), ("water", "Eau", "SOURCE"),
        ("", "Menulet", "MAISON"),
    ]
    private static let indices = Dictionary(uniqueKeysWithValues: plates.enumerated().map { ($1.0, $0) })

    static let side = 384

    static func validIndex(_ value: Int) -> Int {
        plates.indices.contains(value) ? value : plates.count - 1
    }

    static func index(_ id: String) -> Int {
        indices[id] ?? plates.count - 1
    }

    static func makeAtlas(_ device: MTLDevice) -> MTLBuffer? {
        // Single-channel; ~5.8 MiB shared across the entire app.
        guard let buffer = device.makeBuffer(length: plates.count * side * side, options: .storageModeShared) else {
            return nil
        }
        let gray = CGColorSpaceCreateDeviceGray()
        for (i, (_, title, small)) in plates.enumerated() {
            guard
                let canvas = CGContext(
                    data: buffer.contents().advanced(by: i * side * side),
                    width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                    space: gray, bitmapInfo: 0)
            else { return nil }
            canvas.scaleBy(x: CGFloat(side) / 512, y: CGFloat(side) / 512)
            canvas.setFillColor(gray: 0, alpha: 1)
            canvas.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            canvas.setStrokeColor(gray: 1, alpha: 1)
            canvas.setLineWidth(3)
            for y: CGFloat in [66, 445] {
                canvas.move(to: CGPoint(x: 81, y: y))
                canvas.addLine(to: CGPoint(x: 431, y: y))
                canvas.strokePath()
            }
            canvas.saveGState()
            canvas.translateBy(x: 256, y: 347)
            for k in 0..<36 {
                canvas.rotate(by: .pi / 18)
                canvas.move(to: CGPoint(x: 0, y: 39))
                canvas.addLine(to: CGPoint(x: 0, y: k.isMultiple(of: 2) ? 66 : 51))
                canvas.strokePath()
            }
            canvas.strokeEllipse(in: CGRect(x: -32, y: -32, width: 64, height: 64))
            canvas.restoreGState()
            func printLine(_ text: String, _ size: CGFloat, _ y: CGFloat, _ spacing: CGFloat, italic: Bool = true) {
                let font = CTFontCreateWithName(
                    (italic ? "TimesNewRomanPS-ItalicMT" : "TimesNewRomanPSMT") as CFString, size, nil)
                let attributed = NSAttributedString(
                    string: text,
                    attributes: [
                        NSAttributedString.Key(kCTFontAttributeName as String): font,
                        NSAttributedString.Key(kCTKernAttributeName as String): spacing,
                        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
                    ])
                let line = CTLineCreateWithAttributedString(attributed)
                let w = CTLineGetTypographicBounds(line, nil, nil, nil)
                canvas.textPosition = CGPoint(x: 256 - (w - spacing) / 2, y: y)
                CTLineDraw(line, canvas)
            }
            printLine("M", 36, 335, 0)
            printLine(title, title.count >= 7 ? 87 : 111, 179, -2.2)
            printLine(small, 25, 104, 5, italic: false)
        }
        return buffer
    }
}
