import Catalog
import CoreGraphics
import Engine
import Foundation
import Ink
import SwiftUI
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

    @Test func aPagePulledAndBroughtBackStays() {
        #expect(PageThrow.speed(-900, at: -6, farthest: 210) == 0, "Down and up again, a little past home")
        #expect(PageThrow.speed(900, at: 30, farthest: -200) == 0)
        #expect(PageThrow.speed(-900, at: -60, farthest: -60) == -900 && PageThrow.speed(-900, at: -60, farthest: 9) == -900)
        // Without speed, less than a third of the page is not enough.
        #expect(!PageThrow.turns(-240, speed: 0, over: 860) && PageThrow.turns(-260, speed: 0, over: 860))
        #expect(FingerRest.isRest(0.8) && !FingerRest.isRest(0.03))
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

/// Nobody should look at bare ground: a cover shows what was finished anywhere, and until then its glasses.
@MainActor @Suite(.serialized) struct MenuCoverPaintTests {
    /// Drinks no other test puts together in this order, so nothing of the page is on the rack yet.
    private func menu(_ style: DrinkMenu.PosterStyle, _ ids: String...) -> DrinkMenu {
        var menu = DrinkMenu(title: "十二月")
        menu.selectedPosterStyle = style
        for id in ids { if let recipe = Catalog.shared.recipe(id) { menu.add(recipe, catalog: .shared) } }
        return menu
    }

    private func order(_ menu: DrinkMenu, _ press: MenuPress) -> MenuPigments.Order {
        let scene = MenuCompositionScene(entries: menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }, style: menu.selectedPosterStyle, paper: menu.selectedPaper, credit: MenuCredit(menu))
        return scene.order(mirrored: false, press: press)
    }

    @Test func aFinishedPageIsTheCoverToo() async throws {
        let menu = menu(.window, "mojito", "negroni"), page = order(menu, .page), cover = order(menu, .cover)
        #expect(page.page == cover.page && page.key != cover.key && MenuPigments.alike(cover) == nil)
        let large = MenuPigments.print(page)
        guard large.sheet != nil else { return }
        #expect(MenuPigments.ready(cover) == nil && MenuPigments.alike(cover)?.fine == true, "The cover has it to show at once")
        let small = try #require(await MenuPigments.printed(cover, for: .cover))
        #expect(small.sheet?.image.width == cover.shape.width)
        #expect(small.marks.map(\.center) == large.marks.map(\.center) && small.plates == large.plates)
        // Painted anew it would be cut into other pieces of glass than the large one.
        let image = try #require(large.sheet?.image), anew = try #require(PigmentEasel(width: cover.shape.width, tall: Double(image.height) / Double(image.width)))
        PigmentEasel.put(image, in: CGRect(x: 0, y: 0, width: PigmentEasel.across, height: anew.tall), on: anew.page)
        #expect(small.sheet?.image.dataProvider?.data as Data? == anew.finish()?.image.dataProvider?.data as Data?)
    }

    @Test func aSmallPaintingStandsInForTheLargeOne() {
        let menu = menu(.window, "spritz", "negroni"), page = order(menu, .page)
        guard MenuPigments.print(order(menu, .cover)).sheet != nil else { return }
        #expect(MenuPigments.ready(page) == nil && MenuPigments.alike(page)?.fine == false)
        #expect(MenuPigments.print(page).sheet?.image.width == page.shape.width, "And is never blown up into it")
    }

    #if os(macOS)
    /// On the wall itself: the glasses are there first, and a cover that waits gets the page as soon as that is dry, whoever asked for it.
    @Test func whatIsFinishedReachesTheWaitingCover() async throws {
        guard PigmentPress.shared != nil else { return }
        let menu = menu(.window, "daiquiri", "mojito", "negroni")
        var wet: [Int] = [], bare: [Int] = []
        let cover = MenuCover(menu: menu, catalog: .shared).frame(width: 160)
            .onPreferenceChange(MenuDrying.self) { count in MainActor.assumeIsolated { wet.append(count) } }
            .onPreferenceChange(MenuBare.self) { count in MainActor.assumeIsolated { bare.append(count) } }
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 160, height: 208), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: cover)
        window.orderBack(nil)
        defer { window.close() }
        // The cover waits in line behind the page somebody opened meanwhile.
        let page = Task { await MenuPigments.printed(order(menu, .page)) }
        for _ in 0..<2_400 where wet.last != 0 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(wet.last == 0 && bare.last == 0)
        #expect(await page.value?.sheet != nil)
    }
    #endif

    @Test(arguments: DrinkMenu.PosterStyle.allCases.filter(\.isPicture)) func theGlassesStandWhereThePaintingHasThem(_ style: DrinkMenu.PosterStyle) async {
        let order = order(menu(style, "gin_tonic", "daiquiri", "negroni", "whiskey_sour", "espresso_martini"), .cover), painted = MenuPigments.print(order)
        guard let sketch = await MenuPigments.sketch(order) else {
            #expect([.mobile, .shape].contains(style), "These are painted as fast as they are drawn")
            return
        }
        #expect(sketch.print.sheet == nil && sketch.cups.count == painted.plates.count && sketch.print.plates == painted.plates)
        #expect(sketch.print.marks.isEmpty || sketch.print.marks.map(\.center) == painted.marks.map(\.center))
    }
}
