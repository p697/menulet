import Catalog
import SwiftUI

extension View {
    /// Presented navigation roots need an explicit direction when the app language differs from iOS.
    public func localizedInterface() -> some View {
        environment(\.locale, L10n.locale)
            .environment(\.layoutDirection, L10n.isRTL ? .rightToLeft : .leftToRight)
    }
}
