import XCTest

@MainActor final class MemoriesUITests: XCTestCase {
    private func enrolled(_ extra: [String] = []) -> (XCUIApplication, [String]) {
        let app = XCUIApplication()
        let args = ["--sulat-test-legacy-enrollment", "--sulat-test-library", UUID().uuidString, "-completedOnboarding", "YES"]
        app.launchArguments = args; app.launch()
        XCTAssertTrue(app.buttons["Set up encrypted journal"].waitForExistence(timeout: 15)); app.buttons["Set up encrypted journal"].tap()
        let code = app.staticTexts["generatedRecoveryCode"]; XCTAssertTrue(code.waitForExistence(timeout: 5))
        let recovery = code.label
        app.secureTextFields["recoveryCode"].tap(); app.secureTextFields["recoveryCode"].typeText(recovery)
        app.buttons["Verify and open journal"].tap()
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10))
        if !extra.isEmpty { app.terminate(); app.launchArguments = args + extra; app.launch() }
        return (app, args)
    }
    private func reveal(_ element: XCUIElement, app: XCUIApplication) {
        for index in 0..<12 {
            if element.exists && element.isHittable && element.frame.midY > 160 && element.frame.midY < app.frame.maxY - 150 { return }
            if element.exists && element.frame.midY < 160 { app.swipeDown() }
            else if index < 8 { app.swipeUp() } else { app.swipeDown() }
        }
        XCTAssertTrue(element.isHittable)
    }
    func testUnifiedEntriesBecomeMemoriesAndInsightsWithOptionalStreaks() {
        let (app, args) = enrolled()
        app.buttons["quickEmotion-4"].tap()
        XCTAssertTrue(app.staticTexts["Emotion saved in your journal."].waitForExistence(timeout: 5))
        app.tabBars.buttons["Memories"].tap()
        XCTAssertTrue(app.staticTexts["recapCounts"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["recapCounts"].label, "1 entry · 1 recorded day")
        app.tabBars.buttons["Insights"].tap()
        XCTAssertTrue(app.staticTexts["insightEntryCount"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["insightEntryCount"].label, "1 entry · 1 recorded day")
        XCTAssertFalse(app.staticTexts["streakValues"].exists)
        app.buttons["settings"].tap()
        let streak = app.switches["showStreaks"]; reveal(streak, app: app)
        streak.switches.firstMatch.tap()
        app.terminate(); app.launchArguments = args; app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["streakValues"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Insights"].tap()
        XCTAssertTrue(app.staticTexts["streakValues"].waitForExistence(timeout: 10))
    }
    func testMilestoneAndPrivateLabelPersistAndAppearWithoutMaps() {
        let (app, args) = enrolled()
        app.buttons["quickEmotion-3"].tap(); app.tabBars.buttons["Journal"].tap()
        let row = app.staticTexts["Neutral"]; XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap()
        let details = app.buttons["Entry details"]; reveal(details, app: app); details.tap()
        let milestone = app.switches["entryMilestone"]; XCTAssertTrue(milestone.waitForExistence(timeout: 5)); reveal(milestone, app: app)
        milestone.switches.firstMatch.tap()
        app.buttons["entryLocation"].tap()
        let label = app.textViews["placeLabel"]; XCTAssertTrue(label.waitForExistence(timeout: 5)); label.tap(); label.typeText("Synthetic quiet place")
        app.buttons["placeKeyboardDone"].tap(); app.buttons["saveLocation"].tap()
        app.navigationBars.buttons["Done"].tap(); app.buttons["saveEntry"].tap()
        app.terminate(); app.launchArguments = args; app.launch()
        XCTAssertTrue(app.tabBars.buttons["Memories"].waitForExistence(timeout: 10)); app.tabBars.buttons["Memories"].tap()
        let milestones = app.buttons["memoryMilestones"]; XCTAssertTrue(milestones.waitForExistence(timeout: 10))
        XCTAssertTrue(milestones.label.contains("1")); milestones.tap()
        XCTAssertTrue(app.staticTexts["Neutral"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let places = app.buttons["memoryPlaces"]; reveal(places, app: app); places.tap()
        XCTAssertTrue(app.staticTexts["Synthetic quiet place"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Enable Apple maps"].exists)
        XCTAssertFalse(app.maps.firstMatch.exists)
    }
    func testLargeTextMemoriesAndInsightsAudits() throws {
        let previous = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = .light
        defer { XCUIDevice.shared.appearance = previous }
        let (app, _) = enrolled(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.buttons["quickEmotion-3"].tap()
        app.tabBars.buttons["Memories"].tap()
        XCTAssertTrue(app.staticTexts["recapCounts"].waitForExistence(timeout: 10))
        try app.performAccessibilityAudit()
        app.tabBars.buttons["Insights"].tap()
        XCTAssertTrue(app.staticTexts["insightEntryCount"].waitForExistence(timeout: 10))
        try app.performAccessibilityAudit()
    }
    func testDarkLargeTextMemoriesAndInsightsAudits() throws {
        let previous = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = previous }
        let (app, _) = enrolled(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-appearance", "dark"])
        app.buttons["quickEmotion-3"].tap()
        app.tabBars.buttons["Memories"].tap()
        XCTAssertTrue(app.staticTexts["recapCounts"].waitForExistence(timeout: 10))
        try app.performAccessibilityAudit()
        keepScreenshot(app, name: "Dark Memories at accessibility XXXL")
        app.tabBars.buttons["Insights"].tap()
        XCTAssertTrue(app.staticTexts["insightEntryCount"].waitForExistence(timeout: 10))
        try app.performAccessibilityAudit()
        keepScreenshot(app, name: "Dark Insights at accessibility XXXL")
    }
    func testExpandedRecapAndEmotionChartAtLargeText() throws {
        let previous = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = .light
        defer { XCUIDevice.shared.appearance = previous }
        let (app, _) = enrolled(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.buttons["quickEmotion-3"].tap(); app.tabBars.buttons["Memories"].tap()
        XCTAssertTrue(app.staticTexts["recapCounts"].waitForExistence(timeout: 10))
        let emotions = app.disclosureTriangles["Recorded emotions"]; reveal(emotions, app: app); emotions.tap()
        let neutral = app.staticTexts["😐 Neutral: 1"]
        reveal(neutral, app: app); XCTAssertTrue(neutral.exists)
        try auditReadingViewport(app)
        keepScreenshot(app, name: "Expanded Memories emotions at accessibility XXXL")
        app.tabBars.buttons["Insights"].tap()
        XCTAssertTrue(app.staticTexts["insightEntryCount"].waitForExistence(timeout: 10))
        let count = app.staticTexts["insightMoodCount"]; reveal(count, app: app)
        XCTAssertEqual(count.label, "1 check-ins across 1 rated days")
        try auditReadingViewport(app)
        keepScreenshot(app, name: "Insights emotions at accessibility XXXL")
    }
    private func auditReadingViewport(_ app: XCUIApplication) throws {
        let top = app.navigationBars.firstMatch.frame.maxY
        let bottom = app.tabBars.firstMatch.frame.minY
        let viewport = CGRect(x: app.frame.minX, y: top, width: app.frame.width, height: max(0, bottom - top))
        XCTAssertFalse(viewport.isEmpty)
        // Owner-approved exception: only these two fully obscured iOS 17 contrast samples.
        try app.performAccessibilityAudit { issue in
            guard !viewport.isEmpty, issue.auditType == .contrast,
                  let element = issue.element,
                  ["memoryEntries", "insightMean"].contains(element.identifier) else { return false }
            let frame = element.frame
            guard !frame.isEmpty, !frame.isNull, !frame.isInfinite,
                  frame.intersection(viewport).isEmpty else { return false }
            print("M5 audit: handled offscreen contrast [\(element.identifier)], frame=\(frame), viewport=\(viewport)")
            return true
        }
    }
    private func keepScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testManualPlaceMapConsentAndRevocation() {
        let (app, _) = enrolled()
        app.buttons["quickEmotion-3"].tap(); app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Neutral"].waitForExistence(timeout: 5)); app.staticTexts["Neutral"].tap()
        reveal(app.buttons["Entry details"], app: app); app.buttons["Entry details"].tap()
        let location = app.buttons["entryLocation"]; XCTAssertTrue(location.waitForExistence(timeout: 5)); reveal(location, app: app); location.tap()
        let lat = app.textFields["placeLatitude"], lon = app.textFields["placeLongitude"]
        XCTAssertTrue(lat.waitForExistence(timeout: 5)); lat.tap(); lat.typeText("1.23456")
        app.buttons["placeKeyboardDone"].tap(); lon.tap(); lon.typeText("179.91234"); app.buttons["placeKeyboardDone"].tap()
        app.buttons["saveLocation"].tap(); app.navigationBars.buttons["Done"].tap(); app.buttons["saveEntry"].tap()
        app.tabBars.buttons["Memories"].tap()
        let places = app.buttons["memoryPlaces"]; XCTAssertTrue(places.waitForExistence(timeout: 10)); reveal(places, app: app); places.tap()
        XCTAssertTrue(app.staticTexts["Approximate: 1.235, 179.912"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.maps.firstMatch.exists)
        app.buttons["allowMaps"].tap()
        let enable = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Enable Apple maps", "allowMaps")).firstMatch
        XCTAssertTrue(enable.waitForExistence(timeout: 5)); enable.tap()
        XCTAssertTrue(app.maps.firstMatch.waitForExistence(timeout: 15))
        app.buttons["allowMaps"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.maps.firstMatch)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(app.staticTexts["Approximate: 1.235, 179.912"].exists)
    }
    func testMemoryEditorStaysOpenAcrossAutosave() {
        let (app, _) = enrolled()
        app.buttons["quickEmotion-3"].tap(); app.tabBars.buttons["Memories"].tap()
        let entries = app.buttons["memoryEntries"]; XCTAssertTrue(entries.waitForExistence(timeout: 10)); reveal(entries, app: app); entries.tap()
        XCTAssertTrue(app.staticTexts["Neutral"].waitForExistence(timeout: 10)); app.staticTexts["Neutral"].tap()
        let title = app.descendants(matching: .any)["entryTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5)); reveal(title, app: app); title.tap(); title.typeText("Synthetic memory edit")
        app.buttons["dismissKeyboard"].tap()
        let saved = NSPredicate(format: "label == %@", "Saved on this device")
        expectation(for: saved, evaluatedWith: app.staticTexts["saveState"]); waitForExpectations(timeout: 10)
        XCTAssertTrue(app.navigationBars["Edit entry"].exists)
        XCTAssertTrue(app.buttons["saveEntry"].exists)
        app.buttons["saveEntry"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic memory edit"].waitForExistence(timeout: 10))
    }
    func testExplicitCurrentLocationCanSaveMockPlaceWithoutMaps() {
        let (app, _) = enrolled()
        app.buttons["quickEmotion-3"].tap(); app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Neutral"].waitForExistence(timeout: 5)); app.staticTexts["Neutral"].tap()
        reveal(app.buttons["Entry details"], app: app); app.buttons["Entry details"].tap()
        let location = app.buttons["entryLocation"]; XCTAssertTrue(location.waitForExistence(timeout: 5)); reveal(location, app: app); location.tap()
        let capture = app.buttons["captureLocation"]; reveal(capture, app: app); capture.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow Once"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        let latitude = app.textFields["placeLatitude"]
        let received = NSPredicate(format: "value != %@ AND value != %@", "", "Latitude")
        expectation(for: received, evaluatedWith: latitude); waitForExpectations(timeout: 20)
        XCTAssertNotNil(Double(latitude.value as? String ?? ""))
        XCTAssertNotNil(Double(app.textFields["placeLongitude"].value as? String ?? ""))
        XCTAssertFalse(app.maps.firstMatch.exists)
        app.buttons["saveLocation"].tap(); app.navigationBars.buttons["Done"].tap(); app.buttons["saveEntry"].tap()
        app.tabBars.buttons["Memories"].tap()
        let places = app.buttons["memoryPlaces"]; XCTAssertTrue(places.waitForExistence(timeout: 10)); reveal(places, app: app); places.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Approximate:")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.maps.firstMatch.exists)
    }
    func testDeniedCurrentLocationLeavesManualJournalingAvailable() {
        let (app, _) = enrolled()
        app.buttons["quickEmotion-3"].tap(); app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Neutral"].waitForExistence(timeout: 5)); app.staticTexts["Neutral"].tap()
        reveal(app.buttons["Entry details"], app: app); app.buttons["Entry details"].tap()
        let location = app.buttons["entryLocation"]; XCTAssertTrue(location.waitForExistence(timeout: 5)); reveal(location, app: app); location.tap()
        let capture = app.buttons["captureLocation"]; reveal(capture, app: app); capture.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = springboard.alerts.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "Don’t Allow", "Don't Allow")).firstMatch
        if deny.waitForExistence(timeout: 5) { deny.tap() }
        XCTAssertTrue(app.staticTexts["Location access is off. You can still add a private label or manual coordinates."].waitForExistence(timeout: 10))
        let label = app.textViews["placeLabel"]; reveal(label, app: app); label.tap(); label.typeText("Synthetic manual fallback")
        app.buttons["placeKeyboardDone"].tap(); app.buttons["saveLocation"].tap()
        app.navigationBars.buttons["Done"].tap(); app.buttons["saveEntry"].tap()
        app.tabBars.buttons["Memories"].tap()
        let places = app.buttons["memoryPlaces"]; XCTAssertTrue(places.waitForExistence(timeout: 10)); reveal(places, app: app); places.tap()
        XCTAssertTrue(app.staticTexts["Synthetic manual fallback"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.maps.firstMatch.exists)
    }
    func testInvalidManualCoordinatesDoNotSaveOrRequireGPS() {
        let (app, _) = enrolled()
        app.buttons["quickEmotion-3"].tap(); app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Neutral"].waitForExistence(timeout: 5)); app.staticTexts["Neutral"].tap()
        reveal(app.buttons["Entry details"], app: app); app.buttons["Entry details"].tap()
        let location = app.buttons["entryLocation"]; XCTAssertTrue(location.waitForExistence(timeout: 5)); reveal(location, app: app); location.tap()
        let latitude = app.textFields["placeLatitude"]; XCTAssertTrue(latitude.waitForExistence(timeout: 5)); latitude.tap(); latitude.typeText("91")
        app.buttons["placeKeyboardDone"].tap(); app.buttons["saveLocation"].tap()
        XCTAssertTrue(app.staticTexts["locationError"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
