import XCTest

/// Takes the App Store screenshots. Run on an iPhone Pro Max, which gives the 6.9 inch size Apple asks for.
final class StoreScreenshots: XCTestCase {
    func testScreenshots() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        func snap(_ name: String) {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 30))
        snap("01-today")
        app.tabBars.buttons["Plan"].tap()
        XCTAssert(app.navigationBars["Plan"].waitForExistence(timeout: 10))
        snap("04-plan")
        app.tabBars.buttons["Progress"].tap()
        XCTAssert(app.navigationBars["Progress"].waitForExistence(timeout: 10))
        snap("05-progress")
        app.tabBars.buttons["Today"].tap()
        app.buttons["Start Workout"].tap()
        XCTAssert(app.buttons["Log Set 1"].waitForExistence(timeout: 10))
        app.buttons["Log Set 1"].tap()
        XCTAssert(app.buttons["Skip rest"].waitForExistence(timeout: 10))
        snap("02-log")
        app.buttons["Skip rest"].tap()
        app.buttons["Finish"].tap()
        app.buttons["Finish Workout"].firstMatch.tap()
        // Wait for the summary to finish sliding up, or the tap misses.
        XCTAssert(app.staticTexts["Workout done"].waitForExistence(timeout: 10))
        sleep(2)
        app.buttons["Done"].tap()
        XCTAssert(app.buttons["Done"].waitForNonExistence(timeout: 10))
        sleep(1)
        app.tabBars.buttons["Core"].tap()
        XCTAssert(app.navigationBars["Core"].waitForExistence(timeout: 10))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ab Burner'")).firstMatch.tap()
        app.buttons["Start Ab Burner"].tap()
        XCTAssert(app.buttons["Skip this part"].waitForExistence(timeout: 10))
        for _ in 0..<4 {
            app.buttons["Skip this part"].tap()
            if app.staticTexts["Work"].waitForExistence(timeout: 2) { break }
        }
        sleep(5)
        snap("03-core")
    }
}
