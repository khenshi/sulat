import XCTest

@MainActor final class M7SecurityUITests: XCTestCase {
    #if targetEnvironment(simulator)
    private let authenticationTimeout: TimeInterval = 15
    #else
    private let authenticationTimeout: TimeInterval = 180
    #endif
    private func setup(_ app: XCUIApplication, isolation: String, replaceLegacyCode: Bool = false) -> String {
        app.launchArguments = ["--sulat-test-legacy-enrollment", "--sulat-test-library", isolation, "-completedOnboarding", "YES", "--sulat-test-security-fake"]
        app.launch()
        XCTAssertTrue(app.buttons["Set up encrypted journal"].waitForExistence(timeout: authenticationTimeout)); app.buttons["Set up encrypted journal"].tap()
        XCTAssertTrue(app.staticTexts["generatedRecoveryCode"].waitForExistence(timeout: 5))
        let code = app.staticTexts["generatedRecoveryCode"].label
        app.secureTextFields["recoveryCode"].tap(); app.secureTextFields["recoveryCode"].typeText(code)
        app.buttons["Verify and open journal"].tap()
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: authenticationTimeout)); app.buttons["newEntry"].tap()
        let title = app.descendants(matching: .any)["entryTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("M7 synthetic private story")
        app.buttons["saveEntry"].tap()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: authenticationTimeout)); app.buttons["settings"].tap()
        reveal(app.buttons["securitySettings"], in: app); app.buttons["securitySettings"].tap()
        let field = app.secureTextFields["securityRecoveryCode"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        if !replaceLegacyCode { field.tap(); field.typeText(code) }
        let toggle = app.switches["appLockToggle"]
        toggle.switches.firstMatch.tap()
        var activeCode = code
        if replaceLegacyCode {
            let prepare = app.buttons["prepareSecurityRecoveryCode"]; reveal(prepare, in: app); prepare.tap()
            let generated = app.staticTexts["proposedRecoveryCode"]; XCTAssertTrue(generated.waitForExistence(timeout: 5)); activeCode = generated.label
            let verify = app.secureTextFields["verifySecurityRecoveryCode"]; reveal(verify, in: app); verify.tap(); verify.typeText(activeCode)
            let apply = app.buttons["rotateRecovery"]; reveal(apply, in: app); apply.tap()
        } else { app.buttons["enableJournalSecurity"].tap() }
        XCTAssertTrue(app.buttons["unlockJournal"].waitForExistence(timeout: authenticationTimeout))
        if app.alerts["Journal security"].exists { app.alerts.buttons["OK"].tap() }
        app.buttons["unlockJournal"].tap()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: authenticationTimeout))
        return activeCode
    }
    func testLockProtectedEditingExclusionAndBackgroundRevocation() {
        let app = XCUIApplication(); _ = setup(app, isolation: UUID().uuidString)
        app.tabBars.buttons["Journal"].tap()
        let row = app.staticTexts["M7 synthetic private story"]
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.press(forDuration: 1)
        app.buttons["Protect entry"].tap()
        XCTAssertTrue(app.buttons["unlockJournal"].waitForExistence(timeout: authenticationTimeout))
        if app.alerts["Journal security"].exists { app.alerts.buttons["OK"].tap() }
        app.buttons["unlockJournal"].tap(); XCTAssertTrue(app.tabBars.buttons["Journal"].waitForExistence(timeout: authenticationTimeout)); app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.buttons["Protected entry"].waitForExistence(timeout: 5)); XCTAssertFalse(row.exists)
        app.buttons["Protected entry"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["entryTitle"].waitForExistence(timeout: authenticationTimeout))
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertTrue(app.buttons["unlockJournal"].waitForExistence(timeout: authenticationTimeout)); XCTAssertFalse(app.descendants(matching: .any)["entryTitle"].exists)
        app.buttons["unlockJournal"].tap(); XCTAssertTrue(app.tabBars.buttons["Journal"].waitForExistence(timeout: authenticationTimeout)); app.tabBars.buttons["Journal"].tap()
        XCTAssertFalse(row.exists); XCTAssertTrue(app.buttons["Protected entry"].exists)
    }
    func testEncryptedBackupFilesRoundTripAndReplacementRestore() {
        let app = XCUIApplication(); let code = setup(app, isolation: UUID().uuidString)
        openData(app)
        app.buttons["createBackup"].tap()
        XCTAssertTrue(app.buttons["saveTransfer"].waitForExistence(timeout: authenticationTimeout))
        let name = app.staticTexts["preparedFilename"].label
        app.buttons["saveTransfer"].tap(); localFolder(app)
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5)); app.buttons["Save"].tap()
        XCTAssertTrue(app.alerts["Journal security"].waitForExistence(timeout: authenticationTimeout)); app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["unlockJournal"].waitForExistence(timeout: 5)); app.buttons["unlockJournal"].tap()
        openData(app); app.buttons["restoreBackup"].tap(); localFolder(app)
        let base = (name as NSString).deletingPathExtension
        let file = app.collectionViews["File View"].cells.matching(NSPredicate(format: "identifier == %@", base + ", sulatbackup")).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: authenticationTimeout)); file.images.firstMatch.tap()
        XCTAssertTrue(app.secureTextFields["backupRecoveryCode"].waitForExistence(timeout: 15))
        app.secureTextFields["backupRecoveryCode"].tap(); app.secureTextFields["backupRecoveryCode"].typeText(code)
        let replacement = app.staticTexts["restoreNewCode"].label
        app.secureTextFields["restoreVerifyCode"].tap(); app.secureTextFields["restoreVerifyCode"].typeText(replacement)
        app.buttons["validateBackup"].tap()
        XCTAssertTrue(app.buttons["confirmRestore"].waitForExistence(timeout: authenticationTimeout)); app.buttons["confirmRestore"].tap()
        XCTAssertTrue(app.alerts["Journal security"].waitForExistence(timeout: authenticationTimeout)); app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["unlockJournal"].waitForExistence(timeout: 5)); app.buttons["unlockJournal"].tap()
        XCTAssertTrue(app.tabBars.buttons["Journal"].waitForExistence(timeout: authenticationTimeout)); app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["M7 synthetic private story"].waitForExistence(timeout: 5))
    }
    func testSecurityAndOwnershipAccessibilityAtXXXL() throws {
        let originalAppearance = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = originalAppearance }
        XCUIDevice.shared.appearance = .light
        let app = XCUIApplication(); _ = setup(app, isolation: UUID().uuidString)
        app.terminate(); app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]; app.launch()
        XCTAssertTrue(app.buttons["unlockJournal"].waitForExistence(timeout: authenticationTimeout)); app.buttons["unlockJournal"].tap()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: authenticationTimeout)); app.buttons["settings"].tap()
        reveal(app.buttons["securitySettings"], in: app); app.buttons["securitySettings"].tap()
        try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped])
        app.navigationBars.buttons.element(boundBy: 0).tap(); reveal(app.buttons["dataSettings"], in: app); app.buttons["dataSettings"].tap()
        try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped])
        app.terminate(); XCUIDevice.shared.appearance = .dark; app.launchArguments += ["-appearance", "dark"]; app.launch()
        XCTAssertTrue(app.buttons["unlockJournal"].waitForExistence(timeout: authenticationTimeout)); app.buttons["unlockJournal"].tap()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: authenticationTimeout)); app.buttons["settings"].tap()
        reveal(app.buttons["securitySettings"], in: app); app.buttons["securitySettings"].tap()
        try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped])
        app.navigationBars.buttons.element(boundBy: 0).tap(); reveal(app.buttons["dataSettings"], in: app); app.buttons["dataSettings"].tap()
        try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped])
    }
    func testConfirmedDeletionWaitsForRestartAndClearsOnlySyntheticLibrary() {
        let app = XCUIApplication(); _ = setup(app, isolation: UUID().uuidString)
        openData(app)
        let delete = app.buttons["Delete all local journal data"]
        for _ in 0..<5 { if delete.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(delete.isHittable); delete.tap()
        app.buttons["Review permanent deletion"].tap()
        XCTAssertTrue(app.alerts["Confirm local deletion"].waitForExistence(timeout: 5)); app.alerts.buttons["Confirm deletion"].tap()
        XCTAssertTrue(app.alerts["Journal security"].waitForExistence(timeout: authenticationTimeout)); app.alerts.buttons["OK"].tap()
        XCTAssertFalse(app.buttons["Finish confirmed deletion"].exists)
        XCTAssertTrue(app.buttons["Cancel pending deletion"].exists)
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["Finish confirmed deletion"].waitForExistence(timeout: authenticationTimeout)); app.buttons["Finish confirmed deletion"].tap()
        XCTAssertTrue(app.buttons["Set up encrypted journal"].waitForExistence(timeout: authenticationTimeout))
        if app.alerts["Journal security"].exists { app.alerts.buttons["OK"].tap() }
        XCTAssertFalse(app.staticTexts["M7 synthetic private story"].exists)
    }
    func testReadablePDFShareCanBeCancelledAndRevoked() {
        let app = XCUIApplication(); _ = setup(app, isolation: UUID().uuidString)
        openData(app)
        app.buttons["readableExport"].tap()
        let select = app.buttons["Select live committed entries"]
        reveal(select, in: app); select.tap()
        let prepare = app.buttons["prepareExport"]; reveal(prepare, in: app); prepare.tap()
        app.buttons["Export selected entries"].tap()
        XCTAssertTrue(app.buttons["Share a copy"].waitForExistence(timeout: authenticationTimeout)); app.buttons["Share a copy"].tap()
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 10)); close.tap()
        XCTAssertTrue(app.alerts["Journal security"].waitForExistence(timeout: 10)); app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["unlockJournal"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Share a copy"].exists)
    }
    func testLegacySecuritySetupCanReplaceLostCodeAfterVerifiedNewCode() {
        let app = XCUIApplication(); _ = setup(app, isolation: UUID().uuidString, replaceLegacyCode: true)
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["M7 synthetic private story"].waitForExistence(timeout: 5))
    }
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 { if element.exists && element.isHittable { return }; app.swipeUp() }
        XCTAssertTrue(element.exists && element.isHittable)
    }
    private func openData(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: authenticationTimeout)); app.buttons["settings"].tap()
        reveal(app.buttons["dataSettings"], in: app); app.buttons["dataSettings"].tap()
    }
    private func localFolder(_ app: XCUIApplication) {
        let source = app.otherElements["DOC.browsingRoot Source: com.apple.FileProvider.LocalStorage, Title: Sulat"]
        if app.buttons["Sulat, Actions Menu"].waitForExistence(timeout: 3), app.buttons["On My iPhone"].exists || source.exists { return }
        if app.tabBars.buttons["Browse"].exists { app.tabBars.buttons["Browse"].tap() }
        else if app.buttons["Browse"].exists { app.buttons["Browse"].tap() }
        if app.staticTexts["On My iPhone"].waitForExistence(timeout: 3) { app.staticTexts["On My iPhone"].tap() }
        let folder = app.staticTexts["Sulat"]
        let files = app.collectionViews["File View"]
        for _ in 0..<12 { if folder.exists && folder.isHittable { break }; files.swipeUp() }
        if folder.waitForExistence(timeout: 3) && folder.isHittable { folder.tap() }
        XCTAssertTrue(app.buttons["Sulat, Actions Menu"].waitForExistence(timeout: 5))
    }

}
