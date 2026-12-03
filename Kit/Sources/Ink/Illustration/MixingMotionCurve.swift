import Foundation

/// Smooth timing shared by tools approaching the counter and wrist turns passing a spill point.
enum MixingMotionCurve {
    /// Zero velocity and acceleration at either end.
    static func progress(_ phase: Double, from: Double, to: Double) -> Double {
        let t = MixingStoryboard.unit(phase, from: from, to: to)
        return min(1, max(0, t * t * t * (10 + t * (-15 + 6 * t))))
    }

    /// Quintic Hermite segment. Shared endpoint velocities and zero endpoint accelerations
    /// let adjacent turns meet without forcing an artificial pause at the spill threshold.
    static func turn(_ phase: Double, interval: ClosedRange<Double>,
                     from: Double, to: Double, startVelocity: Double, endVelocity: Double) -> Double {
        let h = interval.upperBound - interval.lowerBound
        let t = MixingStoryboard.unit(phase, from: interval.lowerBound, to: interval.upperBound)
        let d = to - from, a = startVelocity * h, b = endVelocity * h
        return from + a * t + (10 * d - 6 * a - 4 * b) * pow(t, 3)
            + (-15 * d + 8 * a + 7 * b) * pow(t, 4) + (6 * d - 3 * a - 3 * b) * pow(t, 5)
    }
}
