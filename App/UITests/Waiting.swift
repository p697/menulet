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
