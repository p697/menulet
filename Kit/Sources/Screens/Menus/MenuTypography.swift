import Catalog
import Foundation
import Ink
import SwiftUI

struct MenuTypography {
    var scale = 1.0
    var spacing = 1.0
    var strength = false
    var measures = false
}

extension EnvironmentValues {
    @Entry var menuTypography = MenuTypography()
}
