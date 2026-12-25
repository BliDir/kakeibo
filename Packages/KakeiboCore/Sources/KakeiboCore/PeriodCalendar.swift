import Foundation

// Pay cycle and period dates (Payday Periods, PD-02).
//
// Rules:
// - A period is named after a month. Calendar mode: period M is the calendar month M.
// - Payday mode: period M starts on the payday in month S, where S = M for day 1, otherwise
//   the month before M. Payday 25: 25 Nov – 24 Dec is the December period.
// - Weekends and holidays do not move a start. A day the month does not have means that
//   month's last day, for that month only (31: Jan 31, Feb 28, Mar 31).
// - A period ends the day before the next one starts, so there are no gaps or overlaps.
// - A change of cycle applies from a period on. Earlier periods keep their start; the one just
//   before the change ends the day before the new cycle's first period (a transition period).
// Dates are `dayKey` strings (`yyyy-MM-dd`, Asia/Tokyo), which sort in date order.

/// The day of the month a pay period starts on.
public enum Payday: Sendable, Hashable {
    /// 1–31. Past the end of a short month it means that month's last day.
    /// Values outside 1–31 count as the nearest valid day.
    case day(Int)
    /// 月末.
    case lastDay

    /// The start day in `month`, always a real date.
    fileprivate func date(in month: LedgerMonth) -> YMD {
        let length = month.lastDate.day
        switch self {
        case .day(let day): return YMD(year: month.year, month: month.month, day: min(max(day, 1), length))
        case .lastDay: return month.lastDate
        }
    }

    /// Day 1 starts a period in its own month; every other day starts the next month's period.
    fileprivate var startsInOwnMonth: Bool {
        if case .day(let day) = self { return day <= 1 }
        return false
    }
}

/// How the user's "month" is counted.
public enum PayCycle: Sendable, Hashable {
    /// The 1st to the end of the month (the default).
    case calendarMonth
    /// From payday to the day before the next payday.
    case payday(Payday)

    /// First day of the period named `period` under this cycle.
    fileprivate func start(of period: LedgerMonth) -> YMD {
        switch self {
        case .calendarMonth:
            return YMD(year: period.year, month: period.month, day: 1)
        case .payday(let payday):
            return payday.date(in: payday.startsInOwnMonth ? period : period.previous)
        }
    }
}

/// A pay cycle and the first period it applies to.
public struct CycleChange: Sendable, Hashable {
    public let firstPeriod: LedgerMonth
    public let cycle: PayCycle

    public init(firstPeriod: LedgerMonth, cycle: PayCycle) {
        self.firstPeriod = firstPeriod
        self.cycle = cycle
    }
}

/// The dates of one period, both ends included.
public struct PeriodRange: Sendable, Hashable {
    /// `yyyy-MM-dd`.
    public let startDayKey: String
    /// `yyyy-MM-dd`.
    public let endDayKey: String
    public let numberOfDays: Int

    /// True when an expense with this dayKey belongs to the period.
    public func contains(dayKey: String) -> Bool {
        startDayKey <= dayKey && dayKey <= endDayKey
    }

    /// From `start` to the day before `nextStart`.
    fileprivate init(start: YMD, nextStart: YMD) {
        startDayKey = start.dayKey
        endDayKey = nextStart.day > 1
            ? YMD(year: nextStart.year, month: nextStart.month, day: nextStart.day - 1).dayKey
            : LedgerMonth(year: nextStart.year, month: nextStart.month).previous.lastDate.dayKey
        numberOfDays = start.days(until: nextStart)
    }
}

extension YMD {
    /// The day of `date` in `calendar`.
    init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    /// Days from this day to `other`, which must not be earlier.
    fileprivate func days(until other: YMD) -> Int {
        var days = other.day - day
        var month = LedgerMonth(year: year, month: self.month)
        let lastMonth = LedgerMonth(year: other.year, month: other.month)
        while month < lastMonth {
            days += month.lastDate.day
            month = month.next
        }
        return days
    }
}

/// Gives every period's dates from the list of pay cycle changes.
public struct PeriodCalendar: Sendable, Hashable {
    /// Oldest first, one per period. Periods before the first change are calendar months.
    public let changes: [CycleChange]

    /// Calendar months only: no changes.
    public static let calendarMonths = PeriodCalendar()

    /// `changes` may be in any order; of several for the same period, the last one given counts.
    public init(changes: [CycleChange] = []) {
        var byPeriod: [LedgerMonth: CycleChange] = [:]
        for change in changes { byPeriod[change.firstPeriod] = change }
        self.changes = byPeriod.values.sorted { $0.firstPeriod < $1.firstPeriod }
    }

    /// The cycle that sets the start of `period`.
    public func cycle(for period: LedgerMonth) -> PayCycle {
        changes.last { $0.firstPeriod <= period }?.cycle ?? .calendarMonth
    }

    public func range(for period: LedgerMonth) -> PeriodRange {
        PeriodRange(start: start(of: period), nextStart: start(of: period.next))
    }

    /// True when `period` is exactly the calendar month it is named after. False for a pay period,
    /// and for a month cut short or extended by a change of cycle.
    public func isCalendarMonth(_ period: LedgerMonth) -> Bool {
        let range = range(for: period)
        return range.startDayKey == period.key + "-01" && range.endDayKey == period.lastDate.dayKey
    }

    public func numberOfDays(in period: LedgerMonth) -> Int {
        range(for: period).numberOfDays
    }

    /// The period a `yyyy-MM-dd` dayKey falls in, or nil when it is not valid.
    public func period(containing dayKey: String) -> LedgerMonth? {
        guard let month = LedgerMonth(dayKey: dayKey), let day = Int(dayKey.suffix(2)) else { return nil }
        return period(containing: YMD(year: month.year, month: month.month, day: day))
    }

    /// The period containing `date` in Asia/Tokyo.
    public func period(containing date: Date) -> LedgerMonth {
        period(containing: YMD(date, calendar: .kakeibo))
    }

    func period(containing day: YMD) -> LedgerMonth {
        // Period M starts after the 1st of M − 1 and no later than the 1st of M, whatever the
        // cycle, so a day in month M is in period M or M + 1.
        let month = LedgerMonth(year: day.year, month: day.month)
        return day >= start(of: month.next) ? month.next : month
    }

    /// 1 for the period's first day. `day` must not be before it.
    func dayNumber(of day: YMD, in period: LedgerMonth) -> Int {
        start(of: period).days(until: day) + 1
    }

    /// The period `count` periods before `period`. Names follow the months, also across a change.
    public func period(_ count: Int, before period: LedgerMonth) -> LedgerMonth {
        let index = period.year * 12 + (period.month - 1) - count
        let month = ((index % 12) + 12) % 12
        return LedgerMonth(year: (index - month) / 12, month: month + 1)
    }

    /// The result of choosing a new cycle.
    public struct Application: Sendable, Hashable {
        /// The calendar with the new change list (`calendar.changes`).
        public let calendar: PeriodCalendar
        /// K: the first period the new cycle applies to.
        public let firstPeriod: LedgerMonth
    }

    /// Applies `cycle` from K, the period containing `day` under the new cycle. Changes from K on
    /// are replaced. Nothing is stored, so this also serves as a preview.
    public func applying(_ cycle: PayCycle, on day: Date) -> Application {
        let uniform = PeriodCalendar(changes: [CycleChange(firstPeriod: .distantPast, cycle: cycle)])
        let candidate = uniform.period(containing: day)
        let first = Self.firstPeriod(
            candidate: candidate,
            previousStartDayKey: start(of: candidate.previous).dayKey,
            newStartDayKey: cycle.start(of: candidate).dayKey
        )
        var kept = changes.filter { $0.firstPeriod < first }
        // Choosing the cycle already in force adds nothing.
        if (kept.last?.cycle ?? .calendarMonth) != cycle {
            kept.append(CycleChange(firstPeriod: first, cycle: cycle))
        }
        return Application(calendar: PeriodCalendar(changes: kept), firstPeriod: first)
    }

    /// The spec's fallback: when the period before the candidate K would have less than 1 day, the
    /// new cycle waits for the next period and the old one covers today.
    ///
    /// With fixed start days this cannot happen: the old start of K − 1 is at the latest the 1st of
    /// that month, and the new start of K at the earliest the 2nd. It guards any later rule that
    /// moves starts.
    static func firstPeriod(
        candidate: LedgerMonth, previousStartDayKey: String, newStartDayKey: String
    ) -> LedgerMonth {
        previousStartDayKey < newStartDayKey ? candidate : candidate.next
    }

    private func start(of period: LedgerMonth) -> YMD {
        cycle(for: period).start(of: period)
    }
}

extension LedgerMonth {
    /// Before any date the app accepts.
    fileprivate static let distantPast = LedgerMonth(year: 1, month: 1)

    fileprivate var lastDate: YMD {
        YMD(year: year, month: month, day: YMD(year: year, month: month, day: 1).daysInMonth)
    }
}
