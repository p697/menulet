import SwiftUI

/// Carries a source only for the duration of a navigation action. Pickers can reuse the same rows without routing.
public struct InkZoom: Sendable {
    public let namespace: Namespace.ID?
    private let action: @MainActor @Sendable (String, @MainActor () -> Void) -> Void

    public init(namespace: Namespace.ID? = nil,
                action: @escaping @MainActor @Sendable (String, @MainActor () -> Void) -> Void = { _, perform in perform() }) {
        self.namespace = namespace
        self.action = action
    }

    @MainActor public func from(_ source: String, perform: @MainActor () -> Void) { action(source, perform) }
}

extension EnvironmentValues {
    @Entry public var inkZoom = InkZoom()
}

extension View {
    public func inkZoomSource(_ id: String) -> some View { modifier(InkZoomModifier(id: id, destination: false)) }
    public func inkZoomDestination(_ id: String?) -> some View { modifier(InkZoomModifier(id: id, destination: true)) }
}

private struct InkZoomModifier: ViewModifier {
    let id: String?
    let destination: Bool
    @Environment(\.inkZoom) private var zoom
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder func body(content: Content) -> some View {
        #if os(iOS)
        if !isStatic, !reduceMotion, let id, let namespace = zoom.namespace {
            if destination { content.navigationTransition(.zoom(sourceID: id, in: namespace)) }
            else { content.matchedTransitionSource(id: id, in: namespace) }
        } else { content }
        #else
        content
        #endif
    }
}
public func roomMark(_ s: String) { NSLog("ROOMMARK %.3f %@", CACurrentMediaTime(), s) } // ROOMMARK
import QuartzCore // ROOMMARK
import Foundation // ROOMMARK
