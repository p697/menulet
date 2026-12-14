import Catalog
import Ink
import SwiftUI

/// The application can supply a device renderer for supported storyboards.
/// Gallery, widget, unsupported programs and static exports keep MixingScene.
/// The screen continues to own transport, captions, audio and accessibility.
public struct AtelierFilm: Sendable {
    public typealias Factory = @MainActor @Sendable (MixingStoryboard) -> AtelierFilm?
    /// During preparation show only the tool and the current measure. The
    /// finished glass keeps its pose while its own colour spreads into the page.
    public enum Picture: Sendable {
        case step(BarTool)
        case served(revealed: Bool)
    }
    public typealias Counter = @MainActor @Sendable (Glassware, Ice, DrinkSpec?, Picture) -> AnyView?
    let frame: @MainActor @Sendable (Double) -> AnyView

    public init(frame: @escaping @MainActor @Sendable (Double) -> AnyView) {
        self.frame = frame
    }
}

extension EnvironmentValues {
    @Entry public var atelierFilm: AtelierFilm.Factory? = nil
    @Entry public var atelierCounter: AtelierFilm.Counter? = nil
}
