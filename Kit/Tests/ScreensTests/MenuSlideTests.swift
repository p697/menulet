import Catalog
import CoreGraphics
import Engine
import Foundation
import Ink
import Testing
@testable import Screens

struct MenuSlideTests {
    @Test func aPageTurnsWhenPulledFarEnoughOrThrown() {
        #expect(!PageThrow.turns(-100, speed: 0, over: 400) && PageThrow.turns(-120, speed: 0, over: 400) && PageThrow.turns(120, speed: 0, over: 400))
        #expect(PageThrow.turns(-29, speed: -650, over: 400) && PageThrow.turns(-90, speed: -800, over: 740), "A short fast flick")
        #expect(!PageThrow.turns(-39, speed: -400, over: 400))
        #expect(!PageThrow.turns(-150, speed: 700, over: 400), "Thrown back, it stays")
        #expect(PageThrow.turns(-330, speed: 200, over: 400))
        #expect(!PageThrow.turns(0, speed: -3_000, over: 400) && !PageThrow.turns(-50, speed: -900, over: 0))
    }

    @Test func thePageHeldBackGivesLessAndLess() {
        let pulls = [40.0, 120, 400, 4_000].map { PageThrow.rubber($0, over: 400) }
        #expect(pulls == pulls.sorted() && pulls[0] < 40 && pulls[3] < 200)
        #expect(PageThrow.rubber(-120, over: 400) == -pulls[1])
    }

    @Test func theFirstPageGoesBackDown() {
        #expect(PageThrow.leaves(90, speed: 0) && !PageThrow.leaves(89, speed: 100) && PageThrow.leaves(30, speed: 500))
        #expect(!PageThrow.leaves(140, speed: -400), "Pushed up again, it stays")
    }
}

@MainActor @Suite(.serialized) struct PaintingStoreTests {
    private func menu(_ style: DrinkMenu.PosterStyle, _ ids: [String] = ["margarita", "negroni", "daiquiri", "whiskey_sour", "espresso_martini"]) -> DrinkMenu {
        var menu = DrinkMenu(title: "酒吧经典五杯")
        menu.selectedPosterStyle = style
        for id in ids { if let recipe = Catalog.shared.recipe(id) { menu.add(recipe, catalog: .shared) } }
        return menu
    }

    private func scene(_ style: DrinkMenu.PosterStyle, _ ids: [String]? = nil) -> MenuCompositionScene {
        let menu = ids.map { menu(style, $0) } ?? menu(style)
        return MenuCompositionScene(entries: menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }, style: style, paper: menu.selectedPaper, credit: nil)
    }

    private func store(_ limit: Int = 96_000_000) -> PaintingStore {
        PaintingStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), limit: limit)
    }

    @Test func aPaintingComesBackAsItWas() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let order = scene(.window).order(mirrored: false, press: .cover), print = MenuPigments.print(order)
        guard let sheet = print.sheet else { return }
        store.write(print, as: order.file)
        let kept = try #require(store.read(order.file))
        #expect(kept.sheet?.image.width == sheet.image.width && kept.sheet?.image.height == sheet.image.height)
        #expect(kept.plates == print.plates && kept.marks.count == print.marks.count && kept.spare == print.spare)
        #expect(kept.sheet?.image.dataProvider?.data as Data? == sheet.image.dataProvider?.data as Data?)
        #expect(store.read("another") == nil)
        try Data("not a painting".utf8).write(to: store.folder.appending(path: order.file + ".painting"))
        #expect(store.read(order.file) == nil)
    }

    @Test func theNameFollowsEverythingThatIsPainted() {
        let order = scene(.window).order(mirrored: false, press: .page)
        #expect(order.file == scene(.window).order(mirrored: false, press: .page).file)
        let others = [scene(.lily).order(mirrored: false, press: .page), scene(.window).order(mirrored: true, press: .page),
                      scene(.window).order(mirrored: false, press: .cover), scene(.window, ["margarita", "negroni", "daiquiri", "whiskey_sour"]).order(mirrored: false, press: .page)]
        #expect(Set(others.map(\.file) + [order.file]).count == 5)
    }

    @Test func theOldestPaintingsMakeRoom() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let print = MenuPigments.print(scene(.window).order(mirrored: false, press: .cover))
        guard print.sheet != nil else { return }
        store.write(print, as: "a")
        let size = try FileManager.default.attributesOfItem(atPath: store.folder.appending(path: "a.painting").path)[.size] as? Int ?? 0
        var tight = store
        tight.limit = size * 5 / 2
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -500)], ofItemAtPath: store.folder.appending(path: "a.painting").path)
        tight.write(print, as: "b")
        #expect(tight.read("a") != nil, "Looked at again, it is the newest")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -400)], ofItemAtPath: store.folder.appending(path: "b.painting").path)
        tight.write(print, as: "c")
        #expect(tight.read("b") == nil && tight.read("a") != nil && tight.read("c") != nil)
    }

    /// A friend orders by touching the picture: every drink has its own place there, on the page.
    @Test(arguments: DrinkMenu.PosterStyle.allCases.filter(\.isPainting)) func everyDrinkHasItsPlace(_ style: DrinkMenu.PosterStyle) {
        let scene = scene(style), print = MenuPigments.print(scene.order(mirrored: false, press: .cover)), spots = scene.spots(print)
        guard print.sheet != nil else { return }
        #expect(Set(spots.map(\.drink)).count == spots.count && spots.allSatisfy { scene.entries.indices.contains($0.drink) })
        let page = CGRect(x: 0, y: 0, width: 1, height: scene.height / 440).insetBy(dx: -0.01, dy: -0.01)
        #expect(spots.allSatisfy { page.contains($0.box) && $0.box.width > 0.03 && $0.box.height > 0.02 }, "\(style) \(spots)")
        if style.isPicture && style != .ledger || style == .group || style == .light { #expect(spots.count == scene.entries.count, "\(style)") }
    }
}
