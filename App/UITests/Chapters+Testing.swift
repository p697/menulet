import XCTest

/// Use the printed navigation and the same menus a reader would.
extension XCUIApplication {
    enum Chapter: String { case journal, drinkMenus }

    /// The colour card, from the glass, a chapter or a page pushed over either. A full-screen recipe is closed first by
    /// the test itself.
    @MainActor func openColours(file: StaticString = #filePath, line: UInt = #line) {
        let card = buttons.matching(identifier: "colours.all")
        for _ in 0..<40 {
            if card.shown != nil { return }
            let way = buttons.matching(identifier: "chapter.back").shown
                ?? buttons.matching(identifier: "home.colours").shown
                ?? searchClose
                ?? buttons.matching(identifier: "page.back").shown
            if let way { way.tap() } else { _ = card.firstMatch.waitForExistence(timeout: 0.5) }
        }
        XCTFail("No way to the colour card from here", file: file, line: line)
    }

    @MainActor func openChapter(_ chapter: Chapter, file: StaticString = #filePath, line: UInt = #line) {
        go(chapter.rawValue, file: file, line: line)
        XCTAssertTrue(buttons["colours." + chapter.rawValue].firstMatch.wait(for: \.isHittable, toEqual: false, timeout: 8),
                      "\(chapter) did not open", file: file, line: line)
    }

    /// A menu's print, from its cover on 酒单; without an `id`, the first one there.
    @MainActor func openPrint(_ id: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let cover = buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.cover." + (id ?? ""))).firstMatch
        // The covers further down are not there until the page is moved.
        _ = buttons["menus.party"].waitForExistence(timeout: 15)
        for _ in 0..<4 {
            if cover.waitForExistence(timeout: 2) { break }
            swipeUp()
        }
        XCTAssertTrue(cover.exists, file: file, line: line)
        bringClear(cover, of: buttons["menus.party"], in: self, file: file, line: line)
        cover.tap()
        XCTAssertTrue(buttons["menus.more"].wait(for: \.isHittable, toEqual: true, timeout: 10), file: file, line: line)
    }

    /// A new menu starts on the wall of colours: three glasses are picked there, wherever the wall happens to lie.
    @MainActor func pickThreeDrinks(file: StaticString = #filePath, line: UInt = #line) {
        buttons["menus.create"].firstMatch.tap()
        let done = buttons["colours.print-selection"]
        XCTAssertTrue(done.waitForExistence(timeout: 8), file: file, line: line)
        for spot in [CGVector(dx: 0.45, dy: 0.68), CGVector(dx: 0.70, dy: 0.50), CGVector(dx: 0.30, dy: 0.35)] {
            coordinate(withNormalizedOffset: spot).tap()
        }
        XCTAssertTrue(done.wait(for: \.isEnabled, toEqual: true, timeout: 5), file: file, line: line)
    }

    /// The title is written where it is printed.
    @MainActor func writeTitle(_ words: String, clear: String = "清空", file: StaticString = #filePath, line: UInt = #line) {
        if !buttons["menu.written"].exists {
            buttons["menus.more"].tap()
            XCTAssertTrue(buttons["menus.edit"].waitForExistence(timeout: 5), file: file, line: line)
            buttons["menus.edit"].tap()
        }
        let title = textFields["menu.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(keyboards.firstMatch.waitForExistence(timeout: 5), file: file, line: line)
        if buttons[clear].firstMatch.exists { buttons[clear].firstMatch.tap() }
        title.typeText(words)
    }

    @MainActor func finishWriting(file: StaticString = #filePath, line: UInt = #line) {
        buttons["menu.written"].tap()
        XCTAssertTrue(buttons["menu.written"].waitForNonExistence(timeout: 5), file: file, line: line)
    }

    /// 设置, over the colour card.
    @MainActor func openSettings(file: StaticString = #filePath, line: UInt = #line) {
        go("settings", file: file, line: line)
        XCTAssertTrue(buttons["settings.close"].waitForExistence(timeout: 8), file: file, line: line)
    }

    @MainActor func openSearch(file: StaticString = #filePath, line: UInt = #line) {
        go("search", file: file, line: line)
        XCTAssertTrue(textFields["ink.search"].waitForExistence(timeout: 8), file: file, line: line)
    }

    /// Search clears its words and goes back to the page it was opened from.
    @MainActor func closeSearch(file: StaticString = #filePath, line: UInt = #line) {
        guard let close = searchClose else { return XCTFail("Search has no close button", file: file, line: line) }
        close.tap()
        XCTAssertTrue(textFields["ink.search"].waitForNonExistence(timeout: 5), file: file, line: line)
    }

    /// 酒架, under the card in the light of what is at home.
    @MainActor func openShelf(file: StaticString = #filePath, line: UInt = #line) {
        openColours(file: file, line: line)
        setLight("ready", file: file, line: line)
        let shelf = buttons["colours.shelf"].firstMatch
        XCTAssertTrue(shelf.wait(for: \.isHittable, toEqual: true, timeout: 8), file: file, line: line)
        shelf.tap()
        XCTAssertTrue(buttons["pan.done"].waitForExistence(timeout: 8), file: file, line: line)
    }

    /// An empty glass, from the first page.
    @MainActor func openCounter(file: StaticString = #filePath, line: UInt = #line) {
        backToGlass(file: file, line: line)
        let empty = buttons.matching(identifier: "home.counter").firstMatch
        XCTAssertTrue(empty.wait(for: \.isHittable, toEqual: true, timeout: 8), file: file, line: line)
        empty.tap()
        XCTAssertTrue(buttons["bar.close"].waitForExistence(timeout: 8), file: file, line: line)
    }

    /// The first page. Open on iPhone Duo the glass already stands beside the card, and there is nothing to close.
    @MainActor func backToGlass(file: StaticString = #filePath, line: UInt = #line) {
        if buttons.matching(identifier: "home.recipe").shown != nil { return }
        openColours(file: file, line: line)
        buttons.matching(identifier: "colours.close").shown?.tap()
        let glass = buttons.matching(NSPredicate(format: "identifier IN {'home.recipe', 'facing.recipe'}")).firstMatch
        XCTAssertTrue(glass.waitForExistence(timeout: 8), file: file, line: line)
        XCTAssertTrue(glass.wait(for: \.isHittable, toEqual: true, timeout: 5), file: file, line: line)
    }

    /// 写配方 on the reader's own creations: at the counter, then on its written page with `record`.
    @MainActor func writeRecipe(record: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        openChapter(.journal, file: file, line: line)
        buttons["folio.creations"].tap()
        XCTAssertTrue(buttons["写配方"].waitForExistence(timeout: 10), file: file, line: line)
        buttons["写配方"].tap()
        XCTAssertTrue(buttons["recipe.record"].waitForExistence(timeout: 8), file: file, line: line)
        if record { buttons["recipe.record"].tap() }
    }

    @MainActor private func go(_ name: String, file: StaticString, line: UInt) {
        openColours(file: file, line: line)
        // The open shelf keeps its own magnifier; the page's words come back when it is closed.
        if name != "all", let done = buttons.matching(identifier: "pan.done").shown {
            done.tap()
            XCTAssertTrue(buttons["pan.done"].waitForNonExistence(timeout: 5), file: file, line: line)
        }
        // The journal stands under the drinks that have been had.
        if name == "journal" { setLight("mine", file: file, line: line) }
        let door = buttons["colours." + name].firstMatch
        XCTAssertTrue(door.wait(for: \.isHittable, toEqual: true, timeout: 5), file: file, line: line)
        door.tap()
    }

    /// 全部 and 家里能调 are on the card; the rarer lights are turned on from 找酒.
    @MainActor func setLight(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let word = buttons["colours." + name].firstMatch
        if !word.exists {
            if name == "ready" { buttons["colours.all"].firstMatch.tap() } else {
                openSearch(file: file, line: line)
                let light = buttons["light." + name].firstMatch
                XCTAssertTrue(light.wait(for: \.isHittable, toEqual: true, timeout: 5), file: file, line: line)
                light.tap()
            }
        }
        XCTAssertTrue(word.wait(for: \.isHittable, toEqual: true, timeout: 8), file: file, line: line)
        if !word.isSelected { word.tap() }
        XCTAssertTrue(word.wait(for: \.isSelected, toEqual: true, timeout: 5), file: file, line: line)
    }

    // Geometry alone can select a keyboard button as the results change.
    @MainActor private var searchClose: XCUIElement? {
        buttons.matching(identifier: "search.close").shown
    }
}

private extension XCUIElementQuery {
    /// The one that can be touched: a covered page can keep its controls in the tree.
    @MainActor var shown: XCUIElement? { allElementsBoundByIndex.first { $0.exists && $0.isHittable } }
}
