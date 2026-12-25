import XCTest

/// The app has no tab bar: the glass (一杯) leads to a recipe and to the colour card (色谱), and everything else opens
/// from the card. Tests go from wherever they are through these, so only this file knows the way.
extension XCUIApplication {
    /// A place with its own door on the colour card. The raw value ends the door's identifier.
    enum Chapter: String {
        case journal, drinkMenus, cabinet
        case tonight
        case alcoholFree = "alcohol-free"

        /// What the reader keeps is behind 我喝过的; ways to a drink are behind 全部.
        fileprivate var isKept: Bool { self == .journal || self == .drinkMenus || self == .cabinet }
    }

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
        go(chapter.rawValue, kept: chapter.isKept, file: file, line: line)
        XCTAssertTrue(buttons["colours." + chapter.rawValue].firstMatch.wait(for: \.isHittable, toEqual: false, timeout: 8),
                      "\(chapter) did not open", file: file, line: line)
    }

    /// 设置, over the colour card.
    @MainActor func openSettings(file: StaticString = #filePath, line: UInt = #line) {
        go("settings", kept: true, file: file, line: line)
        XCTAssertTrue(buttons["settings.close"].waitForExistence(timeout: 8), file: file, line: line)
    }

    @MainActor func openSearch(file: StaticString = #filePath, line: UInt = #line) {
        go("search", kept: false, file: file, line: line)
        XCTAssertTrue(textFields["ink.search"].waitForExistence(timeout: 8), file: file, line: line)
    }

    /// Search clears its words and goes back to the page it was opened from.
    @MainActor func closeSearch(file: StaticString = #filePath, line: UInt = #line) {
        guard let close = searchClose else { return XCTFail("Search has no close button", file: file, line: line) }
        close.tap()
        XCTAssertTrue(textFields["ink.search"].waitForNonExistence(timeout: 5), file: file, line: line)
    }

    @MainActor func openCounter(file: StaticString = #filePath, line: UInt = #line) {
        go("counter", kept: false, file: file, line: line)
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

    /// The card remembers which half was open, so it is always chosen. A door past the edge is scrolled in by the tap.
    @MainActor private func go(_ door: String, kept: Bool, file: StaticString, line: UInt) {
        openColours(file: file, line: line)
        buttons[kept ? "colours.mine" : "colours.all"].firstMatch.tap()
        let door = buttons["colours." + door].firstMatch
        XCTAssertTrue(door.waitForExistence(timeout: 5), file: file, line: line)
        door.tap()
    }

    /// The cross beside the search field has no identifier, and its label follows the app's language.
    @MainActor private var searchClose: XCUIElement? {
        let field = textFields["ink.search"]
        guard field.exists, field.isHittable else { return nil }
        let row = field.frame
        return buttons.allElementsBoundByIndex.first {
            $0.identifier != "search.clear" && abs($0.frame.midY - row.midY) < 24 && !row.intersects($0.frame) && $0.isHittable
        }
    }
}

private extension XCUIElementQuery {
    /// The one that can be touched: a covered page can keep its controls in the tree.
    @MainActor var shown: XCUIElement? { allElementsBoundByIndex.first { $0.exists && $0.isHittable } }
}
