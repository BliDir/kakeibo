import XCTest

/// The ledger on a pay period (Payday Periods, PD-04). There is no setting screen yet (PD-05),
/// so the cycle comes from `KAKEIBO_PAYDAY`.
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

    @MainActor
    private func launch(payday: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["KAKEIBO_IN_MEMORY_STORE"] = "1"
        app.launchEnvironment["KAKEIBO_NO_REFINER"] = "1"
        app.launchEnvironment["KAKEIBO_SEED_SAMPLE"] = "1"
        app.launchEnvironment["KAKEIBO_PAYDAY"] = payday
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_JP"]
        app.launch()
        return app
    }
}
