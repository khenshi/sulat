import XCTest
import Vision

#if targetEnvironment(simulator)
@MainActor final class WidgetGalleryUITests: XCTestCase {
    // WidgetKit's gallery exposes the preview as one system button, without its text children.
    // Read the actual rendered pixels locally rather than accepting a placeholder or dropping the assertion.
    private func visibleText(_ texts: [String], in app: XCUIApplication) throws -> CGRect? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let pixels = try XCTUnwrap(app.screenshot().image.cgImage)
        try VNImageRequestHandler(cgImage: pixels).perform([request])
        return request.results?.first(where: { observation in
            guard let value = observation.topCandidates(1).first?.string else { return false }
            return texts.contains { $0.caseInsensitiveCompare(value) == .orderedSame }
        })?.boundingBox
    }
    private func renderedText(_ text: String, alternatives: [String] = [], in app: XCUIApplication) throws -> CGRect {
        let deadline = Date().addingTimeInterval(30)
        repeat {
            if let rect = try visibleText([text] + alternatives, in: app) { return rect }
            Thread.sleep(forTimeInterval: 0.5)
        } while Date() < deadline
        let failureImage = XCTAttachment(screenshot: app.screenshot())
        failureImage.name = "M8 missing visible text " + text; failureImage.lifetime = .keepAlways; add(failureImage)
        XCTFail("Native widget did not render the expected generic text: " + text)
        throw NSError(domain: "SulatWidgetAcceptance", code: 1)
    }

    private func touch(_ x: CGFloat, _ y: CGFloat, in app: XCUIApplication) -> XCUICoordinate {
        let size = app.windows.firstMatch.frame.size
        return app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: size.width * x, dy: size.height * y))
    }
    private func tapRendered(_ text: String, in app: XCUIApplication) throws {
        let rect = try renderedText(text, in: app)
        touch(rect.midX, 1 - rect.midY, in: app).tap()
    }
    func testLockGalleryOffersGenericCaptureFamilies() throws {
        let app = XCUIApplication(bundleIdentifier: "khenshi.sulat")
        app.launchArguments = ["--sulat-test-library", UUID().uuidString, "-completedOnboarding", "NO"]
        app.launch()
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        touch(0.25, 0.01, in: home).press(forDuration: 0.2, thenDragTo: touch(0.25, 0.8, in: home))
        touch(0.5, 0.6, in: home).press(forDuration: 1.5)
        try tapRendered("Customize", in: home)
        if let lockScreen = try visibleText(["Lock Screen"], in: home) {
            let pane = XCTAttachment(screenshot: home.screenshot())
            pane.name = "M8 wallpaper pane selection"; pane.lifetime = .keepAlways; add(pane)
            // iOS 17 activates the wallpaper thumbnail, rather than its caption below.
            touch(lockScreen.midX, 1 - lockScreen.midY - 0.15, in: home).tap()
        }
        // Locate the full-size editor's accessory row, whether empty or already configured.
        if let row = try visibleText(["Write in Sulat", "Add Widgets"], in: home) {
            touch(0.6, 1 - row.midY, in: home).tap()
        } else {
            // iOS 17's empty accessory reticle can have no visible text.
            let poster = XCUIApplication(bundleIdentifier: "com.apple.PosterBoard")
            let size = home.windows.firstMatch.frame.size
            let candidates = poster.buttons.matching(identifier: "grouped-widgets-reticle-view").allElementsBoundByIndex
                .filter { $0.frame.width > 100 && $0.frame.maxY < size.height }
            let reticle = try XCTUnwrap(candidates.max { $0.frame.midY < $1.frame.midY })
            touch(reticle.frame.midX / size.width, reticle.frame.midY / size.height, in: home).tap()
        }
        _ = try renderedText("Add Widgets", in: home)
        for _ in 0..<3 {
            touch(0.5, 0.85, in: home).press(forDuration: 0.2, thenDragTo: touch(0.5, 0.57, in: home))
        }
        let list = XCTAttachment(screenshot: home.screenshot())
        list.name = "M8 actual accessory list after native scrolling"; list.lifetime = .keepAlways; add(list)
        try tapRendered("Sulat", in: home)
        let options = XCTAttachment(screenshot: home.screenshot())
        options.name = "M8 native accessory family options"; options.lifetime = .keepAlways; add(options)
        _ = try renderedText("Sulat Capture", in: home)
    }

    func testMinimumOSHomeGalleryOffersGenericCaptureWidget() throws {
        guard #unavailable(iOS 18) else { throw XCTSkip("iOS 17 minimum-version gallery fixture") }
        let app = XCUIApplication(bundleIdentifier: "khenshi.sulat")
        app.launchArguments = ["--sulat-test-library", UUID().uuidString, "-completedOnboarding", "NO"]
        app.launch()
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // Use the live screen: hidden gallery/editor controls can remain in SpringBoard's AX tree.
        if try visibleText(["Done"], in: home) == nil {
            touch(0.5, 0.65, in: home).press(forDuration: 1.5)
        }
        _ = try renderedText("Done", in: home)
        let before = XCTAttachment(screenshot: home.screenshot())
        before.name = "M8 minimum OS Home edit state"; before.lifetime = .keepAlways; add(before)
        let addWidget = home.buttons["Add Widget"].exists ? home.buttons["Add Widget"] : home.buttons["Add"]
        XCTAssertTrue(addWidget.waitForExistence(timeout: 5))
        addWidget.tap()
        let search = home.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap(); search.typeText("Sulat")
        let sulat = home.cells["Sulat"]
        XCTAssertTrue(sulat.waitForExistence(timeout: 5)); sulat.tap()
        XCTAssertTrue(home.staticTexts["Sulat Capture"].waitForExistence(timeout: 5))
        _ = try renderedText("Write in Sulat", in: home)
        let preview = XCTAttachment(screenshot: home.screenshot())
        preview.name = "M8 minimum OS native widget gallery"; preview.lifetime = .keepAlways; add(preview)
        touch(0.75, 0.65, in: home).press(forDuration: 0.1, thenDragTo: touch(0.15, 0.65, in: home))
        // SpringBoard retains stale page indicators; require the medium-only rendered footer.
        _ = try renderedText("Open, unlock and confirm to save", in: home)
        let medium = XCTAttachment(screenshot: home.screenshot())
        medium.name = "M8 minimum OS medium widget preview"; medium.lifetime = .keepAlways; add(medium)
        home.buttons[" Add Widget"].tap()
        let finish = home.buttons["Done"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5)); finish.tap()
        let label = try renderedText("Open, unlock and confirm to save", in: home)
        let placed = XCTAttachment(screenshot: home.screenshot())
        placed.name = "M8 minimum OS installed medium widget"; placed.lifetime = .keepAlways; add(placed)
        home.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: label.midX, dy: 1 - label.midY)).tap()
        XCTAssertTrue(app.staticTexts["Welcome to Sulat"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["captureWaiting"].waitForExistence(timeout: 5))
        app.buttons["Cancel capture"].tap()
    }
}
#endif
