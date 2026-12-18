import Catalog
import SwiftUI

/// Things on the bar besides the bottles: tools, an empty glass, ice.
public enum BarTool: Hashable, Sendable {
    case shaker, strainer, muddler, barSpoon, blender, jigger
    /// Cut-glass stirring vessel, for stirred drinks served without ice.
    case mixingGlass
    /// The empty glass the drink is served in.
    case glass(Glassware)
    /// Ice as it goes into the glass or tin. `.none` draws nothing.
    case ice(Ice)

    /// Share one scale across the live guide and its paper fallback. This
    /// is the width of a detached accessory in units of the stage height.
    public var vignetteSize: CGFloat {
        switch self {
        case .jigger: 0.31
        case .muddler, .barSpoon, .strainer: 0.39
        case .mixingGlass, .ice: 0.47
        case .shaker: 0.52
        case .blender: 0.66
        case .glass: 0
        }
    }

    /// Small static prints for the preparation shelf and recipe cards. Never
    /// decode these on a film frame; moving tools have their own geometry.
    var printKey: String? {
        switch self {
        case .glass(let kind): "glass-" + kind.rawValue
        case .ice(.none), .ice(.hot): nil
        case .ice(let kind): "ice-" + kind.rawValue
        case .shaker: "tool-shaker"
        case .strainer: "tool-strainer"
        case .jigger: "tool-jigger"
        case .mixingGlass: "tool-mixingGlass"
        case .muddler: "tool-muddler"
        case .blender: "tool-blender"
        case .barSpoon: "tool-barSpoon"
        }
    }
}

/// Static vignettes use the same paper cutouts in the guide and the share card.
public struct BarToolIllustration: View {
    let tool: BarTool
    public init(_ tool: BarTool, seed: UInt64 = 1) { self.tool = tool }

    public var body: some View {
        if CoastArt.available, let key = tool.printKey {
            CoastArt(key).scaledToFit()
        } else if tool == .ice(.hot) {
            Image(systemName: "flame")
        } else if tool != .ice(.none) {
            Image(systemName: "wineglass")
        }
    }
}

/// Noninteractive guide for a device without a live counter.
public struct CounterScene: View {
    public static let glassShare: CGFloat = 0.8
    let glass: Glassware
    let drink: DrinkSpec?
    let tool: BarTool?

    public init(glass: Glassware, drink: DrinkSpec? = nil, tool: BarTool? = nil, seed: UInt64 = 1) {
        self.glass = glass
        self.drink = drink
        self.tool = tool
    }

    public var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            if let tool, tool != .glass(glass) { BarToolIllustration(tool) }
            if let drink { DrinkIllustration(drink) }
            else { BarToolIllustration(.glass(glass)) }
        }
        .accessibilityHidden(true)
    }
}
