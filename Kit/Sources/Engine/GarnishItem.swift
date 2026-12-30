import Catalog

extension Garnish {
    /// What has to be at home to dress a glass with this. Nil for decorations without a catalog ingredient.
    public var item: RecipeItem? {
        let pair: (IngredientID, Amount)? = switch self {
        case .lemonWheel, .lemonWedge, .lemonTwist: ("lemon", Amount(1, .slice))
        case .limeWheel, .limeWedge, .limeTwist: ("lime", Amount(1, .slice))
        case .orangeWheel, .orangeSlice, .orangeTwist: ("orange", Amount(1, .slice))
        case .grapefruitSlice, .grapefruitTwist: ("grapefruit", Amount(1, .slice))
        case .cherry: ("cocktail_cherry", Amount(1, .piece))
        case .olive: ("olives", Amount(1, .piece))
        case .mint: ("mint", Amount(1, .sprig))
        case .basil: ("basil", Amount(1, .sprig))
        case .coriander: ("cilantro", Amount(1, .sprig))
        case .chili: ("chili", Amount(1, .piece))
        case .passionFruit: ("passion_fruit", Amount(0.5, .piece))
        case .grapes: ("grapes", Amount(3, .piece))
        case .rosemary: ("rosemary", Amount(1, .sprig))
        case .cucumber: ("cucumber", Amount(1, .slice))
        case .strawberry: ("strawberry", Amount(1, .piece))
        case .pineapple: ("pineapple", Amount(1, .wedge))
        case .appleSlice: ("apple", Amount(1, .slice))
        case .lychee: ("lychee", Amount(1, .piece))
        case .cinnamon: ("cinnamon", Amount(1, .piece))
        case .nutmeg: ("nutmeg", Amount(1, .pinch))
        case .saltRim: ("salt", Amount(1, .pinch))
        case .sugarRim: ("sugar", Amount(1, .pinch))
        default: nil
        }
        return pair.map { RecipeItem($0.0, $0.1, optional: true) }
    }
}
