import XCTest

/// Exercises the real document picker and security-scoped URL, using a backup produced through the app's UI.
final class DataRestoreFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testExportToFilesThenRestoreIsNonDestructiveAndRepeatable() {
        let app = launchSettings()
        let name = "Menulet restore " + String(UUID().uuidString.prefix(8))
        let export = app.buttons["settings.export"]
        reveal(export, in: app)
        export.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 15))
        // iOS 26 exposes share actions as cells; the extension can keep the device language rather than the app's.
        let saveToFiles = app.cells.matching(NSPredicate(format: "label IN %@", ["Save to Files", "保存到“文件”"])).firstMatch
        for _ in 0..<5 where !saveToFiles.isHittable { app.swipeUp() }
        inspect(app, named: "导出系统分享菜单")
        XCTAssertTrue(saveToFiles.waitForExistence(timeout: 5))
        saveToFiles.tap()
        let filename = app.textFields["DOCPicker.filenameTextField"]
        XCTAssertTrue(filename.waitForExistence(timeout: 8))
        inspect(app, named: "存储到文件")
        filename.tap()
        let current = filename.value as? String ?? ""
        filename.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + name)
        let save = app.buttons.matching(NSPredicate(format: "label IN %@", ["Save", "存储", "保存"])).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons["settings.restore"].waitForExistence(timeout: 10))

        for attempt in 1...2 {
            let restore = app.buttons["settings.restore"]
            reveal(restore, in: app)
            restore.tap()
            let file = app.cells.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            // The picker opens on recent files, where a file saved a moment ago may not be listed yet.
            if !file.waitForExistence(timeout: 5) {
                app.buttons["Browse"].firstMatch.tap()
                let device = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'On My'")).firstMatch
                if !file.waitForExistence(timeout: 3), device.waitForExistence(timeout: 5) { device.tap() }
            }
            XCTAssertTrue(file.waitForExistence(timeout: 10), app.debugDescription)
            inspect(app, named: "选择备份第\(attempt)次")
            // Tap the file icon rather than its wrapping filename label in Files' icon layout.
            file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
            let confirm = app.buttons["settings.restore.confirm"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(app.staticTexts["Missing content will be added. Nothing you already have will be deleted."].exists)
            inspect(app, named: "恢复备份核对第\(attempt)次")
            confirm.tap()
            let completed = app.alerts["Restore complete"]
            XCTAssertTrue(completed.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(completed.staticTexts["This backup’s content is already here. There is nothing to restore again."].exists)
            completed.buttons.firstMatch.tap()
        }
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForNonExistence(timeout: 5))
        app.openChapter(.journal)
        let entries = app.buttons.matching(identifier: "journal.entry")
        XCTAssertTrue(entries.firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<3 { app.swipeUp() }
        XCTAssertEqual(entries.count, 8, "Neither restore adds duplicate journal entries")
        inspect(app, named: "重复恢复后原有酒记保留")
    }

    @MainActor func testCancellingFileSelectionReturnsToSettings() {
        let app = launchSettings()
        let restore = app.buttons["settings.restore"]
        reveal(restore, in: app)
        restore.tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 8), app.debugDescription)
        cancel.tap()
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings.restore.confirm"].exists)
        XCTAssertFalse(app.alerts["Could not restore"].exists)
    }

    @MainActor private func launchSettings() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-seed-journal", "-app-language", "en",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-route", "xiaojiudan://tab/journal"]
        app.launch()
        app.openSettings()
        return app
    }

    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<7 where !element.isHittable { app.swipeUp() }
        // A long swipe can pass it: look for it on the way back.
        for _ in 0..<7 where !element.isHittable { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor private func inspect(_ app: XCUIApplication, named name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name; screenshot.lifetime = .keepAlways; add(screenshot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "_可访问结构"; tree.lifetime = .keepAlways; add(tree)
    }
}
