import XCTest
import UIKit

@MainActor final class AttachmentUITests: XCTestCase {
    private func enroll(_ extra: [String] = []) -> (XCUIApplication, [String]) {
        let app = XCUIApplication()
        let args = ["--sulat-test-legacy-enrollment", "--sulat-test-library", UUID().uuidString, "-completedOnboarding", "YES"]
        app.launchArguments = args; app.launch()
        XCTAssertTrue(app.buttons["Set up encrypted journal"].waitForExistence(timeout: 15)); app.buttons["Set up encrypted journal"].tap()
        let code = app.staticTexts["generatedRecoveryCode"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        let secret = code.label
        app.secureTextFields["recoveryCode"].tap(); app.secureTextFields["recoveryCode"].typeText(secret)
        app.buttons["Verify and open journal"].tap()
        XCTAssertTrue(app.buttons["newEntry"].waitForExistence(timeout: 10))
        if !extra.isEmpty { app.terminate(); app.launchArguments = args + extra; app.launch() }
        return (app, args)
    }
    private func openAttachments(_ app: XCUIApplication) {
        reveal(app.buttons["manageAttachments"], app: app); app.buttons["manageAttachments"].tap()
        XCTAssertTrue(app.buttons["addLink"].waitForExistence(timeout: 5))
    }
    private func reveal(_ element: XCUIElement, app: XCUIApplication) {
        for _ in 0..<20 {
            let bottom = app.buttons["saveEntry"].exists ? app.buttons["saveEntry"].frame.minY : app.frame.maxY - 80
            if element.exists && element.isHittable && element.frame.midY < bottom - 25 && element.frame.midY > app.frame.minY + 160 { return }
            let down = (element.exists && element.frame.midY < app.frame.minY + 160) || (!element.exists && app.buttons["Discard draft"].isHittable)
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.4 : 0.65))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.65 : 0.4))
            start.press(forDuration: 0.01, thenDragTo: end)
        }
        XCTAssertTrue(element.isHittable)
    }
    func testLinkOnlyJournalReopensAndCanBecomeTextEntry() {
        let (app, args) = enroll()
        app.buttons["newEntry"].tap()
        openAttachments(app)
        reveal(app.buttons["addLink"], app: app); app.buttons["addLink"].tap()
        let url = app.descendants(matching: .any)["attachmentURL"]
        XCTAssertTrue(url.waitForExistence(timeout: 5)); url.tap(); url.typeText("https://example.com/synthetic")
        app.buttons["linkKeyboardDone"].tap(); app.buttons["saveLink"].tap()
        app.buttons["attachmentManagerDone"].tap()
        XCTAssertTrue(app.buttons["saveEntry"].isEnabled); app.buttons["saveEntry"].tap()
        app.terminate(); app.launchArguments = args; app.launch()
        XCTAssertTrue(app.tabBars.buttons["Journal"].waitForExistence(timeout: 10)); app.tabBars.buttons["Journal"].tap()
        let row = app.staticTexts["Entry with attachments"]
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap(); openAttachments(app)
        reveal(app.buttons["example.com"], app: app); app.buttons["example.com"].tap()
        XCTAssertTrue(app.buttons["Open in browser"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["https://example.com/synthetic"].exists)
        app.buttons["attachmentPreviewDone"].tap(); app.buttons["attachmentManagerDone"].tap()
        app.swipeDown(); app.swipeDown()
        let title = app.descendants(matching: .any)["entryTitle"]
        reveal(title, app: app); title.tap(); title.typeText("Synthetic attachment journal")
        app.buttons["dismissKeyboard"].tap(); app.buttons["saveEntry"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic attachment journal"].waitForExistence(timeout: 5))
    }
    func testDrawingCreationAndEditableReopen() {
        let (app, _) = enroll()
        app.buttons["newEntry"].tap()
        openAttachments(app)
        reveal(app.buttons["addDrawing"], app: app); app.buttons["addDrawing"].tap()
        let canvas = app.descendants(matching: .any)["drawingCanvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(canvas.frame.width, 100)
        XCTAssertGreaterThan(canvas.frame.height, 100)
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.3))
        start.press(forDuration: 0, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.6)), withVelocity: .slow, thenHoldForDuration: 0)
        let screenshot = XCTAttachment(screenshot: app.screenshot()); screenshot.lifetime = .keepAlways; add(screenshot)
        XCTAssertTrue(app.staticTexts["Drawing ready"].waitForExistence(timeout: 5))
        app.buttons["Save drawing"].tap()
        XCTAssertTrue(app.staticTexts["Attachment ready. Save the entry to finish."].waitForExistence(timeout: 10))
        app.buttons["attachmentManagerDone"].tap(); app.buttons["saveEntry"].tap()
        app.tabBars.buttons["Journal"].tap(); app.staticTexts["Entry with attachments"].tap(); openAttachments(app)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "attachmentActions-")).firstMatch.tap()
        app.buttons["Edit drawing"].tap()
        XCTAssertTrue(app.buttons["Save drawing"].waitForExistence(timeout: 5))
        app.buttons["Save drawing"].tap()
        XCTAssertTrue(app.buttons["attachmentManagerDone"].waitForExistence(timeout: 10)); app.buttons["attachmentManagerDone"].tap(); app.buttons["saveEntry"].tap()
        XCTAssertTrue(app.staticTexts["Entry with attachments"].waitForExistence(timeout: 5))
    }
    func testPhotoPickerImportAndDocumentCancellation() {
        let (app, _) = enroll()
        app.buttons["newEntry"].tap(); openAttachments(app)
        app.buttons["addDocument"].tap()
        let documents = XCUIApplication(bundleIdentifier: "com.apple.DocumentManagerUICore.Service")
        XCTAssertTrue(documents.buttons["Cancel"].waitForExistence(timeout: 30)); documents.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["addPhotos"].waitForExistence(timeout: 5)); app.buttons["addPhotos"].tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH %@", "Photo,")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 60)); photo.tap()
        let add = app.buttons["Add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10)); XCTAssertTrue(add.isEnabled); add.tap()
        XCTAssertTrue(app.staticTexts["Attachment ready. Save the entry to finish."].waitForExistence(timeout: 20))
        app.buttons["attachmentManagerDone"].tap(); app.buttons["saveEntry"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Entry with attachments"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Memories"].tap()
        let photos = app.buttons["memoryPhotos"]
        XCTAssertTrue(photos.waitForExistence(timeout: 10)); XCTAssertTrue(photos.label.contains("1")); photos.tap()
        XCTAssertTrue(app.staticTexts["Open this photo's entry"].waitForExistence(timeout: 10))
        let preview = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Preview ")).firstMatch
        XCTAssertTrue(preview.exists)
    }
    func testDeniedMicrophoneDoesNotBlockJournaling() {
        let (app, _) = enroll()
        app.buttons["newEntry"].tap(); openAttachments(app)
        app.buttons["addRecording"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = springboard.alerts.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "Don’t Allow", "Don't Allow")).firstMatch
        if deny.waitForExistence(timeout: 3) { deny.tap() }
        XCTAssertTrue(app.staticTexts["Microphone access is off. Enable it in Settings to record; writing still works."].waitForExistence(timeout: 5))
        app.buttons["Discard"].tap(); app.buttons["attachmentManagerDone"].tap()
        app.buttons["entryEmotion-3"].tap(); app.buttons["saveEntry"].tap()
        app.tabBars.buttons["Journal"].tap()
        XCTAssertTrue(app.staticTexts["Neutral"].waitForExistence(timeout: 5))
    }
    func testAttachmentsAtAccessibilityTextSize() throws {
        let (app, _) = enroll(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.buttons["newEntry"].tap()
        openAttachments(app)
        reveal(app.buttons["addLink"], app: app)
        try app.performAccessibilityAudit()
        app.buttons["addLink"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["attachmentURL"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit()
    }
}
