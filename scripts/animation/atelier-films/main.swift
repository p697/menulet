import Catalog
import CoreGraphics
import Engine
import Foundation
import Ink
import Screens

/// Seek the same timeline as the app. Stream opaque BGRA frames to ffmpeg;
/// neutral white disappears when the browser multiplies the ink onto paper.
@main
struct Films {
    enum Failure: Error { case unavailable, bitmap, unknownBeat }

    static func main() async throws {
        let args = CommandLine.arguments
        let catalog = Catalog.shared
        guard let recipe = catalog.recipe(args[1]),
              let board = MixingPlan(recipe: recipe, lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines,
                                     catalog: catalog)?.storyboard,
              let film = AtelierSequence(board),
              let studio = await AtelierStudio.loading.value else { throw Failure.unavailable }
        let count = Int(args[2])!
        let width = 720, height = width * 4 / 3
        let output = FileHandle.standardOutput
        struct Cue: Encodable {
            let at: Int
            let ingredient: String?
            let label: String?
        }
        let cues = try board.beats.enumerated().map { i, beat -> Cue in
            let at = Int((board.start(of: i) / board.duration * Double(count - 1) * 1000 / 30).rounded())
            let label: String
            switch beat.action {
            case .prepare: label = "看调酒"
            case .ice: label = "冰块"
            case .stir: label = "搅拌"
            case .garnish: label = "装饰"
            case .serve: label = "上桌"
            case .chill: label = "冰镇杯子"
            case .rim: return Cue(at: at, ingredient: "salt", label: nil)
            case .shake, .seal: label = "摇和"
            case .unseal, .strain: label = "过滤"
            default:
                guard let index = beat.action.ingredient else { throw Failure.unknownBeat }
                return Cue(at: at, ingredient: board.ingredients[index].identity, label: nil)
            }
            return Cue(at: at, ingredient: nil, label: label)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(cues).write(to: URL(fileURLWithPath: args[3]))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
              let pixels = context.data else { throw Failure.bitmap }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        for index in 0..<count {
            try autoreleasepool {
                let seconds = board.duration * Double(index) / Double(count - 1)
                guard let image = studio.image(film.frame(at: seconds), width: width) else { throw Failure.bitmap }
                context.setFillColor(gray: 1, alpha: 1)
                context.fill(bounds)
                context.draw(image, in: bounds)
                try output.write(contentsOf: Data(bytesNoCopy: pixels, count: width * height * 4, deallocator: .none))
            }
        }
    }
}
