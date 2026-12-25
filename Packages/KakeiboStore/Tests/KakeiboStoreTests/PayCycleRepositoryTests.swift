import Foundation
import KakeiboCore
import SwiftData
import Testing
@testable import KakeiboStore

private struct SaveFailed: Error {}

/// Payday Periods PD-04: saving the pay cycle, and the ledger, budgets, alerts and export on it.
@MainActor
@Suite struct PayCycleRepositoryTests {
    final class Clock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    /// Noon in Tokyo unless `hour` is given.
    static func tokyo(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        Calendar.kakeibo.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    static let oct = LedgerMonth(year: 2026, month: 10)
    static let nov = LedgerMonth(year: 2026, month: 11)
    static let dec = LedgerMonth(year: 2026, month: 12)
    static let jan = LedgerMonth(year: 2027, month: 1)
    static let payday25 = PayCycle.payday(.day(25))

    let container: ModelContainer
    let expenses: ExpenseRepository
    let budgets: BudgetRepository
    let payCycles: PayCycleRepository
    let center = InMemoryNotificationCenter(status: .allowed)
    /// 26 November 2026: the November calendar month, or the December period with payday 25.
    let clock = Clock(Self.tokyo(2026, 11, 26))
    var now: Date { clock.now }

    init() throws {
        container = try KakeiboStore.makeContainer(inMemory: true)
        expenses = ExpenseRepository(container: container)
        budgets = BudgetRepository(container: container)
        payCycles = PayCycleRepository(container: container)
    }

    // MARK: Helpers

    @discardableResult
    private func add(_ day: String, _ yen: Int) throws -> Expense {
        try expenses.create(from: ReceiptDraft(storeName: "店", dayKey: day, totalYen: yen), source: .manual, now: now)
    }

    private func ledger() -> LedgerModel {
        LedgerModel(repository: expenses, budgets: budgets, today: { [clock] in clock.now })
    }

    private func coordinator() -> BudgetAlertCoordinator {
        let settings = AppSettings(defaults: UserDefaults(suiteName: "PayCycleTests-\(UUID().uuidString)")!)
        settings.budgetAlertsEnabled = true
        let notifier = BudgetNotifier(center: center, settings: settings) { _ in BudgetNotificationCopy(title: "t", body: "b") }
        return BudgetAlertCoordinator(expenses: expenses, budgets: budgets, notifier: notifier, now: { [clock] in clock.now })
    }

    /// Lets the save notification arrive, then waits for every run to finish.
    private func settle(_ coordinator: BudgetAlertCoordinator) async {
        for _ in 0..<2 {
            for _ in 0..<5 { await Task.yield() }
            await coordinator.waitUntilIdle()
        }
    }

    private func changes() throws -> [PayCycleChange] {
        try container.mainContext.fetch(FetchDescriptor<PayCycleChange>(sortBy: [SortDescriptor(\.firstPeriodKey)]))
    }

    /// Everything a pay cycle save can touch, for "nothing changed" checks.
    private func snapshot() throws -> [String] {
        let context = container.mainContext
        let cycles = try changes().map { "cycle \($0.firstPeriodKey) \($0.modeRaw) \($0.payday ?? 0)" }
        let rows = try context.fetch(FetchDescriptor<BudgetMonth>()).map {
            "budget \($0.monthKey) \($0.budgetYen ?? -1) \($0.appliedFromTemplate) \($0.handledEighty) \($0.handledHundred)"
        }
        let intents = try context.fetch(FetchDescriptor<BudgetAlertIntent>()).map { "\($0.requestID) \($0.stateRaw)" }
        let template = try budgets.template().map { ["template \($0.amountYen) \($0.startMonthKey)"] } ?? []
        return (cycles + rows + intents + template).sorted()
    }

    // MARK: The change list

    @Test func startsWithCalendarMonths() throws {
        #expect(try payCycles.periods() == .calendarMonths)
        #expect(try expenses.periods() == .calendarMonths)
    }

    @Test func storesEachModeAndReadsItBack() throws {
        try payCycles.save(Self.payday25, now: now)
        #expect(try changes().map(\.modeRaw) == ["payday"])
        #expect(try changes().map(\.payday) == [25])
        #expect(try payCycles.periods().changes == [CycleChange(firstPeriod: Self.dec, cycle: Self.payday25)])

        // Last day, on the same day: today (26 Nov) is before 30 Nov, so November again.
        try payCycles.save(.payday(.lastDay), now: now)
        #expect(try payCycles.periods().changes == [CycleChange(firstPeriod: Self.nov, cycle: .payday(.lastDay))])
        #expect(try changes().map(\.payday) == [nil])
    }

    @Test func aLaterChangeKeepsEarlierPeriods() throws {
        try payCycles.save(Self.payday25, now: now)
        clock.now = Self.tokyo(2027, 1, 20)   // the January period, 25 Dec – 24 Jan
        try payCycles.save(.payday(.day(15)), now: now)
        let periods = try payCycles.periods()
        #expect(periods.changes.count == 2)
        #expect(periods.range(for: Self.dec).startDayKey == "2026-11-25", "history keeps its dates")
        #expect(periods.period(containing: now) == Self.jan.next)
        #expect(periods.range(for: Self.jan).endDayKey == "2027-01-14", "transition period")
    }

    @Test func theCycleInForceAndDayOneStoreNothing() throws {
        var saves = 0
        payCycles.beforeSave = { saves += 1 }
        try payCycles.save(.calendarMonth, now: now)
        try payCycles.save(.payday(.day(1)), now: now)
        #expect(saves == 0)
        try payCycles.save(Self.payday25, now: now)
        try payCycles.save(Self.payday25, now: now)
        #expect(saves == 1)
    }

    // MARK: The budget move

    @Test func switchingToPayday25MovesTheBudgetToDecember() throws {
        try budgets.setBudget(180_000, for: Self.nov, now: now)
        try payCycles.save(Self.payday25, now: now)
        #expect(try budgets.budget(for: Self.dec, now: now) == .yen(180_000))
        #expect(try budgets.budget(for: Self.nov, now: now) == .unset)

        // Only the current period can be edited now.
        #expect(throws: BudgetRepository.Error.readOnlyMonth("2026-11")) {
            try budgets.setBudget(1, for: Self.nov, now: now)
        }
        try budgets.setBudget(170_000, for: Self.dec, now: now)
        #expect(try budgets.budget(for: Self.dec, now: now) == .yen(170_000))
    }

    @Test func aChangeWithinTheSamePeriodKeepsTheBudgetWhereItIs() throws {
        try budgets.setBudget(180_000, for: Self.nov, now: now)
        try payCycles.save(Self.payday25, now: now)
        try payCycles.save(.payday(.day(20)), now: now)   // still the December period
        #expect(try budgets.budget(for: Self.dec, now: now) == .yen(180_000))
    }

    @Test func switchingBackRestoresCalendarMonthsExactly() throws {
        try budgets.saveBudget(180_000, for: Self.nov, useForFutureMonths: true, now: now)
        try add("2026-11-03", 170_000)   // 94%
        try budgets.markHandled([.eighty], for: Self.nov, now: now)
        let before = try snapshot()

        try payCycles.save(Self.payday25, now: now)
        try payCycles.save(.calendarMonth, now: now)
        #expect(try snapshot() == before)
        #expect(try payCycles.periods() == .calendarMonths)

        // December gets the template when it starts, as in v1.2.
        #expect(try budgets.budget(for: Self.dec, now: Self.tokyo(2026, 12, 1)) == .yen(180_000))
    }

    @Test func aTemplateSetInTheLaterPeriodStillStartsAfterTheCurrentOne() throws {
        try payCycles.save(Self.payday25, now: now)
        try budgets.saveBudget(150_000, for: Self.dec, useForFutureMonths: true, now: now)
        #expect(try budgets.template()?.startMonthKey == "2027-01")
        try payCycles.save(.calendarMonth, now: now)   // November again
        #expect(try budgets.budget(for: Self.nov, now: now) == .yen(150_000))
        #expect(try budgets.budget(for: Self.dec, now: Self.tokyo(2026, 12, 1)) == .yen(150_000))
    }

    @Test func aRemovedBudgetStaysRemoved() throws {
        try budgets.saveBudget(180_000, for: Self.nov, useForFutureMonths: true, now: now)
        try budgets.removeBudget(for: Self.nov, now: now)
        try payCycles.save(Self.payday25, now: now)
        #expect(try budgets.budget(for: Self.dec, now: now) == .unset, "the template does not bring it back")
        #expect(try budgets.budget(for: Self.jan, now: Self.tokyo(2026, 12, 25)) == .yen(180_000))
    }

    @Test func theTemplateAppliesFromTheNextPeriod() throws {
        try payCycles.save(Self.payday25, now: now)
        try budgets.saveBudget(180_000, for: Self.dec, useForFutureMonths: true, now: now)
        #expect(try budgets.budget(for: Self.jan, now: Self.tokyo(2026, 12, 24)) == .unset)
        #expect(try budgets.budget(for: Self.jan, now: Self.tokyo(2026, 12, 25, hour: 0)) == .yen(180_000))
    }

    // MARK: Handled thresholds and alerts

    @Test func reachedThresholdsAreHandledAndLaterOnesCleared() throws {
        try budgets.setBudget(10_000, for: Self.nov, now: now)
        try add("2026-11-10", 9_000)    // November: 90% with the next line
        try add("2026-11-25", 500)
        try payCycles.save(Self.payday25, now: now)
        #expect(try budgets.handledThresholds(for: Self.dec).isEmpty, "¥500 of ¥10,000 in the new period")

        // As if an 80% alert had been decided for December.
        try budgets.storeAlertDecision(markHandled: [.eighty], for: Self.dec,
                                       intents: [.init(Self.dec, .eighty, .pending)], now: now)
        try payCycles.save(.calendarMonth, now: now)
        #expect(try budgets.handledThresholds(for: Self.nov) == [.eighty], "November is at 95%")
        #expect(try budgets.handledThresholds(for: Self.dec).isEmpty)
        #expect(try budgets.intent(for: Self.dec, threshold: .eighty)?.state == .cancelled)
    }

    @Test func aPayCycleChangeNeverRaisesAnAlert() async throws {
        // ¥9,500 on 28 October: outside November until a payday of 27 pulls it in.
        try budgets.setBudget(10_000, for: Self.nov, now: now)
        try add("2026-10-28", 9_500)
        let alerts = coordinator()
        alerts.reconcile()
        await settle(alerts)
        #expect(alerts.banner == nil)

        // Last day (31 October): the November period starts later, nothing reached.
        try payCycles.save(.payday(.lastDay), now: now)
        await settle(alerts)
        // Payday 27: the November period is 27 October – 26 November and holds the ¥9,500.
        try payCycles.save(.payday(.day(27)), now: now)
        await settle(alerts)
        #expect(try payCycles.periods().period(containing: now) == Self.nov)
        #expect(try budgets.handledThresholds(for: Self.nov) == [.eighty])
        #expect(alerts.banner == nil)
        #expect(await center.added.isEmpty)

        // The next real crossing still alerts.
        try add("2026-11-26", 600)
        await settle(alerts)
        #expect(alerts.banner?.threshold == .hundred)
        #expect(await center.added == ["budget-2026-11-100"])
    }

    @Test func aTemplateDueInTheNewPeriodRaisesNothingEither() async throws {
        // No November budget, and a template from December that the new period already exceeds.
        try budgets.setTemplate(amountYen: 10_000, now: now)
        try add("2026-11-25", 12_000)
        let alerts = coordinator()
        try payCycles.save(Self.payday25, now: now)
        await settle(alerts)
        #expect(try budgets.budget(for: Self.dec, now: now) == .yen(10_000))
        #expect(try budgets.row(for: Self.dec)?.appliedFromTemplate == true)
        #expect(alerts.banner == nil)
        #expect(await center.added.isEmpty)
    }

    @Test func alertsFollowThePeriodAroundItsStart() async throws {
        try payCycles.save(Self.payday25, now: now)
        try budgets.saveBudget(10_000, for: Self.dec, useForFutureMonths: true, now: now)
        let alerts = coordinator()

        // 24 December is the December period's last day.
        clock.now = Self.tokyo(2026, 12, 24, hour: 23)
        try add("2026-12-24", 8_000)
        await settle(alerts)
        #expect(alerts.banner?.month == Self.dec)
        #expect(await center.added == ["budget-2026-12-80"])
        alerts.dismissBanner()
        try budgets.storeAlertDecision(markHandled: [.hundred], for: Self.dec,
                                       intents: [.init(Self.dec, .hundred, .pending)], now: now)

        // Midnight: January starts from zero with the template, and December's alert is dropped.
        clock.now = Self.tokyo(2026, 12, 25, hour: 0)
        alerts.reconcile()
        await settle(alerts)
        #expect(try budgets.intent(for: Self.dec, threshold: .hundred)?.state == .cancelled)
        #expect(try budgets.row(for: Self.jan)?.budgetYen == 10_000)
        #expect(alerts.banner == nil)

        try add("2026-12-25", 8_000)
        await settle(alerts)
        #expect(alerts.banner?.month == Self.jan)
        #expect(await center.added == ["budget-2026-12-80", "budget-2027-01-80"])
    }

    // MARK: Failed save

    @Test func aFailedSaveChangesNothing() throws {
        try budgets.saveBudget(10_000, for: Self.nov, useForFutureMonths: true, now: now)
        try add("2026-11-25", 9_000)
        try budgets.storeAlertDecision(markHandled: [.eighty], for: Self.nov,
                                       intents: [.init(Self.nov, .eighty, .pending)], now: now)
        let model = ledger()
        let before = try snapshot()
        payCycles.beforeSave = { throw SaveFailed() }
        #expect(throws: SaveFailed.self) { try payCycles.save(Self.payday25, now: now) }
        #expect(try snapshot() == before)
        #expect(model.month == Self.nov)

        // Switching back deletes rows; that rolls back too.
        payCycles.beforeSave = nil
        try payCycles.save(Self.payday25, now: now)
        let switched = try snapshot()
        payCycles.beforeSave = { throw SaveFailed() }
        #expect(throws: SaveFailed.self) { try payCycles.save(.calendarMonth, now: now) }
        #expect(try snapshot() == switched)

        // Trying again works.
        payCycles.beforeSave = nil
        try payCycles.save(.calendarMonth, now: now)
        #expect(try payCycles.periods() == .calendarMonths)
    }

    // MARK: Ledger

    @Test func theLedgerReloadsOnAPayCycleSave() throws {
        try budgets.setBudget(100_000, for: Self.nov, now: now)
        for (day, yen) in [("2026-10-24", 1), ("2026-10-25", 20), ("2026-11-24", 300), ("2026-11-25", 4_000), ("2026-11-26", 50_000)] {
            try add(day, yen)
        }
        let model = ledger()
        #expect(model.month == Self.nov)
        #expect(model.summary.totalYen == 54_300)

        try payCycles.save(Self.payday25, now: now)
        #expect(model.month == Self.dec, "stays on the current period")
        #expect(!model.canShowNext)
        #expect(model.summary.totalYen == 54_000)
        #expect(model.previousSummary.totalYen == 300, "1 – 24 November")
        #expect(model.budgetSummary?.remainingYen == 46_000)
        #expect(model.canEditBudget)

        // A past period stays when browsed; back in calendar mode "December" would be the future.
        model.showPrevious()
        #expect(model.month == Self.nov)
        try payCycles.save(.payday(.day(26)), now: now)
        #expect(model.month == Self.nov)
        #expect(model.summary.totalYen == 4_300)
        try payCycles.save(.calendarMonth, now: now)
        #expect(model.month == Self.nov)
        #expect(!model.canShowNext)
        #expect(model.summary.totalYen == 54_300)
        #expect(model.budgetSummary?.remainingYen == 45_700)
    }

    @Test func midnightMovesTheLedgerToTheNewPeriod() throws {
        try payCycles.save(Self.payday25, now: now)
        clock.now = Self.tokyo(2026, 12, 24, hour: 23)
        let model = ledger()
        #expect(model.month == Self.dec)
        clock.now = Self.tokyo(2026, 12, 25, hour: 0)
        model.refreshForCurrentDate()
        #expect(model.month == Self.jan)
    }

    @Test func insightsAndTheReviewUseTheTwelvePeriodsBefore() throws {
        clock.now = Self.tokyo(2026, 1, 1)
        try payCycles.save(Self.payday25, now: now)
        clock.now = Self.tokyo(2026, 12, 20)
        for month in 9...11 { try add("2026-\(month < 10 ? "0" : "")\(month)-24", 30_000) }   // Sept, Oct, Nov periods
        try add("2026-11-25", 60_000)   // December
        try budgets.setBudget(40_000, for: Self.dec, now: now)
        let model = ledger()
        #expect(model.overspend?.insight.state == .overBudget)
        #expect(model.overspend?.insight.comparison?.baseline.months == [Self.nov, Self.oct, Self.oct.previous])
        let review = try #require(model.makeBudgetReview())
        #expect(!review.isReadOnly)
        #expect(review.review.suggested == .yen(30_000))
    }

    // MARK: Range reads and export

    @Test func readsByPeriodRange() throws {
        clock.now = Self.tokyo(2026, 1, 1)
        try payCycles.save(Self.payday25, now: now)
        for (day, yen) in [("2025-12-24", 1), ("2025-12-25", 2), ("2026-10-24", 3), ("2026-10-25", 4),
                           ("2026-11-24", 5), ("2026-11-25", 6), ("2026-12-24", 7), ("2026-12-25", 8)] {
            try add(day, yen)
        }
        let periods = try expenses.periods()
        #expect(try expenses.expenses(in: Self.dec, periods: periods).map(\.totalYen) == [7, 6])
        #expect(try expenses.expenses(inPeriods: 1, before: Self.dec, periods: periods).map(\.totalYen) == [5, 4])
        #expect(try expenses.expenses(inPeriods: 2, before: Self.dec, periods: periods).map(\.totalYen) == [5, 4, 3])
        #expect(try expenses.expenses(inYear: 2026, periods: periods).map(\.totalYen) == [7, 6, 5, 4, 3, 2])
    }

    @Test func exportsCountThePeriodAndTheYearsTwelvePeriods() throws {
        clock.now = Self.tokyo(2026, 1, 1)
        try payCycles.save(Self.payday25, now: now)
        for (day, yen) in [("2025-12-24", 1), ("2025-12-25", 10), ("2026-11-24", 100), ("2026-11-25", 1_000),
                           ("2026-12-24", 10_000), ("2026-12-25", 100_000)] {
            try add(day, yen)
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PayCycleExport-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let export = ExpenseExport(repository: expenses, directory: folder)

        let period = try export.prepare(period: Self.dec)
        #expect(period.url.lastPathComponent == "kakeibo-2026-12.csv")
        #expect(period.count == 2)
        #expect(period.totalYen == 11_000)
        let year = try export.prepare(year: 2026)
        #expect(year.url.lastPathComponent == "kakeibo-2026.csv")
        #expect(year.count == 4)
        #expect(year.totalYen == 11_110)

        try payCycles.save(.calendarMonth, now: Self.tokyo(2026, 1, 1))
        #expect(try export.prepare(period: Self.dec).totalYen == 110_000)
        #expect(try export.prepare(year: 2026).count == 4)
    }
}
