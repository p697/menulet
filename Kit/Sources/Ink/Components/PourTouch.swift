#if os(iOS)
import CoreHaptics
import UIKit

/// What a pour feels like: a low, steady run that firms up as the glass fills, a tick for each new paint and a soft landing
/// for the next glass. Only a hand on the glass feels it.
@MainActor final class PourTouch {
    private var engine: CHHapticEngine?
    private var run: CHHapticAdvancedPatternPlayer?
    private let tick = UIImpactFeedbackGenerator(style: .light)
    private let land = UIImpactFeedbackGenerator(style: .soft)
    private let full = UIImpactFeedbackGenerator(style: .medium)

    func start(at height: Double) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        if engine == nil {
            engine = try? CHHapticEngine()
            engine?.isAutoShutdownEnabled = true
            engine?.playsHapticsOnly = true
        }
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: 1), .init(parameterID: .hapticSharpness, value: 0.1)], relativeTime: 0, duration: 30)
        guard let engine, (try? engine.start()) != nil, let pattern = try? CHHapticPattern(events: [event], parameters: []),
              let run = try? engine.makeAdvancedPlayer(with: pattern) else { return }
        self.run = run
        fill(height)
        try? run.start(atTime: CHHapticTimeImmediate)
    }

    func fill(_ height: Double) {
        let level = Float(max(0, min(1, height)))
        try? run?.sendParameters([.init(parameterID: .hapticIntensityControl, value: 0.16 + 0.14 * level, relativeTime: 0),
                                  .init(parameterID: .hapticSharpnessControl, value: 0.15 * level, relativeTime: 0)], atTime: CHHapticTimeImmediate)
    }

    func stop() {
        try? run?.stop(atTime: CHHapticTimeImmediate)
        run = nil
    }

    func change() { tick.impactOccurred(intensity: 0.6) }
    func arrive() { land.impactOccurred(intensity: 0.45) }
    func finish() { full.impactOccurred() }
}
#endif
