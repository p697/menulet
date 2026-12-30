import Catalog
import Foundation

/// One purchase, kept for good: every way of painting a menu. Recipes, colours, the shelf and evenings are free.
public enum PlusAccess {
    public static let productID = "com.ziweiliu.xiaojiudan.plus.lifetime"

    /// What the app has always painted with, and the stained glass every month is made in. 几何 took the place of 剪影 and
    /// stays free with it. Anything added since is Plus.
    static let free: Set<DrinkMenu.PosterStyle> = [
        .dusk, .group, .swatch, .poem, .light, .window, .shape, .cut,
        .signature, .signatureList, .handwritten, .gilded, .cellar, .list
    ]

    public static func needsPlus(_ style: DrinkMenu.PosterStyle) -> Bool { !free.contains(style) }

    /// A menu can be painted, saved and looked at in any style. Plus is asked for when it leaves the app: as a picture, or in a friend's hands.
    public static func canHandOut(_ menu: DrinkMenu, purchased: Bool) -> Bool { purchased || !needsPlus(menu.selectedPosterStyle) }

    /// The styles being sold, in the order they are turned.
    public static var paintings: [DrinkMenu.PosterStyle] { DrinkMenu.PosterStyle.paintings.filter(needsPlus) }
}
