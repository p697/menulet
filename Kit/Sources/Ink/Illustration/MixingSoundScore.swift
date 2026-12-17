import Foundation

/// Small, seekable Foley cues timed to the transfer windows of each beat.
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
        for (index, beat) in board.beats.enumerated() {
            if Task.isCancelled { break }
            let start = board.start(of: index), duration = beat.duration
            switch beat.action {
            case .ice:
                let single = board.target(for: beat) == .serving && board.drink.ice.isSinglePiece
                for phase in single ? [0.4] : [0.4, 0.55, 0.7] {
                    append("ice-\(ice % 5 + 1)", start + phase * duration, min(0.17, duration * (1 - phase)))
                    ice += 1
                }
            case .pour, .float, .rinse, .strain, .dump, .decant, .returnToMixing, .roll, .prep(.discardMeltwater):
                let windows: [ClosedRange<Double>]
                switch beat.action {
                case .pour(_, _, true): windows = [MixingStoryboard.measuredFill, MixingStoryboard.measuredEmpty]
                case .rinse: windows = [MixingStoryboard.rinseFill, MixingStoryboard.rinseDrain]
                case .strain, .dump, .returnToMixing: windows = [MixingStoryboard.strainPour]
                case .roll: windows = [0.16...0.39, 0.66...0.89]
                default: windows = [MixingStoryboard.directPour]
                }
                for window in windows {
                    let strain = [.strain, .dump].contains(beat.action)
                    append(strain ? "strain" : "pour-\(pour % 4 + 1)", start + duration * window.lowerBound,
                           duration * (window.upperBound - window.lowerBound))
                    if !strain { pour += 1 }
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
