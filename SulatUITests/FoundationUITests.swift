import XCTest

@MainActor
final class FoundationUITests: XCTestCase {
    private let library = UUID().uuidString
    private var isolation: [String] { ["--sulat-test-library", library] }
    func testOnboardingNavigationAndAppearanceSurviveRelaunch() {
        let app = XCUIApplication()
        // Use Foundation's argument defaults to show onboarding, without erasing app data.
        app.launchArguments = isolation + ["-completedOnboarding", "NO"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Welcome to Sulat"].waitForExistence(timeout: 10))
        let welcome = XCTAttachment(screenshot: app.screenshot()); welcome.name = "Welcome to Sulat"; welcome.lifetime = .keepAlways; add(welcome)
        app.buttons["onboardingNext"].tap()
        XCTAssertTrue(app.staticTexts["Make room for yourself"].exists)
        let reflection = XCTAttachment(screenshot: app.screenshot()); reflection.name = "Welcome reflection screen"; reflection.lifetime = .keepAlways; add(reflection)
        app.buttons["onboardingBack"].tap()
        XCTAssertTrue(app.staticTexts["Welcome to Sulat"].exists)
        app.buttons["onboardingNext"].tap(); app.buttons["onboardingNext"].tap()
        XCTAssertTrue(app.staticTexts["onboardingRecoveryWarning"].exists)
        XCTAssertTrue(app.staticTexts["onboardingLossReminder"].isHittable)
        let privacy = XCTAttachment(screenshot: app.screenshot()); privacy.name = "Welcome privacy screen"; privacy.lifetime = .keepAlways; add(privacy)
        XCTAssertTrue(app.buttons["completeOnboarding"].waitForExistence(timeout: 10))
        app.buttons["completeOnboarding"].tap()
        XCTAssertTrue(app.buttons["quickEmotion-1"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["Set up encrypted journal"].exists)
        XCTAssertTrue(app.buttons["secureRecovery"].exists)
        app.buttons["writeNewEntryCard"].tap()
        XCTAssertTrue(app.buttons["Free writing"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        for title in ["Journal", "Memories", "Insights", "Today"] {
            app.tabBars.buttons[title].tap()
            XCTAssertTrue(app.navigationBars[title].exists)
        }
        app.buttons["settings"].tap()
        app.buttons["colorTheme"].tap()
        app.buttons["theme-ocean"].tap()
        XCTAssertTrue(app.buttons["theme-ocean"].isSelected)
        app.terminate()
        app.launchArguments = isolation + []
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        app.buttons["settings"].tap()
        app.buttons["colorTheme"].tap()
        XCTAssertTrue(app.buttons["theme-ocean"].isSelected)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["resetAppearance"].tap()
        app.buttons["colorTheme"].tap()
        XCTAssertTrue(app.buttons["theme-warmPaper"].isSelected)
    }

    #if targetEnvironment(simulator)
    func testRecoveryCanBeAddedAfterAutomaticSetup() {
        let app = XCUIApplication()
        app.launchArguments = isolation + ["-completedOnboarding", "YES", "--sulat-test-security-fake"]
        app.launch()
        XCTAssertTrue(app.buttons["quickEmotion-1"].waitForExistence(timeout: 15))
        app.buttons["quickEmotion-4"].tap()
        XCTAssertTrue(app.staticTexts["Pleasant"].waitForExistence(timeout: 5))
        app.buttons["settings"].tap()
        let data = app.buttons["dataSettings"]
        for _ in 0..<5 where !data.isHittable { app.swipeUp() }
        data.tap()
        XCTAssertTrue(app.buttons["createBackup"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["createBackup"].isEnabled)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let security = app.buttons["securitySettings"]
        for _ in 0..<5 where !security.isHittable { app.swipeUp() }
        security.tap()
        XCTAssertTrue(app.staticTexts["recoveryDeferredNotice"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.secureTextFields["securityRecoveryCode"].exists)
        let prepare = app.buttons["prepareSecurityRecoveryCode"]
        for _ in 0..<5 where !prepare.isHittable { app.swipeUp() }
        prepare.tap()
        let generated = app.staticTexts["proposedRecoveryCode"]
        XCTAssertTrue(generated.waitForExistence(timeout: 5)); let code = generated.label
        let verify = app.secureTextFields["verifySecurityRecoveryCode"]
        for _ in 0..<5 where !verify.isHittable { app.swipeUp() }
        verify.tap(); verify.typeText(code)
        let apply = app.buttons["rotateRecovery"]
        for _ in 0..<5 where !apply.isHittable { app.swipeUp() }
        XCTAssertTrue(apply.isEnabled); apply.tap()
        XCTAssertTrue(app.alerts["Journal security"].waitForExistence(timeout: 20))
        app.alerts["Journal security"].buttons["OK"].tap()
        XCTAssertTrue(app.buttons["quickEmotion-1"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["secureRecovery"].exists)
        XCTAssertTrue(app.staticTexts["Pleasant"].exists)
        app.buttons["settings"].tap()
        for _ in 0..<5 where !data.isHittable { app.swipeUp() }
        data.tap()
        XCTAssertTrue(app.buttons["createBackup"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["createBackup"].isEnabled)
    }
    #endif

    func testThemesAndLargeTextAccessibility() throws {
        let app = XCUIApplication()
        app.launchArguments = isolation + ["-completedOnboarding", "YES", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 10))
        app.buttons["settings"].tap()
        app.buttons["colorTheme"].tap()
        for theme in ["sage", "rose", "graphite", "ocean", "warmPaper"] {
            let button = app.buttons["theme-" + theme]
            if !button.isHittable { app.swipeUp() }
            button.tap()
            XCTAssertTrue(button.isSelected)
        }
        try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped])
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Theme picker at accessibility XXXL"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["appearance"].tap()
        app.buttons["Dark"].tap()
        app.terminate()
        app.launchArguments = isolation + ["-completedOnboarding", "YES"]
        app.launch()
        app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["appearance"].label.contains("Dark"))
        let dark = XCTAttachment(screenshot: app.screenshot())
        dark.name = "Dark settings after relaunch"
        dark.lifetime = .keepAlways
        add(dark)
        app.buttons["resetAppearance"].tap()
    }

}
