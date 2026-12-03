import Catalog
import Engine
import Foundation
import Ink
import SwiftUI

struct GallerySheet {
    let name: String
    /// Amounts read in millilitres unless a sheet is about ounces, whatever the Mac's region.
    let volume: VolumeUnit
    /// The app's language for the sheet; Simplified Chinese, the source, unless given.
    let language: String?
    let make: @MainActor () -> AnyView

    init(_ name: String, volume: VolumeUnit = .millilitres, language: String? = nil, _ make: @escaping @MainActor () -> some View) {
        self.name = name
        self.volume = volume
        self.language = language
        self.make = { AnyView(make()) }
    }

    /// The sheet in Chinese, and in English as `<name>-en`. Make the copy inside `make` (`L10n.tr`), not before.
    static func bilingual(_ name: String, _ make: @escaping @MainActor () -> some View) -> [GallerySheet] {
        [GallerySheet(name, make), GallerySheet(name + "-en", language: "en", make)]
    }

    /// Every sheet the gallery can render. Each feature contributes its own list.
    @MainActor static var all: [GallerySheet] {
        CoreSheets.all + TonightSheets.all + RecipeSheets.all + CabinetSheets.all + MenuSheets.all
            + JournalSheets.all + OnboardingSheets.all + ShareSheets.all + WidgetSheets.all + ComposerSheets.all + FollowSheets.all + SearchSheets.all + PartySheets.all + TweaksSheets.all + MixingSheets.all + PlusSheets.all + DrinkMenuSheets.all
    }
}

/// iPhone 17 Pro screen (402 × 874 pt) with room for the status bar.
struct Phone<Content: View>: View {
    var height: CGFloat = 874
    var width: CGFloat = 402
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.top, 54)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(PaperBackground())
            .clipped()
    }
}

/// Fixed sample data so every render is identical.
enum Sample {
    static let catalog = Catalog.shared
    static let date = Date(timeIntervalSince1970: 1_791_640_000)
    static let pantry = Pantry(owned: ["gin", "white_rum", "vodka", "campari", "lime_juice", "soda_water", "tonic_water", "cola",
                                       "simple_syrup", "mint", "coffee_liqueur", "cream", "jasmine_tea", "vitamin_c_drink",
                                       "orange_juice", "grenadine", "tequila"])
    static var menu: MenuBuilder.Menu { MenuBuilder(catalog: catalog).menu(for: pantry, on: date) }
}

/// Non-lazy grid: ImageRenderer does not lay out lazy containers off screen.
struct Rows<Item, Cell: View>: View {
    let items: [Item]
    let columns: Int
    let spacing: CGFloat
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: 14) {
                    ForEach(start..<min(start + columns, items.count), id: \.self) { index in cell(items[index]) }
                }
            }
        }
    }
}
