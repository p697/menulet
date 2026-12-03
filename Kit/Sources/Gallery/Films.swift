import Catalog
import Engine
import Foundation
import Ink
import Screens
import SwiftUI

/// A sheet that moves, rendered frame by frame for review as video, in the day theme:
///
///     swift run Gallery --films <output-dir> [film-name ...]
///
/// Each film writes `<name>/frame-0000.png` onwards at `fps`. Join them with
/// `ffmpeg -framerate 30 -i <name>/frame-%04d.png -pix_fmt yuv420p <name>.mp4`.
struct GalleryFilm {
    let name: String
    let seconds: Double
    let make: @MainActor (_ time: Double) -> AnyView

    init(_ name: String, seconds: Double, _ make: @escaping @MainActor (_ time: Double) -> some View) {
        self.name = name
        self.seconds = seconds
        self.make = { AnyView(make($0)) }
    }

    static let fps = 30.0

    /// The whole mixing film of a few drinks that between them use every station of the bar.
    @MainActor static var all: [GalleryFilm] {
        ["daiquiri", "whiskey_sour", "negroni", "manhattan", "mojito", "margarita"].compactMap { id in
            guard let recipe = Sample.catalog.recipe(id),
                  let plan = MixingPlan(recipe: recipe, lines: Matcher(catalog: Sample.catalog).match(recipe, pantry: Pantry()).lines,
                                        catalog: Sample.catalog)
            else { return nil }
            let board = plan.storyboard
            return GalleryFilm("film-\(id)", seconds: board.duration) { time in
                MixingScene(storyboard: board, time: time).frame(width: 360, height: 400).background(PaperBackground())
            }
        }
    }

    @MainActor static func run(output: URL, wanted: Set<String>) throws {
        try render(all.filter { wanted.isEmpty || wanted.contains($0.name) }, output: output)
    }

    /// A bounded review of the real scene: entry, every stroke, settling and return, in both media.
    @MainActor static func runShakes(output: URL, recipes: [String]) throws {
        var films: [GalleryFilm] = []
        for id in recipes.isEmpty ? ["french_gimlet"] : recipes {
            guard let recipe = Sample.catalog.recipe(id),
                  let plan = MixingPlan(recipe: recipe,
                    lines: Matcher(catalog: Sample.catalog).match(recipe, pantry: Pantry()).lines,
                    catalog: Sample.catalog) else { throw GalleryError.arguments(id) }
            let board = plan.storyboard
            for index in board.beats.indices where board.beats[index].action == .shake {
                for watercolor in [false, true] {
                    var theme = InkTheme.day
                    if watercolor { theme.artStyle = .watercolor }
                    let style = watercolor ? "watercolor" : "riso"
                    films.append(GalleryFilm("shake-\(id)-\(index)-\(style)", seconds: board.beats[index].duration) { time in
                        MixingScene(storyboard: board, time: board.start(of: index) + time)
                            .frame(width: 360, height: 400).background(PaperBackground())
                            .environment(\.inkTheme, theme)
                    })
                }
            }
        }
        try render(films, output: output)
    }

    @MainActor private static func render(_ films: [GalleryFilm], output: URL) throws {
        for film in films {
            let folder = output.appendingPathComponent(film.name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for frame in 0...Int((film.seconds * fps).rounded()) {
                let image = L10n.$override.withValue("zh-Hans") { () -> CGImage? in
                    let renderer = ImageRenderer(content: film.make(Double(frame) / fps)
                        .environment(\.locale, L10n.locale)
                        .environment(\.inkTheme, .day)
                        .environment(\.isStaticRender, true)
                        .environment(\.colorScheme, .light))
                    renderer.scale = 2
                    return renderer.cgImage
                }
                guard let image else { throw GalleryError.render("\(film.name) frame \(frame)") }
                let url = folder.appendingPathComponent(String(format: "frame-%04d.png", frame))
                let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
                CGImageDestinationAddImage(destination, image, nil)
                guard CGImageDestinationFinalize(destination) else { throw GalleryError.render(url.path) }
            }
            print(folder.path)
        }
    }
}
