import XCTest

@MainActor final class M7CheckpointUITests: XCTestCase {
    fileprivate static func validation() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--sulat-test-library", UUID().uuidString, "-completedOnboarding", "YES", "--sulat-test-security-validation"]
        app.launch()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 15)); app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["m7Validation"].waitForExistence(timeout: 5)); app.buttons["m7Validation"].tap()
        return app
    }
    func testNativePackageFilesRoundTrip() {
        let app = Self.validation()
        app.buttons["Export synthetic package"].tap()
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = "M7 native package exporter"; image.lifetime = .keepAlways; add(image)
        openLocalSulatFolder(app)
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5)); save.tap()
        XCTAssertTrue(app.staticTexts["Synthetic package exported."].waitForExistence(timeout: 10))
        let name = app.staticTexts["m7ProbeFilename"].label
        app.buttons["Import synthetic package"].tap()
        openLocalSulatFolder(app)
        let base = (name as NSString).deletingPathExtension
        let file = app.collectionViews["File View"].cells.matching(NSPredicate(format: "identifier == %@", base + ", sulatbackup")).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        let icon = file.images.firstMatch
        XCTAssertTrue(icon.isHittable); icon.tap()
        XCTAssertTrue(app.staticTexts["Synthetic package round trip verified."].waitForExistence(timeout: 10))
        app.navigationBars.buttons["Settings"].tap()
    }
    private func openLocalSulatFolder(_ app: XCUIApplication) {
        // iOS 17 exposes a named parent button; newer Files UI exposes the provider root.
        let localFolder = app.otherElements["DOC.browsingRoot Source: com.apple.FileProvider.LocalStorage, Title: Sulat"]
        if app.buttons["Sulat, Actions Menu"].waitForExistence(timeout: 3),
           app.buttons["On My iPhone"].exists || localFolder.exists { return }
        if app.tabBars.buttons["Browse"].exists { app.tabBars.buttons["Browse"].tap() }
        else if app.buttons["Browse"].exists { app.buttons["Browse"].tap() }
        if app.staticTexts["On My iPhone"].waitForExistence(timeout: 3) { app.staticTexts["On My iPhone"].tap() }
        let folder = app.staticTexts["Sulat"]
        // Real devices can have enough local app folders to place Sulat below the viewport.
        let files = app.collectionViews["File View"]
        for _ in 0..<12 {
            if folder.exists && folder.isHittable { break }
            files.swipeUp()
        }
        if folder.exists && folder.isHittable { folder.tap() }
        XCTAssertTrue(app.buttons["Sulat, Actions Menu"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["On My iPhone"].exists || localFolder.exists)
    }

}

@MainActor final class M7DeviceCheckpointUITests: XCTestCase {
    func testNativePasscodeAuthenticationAndBackgroundCancellation() {
        let app = M7CheckpointUITests.validation()
        app.buttons["Create protected test key"].tap()
        XCTAssertTrue(app.staticTexts["Protected test key created."].waitForExistence(timeout: 10))
        app.buttons["Authenticate test key"].tap()
        // The owner enters the passcode in Apple's UI on the phone, never into the test or chat.
        XCTAssertTrue(app.staticTexts["Authenticated test key."].waitForExistence(timeout: 180))
        app.buttons["Authenticate test key"].tap()
        XCTAssertTrue(app.staticTexts["Authenticating test key…"].waitForExistence(timeout: 10))
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertTrue(app.staticTexts["Test authentication cancelled or unavailable."].waitForExistence(timeout: 15))
        app.navigationBars.buttons["Settings"].tap()
    }
    #if !targetEnvironment(simulator)
    func testPhysicalLockDeniesSyntheticCompleteFile() {
        let app = M7CheckpointUITests.validation()
        app.buttons["Prepare physical lock check"].tap()
        XCTAssertTrue(app.staticTexts["Lock the iPhone now for 20 seconds, then unlock it."].waitForExistence(timeout: 5))
        let background = XCTNSPredicateExpectation(predicate: NSPredicate(format: "state IN %@", [XCUIApplication.State.runningBackground.rawValue, XCUIApplication.State.runningBackgroundSuspended.rawValue]), object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [background], timeout: 60), .completed)
        // The owner performs the physical side-button lock/unlock; no security setting is changed.
        let foreground = XCTNSPredicateExpectation(predicate: NSPredicate(format: "state == %d", XCUIApplication.State.runningForeground.rawValue), object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [foreground], timeout: 180), .completed)
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 10)); app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["m7Validation"].waitForExistence(timeout: 5)); app.buttons["m7Validation"].tap()
        XCTAssertTrue(app.staticTexts["Protected-data loss denied synthetic file access."].waitForExistence(timeout: 10))
    }
    #endif
    func testNativeUserPresenceAuthentication() {
        let app = M7CheckpointUITests.validation()
        app.switches["Use Face ID for synthetic key"].switches.firstMatch.tap()
        app.buttons["Create protected test key"].tap()
        XCTAssertTrue(app.staticTexts["Protected test key created."].waitForExistence(timeout: 10))
        app.buttons["Authenticate test key"].tap()
        // The owner controls the OS Face ID permission/authentication or passcode fallback on the device.
        XCTAssertTrue(app.staticTexts["Authenticated test key."].waitForExistence(timeout: 180))
        app.navigationBars.buttons["Settings"].tap()
    }

}
