import XCTest

@MainActor
final class ResultFlowUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCreditsBottomSheetSubmitsAndLoadsLiveReport() throws {
        let app = XCUIApplication()
        app.launch()

        let credits = app.buttons["home.quick.credits"]
        if !credits.isHittable { app.swipeUp() }
        XCTAssertTrue(credits.waitForExistence(timeout: 5))
        credits.tap()

        let field = app.textFields["result.primaryRoll"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("18E51A0479")

        let submit = app.buttons["result.submit"]
        if submit.isHittable {
            submit.tap()
        } else {
            app.keyboards.buttons["go"].tap()
        }

        XCTAssertTrue(app.navigationBars["Student Result"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Credit progress"].waitForExistence(timeout: 45))
        XCTAssertFalse(app.tabBars.firstMatch.isHittable, "Pushed result screens must hide the persistent tab bar")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "credits-live-result"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testBrandedLoadingIndicatorPresentation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-hold-loading", "-appearance", "light"]
        app.launch()

        let credits = app.buttons["home.quick.credits"]
        if !credits.isHittable { app.swipeUp() }
        XCTAssertTrue(credits.waitForExistence(timeout: 5))
        credits.tap()

        let field = app.textFields["result.primaryRoll"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("18E51A0479")

        let submit = app.buttons["result.submit"]
        if submit.isHittable {
            submit.tap()
        } else {
            app.keyboards.buttons["go"].tap()
        }

        let loading = app.descendants(matching: .any)["app.loading"]
        XCTAssertTrue(loading.waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "branded-result-loading"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testOfflineStudentResultStopsLoadingAndOffersRetry() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-test-offline",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityExtraExtraExtraLarge"
        ]
        app.launch()

        let field = app.textFields["Hall ticket number"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("18E51A0479")
        app.buttons["View result"].tap()

        XCTAssertTrue(app.descendants(matching: .any)["app.requestError.offline"].waitForExistence(timeout: 8))
        let retry = app.buttons["Try again"]
        XCTAssertTrue(retry.exists)
        if !retry.isHittable { app.swipeUp() }
        XCTAssertTrue(retry.isHittable, "Retry must remain reachable at the largest Accessibility text size")
        XCTAssertFalse(app.descendants(matching: .any)["app.loading"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "offline-student-result"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testContrastSheetProvidesTwoRollNumberFields() throws {
        let app = XCUIApplication()
        app.launch()

        let explore = app.buttons["Explore"].firstMatch
        XCTAssertTrue(explore.waitForExistence(timeout: 5))
        explore.tap()

        let contrast = app.buttons["explore.contrast"]
        for _ in 0..<6 where !contrast.isHittable { app.swipeUp() }
        XCTAssertTrue(contrast.waitForExistence(timeout: 5))
        contrast.tap()

        XCTAssertTrue(app.textFields["result.primaryRoll"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["result.secondaryRoll"].exists)
        XCTAssertTrue(app.buttons["result.submit"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "result-contrast-sheet"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testColdLaunchNotificationOpensUpdatesAndCanReturnHome() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-notification-updates"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 8))
        let back = app.buttons["updates.back"]
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        back.tap()

        XCTAssertTrue(app.textFields["Hall ticket number"].waitForExistence(timeout: 5))
    }

    func testActiveNotificationResetsCurrentScreenAndCanReturnHome() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-notification-active"]
        app.launch()

        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()

        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 8))
        let back = app.buttons["updates.back"]
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        back.tap()

        XCTAssertTrue(app.textFields["Hall ticket number"].waitForExistence(timeout: 5))
    }

    func testColdLaunchStudentNotificationOpensResultAndCanReturnHome() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-notification-student"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Student Result"].waitForExistence(timeout: 8))
        let back = app.buttons["studentResult.back"]
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        back.tap()

        XCTAssertTrue(app.textFields["Hall ticket number"].waitForExistence(timeout: 5))
    }
}
