import Foundation

/// Pre-chilling water is independent of recipe ingredients and leaves before the spirit is added.
enum MixingMeltwater {
    static let color = "#DAE8EB"
    static let drain: ClosedRange<Double> = 0.43...0.72

    static func fraction(_ board: MixingStoryboard, at time: Double) -> Double {
        guard let drainIndex = board.beats.firstIndex(where: { $0.action == .prep(.discardMeltwater) }),
              let ice = board.beats.indices.first(where: { $0 < drainIndex && board.beats[$0].action == .ice })
        else { return 0 }
        let start = board.start(of: drainIndex)
        let accumulation = MixingMotionCurve.progress(time,
            from: board.start(of: ice) + board.beats[ice].duration * 0.8, to: start)
        let p = (time - start) / board.beats[drainIndex].duration
        return 0.06 * accumulation * (1 - MixingStoryboard.ease(MixingStoryboard.unit(p, from: drain.lowerBound, to: drain.upperBound)))
    }
}
