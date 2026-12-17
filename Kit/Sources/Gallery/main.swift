import Catalog
import Engine
import Foundation
import Ink
import SwiftUI

/// Renders design-review sheets to PNG, in day and night themes.
///
///     swift run Gallery <output-dir> [sheet-name ...]
///
/// Sheets are registered per feature in `Sheets/*.swift`; add yours to `GallerySheet.all`.
@MainActor
enum Gallery {
    static func run() throws {
        InkFonts.register()
        var arguments = Array(CommandLine.arguments.dropFirst())
        var language: String?
        if let index = arguments.firstIndex(of: "--language") {
            guard index + 1 < arguments.count else { throw GalleryError.arguments("--language needs a locale") }
            let requested = arguments[index + 1]
            language = requested == "en-US" ? "en" : requested
            guard L10n.languages.contains(where: { $0.id == language }) else { throw GalleryError.arguments("Unsupported language: \(requested)") }
            arguments.removeSubrange(index...index + 1)
        }
        if arguments.first == "--marketing" {
            guard arguments.count == 3 else { throw GalleryError.arguments("Usage: Gallery --marketing <screenshots-dir> <output-dir>") }
            try Marketing.run(from: URL(fileURLWithPath: arguments[1]), to: URL(fileURLWithPath: arguments[2]))
            return
        }
        if arguments.first == "--assets" {
            try AssetExport.run(to: URL(fileURLWithPath: arguments.dropFirst().first ?? "assets-out"))
            return
        }
        let output = URL(fileURLWithPath: arguments.first ?? "gallery-out")
        let wanted = Set(arguments.dropFirst())
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let sheets = L10n.$override.withValue(language ?? "zh-Hans") { GallerySheet.all }
        for sheet in sheets where wanted.isEmpty || wanted.contains(sheet.name) {
            for theme in [InkTheme.day, .night] {
                let image = L10n.$override.withValue(language ?? sheet.language ?? "zh-Hans") { VolumeUnit.$override.withValue(sheet.volume) { () -> CGImage? in
                    let content = sheet.make()
                        .environment(\.locale, L10n.locale)
                        .environment(\.layoutDirection, L10n.isRTL ? .rightToLeft : .leftToRight)
                        .environment(\.inkTheme, theme)
                        .environment(\.isStaticRender, true)
                        .environment(\.colorScheme, theme.isNight ? .dark : .light)
                    let renderer = ImageRenderer(content: content)
                    renderer.scale = 2
                    return renderer.cgImage
                } }
                guard let image else { throw GalleryError.render(sheet.name) }
                let url = output.appendingPathComponent("\(sheet.name)-\(theme.isNight ? "night" : "day").png")
                let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
                CGImageDestinationAddImage(destination, image, nil)
                guard CGImageDestinationFinalize(destination) else { throw GalleryError.render(url.path) }
                print(url.path)
            }
        }
    }
}

enum GalleryError: Error {
    case arguments(String)
    case render(String)
}

MainActor.assumeIsolated {
    do { try Gallery.run() } catch { print("error: \(error)"); exit(1) }
}
