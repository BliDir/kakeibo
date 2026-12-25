import XCTest

/// The Payday Periods release script (PD-07, `docs/verification-payday.md`): a user's month on a
/// real store file, with the app closed and reopened, a payday chosen mid-month, a period start
/// crossed at Tokyo midnight, an 80% alert in the period, and the way back to calendar months.
///
/// Opt-in, on a new simulator only (it uses the app's own store, which must be empty). The app's
/// date comes from `scripts/fake-clock.c`, built as its header says:
///
///     TEST_RUNNER_KAKEIBO_CLOCK_LIB=/tmp/fake-clock.dylib xcodebuild test -scheme Kakeibo \
///       -destination 'id=<new simulator>' -only-test-configuration English \
///       -only-testing:KakeiboUITests/PaydayVerificationTests
final class PaydayVerificationTests: XCTestCase {
    private var clock: String? { ProcessInfo.processInfo.environment["KAKEIBO_CLOCK_LIB"] }

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(clock == nil, "Set TEST_RUNNER_KAKEIBO_CLOCK_LIB to run the Payday release script")
    }

    @MainActor
    func testPaydayReleaseScript() throws {
        // 1. Calendar months by default. One expense on each side of the coming period start.
        var app = try launch(at: "2026-11-24 23:00:00")
        XCTAssertTrue(app.descendants(matching: .any)["ledger.empty"].firstMatch.waitForExistence(timeout: 10),
                      "needs a new simulator: the ledger must be empty")
        expect(app, month: "November 2026", total: "0 yen")
        spend(100, in: app)
        app.terminate()
        app = try launch(at: "2026-11-25 00:05:00")
        spend(200, in: app)
        expect(app, month: "November 2026", total: "300 yen")
        app.terminate()

        // 2. A budget, then 88% of it: November's 80% alert.
        app = try launch(at: "2026-11-27 12:00:00")
        setBudget("10000", in: app)
        spend(8_500, in: app)
        dismissAlert(app, "November")
        expect(app, month: "November 2026", total: "8,800 yen")
        shot(app, "1-calendar")

        // 3. Payday 25, mid-month: the budget moves, 87% raises no alert, nothing is counted twice.
        changePayday(to: "25th", from: "1st", in: app, budget: "10,000", movesTo: "December")
        expectNoAlert(app)
        expect(app, month: "December period, 25 November to 24 December", total: "8,700 yen")
        shot(app, "2-payday-25")
        app.buttons["ledger.previous"].tap()
        expect(app, month: "November period, 1 November to 24 November", total: "100 yen")
        app.terminate()

        // 4. Relaunched just before the next payday: still the 25th. Midnight starts January.
        app = try launch(at: "2026-12-24 23:59:15")
        expect(app, month: "December period, 25 November to 24 December", total: "8,700 yen")
        expectNoAlert(app)
        let january = "January period, 25 December to 24 January"
        let moved = app.descendants(matching: .any).matching(identifier: "ledger.month")
            .matching(NSPredicate(format: "label BEGINSWITH %@", january)).firstMatch
        XCTAssertTrue(moved.waitForExistence(timeout: 90), "the open ledger moves to the new period at midnight")
        expect(app, month: january, total: "0 yen")
        shot(app, "3-after-midnight")

        // 5. An 80% alert in the new period.
        setBudget("10000", in: app)
        spend(8_000, in: app)
        XCTAssertTrue(app.buttons["budget.alert.dismiss"].waitForExistence(timeout: 5))
        shot(app, "4-alert")
        dismissAlert(app, "January")
        app.terminate()

        // 6. Relaunched the day after: 25 December to 24 January is kept, and the alert is not replayed.
        app = try launch(at: "2026-12-26 12:00:00")
        expect(app, month: january, total: "8,000 yen")
        expectNoAlert(app)
        openSettings(app)
        XCTAssertEqual(app.buttons["payCycle.day"].value as? String, "25th")
        app.tabBars.buttons.element(boundBy: 0).tap()

        // 7. Back to the 1st: calendar months again, with the budget and no alert.
        changePayday(to: "1st", from: "25th", in: app, budget: "10,000", movesTo: "December")
        expectNoAlert(app)
        expect(app, month: "December 2026", total: "8,000 yen")
        XCTAssertTrue(app.buttons["budget.edit"].exists, "December has the budget")
        shot(app, "5-calendar-again")
        app.buttons["ledger.previous"].tap()
        expect(app, month: "November 2026", total: "8,800 yen")
        app.terminate()
        app = try launch(at: "2026-12-26 12:05:00")
        expect(app, month: "December 2026", total: "8,000 yen")
    }

    // MARK: Steps

    @MainActor
    private func launch(at tokyo: String) throws -> XCUIApplication {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "Asia/Tokyo")
        format.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let date = try XCTUnwrap(format.date(from: tokyo))
        let app = XCUIApplication()
        app.launchEnvironment["DYLD_INSERT_LIBRARIES"] = clock
        app.launchEnvironment["KAKEIBO_FAKE_NOW"] = String(Int(date.timeIntervalSince1970))
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_JP"]
        app.launch()
        XCTAssertTrue(app.buttons["ledger.add"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func expect(_ app: XCUIApplication, month: String, total: String, line: UInt = #line) {
        let title = app.descendants(matching: .any)["ledger.month"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), line: line)
        XCTAssertTrue(title.label.hasPrefix(month), title.label, line: line)
        XCTAssertEqual(app.staticTexts["ledger.total"].label, total, line: line)
    }

    /// A manual entry, dated today.
    @MainActor
    private func spend(_ yen: Int, in app: XCUIApplication) {
        app.scrollToTop(app.buttons["ledger.add"]).tap()
        let amount = app.textFields["review.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText(String(yen))
        app.buttons["review.save"].tap()
        XCTAssertTrue(app.buttons["ledger.add"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func setBudget(_ yen: String, in app: XCUIApplication) {
        app.scrollUntilHittable(app.buttons["budget.cta.button"]).tap()
        let amount = app.textFields["budget.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.typeText(yen)
        app.buttons["budget.save"].tap()
        XCTAssertTrue(app.buttons["budget.edit"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func dismissAlert(_ app: XCUIApplication, _ month: String) {
        let dismiss = app.buttons["budget.alert.dismiss"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 5), "80% alert")
        let text = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '80%' AND label CONTAINS %@", month))
        XCTAssertTrue(text.firstMatch.exists, "the alert is \(month)'s 80%")
        dismiss.tap()
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func expectNoAlert(_ app: XCUIApplication, line: UInt = #line) {
        XCTAssertFalse(app.buttons["budget.alert.dismiss"].waitForExistence(timeout: 4), "no alert", line: line)
    }

    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(app.buttons["payCycle.day"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func changePayday(to day: String, from old: String, in app: XCUIApplication, budget: String, movesTo month: String) {
        openSettings(app)
        XCTAssertEqual(app.buttons["payCycle.day"].value as? String, old)
        app.choosePayday(day)
        app.scrollUntilHittable(app.buttons["payCycle.save"]).tap()
        XCTAssertTrue(app.buttons["confirm.action"].waitForExistence(timeout: 5))
        let text = app.staticTexts["payCycle.confirm.budget"].label
        XCTAssertTrue(text.contains(budget) && text.contains(month), text)
        shot(app, "confirm-\(day)")
        app.buttons["confirm.action"].tap()
        XCTAssertTrue(app.buttons["payCycle.save"].waitForNonExistence(timeout: 5))
        app.tabBars.buttons.element(boundBy: 0).tap()
    }

    @MainActor
    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension XCUIApplication {
    /// Scrolls back up until `element` can be tapped.
    @MainActor
    func scrollToTop(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<10 where !element.isHittable { swipeDown(velocity: .slow) }
        return element
    }
}
