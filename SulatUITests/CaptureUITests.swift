import XCTest

// Physical capture writes require the separately provisioned validation identity, still an open M8 gate.
#if targetEnvironment(simulator)
@MainActor final class CaptureUITests: XCTestCase {
    #if targetEnvironment(simulator)
    private func shortcutsPage() -> XCUIApplication {
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        shortcuts.launch()
        if shortcuts.buttons["Continue"].waitForExistence(timeout: 3) { shortcuts.buttons["Continue"].tap() }
        if !shortcuts.navigationBars["Sulat"].exists {
            let sulat = shortcuts.buttons["Sulat"]
            for _ in 0..<3 where !sulat.isHittable { shortcuts.swipeUp() }
            XCTAssertTrue(sulat.waitForExistence(timeout: 5)); sulat.tap()
        }
        return shortcuts
    }
    private func runShortcut(_ title: String, symbol: String, in shortcuts: XCUIApplication) {
        let icon = shortcuts.buttons[symbol]
        if icon.exists && icon.isHittable { icon.tap() }
        else {
            let label = shortcuts.staticTexts[title]
            XCTAssertTrue(label.waitForExistence(timeout: 5)); label.tap()
        }
    }
    func testSimulatorShortcutsDiscoversBothGenericActions() {
        let shortcuts = shortcutsPage()
        XCTAssertTrue(shortcuts.staticTexts["Write"].waitForExistence(timeout: 5))
        XCTAssertTrue(shortcuts.staticTexts["Choose Emotion"].waitForExistence(timeout: 5))
        let image = XCTAttachment(screenshot: shortcuts.screenshot()); image.name = "M8 Shortcuts discovery"; image.lifetime = .keepAlways; add(image)
    }
    func testSimulatorCaptureShortcutsOpenExistingAppWithoutSaving() {
        let app = enrolled()
        let shortcuts = shortcutsPage()
        runShortcut("Write", symbol: "square.and.pencil", in: shortcuts)
        XCTAssertTrue(app.descendants(matching: .any)["entryBody"].waitForExistence(timeout: 10))
        app.buttons["Close"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["No entries yet."].waitForExistence(timeout: 5))
        shortcuts.activate()
        runShortcut("Choose Emotion", symbol: "face.smiling", in: shortcuts)
        XCTAssertTrue(app.buttons["captureEmotion-1"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["captureConfirm"].exists)
        let beforeCancel = XCTAttachment(screenshot: app.screenshot()); beforeCancel.name = "M8 Shortcut chooser before cancellation"; beforeCancel.lifetime = .keepAlways; add(beforeCancel)
        XCTAssertEqual(app.state, .runningForeground)
        app.buttons["captureClose"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["No entries yet."].waitForExistence(timeout: 5))
    }
    #endif
    private func enrolled(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--sulat-test-legacy-enrollment", "--sulat-test-library", UUID().uuidString, "-completedOnboarding", "YES"] + extra
        app.launch()
        let setup = app.buttons["Set up encrypted journal"]
        XCTAssertTrue(setup.waitForExistence(timeout: 15)); setup.tap()
        let code = app.staticTexts["generatedRecoveryCode"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        let field = app.secureTextFields["recoveryCode"]
        field.tap(); field.typeText(code.label)
        app.buttons["Verify and open journal"].tap()
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10))
        return app
    }
    func testExternalEmotionRequiresConfirmationAndEditsUnifiedEntry() throws {
        let app = enrolled()
        app.open(URL(string: "sulat://capture/v1/emotion?level=5")!)
        let confirm = app.buttons["captureConfirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["captureEmotion-5"].isSelected)
        app.buttons["captureClose"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["No entries yet."].waitForExistence(timeout: 5))
        app.open(URL(string: "sulat://capture/v1/emotion?level=2")!)
        XCTAssertTrue(confirm.waitForExistence(timeout: 5)); confirm.tap()
        XCTAssertTrue(app.staticTexts["Emotion saved"].waitForExistence(timeout: 5))
        app.buttons["captureAddWords"].tap()
        let title = app.descendants(matching: .any)["entryTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Synthetic external emotion")
        app.buttons["saveEntry"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic external emotion"].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic external emotion"].waitForExistence(timeout: 10))
    }
    func testExternalCaptureWaitsForExistingEditorAndCancelsOnBackground() throws {
        let app = enrolled()
        app.buttons["newEntry"].tap()
        let title = app.descendants(matching: .any)["entryTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Synthetic current work")
        // Use actual warm external delivery; XCUIApplication.open relaunches its target.
        if #available(iOS 26.0, *) {
            let shortcuts = shortcutsPage()
            runShortcut("Choose Emotion", symbol: "face.smiling", in: shortcuts)
        } else {
            let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
            safari.launch()
            let address = safari.textFields.firstMatch
            XCTAssertTrue(address.waitForExistence(timeout: 5)); address.tap()
            address.typeText("sulat://capture/v1/emotion?level=4\n")
            let open = safari.buttons["Open"]
            if open.waitForExistence(timeout: 5) { open.tap() }
        }
        XCTAssertTrue(title.waitForExistence(timeout: 5)); XCTAssertFalse(app.buttons["captureConfirm"].exists)
        XCTAssertTrue(app.staticTexts["captureWaiting"].waitForExistence(timeout: 5))
        app.buttons["saveEntry"].tap()
        if #available(iOS 26.0, *) {
            XCTAssertTrue(app.buttons["captureEmotion-4"].waitForExistence(timeout: 5))
            app.buttons["captureEmotion-4"].tap()
        }
        XCTAssertTrue(app.buttons["captureConfirm"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertFalse(app.buttons["captureConfirm"].waitForExistence(timeout: 2))
        app.open(URL(string: "sulat://capture/v1/write")!)
        XCTAssertTrue(app.descendants(matching: .any)["entryBody"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic current work"].waitForExistence(timeout: 5))
    }
    func testConfirmationAccessibilityAtLargeType() throws {
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        XCUIDevice.shared.appearance = .light
        let app = enrolled(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        for appearance in ["light", "dark"] {
            XCUIDevice.shared.appearance = appearance == "light" ? .light : .dark
            app.open(URL(string: "sulat://capture/v1/emotion")!)
            XCTAssertTrue(app.buttons["captureEmotion-1"].waitForExistence(timeout: 5))
            try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped])
            let image = XCTAttachment(screenshot: app.screenshot()); image.name = "M8 confirmation XXXL " + appearance; image.lifetime = .keepAlways; add(image)
            app.buttons["captureClose"].tap()
        }
    }
    func testPendingCapturePrecedesReminderAndCancellationHandsOffWithoutWriting() {
        let app = enrolled()
        app.buttons["settings"].tap()
        let settings = app.buttons["reflectionSettings"]
        revealReflection(settings, app: app); settings.tap()
        let slot = app.switches["reminderSlot-8"]
        revealReflection(slot, app: app); slot.switches.firstMatch.tap()
        let enable = app.buttons["enableReminders"]
        revealReflection(enable, app: app); enable.tap()
        let status = app.staticTexts["reminderStatus"]
        revealReflection(status, app: app)
        expectation(for: NSPredicate(format: "label CONTAINS %@", "Reminders scheduled"), evaluatedWith: status)
        waitForExpectations(timeout: 10)
        app.terminate()
        app.launchArguments += ["--sulat-test-open-reminder"]
        app.open(URL(string: "sulat://capture/v1/emotion?level=4")!)
        XCTAssertTrue(app.buttons["captureConfirm"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["reflectionText"].exists)
        app.buttons["captureClose"].tap()
        XCTAssertTrue(app.staticTexts["reflectionText"].waitForExistence(timeout: 10))
        app.navigationBars.buttons["Done"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["No entries yet."].waitForExistence(timeout: 5))
    }
}
#endif
