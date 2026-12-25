import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
import Vision
@testable import Scan

/// Whether this machine reads text at all. A virtual Mac lists every language, then fails each request, so this asks
/// Vision itself with a word, apart from the scanner under test.
func visionReads(_ language: String) async -> Bool {
    var request = RecognizeTextRequest()
    request.recognitionLevel = .accurate
    guard request.supportedRecognitionLanguages.contains(where: { $0.minimalIdentifier.hasPrefix(language) }),
          let word = LabelScannerTests.render(["GIN"]) else { return false }
    return (try? await request.perform(on: word)) != nil
}

/// Runs real on-device OCR over text drawn with CoreText.
@Suite(.enabled("Vision text recognition with zh-Hans is not available here") { await visionReads("zh") })
struct LabelScannerTests {
    let scanner = LabelScanner()
    let matcher = LabelMatcher(catalog: Fixture.catalog)

    @Test(arguments: [("ABSOLUT VODKA", "absolut"), ("孟买蓝宝石 BOMBAY SAPPHIRE", "bombay_sapphire")])
    func readsALabel(_ label: String, _ product: String) async throws {
        let image = try #require(Self.render([label]))
        let lines = try await scanner.recognizeText(in: image)
        #expect(matcher.match(lines).map(\.product?.id) == [product], "Read \(lines.map(\.text))")
    }

    @Test func readsTwoLabelsInOnePhoto() async throws {
        let image = try #require(Self.render(["ABSOLUT VODKA", "孟买蓝宝石 BOMBAY SAPPHIRE"]))
        let matches = try await scanner.scan(image, catalog: Fixture.catalog)
        #expect(Set(matches.compactMap(\.product?.id)) == ["absolut", "bombay_sapphire"])
    }

    @Test func readsTraditionalChinese() async throws {
        let image = try #require(Self.render(["龍舌蘭", "愛爾蘭威士忌"]))
        let matches = try await scanner.scan(image, catalog: Fixture.catalog)
        #expect(Set(matches.map(\.ingredient)) == ["tequila", "irish_whiskey"])
    }

    /// Camera pixels come stored at a quarter or half turn, with the orientation that shows them upright. "绝对" only
    /// counts with "VODKA" on the line below, so this also checks that line positions survive the turn.
    @Test(arguments: [CGImagePropertyOrientation.up, .right, .down, .left])
    func readsAPhotoStoredTurned(_ orientation: CGImagePropertyOrientation) async throws {
        let image = try #require(Self.render(["绝对", "VODKA"]).flatMap { Self.stored($0, as: orientation) })
        let matches = try await scanner.scan(image, orientation: orientation, catalog: Fixture.catalog)
        #expect(matches.map(\.product?.id) == ["absolut"])
    }

    /// Without the orientation the text reads sideways, and lines still find their neighbours along it.
    @Test func readsAPortraitShotPassedAsStored() async throws {
        let image = try #require(Self.render(["绝对", "VODKA"]).flatMap { Self.stored($0, as: .right) })
        let matches = try await scanner.scan(image, catalog: Fixture.catalog)
        #expect(matches.map(\.product?.id) == ["absolut"])
    }

    /// Black text on white, or white on near-black like dark mode, one line per entry, drawn with the system font (and
    /// its CJK fallback).
    static func render(_ lines: [String], dark: Bool = false) -> CGImage? {
        let font = CTFontCreateUIFontForLanguage(.system, 56, "zh-Hans" as CFString)
        let typeset = lines.map { line in
            CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font as Any,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: dark ? 0.95 : 0, alpha: 1),
            ]))
        }
        let margin = 48.0, lineHeight = 96.0
        let width = (typeset.map { CTLineGetTypographicBounds($0, nil, nil, nil) }.max() ?? 0) + margin * 2
        let height = Double(lines.count) * lineHeight + margin * 2
        guard let context = context(width: width, height: height) else { return nil }
        context.setFillColor(CGColor(gray: dark ? 0.08 : 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (index, line) in typeset.enumerated() {
            context.textPosition = CGPoint(x: margin, y: height - margin - Double(index + 1) * lineHeight + 24)
            CTLineDraw(line, context)
        }
        return context.makeImage()
    }

    /// The pixels a camera stores for an upright `image` when it records `orientation`: turned the other way.
    static func stored(_ image: CGImage, as orientation: CGImagePropertyOrientation) -> CGImage? {
        let quarterTurns = switch orientation {
        case .right: 1
        case .down: 2
        case .left: 3
        default: 0
        }
        let width = Double(image.width), height = Double(image.height)
        let size = quarterTurns.isMultiple(of: 2) ? (width, height) : (height, width)
        guard let context = context(width: size.0, height: size.1) else { return nil }
        context.translateBy(x: size.0 / 2, y: size.1 / 2)
        context.rotate(by: Double(quarterTurns) * .pi / 2)
        context.draw(image, in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
        return context.makeImage()
    }

    private static func context(width: Double, height: Double) -> CGContext? {
        CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}
