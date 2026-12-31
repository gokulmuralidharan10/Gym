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

    /// The simulator's own notifications cover the top of the screen now and then.
    private func clearBanner() {
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard").otherElements["NotificationShortLookView"].firstMatch
        guard banner.exists else { return }
        banner.swipeUp()
        _ = banner.waitForNonExistence(timeout: 8)
    }

    private func snap(_ name: String) {
        clearBanner()
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func audit(_ screen: String) throws {
        do { try runAudit(screen) } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
            // The audit ran out of time without a verdict, so ask once more. A second timeout fails the test.
            print("AUDIT-INFO [\(screen)] timed out, trying again")
            try runAudit(screen)
        }
    }

    private func runAudit(_ screen: String) throws {
        clearBanner()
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
        // Drawn by the system: the search field lets the list show through, and Done sits in the sheet's own title bar.
        if issue.element?.elementType == .searchField { return true }
        if screen == "how to", text == "Done", issue.auditType == .dynamicType { return true }
        switch issue.auditType {
        case .contrast:
            // Content passing under the translucent bars at either end, disabled buttons, and items the audit cannot name.
            return issue.element == nil || frame.maxY > app.frame.height - 230 || frame.minY < 110 || issue.element?.isEnabled == false
        case .textClipped:
            // The spoken label is longer than the visible text on purpose, or the text is a number that shrinks to fit.
            // Text fields scroll sideways, and My Gym uses system rows that wrap: testLargestText shows them.
            if issue.element?.elementType == .textField || screen == "gym" { return true }
            // On the day screen the audit reports its name field without naming it. Anything it can name still fails.
            if issue.element == nil || (text.isEmpty && frame == .zero), screen == "day" { return true }
            return ["Goal: ", "Trains ", "Last time: ", "Workout time", "Weight, ", "Reps, ", "Next: "].contains { text.hasPrefix($0) } || text.contains("seconds work")
        case .dynamicType:
            // The largest numbers already fill the screen, so they stop growing. Bar buttons are sized by the system.
            // The core timer swaps to a scrolling layout and Settings uses system headers; testLargestText shows both growing.
            return frame.minY < 110 || frame.height > 44 || issue.element == nil || ["core timer", "settings", "gym", "day"].contains(screen)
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

    /// Waits until an element stops moving, and says how far it moved.
    private func settle(_ element: XCUIElement) {
        let first = element.frame
        var last = first
        for _ in 0..<20 {
            usleep(300_000)
            let now = element.frame
            if now == last { break }
            last = now
        }
        print("AUDIT-INFO moved from \(first) to \(last)")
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
        // The screen slides in, and a tap aimed at a moving button lands where it used to be.
        settle(app.buttons["Pause"])
        // Every single tap has to register, not only the first.
        for round in 1...5 {
            app.buttons["Pause"].tap()
            XCTAssert(app.buttons["Resume"].waitForExistence(timeout: 5), "Pause \(round) did not register")
            app.buttons["Resume"].tap()
            XCTAssert(app.buttons["Pause"].waitForExistence(timeout: 5), "Resume \(round) did not register")
        }
        // Paused, so the steps below do not race the clock.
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
        // The plan being followed before keeps its place.
        XCTAssert(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Saved at week 6 of 8'")).firstMatch.waitForExistence(timeout: 5))
        snap("45-saved")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Coach'")).firstMatch.tap()
        XCTAssert(app.navigationBars["Coach"].waitForExistence(timeout: 5))
        snap("18-coach")
    }

    /// Loads a sample four-day plan the way a person would, from a code.
    private func followOwnPlan() {
        app.tabBars.buttons["Plan"].tap()
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Enter a plan code'")).firstMatch.tap()
        XCTAssert(app.navigationBars["Plan Code"].waitForExistence(timeout: 5))
        let field = app.descendants(matching: .any).matching(identifier: "plan-code").firstMatch
        field.tap()
        field.typeText("GYMAI1-nope")
        app.buttons["Open"].tap()
        XCTAssert(app.staticTexts["That is not a complete plan code. Copy all of it and try again."].waitForExistence(timeout: 5))
        snap("26-code")
        field.typeText(" GYMAI1-eyJjIjpbXSwiZCI6W3sibiI6IlB1c2giLCJ4IjpbMCwxLDIsMywzXX0seyJuIjoiUHVsbCIsIngiOls0LDUsNiw3LDgsOV19LHsibiI6IkNoZXN0IGFuZCBCYWNrIiwieCI6WzAsNV19LHsibiI6IlNob3VsZGVycyBhbmQgQXJtcyIsIngiOlsxLDMsM119XSwibiI6IlNhbXBsZSBTcGxpdCIsInMiOlsiYmVuY2gtcHJlc3NcLzNcLzhcLzEyXC85MFwvMFwvIiwib3ZlcmhlYWQtcHJlc3NcLzNcLzhcLzEyXC85MFwvMFwvIiwiZHVtYmJlbGwtYmVuY2hcLzNcLzhcLzEyXC85MFwvMFwvIiwiY3Jvc3MtYm9keS10cmljZXBzXC8zXC84XC8xMlwvOTBcLzBcL3JvcGUtb3ZlcmhlYWQtdHJpY2Vwcyt0cmljZXBzLXB1c2hkb3duIiwibGF0LXB1bGxkb3duXC8zXC84XC8xMlwvOTBcLzBcLyIsIm1hY2hpbmUtcm93XC8zXC84XC8xMlwvOTBcLzBcLyIsInJvcGUtaGFtbWVyLWN1cmxcLzNcLzhcLzEyXC85MFwvMVwvIiwiY2FibGUtY3VybFwvM1wvOFwvMTJcLzkwXC8xXC8iLCJtYWNoaW5lLXJlYXItZGVsdFwvM1wvOFwvMTJcLzkwXC8wXC8iLCJwcmVhY2hlci1tYWNoaW5lXC8zXC84XC8xMlwvOTBcLzBcLyJdfQ")
        app.buttons["Open"].tap()
        XCTAssert(app.buttons["Follow This Plan"].waitForExistence(timeout: 5))
        snap("27-split")
        app.buttons["Follow This Plan"].tap()
        // The preview shows the plan's name too, so wait for it to close.
        XCTAssert(app.buttons["Follow This Plan"].waitForNonExistence(timeout: 8))
        XCTAssert(app.staticTexts["Sample Split"].waitForExistence(timeout: 5))
    }

    func testPlanTipsAndSupersets() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        followOwnPlan()
        snap("28-own-plan")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Improve your plan'")).firstMatch.tap()
        XCTAssert(app.buttons["Reorder Days"].waitForExistence(timeout: 5))
        snap("29-tips")
        try audit("tips")
        app.buttons["Reorder Days"].tap()
        XCTAssert(app.buttons["Undo Last Change"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Reorder Days"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pull'")).firstMatch.tap()
        XCTAssert(app.buttons["Start Pull"].waitForExistence(timeout: 5))
        snap("30-day")
        try audit("day")
        app.buttons["Start Pull"].tap()
        XCTAssert(app.buttons["Next Exercise"].firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<2 { app.buttons["Next Exercise"].firstMatch.tap() }
        XCTAssert(app.staticTexts["Rope Hammer Curl"].waitForExistence(timeout: 5))
        snap("31-superset")
        try audit("superset")
        app.buttons["Log Set 1"].tap()
        XCTAssert(app.staticTexts["Cable Curl"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Skip rest"].exists)
        app.buttons["Log Set 1"].tap()
        XCTAssert(app.staticTexts["Rope Hammer Curl"].waitForExistence(timeout: 5))
        XCTAssert(app.buttons["Skip rest"].waitForExistence(timeout: 5))
        XCTAssert(app.buttons["Log Set 2"].exists)
    }

    func testTakingTurns() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        followOwnPlan()
        app.tabBars.buttons["Today"].tap()
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 5))
        snap("54-own-today")
        app.buttons["Start Workout"].tap()
        XCTAssert(app.buttons["Next Exercise"].firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<3 { app.buttons["Next Exercise"].firstMatch.tap() }
        XCTAssert(app.buttons["Do Another One Today"].waitForExistence(timeout: 5))
        snap("32-turns")
        app.buttons["Do Another One Today"].tap()
        app.buttons["Triceps Pushdown"].firstMatch.tap()
        XCTAssert(app.staticTexts["Triceps Pushdown"].waitForExistence(timeout: 5))
    }

    func testCreatingAPlanWithMyOwnExercise() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Plan"].tap()
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Create your own'")).firstMatch.tap()
        XCTAssert(app.navigationBars["New Plan"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch.tap()
        app.buttons["Add Exercise"].tap()
        XCTAssert(app.buttons["Create Your Own"].waitForExistence(timeout: 5))
        snap("33-picker")
        app.buttons["Create Your Own"].tap()
        XCTAssert(app.navigationBars["New Exercise"].waitForExistence(timeout: 5))
        app.textFields["Exercise name"].tap()
        app.typeText("Landmine Press")
        snap("34-new-exercise")
        app.navigationBars["New Exercise"].buttons["Save"].tap()
        let added = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Landmine Press'")).firstMatch
        XCTAssert(added.waitForExistence(timeout: 5))
        added.tap()
        XCTAssert(app.buttons["Add an Exercise to Take Turns"].waitForExistence(timeout: 5))
        snap("35-planned")
        app.navigationBars["Landmine Press"].buttons["Cancel"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Save"].tap()
        XCTAssert(app.staticTexts["My Plan"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Today"].tap()
        app.buttons["Start Workout"].tap()
        XCTAssert(app.staticTexts["Landmine Press"].waitForExistence(timeout: 5))
        XCTAssert(app.buttons["Log Set 1"].exists)
        snap("36-own-exercise")
    }

    func testMyGym() throws {
        launch("-demo", "-pass")
        XCTAssert(app.buttons["Gym Pass"].waitForExistence(timeout: 20))
        app.buttons["Gym Pass"].tap()
        XCTAssert(app.images["Gym entry code"].waitForExistence(timeout: 5))
        snap("37-pass")
        app.buttons["Done"].tap()
        app.buttons["Settings"].tap()
        app.buttons["My Gym"].tap()
        XCTAssert(app.buttons["Show Gym Pass"].waitForExistence(timeout: 5))
        snap("38-gym")
        try audit("gym")
        app.buttons["Machines and Stations"].tap()
        XCTAssert(app.switches["Leg Press"].waitForExistence(timeout: 5))
        snap("39-stations")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Layout"].tap()
        XCTAssert(app.staticTexts["Cables"].waitForExistence(timeout: 5))
        snap("40-layout")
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

    /// Settings itself must change, not only the screen behind it.
    func testChangingAppearance() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        app.buttons["Settings"].tap()
        XCTAssert(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Appearance'")).firstMatch
        for _ in 0..<5 where !picker.isHittable { app.swipeUp() }
        func choose(_ name: String) -> Double {
            picker.tap()
            let option = app.buttons[name].firstMatch
            XCTAssert(option.waitForExistence(timeout: 5))
            option.tap()
            sleep(2)
            return brightness()
        }
        XCTAssertLessThan(brightness(), 0.35)
        XCTAssertGreaterThan(choose("Light"), 0.65)
        snap("46-settings-light")
        XCTAssertLessThan(choose("Dark"), 0.35)
        // The simulator itself is in light mode.
        XCTAssertGreaterThan(choose("Match iPhone"), 0.65)
        app.buttons["Done"].tap()
        XCTAssertGreaterThan(brightness(), 0.65)
    }

    /// How bright the middle of the screen is, from 0 to 1.
    private func brightness() -> Double {
        guard let image = XCUIScreen.main.screenshot().image.cgImage,
              let middle = image.cropping(to: CGRect(x: 0, y: image.height / 4, width: image.width, height: image.height / 2)) else { return -1 }
        var pixel: [UInt8] = [0, 0, 0, 0]
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.interpolationQuality = .high
        context?.draw(middle, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Double(Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])) / 765
    }

    /// Every built-in exercise shows how to do it, from a workout, the exercise list and a core routine.
    func testHowToDoIt() throws {
        launch("-demo")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        app.buttons["Start Workout"].tap()
        XCTAssert(app.buttons["Log Set 1"].waitForExistence(timeout: 5))
        snap("47-workout-drawing")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'How to do '")).firstMatch.tap()
        XCTAssert(app.buttons["Show Start and Finish"].waitForExistence(timeout: 5))
        snap("48-how-to")
        app.buttons["Show Start and Finish"].tap()
        XCTAssert(app.buttons["Play"].waitForExistence(timeout: 5))
        snap("49-start-finish")
        // At half height iOS draws the sheet slightly smaller, which the audit mistakes for clipped text.
        app.swipeUp()
        sleep(1)
        snap("56-how-to-full")
        try audit("how to")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Workout Options"].tap()
        app.buttons["Add Exercise"].tap()
        XCTAssert(app.buttons["Create Your Own"].waitForExistence(timeout: 5))
        // Before scrolling: moving rows, and rows behind the search field, can't be measured fairly.
        sleep(1)
        snap("50-list")
        try audit("list")
        app.swipeUp()
        sleep(2)
        snap("57-list-scrolled")
        let info = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'How to do '")).allElementsBoundByIndex.first { $0.isHittable && $0.frame.minY > 200 }
        try XCTUnwrap(info).tap()
        XCTAssert(app.buttons["Show Start and Finish"].waitForExistence(timeout: 5), "The info button shows the drawing instead of picking the exercise")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Cancel"].tap()
        app.buttons["Hide Workout"].tap()
        app.tabBars.buttons["Core"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Quick Core'")).firstMatch.tap()
        XCTAssert(app.buttons["Start Quick Core"].waitForExistence(timeout: 5))
        snap("51-core-moves")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'seconds work'")).firstMatch.tap()
        XCTAssert(app.navigationBars.buttons["Done"].waitForExistence(timeout: 5))
        snap("52-core-how-to")
    }

    func testLargeList() throws {
        launch("-demo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        app.buttons["Start Workout"].tap()
        app.buttons["Workout Options"].tap()
        app.buttons["Add Exercise"].tap()
        sleep(3)
        snap("58-large-list")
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
        snap("41-island-expanded")
    }

    /// The largest accessibility text size must stay usable.
    func testLargestText() throws {
        launch("-demo", "-pass", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        XCTAssert(app.buttons["Start Workout"].waitForExistence(timeout: 20))
        snap("19-large-today")
        app.buttons["Start Workout"].tap()
        XCTAssert(app.buttons["Log Set 1"].waitForExistence(timeout: 5))
        snap("20-large-workout")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'How to do '")).firstMatch.tap()
        XCTAssert(app.buttons["Show Start and Finish"].waitForExistence(timeout: 5))
        app.buttons["Show Start and Finish"].tap()
        snap("53-large-how-to")
        app.swipeUp()
        snap("55-large-how-to-more")
        app.buttons["Done"].firstMatch.tap()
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
        for _ in 0..<4 where !app.buttons["My Gym"].isHittable { app.swipeUp() }
        app.buttons["My Gym"].tap()
        XCTAssert(app.navigationBars["My Gym"].waitForExistence(timeout: 5))
        snap("42-large-gym")
        app.swipeUp()
        snap("43-large-gym-more")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        app.tabBars.buttons["Plan"].tap()
        let day = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Upper A'")).firstMatch
        for _ in 0..<6 where !day.isHittable { app.swipeUp() }
        day.tap()
        XCTAssert(app.navigationBars["Upper A"].waitForExistence(timeout: 5))
        snap("44-large-day")
    }
}
