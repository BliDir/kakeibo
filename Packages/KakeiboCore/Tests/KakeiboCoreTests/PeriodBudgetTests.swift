import Foundation
import Testing
@testable import KakeiboCore

// Budget, alert and insight math on pay periods (PD-03). Calendar mode is covered by the
// existing budget tests, which pass no `PeriodCalendar`.

private struct Item: InsightItem {
    var dayKey: String
    var totalYen: Int
    var category: ExpenseCategory = .groceries
    var storeName: String = "西友"
    var tax10Yen: Int? = nil
    var tax8Yen: Int? = nil
}

private func tokyo(_ dayKey: String, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    let p = dayKey.split(separator: "-").map { Int($0)! }
    return Calendar.kakeibo.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: hour, minute: minute))!
}

private func month(_ key: String) -> LedgerMonth { LedgerMonth(dayKey: key + "-01")! }

private func items(_ day: String, _ count: Int, of yen: Int, _ category: ExpenseCategory = .groceries,
                   store: String = "西友") -> [Item] {
    Array(repeating: Item(dayKey: day, totalYen: yen, category: category, storeName: store), count: count)
}

/// Payday 25 since January 2026: December is 25 Nov – 24 Dec.
private let payday25 = PeriodCalendar(changes: [CycleChange(firstPeriod: month("2026-01"), cycle: .payday(.day(25)))])
private let december = month("2026-12")

/// Payday 25, then 27 from December: November is a 33-day period, 25 Oct – 26 Nov.
private let longNovember = payday25.applying(.payday(.day(27)), on: tokyo("2026-11-27")).calendar

// MARK: - Weekly amount

@Suite struct PeriodWeeklyAllowanceTests {
    private func allowance(_ period: LedgerMonth, _ remaining: Int, _ now: String,
                           _ periods: PeriodCalendar = payday25) -> WeeklyAllowance? {
        WeeklyAllowance(month: period, remainingYen: remaining, now: tokyo(now), periods: periods)
    }

    /// Tuesday 22 December: the period ends on Thursday 24, before Sunday.
    @Test func clippedToThePeriodsEnd() throws {
        let w = try #require(allowance(december, 9_000, "2026-12-22"))
        #expect(w.daysLeftInMonth == 3)
        #expect(w.daysLeftInWeek == 3)
        #expect(w.throughDayKey == "2026-12-24")
        #expect(w.yen == 9_000)
        // Last day.
        let last = try #require(allowance(december, 9_000, "2026-12-24"))
        #expect(last.daysLeftInMonth == 1)
        #expect(last.fromDayKey == last.throughDayKey)
    }

    /// Monday 30 November: the week runs into December inside one period.
    @Test func weekCrossesAMonthsEnd() throws {
        let w = try #require(allowance(december, 25_000, "2026-11-30"))
        #expect(w.daysLeftInMonth == 25)
        #expect(w.daysLeftInWeek == 7)
        #expect(w.fromDayKey == "2026-11-30")
        #expect(w.throughDayKey == "2026-12-06")
        #expect(w.yen == 7_000)
    }

    @Test func onlyForTheCurrentPeriod() throws {
        #expect(allowance(december, 9_000, "2026-12-25") == nil)
        #expect(allowance(december, 9_000, "2026-11-24") == nil)
        // The new period starts on Friday 25 December and ends on 24 January.
        let january = try #require(allowance(month("2027-01"), 31_000, "2026-12-25"))
        #expect(january.daysLeftInMonth == 31)
        #expect(january.throughDayKey == "2026-12-27")
        #expect(january.yen == 3_000)
    }

    @Test func summaryUsesThePeriod() {
        let summary = BudgetSummary(month: december, budget: .yen(100_000), spentYen: 75_000,
                                    now: tokyo("2026-11-30"), periods: payday25)
        #expect(summary.weeklyAllowance?.yen == 7_000)
        let closed = BudgetSummary(month: month("2026-11"), budget: .yen(100_000), spentYen: 75_000,
                                   now: tokyo("2026-11-30"), periods: payday25)
        #expect(closed.remainingYen == 25_000)
        #expect(closed.weeklyAllowance == nil)
    }
}

// MARK: - Pace and projection

@Suite struct PeriodPaceTests {
    @Test func thirtyThreeDayPeriod() throws {
        let november = month("2026-11")
        #expect(longNovember.numberOfDays(in: november) == 33)
        let now = tokyo("2026-11-10") // day 17, a Tuesday
        #expect(MonthPace(month: november, now: now, periods: longNovember) == MonthPace(elapsedDays: 17, daysInMonth: 33))
        #expect(MonthProjection.projectedYen(month: november, spentYen: 17_000, now: now, periods: longNovember) == 33_000)

        // 17 days left, today included.
        let analysis = OverspendAnalysis(month: november, budget: .yen(204_000), items: items("2026-10-25", 17, of: 10_000),
                                         history: [Item](), now: now, periods: longNovember)
        #expect(analysis.insight.state == .onPaceToOverspend)
        #expect(analysis.insight.projectedYen == 330_000)
        #expect(analysis.dailyAmountYen == 2_000)
        #expect(analysis.weeklyAmountYen == 12_000) // Tuesday to Sunday: 6 of 17 days
    }

    @Test func twentyEightDayPeriod() {
        let march = month("2027-03") // 25 Feb – 24 Mar
        #expect(payday25.numberOfDays(in: march) == 28)
        // 1 March is the period's 5th day.
        let now = tokyo("2027-03-01")
        #expect(MonthPace(month: march, now: now, periods: payday25) == MonthPace(elapsedDays: 5, daysInMonth: 28))
        #expect(MonthProjection.projectedYen(month: march, spentYen: 10_000, now: now, periods: payday25) == 56_000)
        #expect(MonthPace(month: march, now: tokyo("2027-03-25"), periods: payday25)?.isFullMonth == true)
        #expect(MonthPace(month: march, now: tokyo("2027-02-24"), periods: payday25) == nil, "a future period")
    }

    @Test func projectionStartsOnThePeriodsFifthDay() {
        func projected(_ day: String) -> Int? {
            MonthProjection.projectedYen(month: december, spentYen: 5_000, now: tokyo(day), periods: payday25)
        }
        #expect(projected("2026-11-28") == nil)
        #expect(projected("2026-11-29") == 30_000)
        #expect(projected("2026-12-24") == 5_000)
        #expect(projected("2026-12-25") == nil)
    }
}

// MARK: - Alerts

@Suite struct PeriodAlertTests {
    private func evaluate(_ period: LedgerMonth, _ now: Date) -> BudgetAlertPolicy.Decision {
        BudgetAlertPolicy.evaluate(.init(month: period, budget: .yen(100_000), spentYen: 85_000, handled: [],
                                         notificationsAllowed: true, now: now, periods: payday25))
    }

    /// The period changes at Tokyo midnight on the 25th, not on the 1st.
    @Test func onlyTheCurrentPeriodRaises() {
        let november = month("2026-11")
        let lastMinute = tokyo("2026-11-24", 23, 59), firstMinute = tokyo("2026-11-25", 0, 0)
        #expect(evaluate(november, lastMinute).event?.threshold == .eighty)
        #expect(evaluate(december, lastMinute).event == nil)
        #expect(evaluate(november, firstMinute).event == nil)
        #expect(evaluate(november, firstMinute).reached == [.eighty], "still shown for the closed period")
        #expect(evaluate(december, firstMinute).event?.threshold == .eighty)
        // 1 December changes nothing.
        #expect(evaluate(december, tokyo("2026-12-01")).event?.threshold == .eighty)
    }

    @Test func staleIntentsFollowThePeriod() {
        func stale(_ key: String, _ now: Date) -> Bool {
            BudgetAlertPolicy.isStale(intentMonthKey: key, now: now, periods: payday25)
        }
        #expect(!stale("2026-11", tokyo("2026-11-24", 23, 59)))
        #expect(stale("2026-11", tokyo("2026-11-25", 0, 0)))
        #expect(!stale("2026-12", tokyo("2026-11-25", 0, 0)))
    }
}

// MARK: - Baselines

@Suite struct PeriodBaselineTests {
    /// Calendar months, then `payday` from December: November is cut short.
    private func switching(to payday: Int) -> PeriodCalendar {
        PeriodCalendar.calendarMonths.applying(.payday(.day(payday)), on: tokyo("2026-11-28")).calendar
    }

    private let history = ["2026-11-10", "2026-10-28", "2026-09-28", "2026-08-28", "2026-07-28"]
        .map { Item(dayKey: $0, totalYen: 1_000) }

    @Test func expensesAreGroupedByPeriod() throws {
        // Two expenses in one calendar month, in two periods.
        let split = [Item(dayKey: "2026-10-24", totalYen: 1_000), Item(dayKey: "2026-10-25", totalYen: 2_000)]
        let baseline = try #require(SpendingBaseline(before: december, history: split, periods: payday25))
        #expect(baseline.months == [month("2026-11"), month("2026-10")])
        // 25 November is in the analysed period, so not in its baseline.
        let current = try #require(SpendingBaseline(before: december, history: [Item(dayKey: "2026-11-25", totalYen: 1_000)],
                                                    periods: payday25))
        #expect(current.isLimitedHistory)
    }

    /// November is 1–14 (14 days) against 30: left out, and an earlier month takes its place.
    @Test func transitionPeriodIsLeftOut() throws {
        let periods = switching(to: 15)
        #expect(periods.numberOfDays(in: month("2026-11")) == 14)
        let baseline = try #require(SpendingBaseline(before: december, history: history, periods: periods))
        #expect(baseline.months == ["2026-10", "2026-09", "2026-08"].map(month))
        #expect(baseline.categories[.groceries]?.yen == 3_000)
    }

    /// Exactly 7 days apart still counts; 8 does not.
    @Test(arguments: [(24, 23, true), (23, 22, false)])
    func sevenDaysIsTheLimit(payday: Int, days: Int, included: Bool) throws {
        let periods = switching(to: payday)
        #expect(periods.numberOfDays(in: december) == 30)
        #expect(periods.numberOfDays(in: month("2026-11")) == days)
        let baseline = try #require(SpendingBaseline(before: december, history: history, periods: periods))
        #expect(baseline.months.contains(month("2026-11")) == included)
    }

    @Test func onlyATransitionBeforeMeansLimitedHistory() throws {
        let baseline = try #require(SpendingBaseline(before: december, history: [history[0]], periods: switching(to: 15)))
        #expect(baseline.isLimitedHistory)
    }

    /// ¥93,000 in a usual period × 10 of 30 days.
    @Test func comparisonUsesThePeriodsPace() throws {
        let past = ["2026-10-28", "2026-09-28", "2026-08-28"].map { Item(dayKey: $0, totalYen: 93_000) }
        // 24 November belongs to the period before.
        let current = [Item(dayKey: "2026-11-24", totalYen: 7_000), Item(dayKey: "2026-11-25", totalYen: 40_000)]
        let comparison = try #require(SpendingComparison(month: december, items: current, history: past,
                                                         now: tokyo("2026-12-04"), periods: payday25))
        #expect(comparison.pace == MonthPace(elapsedDays: 10, daysInMonth: 30))
        #expect(comparison.categories.first?.spentYen == 40_000)
        #expect(comparison.categories.first?.baselineYen == 31_000)
    }
}

// MARK: - Insight and review

@Suite struct PeriodInsightTests {
    @Test func stateFollowsThePeriod() {
        func state(_ now: String) -> BudgetInsight.State {
            BudgetInsight(month: december, budget: .yen(10_000), items: items("2026-11-28", 1, of: 12_000),
                          history: [Item](), now: tokyo(now), periods: payday25).state
        }
        #expect(state("2026-11-24") == .none, "not started")
        #expect(state("2026-11-28") == .overBudget)
        #expect(state("2026-12-24") == .overBudget)
        #expect(state("2026-12-25") == .closedMonthOverBudget)
    }

    /// Ten equal ¥10,000 trips a month, and two in the 14-day transition period.
    @Test func suggestedBudgetLeavesOutTheTransition() {
        let periods = PeriodCalendar.calendarMonths.applying(.payday(.day(15)), on: tokyo("2026-11-20")).calendar
        let history = items("2026-11-10", 2, of: 10_000)
            + ["2026-10-10", "2026-09-10"].flatMap { items($0, 10, of: 10_000) }
        let review = BudgetReview(month: december, budget: .yen(200_000), items: [Item](), history: history,
                                  pastBudgets: [:], now: tokyo("2026-11-20"), periods: periods)
        #expect(review.analysis.insight.comparison?.baseline.months == ["2026-10", "2026-09"].map(month))
        #expect(review.suggested == .yen(100_000))
        let one = BudgetReview(month: december, budget: .yen(200_000), items: [Item](),
                               history: Array(history.prefix(12)), pastBudgets: [:], now: tokyo("2026-11-20"), periods: periods)
        #expect(one.suggested == .notEnoughHistory, "one usual month and a transition")
    }

    /// Spending late in a calendar month belongs to the next period, and so does its budget.
    @Test func lowerWhenThreePeriodsWereWellUnder() {
        let history = ["2026-10-28", "2026-09-28", "2026-08-28"].flatMap { items($0, 5, of: 10_000) }
        let budgets = Dictionary(uniqueKeysWithValues: ["2026-11", "2026-10", "2026-09"].map { (month($0), MonthlyBudget.yen(100_000)) })
        let review = BudgetReview(month: december, budget: .yen(100_000), items: [Item](), history: history,
                                  pastBudgets: budgets, now: tokyo("2026-11-26"), periods: payday25)
        #expect(review.recommendation == .lower(toYen: 50_000))
    }

    /// Dining is above usual in the November and December periods.
    @Test func raiseWhenACategoryRepeats() {
        // Each period: groceries on the 28th, dining on the 10th.
        func period(_ start: String, _ end: String, dining: Int) -> [Item] {
            items(start, 10, of: 5_000) + items(end, dining, of: 2_000, .dining, store: "喫茶ポエム")
        }
        let history = period("2026-06-28", "2026-07-10", dining: 5) + period("2026-07-28", "2026-08-10", dining: 5)
            + period("2026-08-28", "2026-09-10", dining: 5) + period("2026-09-28", "2026-10-10", dining: 5)
            + period("2026-10-28", "2026-11-10", dining: 15)
        let review = BudgetReview(month: december, budget: .yen(55_000), items: period("2026-11-28", "2026-12-10", dining: 20),
                                  history: history, pastBudgets: [:], now: tokyo("2026-12-24"), periods: payday25)
        #expect(review.suggested == .yen(60_000))
        #expect(review.recommendation == .raise(toYen: 60_000, category: .dining))
    }

    @Test func previewUsesThePeriodAndClosesWithIt() throws {
        func review(_ now: String) -> BudgetReview {
            BudgetReview(month: december, budget: .yen(50_000), items: items("2026-11-28", 6, of: 10_000),
                         history: [Item](), pastBudgets: [:], now: tokyo(now), periods: payday25)
        }
        // Tuesday 22 December: 3 days left.
        let open = review("2026-12-22")
        #expect(open.isEditable)
        let preview = try #require(open.preview(.thisMonthOnly, newBudgetYen: 69_000, now: tokyo("2026-12-22")))
        #expect(preview.remainingYen == 9_000)
        #expect(preview.dailyAmountYen == 3_000)
        #expect(preview.weeklyAmountYen == 9_000)
        let closed = review("2026-12-25")
        #expect(!closed.isEditable)
        #expect(closed.preview(.thisMonthOnly, newBudgetYen: 69_000, now: tokyo("2026-12-25")) == nil)
    }
}
