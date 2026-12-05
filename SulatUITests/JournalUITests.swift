import XCTest

@MainActor final class JournalUITests: XCTestCase {
    func testEncryptedEnrollmentDraftRecoveryEditSearchAndDelete() throws {
        let app = XCUIApplication()
        let isolation = ["--sulat-test-legacy-enrollment", "--sulat-test-library", UUID().uuidString, "-completedOnboarding", "YES"]
        app.launchArguments = isolation
        app.launch()
        enroll(app)
        let newEntry = app.buttons["newEntry"]
        XCTAssertTrue(newEntry.waitForExistence(timeout: 10)); newEntry.tap()
        let title = app.descendants(matching: .any)["entryTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Synthetic M2 fixture")
        let body = app.descendants(matching: .any)["entryBody"]
        body.tap(); body.typeText("A synthetic memory for UI verification.")
        XCTAssertTrue(app.staticTexts["Draft saved on this device"].waitForExistence(timeout: 5))
        app.terminate(); app.launchArguments = isolation; app.launch()
        let row = app.staticTexts["Synthetic M2 fixture"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["entryBody"].waitForExistence(timeout: 5))
        app.buttons["saveEntry"].tap()
        app.tabBars.buttons["Journal"].tap()
        let search = app.textFields["journalSearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap(); search.typeText("synthetic memory")
        XCTAssertTrue(row.exists)
        app.buttons["clearSearch"].tap()
        row.press(forDuration: 1)
        app.buttons["Delete"].tap()
        app.buttons["Delete entry"].tap()
        XCTAssertFalse(row.waitForExistence(timeout: 2))
        app.terminate(); app.launchArguments = isolation; app.launch()
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Synthetic M2 fixture"].exists)
    }
    private func enroll(_ app: XCUIApplication) {
        let setup = app.buttons["Set up encrypted journal"]
        XCTAssertTrue(setup.waitForExistence(timeout: 15)); setup.tap()
        let generated = app.staticTexts["generatedRecoveryCode"]
        XCTAssertTrue(generated.waitForExistence(timeout: 5))
        let recoveryCode = generated.label
        let field = app.secureTextFields["recoveryCode"]
        field.tap(); field.typeText(recoveryCode)
        app.buttons["Verify and open journal"].tap()
    }

    func testEditorAndTimelineAccessibilityAtLargeType() throws {
        let app = XCUIApplication()
        let isolation = ["--sulat-test-legacy-enrollment", "--sulat-test-library", UUID().uuidString, "-completedOnboarding", "YES"]
        app.launchArguments = isolation; app.launch(); enroll(app)
        app.terminate()
        app.launchArguments = isolation + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10))
        app.buttons["newEntry"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["entryBody"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped])
        let editor = XCTAttachment(screenshot: app.screenshot()); editor.name = "M2 editor accessibility XXXL"; editor.lifetime = .keepAlways; add(editor)
        app.buttons["Close"].tap()
        app.tabBars.buttons["Journal"].tap()
        try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped])
        let timeline = XCTAttachment(screenshot: app.screenshot()); timeline.name = "M2 journal accessibility XXXL"; timeline.lifetime = .keepAlways; add(timeline)
    }

    func testCategoryTagAndFavoritePersistAndCombineAsFilters() {
        let app = XCUIApplication()
        let isolation = ["--sulat-test-legacy-enrollment", "--sulat-test-library", UUID().uuidString, "-completedOnboarding", "YES"]
        app.launchArguments = isolation; app.launch(); enroll(app)
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10)); app.buttons["newEntry"].tap()
        let title = app.descendants(matching: .any)["entryTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Synthetic labeled entry")
        XCTAssertTrue(app.buttons["dismissKeyboard"].waitForExistence(timeout: 5)); app.buttons["dismissKeyboard"].tap()
        app.buttons["Entry details"].tap()
        XCTAssertTrue(app.navigationBars["Entry details"].waitForExistence(timeout: 5))
        app.buttons["Manage categories and tags"].tap()
        XCTAssertTrue(app.navigationBars["Categories and tags"].waitForExistence(timeout: 5))
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("Synthetic category"); app.buttons["Add"].tap()
        name.tap(); name.typeText("Synthetic tag"); enable(app.switches["Tag"]); app.buttons["Add"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["entryCategory"].tap(); app.buttons["Synthetic category"].tap()
        enable(app.switches["Favorite"]); enable(app.switches["Synthetic tag"])
        app.buttons["Done"].tap(); app.buttons["saveEntry"].tap()
        app.terminate(); app.launchArguments = isolation; app.launch()
        XCTAssertTrue(app.tabBars.buttons["Journal"].waitForExistence(timeout: 10)); app.tabBars.buttons["Journal"].tap()
        app.buttons["Filters"].tap()
        enable(app.switches["Favorites only"])
        app.buttons["filterCategory"].tap(); app.buttons["Synthetic category"].tap()
        app.buttons["filterTag"].tap(); app.buttons["Synthetic tag"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic labeled entry"].waitForExistence(timeout: 5))
    }

    private func enable(_ toggle: XCUIElement) {
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        // SwiftUI exposes a row-sized switch plus its native thumb; target the actual control.
        let control = toggle.switches.firstMatch
        if control.exists { control.tap() } else { toggle.tap() }
        let changed = expectation(for: NSPredicate(format: "value == %@", "1"), evaluatedWith: toggle)
        wait(for: [changed], timeout: 5)
    }

}
