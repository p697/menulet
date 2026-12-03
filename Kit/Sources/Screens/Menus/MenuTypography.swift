import Catalog
import Foundation
import Ink
import SwiftUI

struct MenuTypography {
    var scale = 1.0
    var spacing = 1.0
    var strength = false
    var measures = false
    var select: ((UUID) -> Void)?
}

extension EnvironmentValues {
    @Entry var menuTypography = MenuTypography()
}

public extension DrinkMenu {
    func artworkTheme(following theme: InkTheme) -> InkTheme {
        var result = selectedPaper.theme
        result.artStyle = designOptions.artStyle ?? theme.artStyle
        return result
    }
}
