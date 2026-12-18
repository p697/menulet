import Catalog
import SwiftUI

public struct JournalEmptyGlass: View {
    let glass: Glassware
    public init(_ glass: Glassware = .rocks) { self.glass = glass }
    public var body: some View { BarToolIllustration(.glass(glass)).accessibilityHidden(true) }
}
