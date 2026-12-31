#if os(macOS)
import Catalog
import Ink
import SwiftUI
import Testing
@testable import Screens

/// A drink is touched where it is painted, whichever way the page is read.
@MainActor @Suite(.serialized) struct MenuPlacesTests {
    nonisolated private struct Case: CustomTestStringConvertible, Sendable {
        let style: DrinkMenu.PosterStyle, mirrored: Bool
        var testDescription: String { style.rawValue + (mirrored ? " from the right" : " from the left") }
    }
    nonisolated private static let cases = DrinkMenu.PosterStyle.paintings.flatMap { [Case(style: $0, mirrored: false), Case(style: $0, mirrored: true)] }

    @Test(arguments: cases) private func picturesAndTouchesShareOnePlace(_ each: Case) async throws {
        guard PigmentPress.shared != nil else { return }
        var menu = DrinkMenu(title: "Friday")
        menu.selectedPosterStyle = each.style
        for id in ["gin_tonic", "daiquiri", "negroni", "margarita"] { menu.add(try #require(Catalog.shared.recipe(id)), catalog: .shared) }
        let size = CGSize(width: 440, height: 900), drinks = menu.artworkPages(in: .shared)[0]
        let seen = Seen()
        let page = MenuPicture(menu: menu, catalog: .shared, small: true)
            .overlayPreferenceValue(MenuNameFrames.self) { frames in
                GeometryReader { page in
                    let wide = CGAffineTransform(scaleX: 1 / max(1, page.size.width), y: 1 / max(1, page.size.width))
                    let places = frames.spots.mapValues { page[$0.frame].applying(wide) }, names = frames.names.mapValues { page[$0].applying(wide) }
                    Color.clear.onChange(of: [places, names], initial: true) { (seen.places, seen.names) = (places, names) }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .frame(width: size.width)
            .environment(\.layoutDirection, each.mirrored ? .rightToLeft : .leftToRight)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: page)
        window.orderBack(nil)
        defer { window.close() }
        // These have no glasses; the names are what there is to touch.
        let named = each.style == .swatch || each.style == .poem
        for _ in 0..<2_400 where (named ? seen.names : seen.places).count < drinks.count { try await Task.sleep(for: .milliseconds(50)) }
        #expect((named ? seen.names : seen.places).count == drinks.count)
        // What the paint was mixed for, in page widths from the left edge of the glass everybody looks at.
        let scene = MenuCompositionScene(entries: drinks.map { MenuEntry($0, in: menu, catalog: .shared) }, style: each.style, paper: menu.selectedPaper,
                                         credit: each.style.isPicture || each.style == .group ? MenuCredit(menu) : nil)
        let painted = try #require(await MenuPigments.printed(scene.order(mirrored: each.mirrored, press: .cover)))
        for spot in scene.spots(painted) {
            let place = try #require(seen.places[drinks[spot.drink].id])
            #expect(abs(place.midX - spot.box.midX) < 0.005, "\(each.testDescription): \(drinks[spot.drink].snapshot.recipe.id)")
        }
        // The names stand where the same print has them. A line of the list also holds what is in the drink.
        if each.style.isPicture || each.style == .swatch {
            for mark in painted.marks where seen.names[drinks[mark.drink].id] != nil {
                #expect(abs(seen.names[drinks[mark.drink].id]!.midX - mark.center.x) < (each.style == .ledger ? mark.size.width / 2 : 0.05), "\(each.testDescription): \(drinks[mark.drink].snapshot.recipe.id)'s name")
            }
        } else if each.style == .dusk {
            #expect(drinks.allSatisfy { (seen.names[$0.id]!.midX > 0.5) == each.mirrored })
        }
    }

    /// Red names stand clear of each other and stay on the page.
    @Test func ringsAreSignedWhereThereIsRoom() {
        let page = CGRect(x: 0, y: 0, width: 440, height: 640)
        let rings = [CGRect(x: 10, y: 4, width: 120, height: 160), CGRect(x: 150, y: 4, width: 120, height: 160), CGRect(x: 310, y: 4, width: 126, height: 160)]
        let spots = MenuOrders.spots(rings.map { ($0, MenuOrders.measure("安安、小周")) }, avoiding: rings.map { $0.insetBy(dx: 12, dy: 12) }, on: page)
        #expect(spots.count == 3 && spots.allSatisfy(page.contains))
        #expect(!spots[0].intersects(spots[1]) && !spots[1].intersects(spots[2]))
        #expect(MenuOrders.measure(String(repeating: "长", count: 20)).width == 150)
    }

    @MainActor final class Seen { var places: [UUID: CGRect] = [:], names: [UUID: CGRect] = [:] }
}
#endif
