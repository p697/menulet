import Engine
import Ink

/// One quiet, interruptible voice. Timings are relative to the movement, so
/// stopping midway through a shake never leaves a second, disembodied rattle.
@MainActor final class CoastSounds {
    private struct Cue {
        let asset: String
        let at: Double
        let volume: Float
        let loop: Bool
        init(_ asset: String, _ at: Double, level: Float = 0.84, loop: Bool = false) {
            self.asset = asset
            self.at = at
            volume = level
            self.loop = loop
        }
    }

    private let player = MixingSoundPlayer()
    private var delayed: Task<Void, Never>?
    private var moving = false

    /// The caller updates this only on a transition between moving and resting.
    func setMoving(_ newValue: Bool) {
        guard moving != newValue else { return }
        moving = newValue
        player.setLoopPlaying(newValue)
    }

    func press() {
        stop()
        schedule([Cue("crush", 0)], start: CoastSession.now)
    }

    func play(_ motion: CoastMotion) {
        if case .released = motion.phase, !motion.usesPipette { stop(); return }
        if case .lifting = motion.phase {
            if motion.move != .muddle { stop() }
            return
        }
        let cues: [Cue]
        switch motion.move {
        case .pour where motion.usesPipette:
            // Drop n may already be in flight on release. Cancel only the
            // pending cues and keep its impact at the original contact time.
            let now = CoastSession.now - motion.start
            delayed?.cancel()
            if motion.reduced && motion.phase == .automatic {
                cues = [Cue("drop", 0)]
            } else {
                cues = motion.pipetteTouches.filter { $0 >= now }.map { Cue("drop", $0) }
            }
        case .pour:
            if case .automatic = motion.phase, CoastSession.now - motion.start > 0.12, player.hasEffect { return }
            cues = [Cue("pour-2", CoastFlow.approach - 0.04, loop: motion.phase == .holding)]
        case .mix(.shake) where !motion.reduced:
            let transfer = motion.shakeTransfer
            switch motion.phase {
            case .shaking:
                cues = [Cue("seal", 0.12, level: 0.6), Cue("shake", 0.35, level: 0.74, loop: true)]
            case .decanting(let released):
                let kick = max(0.49, released)
                cues = [Cue("shake", kick, level: 0.58), Cue("unseal", transfer - 0.25, level: 0.62),
                        Cue("strain", transfer + 0.16)]
            default:
                cues = [Cue("seal", 0.23, level: 0.6), Cue("shake", 0.52, level: 0.74),
                        Cue("unseal", 1.34, level: 0.62), Cue("strain", transfer + 0.16)]
            }
        case .mix(let method):
            cues = [Cue(method == .shake ? "shake" : "stir", 0.06, loop: motion.phase == .circling)]
        case .ice(let ice) where ice != .none:
            cues = [Cue(ice.isSinglePiece ? "ice-1" : "ice-2", 0.22)]
        case .sugar(let amount?) where amount.unit == .tsp:
            cues = amount.value > 1 ? [Cue("sprinkle", 0.31), Cue("sprinkle", 0.87)] : [Cue("sprinkle", 0.35)]
        case .sugar(.some): cues = [Cue("seal", 0.48, level: 0.74)]
        case .muddle:
            cues = [Cue("crush", 0.43), Cue("crush", 0.82, level: 0.58), Cue("crush", 1.21, level: 0.42)]
        case .empty where motion.phase == .bloom: cues = [Cue("finish", 0.09, level: 0.75)]
        default: return
        }
        if !motion.usesPipette { stop() }
        moving = motion.phase == .shaking
        schedule(cues, start: motion.start)
    }

    private func schedule(_ cues: [Cue], start: Double) {
        guard !cues.isEmpty else { return }
        delayed = Task { [weak self, player] in
            guard await player.prepareEffects() else { return }
            for cue in cues {
                let delay = cue.at - (CoastSession.now - start)
                if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                guard !Task.isCancelled, let self else { return }
                player.playEffect(cue.asset, volume: cue.volume, loop: cue.loop,
                                  playing: cue.asset != "shake" || !cue.loop || moving)
            }
        }
    }

    func stop() {
        delayed?.cancel()
        delayed = nil
        moving = false
        player.stop()
    }
}
