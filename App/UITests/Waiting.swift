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

/// 跟着调 and 记一杯 follow a recipe's ingredients. The buttons along the bottom lie over the page, so one that is only
/// partly past them counts as hittable while the tap lands on the button above it: bring it clear first.
@MainActor func tapRecipeTool(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    let tool = app.buttons[id].firstMatch, bar = app.buttons["recipe.mix"].firstMatch
    XCTAssertTrue(tool.waitForExistence(timeout: 10), file: file, line: line)
    XCTAssertTrue(bar.waitForExistence(timeout: 5), file: file, line: line)
    for _ in 0..<4 where tool.frame.maxY > bar.frame.minY {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).press(forDuration: 0.1,
            thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)), withVelocity: .slow, thenHoldForDuration: 0.3)
    }
    XCTAssertLessThanOrEqual(tool.frame.maxY, bar.frame.minY, "\(id) stays under the bottom buttons", file: file, line: line)
    tool.tap()
}
