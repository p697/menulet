import SwiftUI

/// A small confirmation settles into the margin, with one light tap. No enlarged or rotated stamp.
private struct ConfirmIn: ViewModifier {
    let delay: Double
    @State private var appeared = false
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let visible = appeared || isStatic || reduceMotion
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 4)
            .sensoryFeedback(.impact(weight: .light), trigger: appeared) { _, new in new }
            .task {
                guard !appeared, !isStatic else { return }
                guard !reduceMotion else { appeared = true; return }
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                withAnimation(.easeOut(duration: 0.2)) { appeared = true }
            }
    }
}

extension View {
    public func confirmIn(delay: Double = 0.15) -> some View { modifier(ConfirmIn(delay: delay)) }
}
