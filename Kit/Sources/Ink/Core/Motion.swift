import SwiftUI

extension Animation {
    /// State changes still happen immediately when motion is reduced.
    public static func ink(_ animation: Animation = .snappy, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

extension AnyTransition {
    /// A short opacity change replaces movement for readers who reduce motion.
    public static func ink(_ transition: AnyTransition, reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : transition
    }
}
