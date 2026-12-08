import XCTest

final class OnboardingTests: XCTestCase {
    let app = XCUIApplication()

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
    private func tap(_ title: String) {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 6), title)
        button.tap()
    }

    func testNewUserAndDatedImport() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Use an iPhone simulator for the sample import.")
        #else
        continueAfterFailure = false
        app.launch()
        try XCTSkipUnless(app.buttons["Start offline"].waitForExistence(timeout: 5),
                          "Use a fresh simulator install, without an existing account.")
        capture("Welcome")
        tap("Connect LeetCode")
        XCTAssertTrue(app.textFields["Username or profile URL"].waitForExistence(timeout: 5))
        capture("LeetCode")
        tap("Cancel")
        tap("Google")
        XCTAssertTrue(app.staticTexts["Import with Google"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Open NeetCode in Safari"].exists)
        capture("Google")
        XCTAssertTrue(app.buttons["Open NeetCode in Safari"].isEnabled)
        tap("Use an existing GitHub sync only")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
        tap("Cancel")
        tap("Cancel")
        tap("GitHub")
        XCTAssertTrue(app.buttons["More options"].waitForExistence(timeout: 5))
        capture("Connect")
        tap("More options")
        tap("Manual setup")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
        capture("GitHub")
        tap("Cancel")
        tap("Start offline")
        XCTAssertTrue(app.staticTexts["Bring in past solves"].waitForExistence(timeout: 5))
        capture("History")
        tap("Import with Google")
        XCTAssertTrue(app.staticTexts["Import with Google"].waitForExistence(timeout: 5))
        tap("Cancel")
        tap("Add past solves")
        tap("Import a list")
        let text = app.textViews.firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap()
        text.typeText("binary-search,2025-12-08,Accepted\nbinary-search,2025-12-08,Accepted\nanagram-groups,2025-12-09,Wrong Answer\ntwo-integer-sum,2025-12-07,Accepted\nmissing-verdict,2025-12-06")
        if app.toolbars.buttons["Done"].exists { app.toolbars.buttons["Done"].tap() }
        if !app.buttons["Review dates"].isHittable { app.swipeUp() }
        tap("Review dates")
        XCTAssertTrue(app.buttons["Add 2 solves"].waitForExistence(timeout: 6))
        capture("Review")
        tap("Add 2 solves")
        XCTAssertTrue(app.staticTexts["Added 2 solves"].waitForExistence(timeout: 6))
        tap("Done")
        app.terminate()
        app.launch()
        tap("Add past solves")
        tap("Imported solves")
        XCTAssertTrue(app.staticTexts["binary-search"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["two-integer-sum"].exists)
        XCTAssertFalse(app.staticTexts["anagram-groups"].exists)
        capture("Imported")
        #endif
    }
}
