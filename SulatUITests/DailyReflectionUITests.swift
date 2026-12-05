import XCTest

@MainActor private func reflectionApp(_ extra: [String] = []) -> (XCUIApplication, [String]) {
    let app = XCUIApplication()
    let arguments = ["--sulat-test-legacy-enrollment", "--sulat-test-library", UUID().uuidString, "-completedOnboarding", "YES"] + extra
    app.launchArguments = arguments; app.launch()
    XCTAssertTrue(app.buttons["Set up encrypted journal"].waitForExistence(timeout: 15)); app.buttons["Set up encrypted journal"].tap()
    let code = app.staticTexts["generatedRecoveryCode"]; XCTAssertTrue(code.waitForExistence(timeout: 5))
    let recovery = code.label
    app.secureTextFields["recoveryCode"].tap(); app.secureTextFields["recoveryCode"].typeText(recovery)
    app.buttons["Verify and open journal"].tap()
    XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10))
    return (app, arguments)
}
@MainActor func revealReflection(_ element: XCUIElement, app: XCUIApplication) {
    for index in 0..<12 {
        let top = app.navigationBars.firstMatch.exists ? app.navigationBars.firstMatch.frame.maxY : app.frame.minY
        let tab = app.tabBars.firstMatch
        let bottom = tab.exists && tab.isHittable ? tab.frame.minY : app.frame.maxY
        if element.exists && element.isHittable && element.frame.midY > top && element.frame.midY < bottom { return }
        if element.exists && element.frame.midY < top { app.swipeDown() }
        else if index < 8 { app.swipeUp() } else { app.swipeDown() }
    }
    XCTAssertTrue(element.isHittable)
}
@MainActor private func reminderSettings(_ app: XCUIApplication) {
    let settings = app.buttons["settings"]; XCTAssertTrue(settings.waitForExistence(timeout: 10)); settings.tap()
    let reflections = app.buttons["reflectionSettings"]; revealReflection(reflections, app: app); reflections.tap()
    XCTAssertTrue(app.switches["showReflections"].waitForExistence(timeout: 5))
}
@MainActor private func backToToday(_ app: XCUIApplication) {
    for _ in 0..<5 {
        if app.navigationBars["Today"].exists { return }
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }
    XCTAssertTrue(app.navigationBars["Today"].exists)
}
@MainActor final class DailyReflectionUITests: XCTestCase {
    func testReadingCreatesNoEntryAndWritingCapturesOneGuidedEntry() {
        let (app, _) = reflectionApp()
        let link = app.buttons["dailyReflections"]; revealReflection(link, app: app); link.tap()
        let text = app.staticTexts["reflectionText"]; XCTAssertTrue(text.waitForExistence(timeout: 10))
        let original = text.label
        let another = app.buttons["anotherReflection"]; revealReflection(another, app: app); another.tap()
        expectation(for: NSPredicate(format: "label != %@", original), evaluatedWith: text); waitForExpectations(timeout: 10)
        let question = text.label
        backToToday(app); app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["No entries yet."].waitForExistence(timeout: 5))
        app.tabBars.buttons["Today"].tap(); revealReflection(link, app: app); link.tap()
        XCTAssertTrue(text.waitForExistence(timeout: 10)); XCTAssertEqual(text.label, question)
        let write = app.buttons["writeReflection"]; revealReflection(write, app: app); write.tap()
        let title = app.descendants(matching: .any)["entryTitle"].firstMatch; XCTAssertTrue(title.waitForExistence(timeout: 5))
        revealReflection(title, app: app); title.tap(); title.typeText("Synthetic reflection journal")
        app.buttons["dismissKeyboard"].tap()
        let emotion = app.buttons["entryEmotion-3"]; revealReflection(emotion, app: app); emotion.tap()
        app.buttons["saveEntry"].tap(); backToToday(app); app.tabBars.buttons["Journal"].tap()
        let row = app.staticTexts["Synthetic reflection journal"]; XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        let prompt = app.staticTexts[question]; revealReflection(prompt, app: app); XCTAssertTrue(prompt.exists)
        XCTAssertTrue(app.buttons["entryEmotion-3"].isSelected)
    }
    func testPersonalizationRevocationAndHiddenTodayPreferencePersist() {
        let (app, arguments) = reflectionApp()
        app.buttons["quickEmotion-1"].tap(); reminderSettings(app)
        let consent = app.switches["personalizeReflections"]; consent.switches.firstMatch.tap()
        backToToday(app)
        let link = app.buttons["dailyReflections"]; revealReflection(link, app: app); link.tap()
        XCTAssertTrue(app.buttons["reflectionType"].waitForExistence(timeout: 10)); app.buttons["reflectionType"].tap()
        app.buttons["Morning intentions"].tap()
        let context = app.staticTexts["reflectionContext"]; XCTAssertTrue(context.waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "label == %@", "Personalized from your journal."), evaluatedWith: context); waitForExpectations(timeout: 10)
        app.buttons["dailyReflectionSettings"].tap(); consent.switches.firstMatch.tap()
        let show = app.switches["showReflections"]; show.switches.firstMatch.tap()
        backToToday(app); XCTAssertFalse(app.buttons["dailyReflections"].exists)
        app.terminate(); app.launchArguments = arguments; app.launch()
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10)); XCTAssertFalse(app.buttons["dailyReflections"].exists)
        reminderSettings(app)
        XCTAssertEqual(app.switches["personalizeReflections"].switches.firstMatch.value as? String, "0")
        app.switches["showReflections"].switches.firstMatch.tap(); backToToday(app)
        revealReflection(link, app: app); link.tap()
        XCTAssertTrue(context.waitForExistence(timeout: 10)); XCTAssertEqual(context.label, "Original reflection.")
    }
    func testReminderConfigurationReconcilesAfterRelaunchAndDisables() {
        let (app, arguments) = reflectionApp(); reminderSettings(app)
        let slot = app.switches["reminderSlot-8"]; revealReflection(slot, app: app); slot.switches.firstMatch.tap()
        let enable = app.buttons["enableReminders"]; revealReflection(enable, app: app); enable.tap()
        let status = app.staticTexts["reminderStatus"]; revealReflection(status, app: app)
        expectation(for: NSPredicate(format: "label CONTAINS %@", "Reminders scheduled"), evaluatedWith: status); waitForExpectations(timeout: 10)
        app.terminate(); app.launchArguments = arguments + ["--sulat-test-open-reminder"]; app.launch()
        XCTAssertTrue(app.staticTexts["reflectionText"].waitForExistence(timeout: 15))
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10)); reminderSettings(app)
        revealReflection(status, app: app)
        expectation(for: NSPredicate(format: "label CONTAINS %@", "Reminders scheduled"), evaluatedWith: status); waitForExpectations(timeout: 10)
        let disable = app.buttons["disableReminders"]; revealReflection(disable, app: app); disable.tap()
        revealReflection(status, app: app)
        expectation(for: NSPredicate(format: "label == %@", "Reminders are off."), evaluatedWith: status); waitForExpectations(timeout: 10)
    }
    func testDeniedNotificationsLeaveReflectionsAvailable() {
        let (app, _) = reflectionApp(["--sulat-test-notification-denied"]); reminderSettings(app)
        let slot = app.switches["reminderSlot-8"]; revealReflection(slot, app: app); slot.switches.firstMatch.tap()
        let enable = app.buttons["enableReminders"]; revealReflection(enable, app: app); enable.tap()
        let problem = app.staticTexts["reminderProblem"]; revealReflection(problem, app: app)
        XCTAssertTrue(problem.waitForExistence(timeout: 5)); XCTAssertTrue(problem.label.contains("iOS Settings"))
        backToToday(app)
        let link = app.buttons["dailyReflections"]; revealReflection(link, app: app); link.tap()
        XCTAssertTrue(app.staticTexts["reflectionText"].waitForExistence(timeout: 10))
    }
    func testDailyReflectionLargeTextLightAndDark() throws {
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        let (app, arguments) = reflectionApp()
        for appearance in ["light", "dark"] {
            XCUIDevice.shared.appearance = appearance == "light" ? .light : .dark
            app.terminate(); app.launchArguments = arguments + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-appearance", appearance]; app.launch()
            let link = app.buttons["dailyReflections"]; XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10)); revealReflection(link, app: app); link.tap()
            XCTAssertTrue(app.staticTexts["reflectionText"].waitForExistence(timeout: 10))
            try app.performAccessibilityAudit()
            let image = XCTAttachment(screenshot: app.screenshot()); image.name = "Daily Reflection XXXL " + appearance; image.lifetime = .keepAlways; add(image)
        }
    }
}
@MainActor private func cleanupNativeReminders(_ arguments: [String]) {
    let app = XCUIApplication(); app.terminate()
    app.launchArguments = arguments + ["--sulat-test-clear-reminders"]; app.launch()
    XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 15)); reminderSettings(app)
    let status = app.staticTexts["reminderStatus"]; revealReflection(status, app: app)
    let off = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Reminders are off."), object: status)
    XCTAssertEqual(XCTWaiter.wait(for: [off], timeout: 10), .completed)
    app.terminate()
}
@MainActor final class NativeReminderUITests: XCTestCase {
    func testNativePermissionAndWeeklyReadbackThenOwnedCleanup() {
        let (app, args) = reflectionApp(["--sulat-test-native-notifications"])
        addTeardownBlock { [args] in await MainActor.run { cleanupNativeReminders(args) } }
        reminderSettings(app)
        let slot = app.switches["reminderSlot-8"]; revealReflection(slot, app: app); slot.switches.firstMatch.tap()
        let enable = app.buttons["enableReminders"]; revealReflection(enable, app: app); enable.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        let status = app.staticTexts["reminderStatus"]; revealReflection(status, app: app)
        expectation(for: NSPredicate(format: "label CONTAINS %@", "Reminders scheduled"), evaluatedWith: status); waitForExpectations(timeout: 15)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Next scheduled:")).firstMatch.exists)
        let send = app.buttons["isolatedTestReminder"]; revealReflection(send, app: app); send.tap()
        XCTAssertTrue(app.staticTexts["Isolated test reminder queued."].waitForExistence(timeout: 5))
        backToToday(app)
        app.buttons["newEntry"].tap()
        let title = app.descendants(matching: .any)["entryTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5)); revealReflection(title, app: app)
        title.tap(); title.typeText("Uninterrupted synthetic writing")
        app.buttons["dismissKeyboard"].tap()
        XCUIDevice.shared.press(.home)
        let background = XCTNSPredicateExpectation(predicate: NSPredicate(format: "state IN %@", [XCUIApplication.State.runningBackground.rawValue, XCUIApplication.State.runningBackgroundSuspended.rawValue]), object: app)
        let moved = XCTWaiter.wait(for: [background], timeout: 10)
        XCTAssertEqual(moved, .completed)
        guard moved == .completed else { return }
        let notice = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "A quiet moment is here when you want it.")).firstMatch
        if !notice.waitForExistence(timeout: 35) {
            // iOS may retain a delivered alert in Notification Center instead of showing a banner.
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.01)).press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.85)))
        }
        XCTAssertTrue(notice.waitForExistence(timeout: 5)); notice.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.value as? String, "Uninterrupted synthetic writing")
        XCTAssertFalse(app.staticTexts["reflectionText"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["reflectionText"].waitForExistence(timeout: 15))
        app.navigationBars.buttons["Done"].tap()
        reminderSettings(app)
        let disable = app.buttons["disableReminders"]; revealReflection(disable, app: app); disable.tap()
        revealReflection(status, app: app)
        expectation(for: NSPredicate(format: "label == %@", "Reminders are off."), evaluatedWith: status); waitForExpectations(timeout: 10)
    }
}
