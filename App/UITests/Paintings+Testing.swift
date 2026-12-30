import XCTest

extension XCUIApplication {
    /// Picks a painting from the strip under the page, as a reader would: touch the name, find the sample, touch it.
    @MainActor func choosePainting(_ style: String, file: StaticString = #filePath, line: UInt = #line) {
        let sample = buttons["menu.style." + style], row = scrollViews["menu.appearance"]
        if !row.exists, buttons["menus.painting"].exists { buttons["menus.painting"].tap() }
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The strip did not open", file: file, line: line)
        // The samples lie in two trays.
        for tray in ["scenes", "plain"] where !sample.exists { buttons["menu.styles." + tray].tap(); _ = sample.waitForExistence(timeout: 2) }
        XCTAssertTrue(sample.waitForExistence(timeout: 5), "No sample of \(style)", file: file, line: line)
        // A flick can run past the one looked for; a short drag moves about one sample at a time.
        for _ in 0..<16 where !(sample.isHittable && row.frame.insetBy(dx: 24, dy: 0).contains(CGPoint(x: sample.frame.midX, y: row.frame.midY))) {
            let ahead = sample.frame.midX > row.frame.midX
            row.coordinate(withNormalizedOffset: CGVector(dx: ahead ? 0.8 : 0.2, dy: 0.4))
                .press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: ahead ? 0.3 : 0.7, dy: 0.4)),
                       withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        sample.tap()
        XCTAssertTrue(sample.wait(for: \.isSelected, toEqual: true, timeout: 5), file: file, line: line)
    }
}
