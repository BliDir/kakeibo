import Foundation
import Testing
@testable import KakeiboCore

private func month(_ key: String) -> LedgerMonth { LedgerMonth(dayKey: key + "-01")! }
private func day(_ key: String) -> Date { DayKey.date(from: key)! }
private func payday(_ day: Int) -> PayCycle { .payday(.day(day)) }

/// A calendar that has always used `cycle`.
private func always(_ cycle: PayCycle) -> PeriodCalendar {
    PeriodCalendar(changes: [CycleChange(firstPeriod: month("1990-01"), cycle: cycle)])
}

private func dates(_ calendar: PeriodCalendar, _ period: String) -> String {
    let range = calendar.range(for: month(period))
    return "\(range.startDayKey)...\(range.endDayKey)"
}

private let everyPayday: [PayCycle] = (1...31).map(payday) + [.payday(.lastDay)]

/// Every period from `first` to `last` starts the day after the one before ends, has the stated
/// number of days (counted by Foundation, not by our own code), and contains its own days.
private func expectContiguous(_ calendar: PeriodCalendar, from first: String, to last: String) {
    var period = month(first)
    while period <= month(last) {
        let range = calendar.range(for: period)
        let next = calendar.range(for: period.next)
        let start = day(range.startDayKey)
        let days = Calendar.kakeibo.dateComponents([.day], from: start, to: day(next.startDayKey)).day!
        #expect(range.numberOfDays == days)
        #expect(range.numberOfDays >= 1)
        #expect(calendar.numberOfDays(in: period) == days)
        let end = Calendar.kakeibo.date(byAdding: .day, value: days - 1, to: start)!
        #expect(range.endDayKey == DayKey.make(from: end))
        #expect(calendar.period(containing: range.startDayKey) == period)
        #expect(calendar.period(containing: range.endDayKey) == period)
        #expect(calendar.period(containing: end) == period)
        period = period.next
    }
}

@Suite struct PeriodCalendarTests {
    // MARK: Calendar mode

    @Test func tellsCalendarMonthsFromPayPeriods() {
        #expect(PeriodCalendar.calendarMonths.isCalendarMonth(month("2028-02")))
        for cycle in everyPayday where cycle != payday(1) {
            var period = month("2026-01")
            while period <= month("2028-12") {
                #expect(!always(cycle).isCalendarMonth(period), "\(cycle) \(period.key)")
                period = period.next
            }
        }
        #expect(always(payday(1)).isCalendarMonth(month("2026-12")))

        // Payday 25 from December: November ends early, so it is not a calendar month either.
        let changed = PeriodCalendar(changes: [CycleChange(firstPeriod: month("2026-12"), cycle: payday(25))])
        #expect(changed.isCalendarMonth(month("2026-10")))
        #expect(!changed.isCalendarMonth(month("2026-11")))
        #expect(!changed.isCalendarMonth(month("2026-12")))
    }

    @Test func calendarModeIsTheCalendarMonth() {
        #expect(PeriodCalendar.calendarMonths.changes.isEmpty)
        for calendar in [PeriodCalendar.calendarMonths, always(.calendarMonth), always(payday(1))] {
            var period = month("1989-01")
            while period <= month("2099-12") {
                let range = calendar.range(for: period)
                let days = Calendar.kakeibo.range(of: .day, in: .month, for: period.firstDay)!.count
                #expect(range.startDayKey == period.key + "-01")
                #expect(range.endDayKey == period.key + "-\(days)")
                #expect(range.numberOfDays == days)
                period = period.next
            }
        }
        #expect(PeriodCalendar.calendarMonths.period(containing: "2026-11-30") == month("2026-11"))
    }

    // MARK: Payday dates

    @Test(arguments: [
        // Starts stay on the chosen date on a Sunday, a holiday and a bank holiday.
        (25, "2026-11", "2026-10-25...2026-11-24"), // Sunday
        (25, "2026-12", "2026-11-25...2026-12-24"),
        (25, "2027-01", "2026-12-25...2027-01-24"), // across the year
        (25, "2027-05", "2027-04-25...2027-05-24"), // Sunday
        (22, "2027-04", "2027-03-22...2027-04-21"), // substitute holiday
        (31, "2027-01", "2026-12-31...2027-01-30"), // bank holiday
        (3, "2027-06", "2027-05-03...2027-06-02"), // Constitution Day
        (1, "2027-01", "2027-01-01...2027-01-31"), // New Year's Day, own month
        (2, "2027-01", "2026-12-02...2027-01-01"), // first day named for the next month
    ])
    func fixedDates(payday day: Int, period: String, expected: String) {
        #expect(dates(always(payday(day)), period) == expected)
    }

    @Test func lastDayOnASunday() {
        #expect(dates(always(.payday(.lastDay)), "2027-02") == "2027-01-31...2027-02-27")
    }

    /// The February and March periods: a missing date clamps in February only.
    @Test(arguments: [
        (PayCycle.payday(.day(1)), "2027-02-01...2027-02-28", "2027-03-01...2027-03-31",
         "2028-02-01...2028-02-29", "2028-03-01...2028-03-31"),
        (.payday(.day(29)), "2027-01-29...2027-02-27", "2027-02-28...2027-03-28",
         "2028-01-29...2028-02-28", "2028-02-29...2028-03-28"),
        (.payday(.day(30)), "2027-01-30...2027-02-27", "2027-02-28...2027-03-29",
         "2028-01-30...2028-02-28", "2028-02-29...2028-03-29"),
        (.payday(.day(31)), "2027-01-31...2027-02-27", "2027-02-28...2027-03-30",
         "2028-01-31...2028-02-28", "2028-02-29...2028-03-30"),
        (.payday(.lastDay), "2027-01-31...2027-02-27", "2027-02-28...2027-03-30",
         "2028-01-31...2028-02-28", "2028-02-29...2028-03-30"),
    ])
    func february(cycle: PayCycle, feb: String, mar: String, leapFeb: String, leapMar: String) {
        let calendar = always(cycle)
        #expect(dates(calendar, "2027-02") == feb)
        #expect(dates(calendar, "2027-03") == mar)
        #expect(dates(calendar, "2028-02") == leapFeb)
        #expect(dates(calendar, "2028-03") == leapMar)
    }

    @Test(arguments: everyPayday)
    func contiguousOverTenYears(cycle: PayCycle) {
        expectContiguous(always(cycle), from: "2023-12", to: "2034-01")
    }

    // MARK: Finding periods

    @Test func containingADay() {
        let calendar = always(payday(25))
        #expect(calendar.period(containing: "2026-11-24") == month("2026-11"))
        #expect(calendar.period(containing: "2026-11-25") == month("2026-12"))
        #expect(calendar.period(containing: "2026-12-25") == month("2027-01"))
        #expect(calendar.period(containing: "2027-02-30") == nil)
        let range = calendar.range(for: month("2026-12"))
        #expect(range.contains(dayKey: "2026-11-25"))
        #expect(range.contains(dayKey: "2026-12-24"))
        #expect(!range.contains(dayKey: "2026-11-24"))
        #expect(!range.contains(dayKey: "2026-12-25"))
    }

    @Test func containingADateUsesTokyo() {
        let calendar = always(payday(25))
        let tokyoMidnight = Calendar.kakeibo.startOfDay(for: day("2026-11-25"))
        #expect(calendar.period(containing: tokyoMidnight) == month("2026-12"))
        #expect(calendar.period(containing: tokyoMidnight.addingTimeInterval(-1)) == month("2026-11"))
    }

    @Test func periodsBefore() {
        let calendar = PeriodCalendar.calendarMonths
        #expect(calendar.period(0, before: month("2026-12")) == month("2026-12"))
        #expect(calendar.period(3, before: month("2027-01")) == month("2026-10"))
        #expect(calendar.period(12, before: month("2027-01")) == month("2026-01"))
        #expect(calendar.period(13, before: month("2027-12")) == month("2026-11"))
    }

    // MARK: Changes

    @Test func changesAreSortedAndTheLastOneForAPeriodCounts() {
        let calendar = PeriodCalendar(changes: [
            CycleChange(firstPeriod: month("2027-03"), cycle: payday(10)),
            CycleChange(firstPeriod: month("2026-12"), cycle: payday(25)),
            CycleChange(firstPeriod: month("2027-03"), cycle: payday(15)),
        ])
        #expect(calendar.changes.map(\.firstPeriod) == [month("2026-12"), month("2027-03")])
        #expect(calendar.cycle(for: month("2026-11")) == .calendarMonth)
        #expect(calendar.cycle(for: month("2027-02")) == payday(25))
        #expect(calendar.cycle(for: month("2027-03")) == payday(15))
    }

    @Test func calendarToPayday25() {
        let result = PeriodCalendar.calendarMonths.applying(payday(25), on: day("2026-11-26"))
        #expect(result.firstPeriod == month("2026-12"))
        #expect(result.calendar.changes == [CycleChange(firstPeriod: month("2026-12"), cycle: payday(25))])
        #expect(dates(result.calendar, "2026-10") == "2026-10-01...2026-10-31")
        #expect(dates(result.calendar, "2026-11") == "2026-11-01...2026-11-24")
        #expect(dates(result.calendar, "2026-12") == "2026-11-25...2026-12-24")

        // Before the 25th, the current period keeps its name and the one before it is cut short.
        let earlier = PeriodCalendar.calendarMonths.applying(payday(25), on: day("2026-11-24"))
        #expect(earlier.firstPeriod == month("2026-11"))
        #expect(dates(earlier.calendar, "2026-10") == "2026-10-01...2026-10-24")
        #expect(dates(earlier.calendar, "2026-11") == "2026-10-25...2026-11-24")
    }

    @Test func payday25ToCalendar() {
        let before = PeriodCalendar(changes: [CycleChange(firstPeriod: month("2026-06"), cycle: payday(25))])
        let result = before.applying(.calendarMonth, on: day("2026-11-26"))
        #expect(result.firstPeriod == month("2026-11"))
        #expect(result.calendar.changes.map(\.cycle) == [payday(25), .calendarMonth])
        #expect(dates(result.calendar, "2026-09") == "2026-08-25...2026-09-24")
        #expect(dates(result.calendar, "2026-10") == "2026-09-25...2026-10-31") // long transition
        #expect(dates(result.calendar, "2026-11") == "2026-11-01...2026-11-30")
    }

    @Test func payday25To15() {
        let before = always(payday(25))
        let result = before.applying(payday(15), on: day("2026-11-20"))
        #expect(result.firstPeriod == month("2026-12"))
        #expect(dates(result.calendar, "2026-10") == dates(before, "2026-10"))
        #expect(dates(result.calendar, "2026-11") == "2026-10-25...2026-11-14") // short transition
        #expect(dates(result.calendar, "2026-12") == "2026-11-15...2026-12-14")
    }

    @Test func switchingBackAtOnceLeavesNoChange() {
        let payday25 = PeriodCalendar.calendarMonths.applying(payday(25), on: day("2026-11-26")).calendar
        let back = payday25.applying(.calendarMonth, on: day("2026-11-26"))
        #expect(back.calendar == .calendarMonths)
        #expect(back.firstPeriod == month("2026-11"))
    }

    @Test func choosingTheSameCycleKeepsTheList() {
        let calendar = PeriodCalendar.calendarMonths.applying(payday(25), on: day("2026-11-26")).calendar
        let again = calendar.applying(payday(25), on: day("2027-03-01"))
        #expect(again.calendar == calendar)
        #expect(again.firstPeriod == month("2027-03"))
        #expect(PeriodCalendar.calendarMonths.applying(.calendarMonth, on: day("2026-11-26")).calendar == .calendarMonths)
    }

    @Test func aChangeReplacesLaterOnes() {
        let calendar = PeriodCalendar(changes: [
            CycleChange(firstPeriod: month("2026-06"), cycle: payday(25)),
            CycleChange(firstPeriod: month("2027-03"), cycle: payday(10)),
        ])
        let result = calendar.applying(payday(15), on: day("2026-11-20"))
        #expect(result.calendar.changes == [
            CycleChange(firstPeriod: month("2026-06"), cycle: payday(25)),
            CycleChange(firstPeriod: month("2026-12"), cycle: payday(15)),
        ])
    }

    /// Every switch between two cycles, on days across a leap February and a new year: today is in
    /// K, earlier periods do not move, and there is no gap, overlap or empty period.
    @Test(arguments: [PayCycle.calendarMonth] + everyPayday)
    func everySwitchStaysContiguous(old: PayCycle) {
        let before = always(old)
        for new in [PayCycle.calendarMonth] + everyPayday {
            for today in ["2027-12-31", "2028-01-01", "2028-02-28", "2028-02-29", "2028-03-01", "2028-03-15"] {
                let result = before.applying(new, on: day(today))
                let first = result.firstPeriod
                #expect(result.calendar.period(containing: today) == first)
                #expect(result.calendar.cycle(for: first) == new)
                #expect(result.calendar.range(for: first.previous).startDayKey
                    == before.range(for: first.previous).startDayKey)
                #expect(result.calendar.range(for: first.previous.previous)
                    == before.range(for: first.previous.previous))
                expectContiguous(result.calendar, from: "2027-11", to: "2028-05")
            }
        }
    }

    /// The shortest transition fixed dates allow is exactly 1 day, which does not fall back.
    @Test func oneDayTransitionIsKept() {
        let result = PeriodCalendar.calendarMonths.applying(payday(2), on: day("2026-11-10"))
        #expect(result.firstPeriod == month("2026-12"))
        #expect(dates(result.calendar, "2026-11") == "2026-11-01...2026-11-01")
        #expect(result.calendar.numberOfDays(in: month("2026-11")) == 1)
        #expect(dates(result.calendar, "2026-12") == "2026-11-02...2026-12-01")
    }

    /// Fixed dates cannot reach the fallback, so its rule is tested directly.
    @Test func shortTransitionFallback() {
        func first(previousStart: String, newStart: String) -> LedgerMonth {
            PeriodCalendar.firstPeriod(
                candidate: month("2026-12"), previousStartDayKey: previousStart, newStartDayKey: newStart)
        }
        #expect(first(previousStart: "2026-11-01", newStart: "2026-11-02") == month("2026-12"))
        #expect(first(previousStart: "2026-11-01", newStart: "2026-11-01") == month("2027-01"))
        #expect(first(previousStart: "2026-11-01", newStart: "2026-10-30") == month("2027-01"))
    }
}
