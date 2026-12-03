import Catalog
import SwiftUI

/// The two moods of the app: a paper menu by day, a chalkboard menu at night.
public struct InkTheme: Sendable, Equatable {
    public var paper: Color
    /// Slightly deeper paper for grouped areas.
    public var paperShade: Color
    public var ink: Color
    public var inkSoft: Color
    public var inkFaint: Color
    /// 朱砂 — a restrained accent for selection, missing ingredients and celebratory words.
    public var accent: Color
    /// Highlights on glass, ice and foam.
    public var shine: Color
    public var isNight: Bool
    public var artStyle: ArtStyle = .riso
    public var watercolorBloom = false

    public static let day = InkTheme(
        paper: Color(hex: "#F6F1E7"),
        paperShade: Color(hex: "#EEE6D6"),
        ink: Color(hex: "#211C18"),
        inkSoft: Color(hex: "#6E645A"),
        inkFaint: Color(hex: "#B5AA9C"),
        accent: Color(hex: "#B23A24"),
        shine: Color(hex: "#FFFDF8"),
        isNight: false
    )

    public static let night = InkTheme(
        paper: Color(hex: "#191715"),
        paperShade: Color(hex: "#23201D"),
        ink: Color(hex: "#EDE5D6"),
        inkSoft: Color(hex: "#A79D90"),
        inkFaint: Color(hex: "#5C554D"),
        accent: Color(hex: "#EE6A50"),
        shine: Color(hex: "#FFFFFF"),
        isNight: true
    )

    public static func resolve(_ scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> InkTheme {
        var theme: InkTheme = scheme == .dark ? .night : .day
        if contrast == .increased {
            theme.inkSoft = Color(hex: theme.isNight ? "#D0C5B5" : "#51463B")
            theme.inkFaint = Color(hex: theme.isNight ? "#A39889" : "#817264")
        }
        return theme
    }

    /// The paper illustration colours are mixed into. At night it sits a little above the board, so liquids, steel and
    /// glass keep their colour instead of sinking into it.
    public var illustrationPaper: RGB { isNight ? RGB(hex: "#3B3631") : RGB(hex: "#F6F1E7") }
}

extension EnvironmentValues {
    @Entry public var inkTheme: InkTheme = .day
}

extension Color {
    /// `#RRGGBB` → Color. Invalid input yields a neutral grey rather than crashing.
    public init(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let value = UInt64(digits, radix: 16) ?? 0x888888
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// RGB components for blending colours in code (illustrations mix liquid with paper).
public struct RGB: Sendable, Hashable {
    public var r: Double, g: Double, b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    public init(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let value = UInt64(digits, radix: 16) ?? 0x888888
        r = Double((value >> 16) & 0xFF) / 255
        g = Double((value >> 8) & 0xFF) / 255
        b = Double(value & 0xFF) / 255
    }

    public func mix(_ other: RGB, _ t: Double) -> RGB {
        RGB(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
    }

    public var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }

    public var saturation: Double {
        let maxValue = max(r, g, b), minValue = min(r, g, b)
        return maxValue == 0 ? 0 : (maxValue - minValue) / maxValue
    }

    /// The same hue pushed to a clearly visible saturation and lightness, for washes behind pale drinks.
    public var vivid: RGB {
        let maxValue = max(r, g, b), minValue = min(r, g, b)
        guard maxValue - minValue > 0.02 else { return RGB(hex: "#E2C79A") }
        let targetSaturation = max(saturation, 0.45)
        let targetValue = min(max(maxValue, 0.55), 0.92)
        func channel(_ c: Double) -> Double {
            let normalized = (c - minValue) / (maxValue - minValue)
            return targetValue * (1 - targetSaturation) + targetValue * targetSaturation * normalized
        }
        return RGB(r: channel(r), g: channel(g), b: channel(b))
    }

    public var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }
}
