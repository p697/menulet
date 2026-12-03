import Catalog
import Foundation

struct MixingEmphasis {
    let board: MixingStoryboard
    let frame: MixingStoryboard.Frame
    let blend: Double

    init(board: MixingStoryboard, time: Double) {
        self.board = board
        let frame = board.frame(at: time)
        self.frame = frame
        blend = Self.ease((time - board.start(of: frame.beat)) / 0.48)
    }
    static func ease(_ value: Double) -> Double { let p = min(1, max(0, value)); return p * p * (3 - 2 * p) }
    func ingredient(_ i: Int) -> Double {
        let current = board.beats[frame.beat].action.ingredient == i ? 1.0 : 0
        let previous = frame.beat > 0 && board.beats[frame.beat - 1].action.ingredient == i ? 1.0 : 0
        return previous + (current - previous) * blend
    }
    private func foreground(_ key: String, beat: Int) -> Double {
        let b = board.beats[beat]
        let target = board.target(for: b) == .mixing ? "shaker" : (board.target(for: b) == .sidecar ? "sidecar" : "glass")
        if b.action == .prepare { return 1 }
        if let i = b.action.ingredient {
            if (key == "spoon" && b.technique == .alongSpoon) { return 1 }
            if key == "bottle.\(i)" || key == "rack.\(i)" || key == "jigger" || key == target { return 1 }
        }
        switch b.action {
        case .ice: return ["scoop", "ice.bucket", target].contains(key) ? 1 : 0
        case .seal, .shake, .unseal: return ["shaker", "lid"].contains(key) ? 1 : 0
        case .fitStrainer, .strain: return ["shaker", "strainer", "glass", "fineStrainer"].contains(key) ? 1 : 0
        case .stir: return ["spoon", target].contains(key) ? 1 : 0
        case .float: return ["spoon", target].contains(key) ? 1 : 0
        case .muddle: return ["muddler", target].contains(key) ? 1 : 0
        case .blend, .heat, .whisk: return ["shaker", "appliance", "blender.lid", "whisk"].contains(key) ? 1 : 0
        case .roll, .dump, .decant, .returnToMixing: return ["shaker", "receiver", "decant.receiver", "glass", "strainer"].contains(key) ? 1 : 0
        case .rinse, .rim, .chill, .discardIce, .prep: return [target, "rinseBowl", "spoon", "straw"].contains(key) ? 1 : 0
        case .garnish, .serve: return key == "glass" || key.hasPrefix("garnish.") ? 1 : 0
        default: return 0
        }
    }
    func opacity(_ key: String) -> Double {
        let now = foreground(key, beat: frame.beat)
        let before = foreground(key, beat: max(0, frame.beat - 1))
        return 0.64 + 0.36 * (before + (now - before) * blend)
    }
}
