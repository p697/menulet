import Catalog
import CoreGraphics
import Foundation

/// Tool ownership crosses recipe-step boundaries, but not a vessel change or a reloading action.
/// These rules use the score rather than playback history, so scrubbing and excerpts agree.
enum MixingToolContinuity {
    enum Tool: String, CaseIterable { case spoon, muddler, whisk, jigger }

    static func uses(_ tool: Tool, in beat: MixingStoryboard.Beat) -> Bool {
        switch tool {
        case .spoon:
            if beat.action == .stir || beat.technique == .alongSpoon { return true }
            if case .float = beat.action { return true }
        case .muddler: return beat.action == .muddle
        case .whisk: return beat.action == .whisk
        case .jigger:
            if case .pour(_, _, true) = beat.action { return true }
        }
        return false
    }

    static func connects(_ tool: Tool, in board: MixingStoryboard, from: Int, to: Int) -> Bool {
        guard to == from + 1, board.beats.indices.contains(from), board.beats.indices.contains(to) else { return false }
        let a = board.beats[from], b = board.beats[to]
        return uses(tool, in: a) && uses(tool, in: b) && board.target(for: a) == board.target(for: b)
    }

    // Finish the actual work before handing off; start the next stroke only after taking over.
    static func departure(_ beat: MixingStoryboard.Beat) -> Double {
        switch beat.action {
        case .stir, .muddle: 0.86
        case .whisk: 0.84
        default: 0.80
        }
    }
    static func arrival(_ beat: MixingStoryboard.Beat) -> Double {
        beat.action == .stir || beat.action == .whisk ? 0.18 : 0.22
    }
}

extension Choreography {
    /// Only the first action takes a tool from storage and only the last puts it back.
    /// Between uses, one continuous clock spans the outgoing and incoming beat.
    func workingTool(_ tool: MixingToolContinuity.Tool, rest: Pose, glass: Pose, shaker: Pose) -> Pose {
        let index = state.beat, beat = storyboard.beats[index], p = state.progress
        guard MixingToolContinuity.uses(tool, in: beat) else { return rest }
        let incoming = MixingToolContinuity.connects(tool, in: storyboard, from: index - 1, to: index)
        let outgoing = MixingToolContinuity.connects(tool, in: storyboard, from: index, to: index + 1)
        func bridge(_ from: Int, _ to: Int) -> Pose {
            let leave = MixingToolContinuity.departure(storyboard.beats[from])
            let enter = MixingToolContinuity.arrival(storyboard.beats[to])
            let a = toolPlacement(at: from, phase: leave, glass: glass, shaker: shaker).inside
            let b = toolPlacement(at: to, phase: enter, glass: glass, shaker: shaker).inside
            let start = storyboard.start(of: from) + storyboard.beats[from].duration * leave
            let end = storyboard.start(of: to) + storyboard.beats[to].duration * enter
            return blend(a, b, MixingMotionCurve.progress(time, from: start, to: end))
        }
        if incoming && p < MixingToolContinuity.arrival(beat) { return bridge(index - 1, index) }
        if outgoing && p > MixingToolContinuity.departure(beat) { return bridge(index, index + 1) }
        let placement = toolPlacement(at: index, phase: p, glass: glass, shaker: shaker)
        var pose = placement.inside
        if !incoming {
            pose = blend(rest, placement.above, span(p, 0, 0.12), arc: 20)
            pose = blend(pose, placement.inside, span(p, 0.12, 0.22))
        }
        if !outgoing {
            pose = blend(pose, placement.above, span(p, 0.80, 0.89))
            pose = blend(pose, rest, span(p, 0.89, 1), arc: 20)
        }
        return pose
    }

    private func toolPlacement(at index: Int, phase p: Double, glass: Pose, shaker: Pose) -> (above: Pose, inside: Pose) {
        let beat = storyboard.beats[index]
        let mixing = storyboard.target(for: beat) == .mixing
        let parent = mixing ? shaker : glass
        let mouthY = MixingVesselGeometry(vessel: storyboard.vessel(at: time)).mouthY
        let rim = mixing ? shaker.point(CGPoint(x: 0, y: mouthY))
            : glass.point(CGPoint(x: geometry.rim.center.x - 50, y: geometry.rim.center.y - 134))
        switch beat.action {
        case .stir:
            let circulation = MixingStirring(phase: p)
            let angle = circulation.angle, activity = circulation.activity
            let lifting = storyboard.beats.contains { $0.action == .muddle }
            let bottom = mixing ? shaker.point(CGPoint(x: 0, y: 32)) : glass.point(CGPoint(x: 0, y: -27))
            return (Pose(parent.x, rim.y - 24), Pose(
                parent.x + (lifting ? 5 : 13) * sin(angle) * activity,
                bottom.y + (lifting ? -15 * (1 - cos(angle)) : 4 * cos(angle)) * activity,
                rotation: (lifting ? 3 : 6) * sin(angle) * activity))
        case .muddle:
            let pressing = span(p, 0.18, 0.27) * (1 - span(p, 0.74, 0.84))
            let press = (1 - cos(span(p, 0.22, 0.79) * .pi * 6)) * 0.5 * pressing
            let bottom = mixing ? shaker.point(CGPoint(x: 0, y: 42))
                : glass.point(CGPoint(x: 0, y: geometry.liquidBottom - 141))
            return (Pose(parent.x, rim.y - 25), Pose(bottom.x, bottom.y - 10 * (1 - press)))
        case .whisk:
            let seconds = storyboard.start(of: index) + storyboard.beats[index].duration * p
            let activity = span(p, 0.18, 0.25) * (1 - span(p, 0.76, 0.84))
            return (Pose(251, rim.y - 18), Pose(251 + sin(seconds * 19) * 8 * activity,
                310 + cos(seconds * 19) * 3 * activity, rotation: sin(seconds * 19) * 8 * activity))
        default: // Spoon-guided pours and floating share the same through-the-mouth entry.
            let frame = index == state.beat && p == state.progress ? state
                : storyboard.frame(at: storyboard.start(of: index) + storyboard.beats[index].duration * p)
            let surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop)
                * storyboard.drink.look.fill * min(1, frame.liquids.reduce(0) { $0 + $1.serving }
                    / max(1, storyboard.ingredients.reduce(0) { $0 + $1.millilitres }))
            let contact = glass.point(CGPoint(x: geometry.rim.rx * 0.25,
                y: (beat.technique == .alongSpoon ? geometry.liquidBottom - 12 : surface - 2) - 134))
            return (Pose(rim.x, rim.y - 14, rotation: -4, scale: 0.88),
                    Pose(contact.x, contact.y, rotation: -4, scale: 0.88))
        }
    }
}
