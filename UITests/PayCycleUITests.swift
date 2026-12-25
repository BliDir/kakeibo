import XCTest

/// Pay periods: the ledger on one (PD-04, with the cycle from `KAKEIBO_PAYDAY`), and choosing the
/// payday in Settings (PD-05), and the period's name and dates on every screen (PD-06).
final class PayCycleUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        // The Japanese test plan configuration runs only the smoke test; these tests force English.
        try XCTSkipIf(ProcessInfo.processInfo.environment["KAKEIBO_SMOKE_ONLY"] == "1", "Smoke test only in this configuration")
    }

    /// Payday is today, so the current period starts today and holds only today's two sample
    /// receipts. On the 1st that is the calendar month, where all four samples are today's.
    @MainActor
    func testTheLedgerShowsThePayPeriod() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let today = calendar.component(.day, from: .now)
        let app = launch(payday: String(today))
        let total = app.staticTexts["ledger.total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertEqual(total.label, today == 1 ? "5,198 yen" : "2,388 yen")
        XCTAssertEqual(app.staticTexts["ledger.count"].label, today == 1 ? "4 receipts" : "2 receipts")
        XCTAssertFalse(app.buttons["ledger.next"].isEnabled, "no future periods")
    }

    @MainActor
    func testCalendarModeShowsTheCalendarMonth() {
        let app = launch(payday: "calendar")
        let total = app.staticTexts["ledger.total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertEqual(total.label, "5,198 yen")
    }

    // MARK: Settings (PD-05)

    /// Payday 25, confirmed, then back to the 1st. The expected month follows today's date: from
    /// the 25th on, the current period is named after the next month.
    @MainActor
    func testSwitchToPayday25AndBack() {
        let app = launch()
        let month = app.descendants(matching: .any)["ledger.month"].firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        let calendarLabel = month.label
        let calendarTotal = app.staticTexts["ledger.total"].label
        XCTAssertTrue(calendarLabel.contains(monthName(0)), calendarLabel)

        openSettings(app)
        XCTAssertEqual(dayMenu(app).value as? String, "1st", "calendar months by default")
        XCTAssertFalse(app.buttons["payCycle.save"].exists, "nothing to save yet")
        choose("25th", in: app)
        XCTAssertEqual(app.staticTexts["payCycle.preview.title"].label, "Preview, not saved yet")
        let offset = today >= 25 ? 1 : 0
        for index in 0..<3 {
            let line = app.descendants(matching: .any)["payCycle.preview.\(index)"].firstMatch
            XCTAssertTrue(line.label.contains("\(monthName(offset + index)) period, "), line.label)
            XCTAssertTrue(line.label.contains(" 25 \(monthName(offset + index - 1)) to "), line.label)
        }

        // Cancel keeps the choice and stores nothing.
        save(app)
        let period = app.descendants(matching: .any)["payCycle.confirm.period"].firstMatch
        XCTAssertTrue(period.label.hasPrefix("\(monthName(offset)) period, "), period.label)
        XCTAssertEqual(app.staticTexts["payCycle.confirm.budget"].label, "You have no budget set, so none moves.")
        app.buttons["confirm.cancel"].tap()
        XCTAssertTrue(app.buttons["confirm.action"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(dayMenu(app).value as? String, "25th")

        save(app)
        app.buttons["confirm.action"].tap()
        XCTAssertTrue(app.buttons["payCycle.save"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["payCycle.preview.title"].label, "Your periods")

        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(month.waitForExistence(timeout: 3))
        XCTAssertTrue(month.label.contains(monthName(offset)), month.label)
        if offset == 1 { XCTAssertNotEqual(month.label, calendarLabel) }
        // Before the 25th the name stays and last month's sample (the 28th) joins the period;
        // on the 25th yesterday's samples leave it. From the 26th on, all four are still in it.
        if today <= 25 { XCTAssertNotEqual(app.staticTexts["ledger.total"].label, calendarTotal) }

        openSettings(app)
        choose("1st", in: app)
        save(app)
        app.buttons["confirm.action"].tap()
        XCTAssertTrue(app.buttons["payCycle.save"].waitForNonExistence(timeout: 3))
        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(month.waitForExistence(timeout: 3))
        XCTAssertEqual(month.label, calendarLabel)
        XCTAssertEqual(app.staticTexts["ledger.total"].label, calendarTotal)
    }

    @MainActor
    func testAFailedSaveKeepsTheChoice() {
        let app = launch(extra: ["KAKEIBO_FAIL_PAY_CYCLE_SAVES": "1"])
        openSettings(app)
        choose("5th", in: app)
        save(app)
        app.buttons["confirm.action"].tap()
        XCTAssertTrue(app.buttons["failure.back"].waitForExistence(timeout: 3))
        app.buttons["failure.back"].tap()
        XCTAssertTrue(app.buttons["failure.back"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(dayMenu(app).value as? String, "5th")

        save(app)
        app.buttons["confirm.action"].tap()
        XCTAssertTrue(app.buttons["payCycle.save"].waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.buttons["failure.retry"].exists)
        XCTAssertEqual(dayMenu(app).value as? String, "5th")
    }

    // MARK: Period names and dates (PD-06)

    /// Payday 25: the switcher, budget, Summary and export show the period, never "month".
    @MainActor
    func testScreensNameThePeriodAndItsDates() {
        let app = launch(payday: "25")
        // From the 25th on, the current period ends next month.
        let end = today >= 25 ? 1 : 0
        let spoken = "\(monthName(end)) period, 25 \(monthName(end - 1)) to 24 \(monthName(end))"
        let month = app.descendants(matching: .any)["ledger.month"].firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        XCTAssertTrue(month.label.hasPrefix(spoken), month.label)
        XCTAssertEqual(app.buttons["ledger.previous"].label, "Previous period")
        assertNoMonthWording(app, "ledger, no budget")

        app.scrollUntilHittable(app.buttons["budget.cta.button"]).tap()
        let amount = app.textFields["budget.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 3))
        assertNoMonthWording(app, "budget sheet")
        amount.typeText("20000")
        app.buttons["budget.save"].tap()
        XCTAssertTrue(app.buttons["budget.edit"].waitForExistence(timeout: 5))
        let left = app.descendants(matching: .any)["budget.left"].firstMatch
        XCTAssertTrue(left.label.hasPrefix("Left this period"), left.label)
        assertNoMonthWording(app, "ledger with a budget")

        app.tabBars.buttons.element(boundBy: 1).tap()
        let summaryMonth = app.descendants(matching: .any)["summary.month"].firstMatch
        XCTAssertTrue(summaryMonth.waitForExistence(timeout: 3))
        XCTAssertTrue(summaryMonth.label.hasPrefix(spoken), summaryMonth.label)
        assertNoMonthWording(app, "summary")

        app.buttons["summary.export"].tap()
        let period = app.buttons["export.choice.month"], year = app.buttons["export.choice.year"]
        XCTAssertTrue(period.waitForExistence(timeout: 5))
        XCTAssertEqual(period.label, "This period, 25 \(monthName(end - 1)) to 24 \(monthName(end))")
        XCTAssertTrue((year.value as? String ?? "").hasPrefix("The 12 periods named in 20"), "\(year.value ?? "")")
        assertNoMonthWording(app, "export")
    }

    /// Payday on the last day: the period holds this month's expenses so far, so the made-up
    /// month is over its budget. On the last day itself a new period starts, with none of them.
    @MainActor
    func testInsightAnalysisAndReviewSayPeriod() throws {
        let days = tokyo.range(of: .day, in: .month, for: .now)!.count
        try XCTSkipIf(today == days, "a new period starts today, so there is no insight to show")
        let app = launch(payday: "last", seed: false, extra: ["KAKEIBO_SEED_INSIGHT": "over", "KAKEIBO_NOTIFICATIONS": "denied"])
        let dismiss = app.buttons["budget.alert.dismiss"]
        if dismiss.waitForExistence(timeout: 5) { dismiss.tap() }
        app.scrollUntilHittable(app.buttons["insight.see"])
        assertNoMonthWording(app, "insight card")
        app.buttons["insight.see"].tap()
        XCTAssertTrue(app.buttons["analysis.back"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["For the rest of the period"].exists)
        app.scrollUntilHittable(app.descendants(matching: .any)["analysis.method"].firstMatch).tap()
        assertNoMonthWording(app, "analysis")
        app.scrollUntilHittable(app.buttons["analysis.review"]).tap()
        XCTAssertTrue(app.buttons["budgetReview.choice.month"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["budgetReview.choice.month"].label, "This period only")
        assertNoMonthWording(app, "budget review")
    }

    /// Nothing in the accessibility tree says "month", on or below the visible part of the screen.
    @MainActor
    private func assertNoMonthWording(_ app: XCUIApplication, _ screen: String) {
        let saysMonth = NSPredicate(format: "label CONTAINS[c] 'month' OR value CONTAINS[c] 'month'")
        for type in [XCUIElement.ElementType.staticText, .button, .switch, .textField, .other] {
            let found = app.descendants(matching: type).matching(saysMonth).firstMatch
            if found.exists { XCTFail("\(screen): \(found.label) \(found.value ?? "")") }
        }
    }

    // MARK: Helpers

    private var tokyo: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    private var today: Int { tokyo.component(.day, from: .now) }

    /// The English name of the month `offset` months from now.
    private func monthName(_ offset: Int) -> String {
        let index = tokyo.component(.month, from: .now) - 1 + offset
        return ["January", "February", "March", "April", "May", "June", "July", "August", "September",
                "October", "November", "December"][(index + 12) % 12]
    }

    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(dayMenu(app).waitForExistence(timeout: 5))
    }

    @MainActor
    private func dayMenu(_ app: XCUIApplication) -> XCUIElement { app.buttons["payCycle.day"] }

    @MainActor
    private func choose(_ day: String, in app: XCUIApplication) {
        app.choosePayday(day)
        XCTAssertEqual(dayMenu(app).value as? String, day)
    }

    /// Opens the confirmation.
    @MainActor
    private func save(_ app: XCUIApplication) {
        app.scrollUntilHittable(app.buttons["payCycle.save"]).tap()
        XCTAssertTrue(app.buttons["confirm.action"].waitForExistence(timeout: 3))
    }

    @MainActor
    private func launch(payday: String? = nil, seed: Bool = true, extra: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["KAKEIBO_IN_MEMORY_STORE"] = "1"
        app.launchEnvironment["KAKEIBO_NO_REFINER"] = "1"
        if seed { app.launchEnvironment["KAKEIBO_SEED_SAMPLE"] = "1" }
        if let payday { app.launchEnvironment["KAKEIBO_PAYDAY"] = payday }
        for (key, value) in extra { app.launchEnvironment[key] = value }
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_JP"]
        app.launch()
        return app
    }
}

extension XCUIApplication {
    /// Export is on the Summary tab (Quiet Paper, issue 114).
    @MainActor
    func openExport() {
        tabBars.buttons.element(boundBy: 1).tap()
        let export = buttons["summary.export"]
        _ = export.waitForExistence(timeout: 5)
        export.tap()
    }

    /// The budget alert banner covers a screen's Back button until it is closed (or 10 s pass).
    @MainActor
    func closeAlertBanner() {
        let close = buttons["budget.alert.dismiss"]
        guard close.exists else { return }
        close.tap()
        _ = close.waitForNonExistence(timeout: 3)
    }

    /// Picks a day in Settings' "Month starts on" menu, which is longer than the screen.
    @MainActor
    func choosePayday(_ day: String) {
        scrollUntilHittable(buttons["payCycle.day"]).tap()
        let option = buttons.matching(NSPredicate(format: "label == %@ AND identifier != 'payCycle.day'", day)).firstMatch
        _ = option.waitForExistence(timeout: 2)
        let list = collectionViews.firstMatch
        for swipe in 0..<12 where !(option.exists && option.isHittable) {
            // Down the list first, then back up.
            if swipe < 6 { list.swipeUp(velocity: .slow) } else { list.swipeDown(velocity: .slow) }
        }
        option.tap()
    }

    /// Scrolls up in small steps until `element` can be tapped.
    @MainActor
    @discardableResult
    func scrollUntilHittable(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<10 where !element.isHittable { swipeUp(velocity: .slow) }
        return element
    }
}
