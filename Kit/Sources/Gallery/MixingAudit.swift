import Catalog
import Engine
import Foundation
import Ink
import Screens
import SwiftUI

/// Deterministic film contact sheets, including every catalog recipe and every authored action.
/// The manifest links a screenshot back to recipe, action, source step and absolute seek time.
@MainActor enum MixingAudit {
    static func run(output: URL, recipes requested: [String], finishesOnly: Bool = false, liquidsOnly: Bool = false, gripsOnly: Bool = false, solidsOnly: Bool = false) throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let catalog = Catalog.shared
        let recipes = requested.isEmpty ? catalog.recipes : requested.compactMap { catalog.recipe($0) }
        var manifest: [[String: Any]] = []
        for recipe in recipes {
            let lines = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
            guard let plan = MixingPlan(recipe: recipe, lines: lines, catalog: catalog) else {
                throw GalleryError.render("No film: \(recipe.id)")
            }
            let board = plan.storyboard
            for index in board.beats.indices where !finishesOnly || index == board.beats.count - 1 {
                let beat = board.beats[index]
                let phases: [Double]
                if solidsOnly {
                    switch beat.action {
                    case .add: phases = [0.25, 0.45, 0.62, 0.8, 1]
                    case .muddle, .stir, .ice, .garnish: phases = [0.3, 0.7, 1]
                    case .serve: phases = [1]
                    default: continue
                    }
                } else if gripsOnly {
                    switch beat.action {
                    case .unseal, .fitStrainer, .strain, .dump: phases = [0.10, 0.30, 0.50, 0.70, 0.85, 0.96]
                    default: continue
                    }
                } else if liquidsOnly {
                    switch beat.action {
                    case .pour(_, _, true): phases = [0.08, 0.16, 0.30, 0.43, 0.50, 0.54, 0.58, 0.62, 0.70, 0.80, 0.86, 0.90, 0.94, 0.98, 1.0]
                    case .pour, .strain, .dump, .float, .decant, .roll, .shake: phases = [0.33, 0.40, 0.55, 0.73, 0.81]
                    default: continue
                    }
                } else { phases = [index == board.beats.count - 1 ? 1 : 0.55] }
                for phase in phases {
                let time = board.start(of: index) + beat.duration * phase
                let suffix = (liquidsOnly || gripsOnly || solidsOnly) ? "-\(Int((phase * 100).rounded()))" : ""
                let file = "\(recipe.id)-\(String(format:"%02d",index))\(suffix).png"
                let content = VStack(spacing: 4) {
                    Text(verbatim: recipe.nameEn).font(InkFont.caption(14)).frame(height: 24)
                    MixingScene(storyboard: board, time: time).frame(width: 360, height: 400)
                    Text(verbatim: beat.caption).font(InkFont.body(15)).frame(height: 24)
                    Text(verbatim: beat.detail).font(InkFont.caption(11)).multilineTextAlignment(.center).frame(
                        width: 340, height: 52)
                }.frame(width: 360, height: 520).background(PaperBackground())
                    .environment(\.inkTheme, InkTheme.day).environment(\.isStaticRender, true)
                let renderer = ImageRenderer(content: content)
                renderer.scale = 2
                guard let image = renderer.cgImage else { throw GalleryError.render(file) }
                let url = output.appendingPathComponent(file)
                let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
                CGImageDestinationAddImage(destination, image, nil)
                guard CGImageDestinationFinalize(destination) else { throw GalleryError.render(file) }
                manifest.append([
                    "recipe": recipe.id, "beat": index, "action": String(describing: beat.action),
                    "step": beat.step.map { $0 as Any } ?? NSNull(), "time": time, "duration": board.duration,
                    "file": file,
                ])
                }
            }
            print("\(recipe.id): \(board.beats.count) frames, \(board.duration)s")
        }
        try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(
            to: output.appendingPathComponent("manifest.json"))
    }
}
