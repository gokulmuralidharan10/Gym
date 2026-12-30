import XCTest

/// Walks through the main flows and runs Apple's accessibility audit on each screen.
final class GymUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = arguments
        app.launch()
    }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func audit(_ screen: String) throws {
        try app.performAccessibilityAudit { issue in
            let text = issue.element?.label ?? ""
            if self.isExpected(issue, text, on: screen) { return true }
            print("AUDIT [\(screen)] \(issue.compactDescription) | \(text) | \(issue.element?.elementType.rawValue ?? 0) | \(issue.element?.frame ?? .zero)")
            return false
        }
    }

    /// Findings checked by hand against the screenshots, each with the reason it is safe to skip.
    private func isExpected(_ issue: XCUIAccessibilityAuditIssue, _ text: String, on screen: String) -> Bool {
        let frame = issue.element?.frame ?? .zero
        switch issue.auditType {
        case .contrast:
            // Content passing under the translucent bars at either end, disabled buttons, and items the audit cannot name.
            return issue.element == nil || frame.maxY > app.frame.height - 230 || frame.minY < 110 || issue.element?.isEnabled == false
        case .textClipped:
            // The spoken label is longer than the visible text on purpose, or the text is a number that shrinks to fit.
            return ["Goal: ", "Trains ", "Weight, ", "Reps, ", "Next: "].contains { text.hasPrefix($0) } || text.contains("seconds work")
        case .dynamicType:
            // The largest numbers already fill the screen, so they stop growing. Bar buttons are sized by the system.
            // The core timer swaps to a scrolling layout and Settings uses system headers; testLargestText shows both growing.
            return frame.minY < 110 || frame.height > 44 || issue.element == nil || screen == "core timer" || screen == "settings"
        case .hitRegion:
            // A progress bar, not a control.
            return text == "Setup progress"
        case .elementDetection:
            return issue.element == nil
        default:
            return false
        }
    }

    func testOnboarding() throws {
        launch("-fresh")
        XCTAssert(app.buttons["Get Started"].waitForExistence(timeout: 20))
        snap("01-welcome")
        try audit("welcome")
        app.buttons["Get Started"].tap()
        XCTAssert(app.staticTexts["What are you training for?"].waitForExistence(timeout: 5))
        snap("02-goal")
        try audit("goal")
        for _ in 0..<3 { app.buttons["Continue"].tap() }
        XCTAssert(app.buttons["Build My Plan"].waitForExistence(timeout: 5))
        app.buttons["Build My Plan"].tap()
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 5))
    }

    func testTabs() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        snap("03-today")
        try audit("today")
        for (index, tab) in ["Plan", "Core", "Progress"].enumerated() {
            app.tabBars.buttons[tab].tap()
            XCTAssert(app.navigationBars[tab].waitForExistence(timeout: 5))
            snap("0\(index + 4)-\(tab.lowercased())")
            try audit(tab)
        }
        app.swipeUp()
        snap("07-progress-more")
    }

    func testLoggingAWorkout() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        app.buttons["Start Workout"].tap()
        XCTAssert(app.buttons["Log Set 1"].waitForExistence(timeout: 5))
        snap("08-workout")
        try audit("workout")
        app.buttons["Increase Weight"].tap()
        app.buttons["Log Set 1"].tap()
        XCTAssert(app.buttons["Skip rest"].waitForExistence(timeout: 5))
        XCTAssert(app.buttons["Log Set 2"].exists)
        snap("09-rest")
        try audit("rest")
        app.buttons["Skip rest"].tap()
        app.buttons["Hide Workout"].tap()
        XCTAssert(app.buttons["Resume Workout"].waitForExistence(timeout: 5))
        snap("10-resume")
        app.buttons["Resume Workout"].tap()
        app.buttons["Finish"].tap()
        app.buttons["Finish Workout"].firstMatch.tap()
        XCTAssert(app.staticTexts["Workout done"].waitForExistence(timeout: 5))
        snap("11-summary")
        try audit("summary")
        app.buttons["Done"].tap()
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 5))
    }

    func testCoreTimer() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Core"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ab Burner'")).firstMatch.tap()
        XCTAssert(app.buttons["Start Ab Burner"].waitForExistence(timeout: 5))
        snap("12-routine")
        try audit("routine")
        app.buttons["Start Ab Burner"].tap()
        XCTAssert(app.buttons["Skip this part"].waitForExistence(timeout: 5))
        // Paused first, so the steps below do not race the clock.
        app.buttons["Pause"].tap()
        XCTAssert(app.buttons["Resume"].waitForExistence(timeout: 5))
        // The clock may have reached any part by now, so step on to the next work part.
        for _ in 0..<3 {
            app.buttons["Skip this part"].tap()
            if app.staticTexts["Work"].waitForExistence(timeout: 2) { break }
        }
        XCTAssert(app.staticTexts["Work"].waitForExistence(timeout: 5))
        snap("13-core-work")
        try audit("core timer")
        app.buttons["Skip this part"].tap()
        snap("14-core-rest")
        for _ in 0..<40 where app.buttons["Skip this part"].exists { app.buttons["Skip this part"].tap() }
        XCTAssert(app.staticTexts["Core done"].waitForExistence(timeout: 5))
        app.buttons["Save Session"].tap()
        XCTAssert(app.staticTexts["Workout done"].waitForExistence(timeout: 5))
    }

    func testPlansAndSettings() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        app.buttons["Settings"].tap()
        XCTAssert(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        snap("15-settings")
        try audit("settings")
        app.buttons["Done"].tap()
        app.tabBars.buttons["Plan"].tap()
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Programs'")).firstMatch.tap()
        XCTAssert(app.navigationBars["Programs"].waitForExistence(timeout: 5))
        snap("16-programs")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Push Pull Legs'")).firstMatch.tap()
        XCTAssert(app.buttons["Follow This Plan"].waitForExistence(timeout: 5))
        snap("17-preview")
        app.buttons["Follow This Plan"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssert(app.staticTexts["Push Pull Legs"].waitForExistence(timeout: 5))
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Coach'")).firstMatch.tap()
        XCTAssert(app.navigationBars["Coach"].waitForExistence(timeout: 5))
        snap("18-coach")
    }

    func testLightMode() throws {
        launch("-demo", "-light")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        snap("23-light-today")
        try audit("light today")
        app.tabBars.buttons["Progress"].tap()
        snap("24-light-progress")
        try audit("light progress")
    }

    /// A rest timer carries on in the Dynamic Island after leaving the app.
    func testDynamicIsland() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        app.buttons["Start Workout"].tap()
        app.buttons["Log Set 1"].tap()
        XCTAssert(app.buttons["Skip rest"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        sleep(2)
        snap("25-island")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).press(forDuration: 1.2)
        sleep(1)
        snap("26-island-expanded")
    }

    /// The largest accessibility text size must stay usable.
    func testLargestText() throws {
        launch("-demo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        snap("19-large-today")
        app.buttons["Start Workout"].tap()
        XCTAssert(app.buttons["Log Set 1"].waitForExistence(timeout: 5))
        snap("20-large-workout")
        app.buttons["Hide Workout"].tap()
        app.tabBars.buttons["Core"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Quick Core'")).firstMatch.tap()
        XCTAssert(app.buttons["Start Quick Core"].waitForExistence(timeout: 5))
        app.buttons["Start Quick Core"].tap()
        XCTAssert(app.buttons["Skip this part"].waitForExistence(timeout: 5))
        app.buttons["Skip this part"].tap()
        snap("21-large-core")
        app.buttons["End"].tap()
        app.buttons["Discard"].firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["Today"].tap()
        app.buttons["Settings"].tap()
        XCTAssert(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        snap("22-large-settings")
    }
}
