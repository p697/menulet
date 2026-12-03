import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Ink

struct AccessibilityTests {
    @Test func increasedContrastKeepsTextAndRulesReadable() throws {
        func luminance(_ color: Color) throws -> Double {
            let rgb = try #require(NSColor(color).usingColorSpace(.sRGB))
            func linear(_ value: CGFloat) -> Double { value <= 0.04045 ? Double(value) / 12.92 : pow((Double(value) + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
        }
        for scheme in [ColorScheme.light, .dark] {
            let theme = InkTheme.resolve(scheme, contrast: .increased)
            for paper in [theme.paper, theme.paperShade] {
                let background = try luminance(paper)
                for (ink, minimum) in [(theme.inkSoft, 4.5), (theme.inkFaint, 3.0), (theme.accent, 4.5)] {
                    let foreground = try luminance(ink)
                    #expect((max(foreground, background) + 0.05) / (min(foreground, background) + 0.05) >= minimum)
                }
            }
        }
    }

    @Test func navigationSymbolsFollowTheReadingDirection() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources/Screens")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        #expect(!files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for symbol in ["arrow.right", "arrow.left", "chevron.right", "chevron.left"] {
                #expect(!text.contains("\"\(symbol)\""), "Use semantic navigation symbols in \(file.lastPathComponent)")
            }
        }
    }
}
