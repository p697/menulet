#if os(iOS)
import UIKit
#endif

/// Feedback for completed model actions. Selection and animated landings use their view's sensoryFeedback instead.
@MainActor
public enum InkFeedback {
    public static func added() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    public static func removed() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    public static func saved() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}
