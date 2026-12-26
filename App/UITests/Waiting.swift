import XCTest

/// A tap returns before the page has answered it, so a value read straight away can still be the old one.
/// These wait for the answer, then assert exactly what a plain comparison would.
@MainActor func assertValue(_ element: XCUIElement, _ expected: String, timeout: TimeInterval = 5,
                            file: StaticString = #filePath, line: UInt = #line) {
    _ = settled(element, NSPredicate(format: "value == %@", expected), timeout)
    XCTAssertEqual(element.value as? String, expected, file: file, line: line)
}

@MainActor func assertValue(_ element: XCUIElement, contains part: String, timeout: TimeInterval = 5,
                            file: StaticString = #filePath, line: UInt = #line) {
    let found = settled(element, NSPredicate(format: "value CONTAINS %@", part), timeout)
    XCTAssertTrue(found, "\(part) is not in \(element.value as? String ?? "nothing")", file: file, line: line)
}

@MainActor private func settled(_ element: XCUIElement, _ predicate: NSPredicate, _ timeout: TimeInterval) -> Bool {
    XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
}

/// 跟着调 stands along the bottom; 调我的版本, 记一杯 and 看调酒 come after the ingredients, on the page behind it. On the
/// reader's own drinks (the ones with 加入酒单 on the page) 再调这一杯 has its place.
@MainActor func tapRecipeTool(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    let tool = app.buttons[id].firstMatch
    let bar = app.buttons[app.buttons["recipe.menu"].exists ? "recipe.mix" : "recipe.follow"].firstMatch
    XCTAssertTrue(tool.waitForExistence(timeout: 10), file: file, line: line)
    XCTAssertTrue(bar.waitForExistence(timeout: 5), file: file, line: line)
    let beside = (id == "recipe.mix" && bar.identifier == "recipe.follow")
    if tool.identifier != bar.identifier && !beside { bringClear(tool, of: bar, in: app, file: file, line: line) }
    XCTAssertTrue(tool.isHittable, "\(id) cannot be touched", file: file, line: line)
    tool.tap()
}

/// The buttons along the bottom lie over the page, so something only partly past them counts as hittable while the tap
/// lands on the button above it. Scrolls until all of it is past them.
@MainActor func bringClear(_ element: XCUIElement, of bar: XCUIElement, in app: XCUIApplication,
                           file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(element.waitForExistence(timeout: 10), file: file, line: line)
    XCTAssertTrue(bar.waitForExistence(timeout: 5), file: file, line: line)
    // Beside another page on iPad, the drag has to be on the element's own.
    let column = min(max(element.frame.midX / max(app.frame.width, 1), 0.1), 0.9)
    for _ in 0..<8 where element.frame.maxY > bar.frame.minY {
        app.coordinate(withNormalizedOffset: CGVector(dx: column, dy: 0.7)).press(forDuration: 0.1,
            thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: column, dy: 0.45)), withVelocity: .slow, thenHoldForDuration: 0.3)
    }
    XCTAssertLessThanOrEqual(element.frame.maxY, bar.frame.minY, "Still under the bottom buttons", file: file, line: line)
}
