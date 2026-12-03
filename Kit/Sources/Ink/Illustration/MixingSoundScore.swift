import Foundation

/// Small, seekable Foley cues taken from the same visible streams and ice contacts as the renderer.
/// Built once off the main actor; the frame loop only looks up the current cues.
public struct MixingSoundScore: Sendable {
    public struct Cue: Sendable, Equatable, Identifiable {
        public let id: Int
        public let asset: String
        public let start: Double
        public let duration: Double
        public var end: Double { start + duration }
    }
    public let cues: [Cue]

    public init(_ board: MixingStoryboard) {
        var cues: [Cue] = []
        func append(_ asset: String, _ start: Double, _ duration: Double) {
            guard start.isFinite, duration.isFinite, duration > 0.02 else { return }
            cues.append(.init(id: cues.count, asset: asset, start: max(0, start), duration: min(duration, board.duration - start)))
        }
        var pour = 0, ice = 0
        let rate = 30.0
        for (index, beat) in board.beats.enumerated() {
            if Task.isCancelled { break }
            let start = board.start(of: index), duration = beat.duration
            switch beat.action {
            case .pour, .float, .rinse, .strain, .dump, .decant, .returnToMixing, .roll, .prep(.discardMeltwater):
                var opened: Double?
                let samples = Int(ceil(duration * rate))
                for tick in 0...samples {
                    let offset = min(duration, Double(tick) / rate)
                    let flowing = tick < samples && MixingMotion.sample(board, at: start + offset).streams.contains { $0.strength > 0.035 }
                    if flowing && opened == nil { opened = offset }
                    if !flowing, let from = opened {
                        let asset: String
                        if [.strain, .dump].contains(beat.action) { asset = "strain" }
                        else { asset = "pour-\(pour % 4 + 1)"; pour += 1 }
                        append(asset, start + from, offset - from + 0.025)
                        opened = nil
                    }
                }
            case .ice:
                func landed(at time: Double) -> Set<String> {
                    Set(MixingMotion.sample(board, at: time).ice.filter(\.landed).map { "\($0.target):\($0.id)" })
                }
                var previous = landed(at: start)
                for tick in 1...Int(ceil(duration * rate)) {
                    let offset = min(duration - 0.000001, Double(tick) / rate)
                    let now = landed(at: start + offset)
                    for _ in now.subtracting(previous).sorted() {
                        append("ice-\(ice % 5 + 1)", start + offset - 0.012, 0.17)
                        ice += 1
                    }
                    previous = now
                }
            case .shake:
                // A dry shake must not play an ice-filled shaker recording.
                if board.frame(at: start).mixingIce > 0.001 {
                    append("shake", start + duration * 0.18, duration * 0.64)
                }
            case .stir:
                append("stir", start + duration * 0.18, duration * 0.68)
            case .seal: append("seal", start + duration * 0.3, min(0.52, duration * 0.7))
            case .unseal: append("unseal", start + duration * 0.3, min(0.54, duration * 0.7))
            default: break
            }
        }
        self.cues = cues.sorted { $0.start < $1.start }
    }

    public func active(at time: Double) -> [Cue] {
        guard time.isFinite else { return [] }
        return cues.filter { $0.start <= time && time < $0.end }
    }
}
