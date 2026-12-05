import XCTest

@MainActor final class ReflectionUITests: XCTestCase {
    private func enrolled(_ extra: [String] = []) -> (XCUIApplication, [String]) {
        let app = XCUIApplication()
        let arguments = ["--sulat-test-legacy-enrollment", "--sulat-test-library", UUID().uuidString, "-completedOnboarding", "YES"]
        app.launchArguments = arguments; app.launch()
        let setup = app.buttons["Set up encrypted journal"]
        XCTAssertTrue(setup.waitForExistence(timeout: 15)); setup.tap()
        let code = app.staticTexts["generatedRecoveryCode"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        let recovery = code.label
        app.secureTextFields["recoveryCode"].tap(); app.secureTextFields["recoveryCode"].typeText(recovery)
        app.buttons["Verify and open journal"].tap()
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10))
        if !extra.isEmpty { app.terminate(); app.launchArguments = arguments + extra; app.launch() }
        return (app, arguments)
    }
    func testQuickEmotionAndJournalAreOneEditableEntry() {
        let (app, arguments) = enrolled()
        let quick = app.buttons["quickEmotion-4"]
        XCTAssertTrue(quick.waitForExistence(timeout: 5)); quick.tap()
        XCTAssertTrue(app.staticTexts["Pleasant"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["quickEmotionStatus"].exists)
        XCTAssertFalse(app.buttons["writeWithTemplate"].exists)
        app.tabBars.buttons["Journal"].tap()
        let row = app.staticTexts["Pleasant"]
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap()
        XCTAssertTrue(app.buttons["entryEmotion-4"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["entryEmotion-4"].isSelected)
        let body = app.descendants(matching: .any)["entryBody"]
        body.tap(); body.typeText("Synthetic words added later")
        app.buttons["dismissKeyboard"].tap(); app.buttons["saveEntry"].tap()
        app.terminate(); app.launchArguments = arguments; app.launch()
        XCTAssertTrue(app.tabBars.buttons["Journal"].waitForExistence(timeout: 10)); app.tabBars.buttons["Journal"].tap()
        let text = app.staticTexts["Synthetic words added later"]
        XCTAssertTrue(text.waitForExistence(timeout: 5)); text.tap()
        XCTAssertTrue(app.buttons["entryEmotion-4"].isSelected)
        app.buttons["entryEmotion-5"].tap(); app.buttons["saveEntry"].tap()
        text.tap(); XCTAssertTrue(app.buttons["entryEmotion-5"].isSelected)
    }
    func testTodayWritingCardOffersFreeWritingAndTemplates() {
        let (app, _) = enrolled()
        for level in 1...5 {
            XCTAssertTrue(app.buttons["quickEmotion-\(level)"].exists)
        }
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "Today custom moods and writing card"; home.lifetime = .keepAlways; add(home)
        let card = app.buttons["writeNewEntryCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 5)); card.tap()
        XCTAssertTrue(app.buttons["Free writing"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Create template"].exists)
        app.buttons["Free writing"].tap()
        XCTAssertTrue(app.buttons["entryEmotion-1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["saveEntry"].isEnabled)
    }
    func testNewJournalCanSaveOnlyAnEmotionOrOnlyText() {
        let (app, _) = enrolled()
        app.buttons["newEntry"].tap()
        XCTAssertTrue(app.buttons["entryEmotion-3"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["saveEntry"].isEnabled)
        app.buttons["entryEmotion-3"].tap()
        XCTAssertTrue(app.buttons["saveEntry"].isEnabled); app.buttons["saveEntry"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Neutral"].waitForExistence(timeout: 5))
        app.buttons["newEntry"].tap()
        let title = app.descendants(matching: .any)["entryTitle"]
        title.tap(); title.typeText("Synthetic text-only journal")
        app.buttons["dismissKeyboard"].tap(); app.buttons["saveEntry"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic text-only journal"].waitForExistence(timeout: 5))
    }
    func testCustomTemplateCreationAndHistoricalPrompts() {
        let (app, arguments) = enrolled()
        app.buttons["writeNewEntryCard"].tap(); app.buttons["Create template"].tap()
        let name = app.textFields["templateName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Synthetic custom")
        let prompt = app.textViews.matching(NSPredicate(format: "identifier BEGINSWITH %@", "templatePrompt-")).firstMatch
        prompt.tap(); prompt.typeText("Synthetic original prompt")
        XCTAssertTrue(app.buttons["templateKeyboardDone"].waitForExistence(timeout: 5)); app.buttons["templateKeyboardDone"].tap()
        app.buttons["saveTemplate"].tap()
        XCTAssertTrue(app.buttons["Synthetic custom"].waitForExistence(timeout: 5)); app.swipeUp(); app.buttons["Synthetic custom"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic original prompt"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["saveEntry"].isEnabled)
        let answer = app.descendants(matching: .any)["guidedResponse-0"]
        answer.tap(); answer.typeText("Synthetic custom answer")
        XCTAssertTrue(app.buttons["dismissKeyboard"].waitForExistence(timeout: 5)); app.buttons["dismissKeyboard"].tap()
        app.buttons["saveEntry"].tap()
        XCTAssertTrue(app.buttons["Synthetic custom"].waitForExistence(timeout: 5))
        app.swipeUp()
        app.buttons["Synthetic custom"].press(forDuration: 1); app.buttons["Edit template"].tap()
        let editedPrompt = app.textViews.matching(NSPredicate(format: "identifier BEGINSWITH %@", "templatePrompt-")).firstMatch
        XCTAssertTrue(editedPrompt.waitForExistence(timeout: 5)); editedPrompt.tap()
        // Select the one-paragraph fixture without depending on edit-menu pagination.
        editedPrompt.tap(withNumberOfTaps: 3, numberOfTouches: 1)
        editedPrompt.typeText("Changed source prompt")
        XCTAssertEqual(editedPrompt.value as? String, "Changed source prompt")
        app.buttons["templateKeyboardDone"].tap(); app.buttons["saveTemplate"].tap()
        app.swipeUp()
        app.buttons["Synthetic custom"].press(forDuration: 1); app.buttons["Delete template"].tap()
        app.buttons["Delete template"].tap()
        app.buttons["Close"].tap()
        app.terminate(); app.launchArguments = arguments; app.launch()
        XCTAssertTrue(app.staticTexts["Untitled entry"].waitForExistence(timeout: 10)); app.staticTexts["Untitled entry"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic original prompt"].waitForExistence(timeout: 5))
        XCTAssertTrue((app.descendants(matching: .any)["guidedResponse-0"].value as? String)?.contains("Synthetic custom answer") == true)
    }
    func testFullyVisibleTemplateAtLargeTextHasStrictContrast() throws {
        let (app, _) = enrolled(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        try auditFullyVisibleTemplate(app)
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = "Fully visible template XXXL"; image.lifetime = .keepAlways; add(image)
    }
    func testUnifiedEmotionScaleAtLargeText() throws {
        let (app, _) = enrolled(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["quickEmotion-1"].waitForExistence(timeout: 10))
        try auditToday(app, scrolled: false)
        let home = XCTAttachment(screenshot: app.screenshot()); home.name = "Unified emotion home XXXL"; home.lifetime = .keepAlways; add(home)
        try auditFullyVisibleTemplate(app)
        app.buttons["newEntry"].tap()
        XCTAssertTrue(app.buttons["entryEmotion-1"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped])
        let editor = XCTAttachment(screenshot: app.screenshot()); editor.name = "Unified entry editor XXXL"; editor.lifetime = .keepAlways; add(editor)
    }
    private func readingViewport(_ app: XCUIApplication) -> CGRect? {
        guard app.navigationBars.firstMatch.exists, app.tabBars.firstMatch.exists else { return nil }
        let frame = app.frame
        let top = app.navigationBars.firstMatch.frame.maxY, bottom = app.tabBars.firstMatch.frame.minY
        let viewport = CGRect(x: frame.minX, y: top, width: frame.width, height: bottom - top)
        return validFrame(viewport) ? viewport : nil
    }
    private func validFrame(_ frame: CGRect) -> Bool {
        !frame.isNull && !frame.isInfinite && !frame.isEmpty &&
        [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
    }
    private func auditToday(_ app: XCUIApplication, scrolled: Bool) throws {
        let types: XCUIAccessibilityAuditType = scrolled ? [.contrast] : [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped]
        try app.performAccessibilityAudit(for: types) { issue in
            guard issue.auditType == .contrast, let element = issue.element,
                  let viewport = self.readingViewport(app), self.validFrame(element.frame) else { return false }
            let frame = element.frame
            if scrolled, element.identifier == "reflectionGreeting", frame.intersection(viewport).isEmpty {
                print("M6 approved offscreen handling: reflectionGreeting")
                return true
            }
            print("M6 unhandled contrast: id=\(element.identifier) label=\(element.label) frame=\(frame) viewport=\(viewport) scrolled=\(scrolled)")
            return false
        }
    }
    private func auditFullyVisibleTemplate(_ app: XCUIApplication) throws {
        let template = app.buttons["writeNewEntryCard"]
        for _ in 0..<5 {
            if let viewport = readingViewport(app), template.exists, viewport.contains(template.frame) { break }
            app.swipeUp()
        }
        let viewport = try XCTUnwrap(readingViewport(app))
        XCTAssertTrue(template.exists && template.isHittable)
        XCTAssertTrue(validFrame(template.frame) && viewport.contains(template.frame))
        let reflections = app.buttons["dailyReflections"]
        XCTAssertTrue(reflections.exists && reflections.isHittable)
        XCTAssertTrue(validFrame(reflections.frame) && viewport.contains(reflections.frame))
        try auditToday(app, scrolled: true)
    }

}
