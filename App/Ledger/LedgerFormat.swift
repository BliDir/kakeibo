import Foundation
import KakeiboCore
import SwiftUI

/// Dates and labels for the ledger, in the app's language and Asia/Tokyo.
enum LedgerFormat {
    /// The language the app is showing (follows the system, limited to ja and en).
    static var language: AppLanguage {
        Bundle.main.preferredLocalizations.first?.hasPrefix("ja") == true ? .ja : .en
    }

    /// "¥1,234" in English, "1,234円" in Japanese.
    static func yen(_ amount: Int) -> String {
        Yen.format(amount, for: language)
    }

    /// "November 2026" or "2026年11月".
    static func monthTitle(_ month: LedgerMonth) -> String {
        formatter(template: "yMMMM").string(from: month.firstDay)
    }

    /// "October" or "10月", for "October ¥178,180".
    static func monthName(_ month: LedgerMonth) -> String {
        formatter(template: "MMMM").string(from: month.firstDay)
    }

    /// "令和8年11月 · Reiwa 8" in English, "令和8年11月" in Japanese.
    static func eraSubtitle(_ month: LedgerMonth) -> String {
        let era = JapaneseEra.label(for: month)
        return language == .ja ? era : "\(era) · \(JapaneseEra.englishYear(for: month))"
    }

    /// "Tue, Nov 3 · 火" in English, "11月3日(火)" in Japanese.
    static func dayTitle(_ dayKey: String) -> String {
        guard let date = DayKey.date(from: dayKey) else { return dayKey }
        if language == .ja {
            return formatter(template: "MMMdEEE").string(from: date)
        }
        return formatter(template: "EEEMMMd").string(from: date) + " · " + japaneseWeekday.string(from: date)
    }

    /// "Thu, Nov 5" in English, "11月5日(木)" in Japanese.
    static func shortDay(_ dayKey: String) -> String {
        guard let date = DayKey.date(from: dayKey) else { return dayKey }
        return formatter(template: language == .ja ? "MMMdEEE" : "EEEMMMd").string(from: date)
    }

    // MARK: Pay periods

    /// "December" or "12月分": a pay period's name, next to its dates.
    static func periodName(_ month: LedgerMonth) -> String {
        language == .ja ? "\(month.month)月分" : monthName(month)
    }

    /// A period's name: "November" / "11月" for a calendar month, "December" / "12月分" for a pay period.
    static func name(_ month: LedgerMonth, _ periods: PeriodCalendar) -> String {
        periods.isCalendarMonth(month) ? monthName(month) : periodName(month)
    }

    /// "November 2026" / "2026年11月" for a calendar month, "December · 25 Nov – 24 Dec" /
    /// "12月分 · 11/25〜12/24" for a pay period.
    static func title(_ month: LedgerMonth, _ periods: PeriodCalendar) -> String {
        if periods.isCalendarMonth(month) { return monthTitle(month) }
        return "\(periodName(month)) · \(shortPeriodDates(periods.range(for: month)))"
    }

    /// `title`, read by VoiceOver as "December period, 25 November to 24 December" /
    /// "12月分、11月25日から12月24日まで" for a pay period.
    static func titleText(_ month: LedgerMonth, _ periods: PeriodCalendar) -> Text {
        Text(verbatim: title(month, periods)).accessibilityLabel(spokenTitle(month, periods))
    }

    /// `title` as VoiceOver reads it.
    static func spokenTitle(_ month: LedgerMonth, _ periods: PeriodCalendar) -> Text {
        Text(verbatim: periods.isCalendarMonth(month)
            ? monthTitle(month) : spokenPeriod(month, periods.range(for: month), weekdays: false))
    }

    /// "25 Nov – 24 Dec" or "11/25〜12/24". A date never breaks across lines.
    static func shortPeriodDates(_ range: PeriodRange) -> String {
        shortDates(from: range.startDayKey, through: range.endDayKey)
    }

    /// "25 Dec – 27 Dec" or "12/25〜12/27"; one day shows once.
    static func shortDates(from: String, through: String) -> String {
        let format = language == .ja ? "M/d" : "d'\u{00A0}'MMM"
        if from == through { return fixed(format, from) }
        return fixed(format, from) + (language == .ja ? "〜" : "\u{00A0}– ") + fixed(format, through)
    }

    /// "Wed 25 Nov – Thu 24 Dec" or "11/25(水)〜12/24(木)".
    static func periodDates(_ range: PeriodRange) -> String {
        let format = language == .ja ? "M/d(EEEEE)" : "EEE d MMM"
        return fixed(format, range.startDayKey) + (language == .ja ? "〜" : " – ") + fixed(format, range.endDayKey)
    }

    /// "December period, Wednesday 25 November to Thursday 24 December" or
    /// "12月分、11月25日水曜日から12月24日木曜日まで", for VoiceOver.
    /// The dates only, without weekdays, when `weekdays` is false.
    static func spokenPeriod(_ month: LedgerMonth, _ range: PeriodRange, weekdays: Bool = true) -> String {
        let dates = spokenDates(range, weekdays: weekdays)
        return language == .ja ? "\(periodName(month))、\(dates)" : "\(periodName(month)) period, \(dates)"
    }

    /// "25 November to 24 December" / "11月25日から12月24日まで".
    static func spokenDates(_ range: PeriodRange, weekdays: Bool = false) -> String {
        if language == .ja {
            let format = weekdays ? "M月d日EEEE" : "M月d日"
            return "\(fixed(format, range.startDayKey))から\(fixed(format, range.endDayKey))まで"
        }
        let format = weekdays ? "EEEE d MMMM" : "d MMMM"
        return "\(fixed(format, range.startDayKey)) to \(fixed(format, range.endDayKey))"
    }

    /// The day a month starts on: "1st", "25th", "Last day" or "1日", "25日", "月末".
    static func startDay(_ cycle: PayCycle) -> String {
        switch cycle {
        case .calendarMonth: ordinalDay(1)
        case .payday(.day(let day)): ordinalDay(day)
        case .payday(.lastDay): String(localized: "payCycle.lastDay")
        }
    }

    private static func ordinalDay(_ day: Int) -> String {
        if language == .ja { return "\(day)日" }
        let suffix = switch day {
        case 1, 21, 31: "st"
        case 2, 22: "nd"
        case 3, 23: "rd"
        default: "th"
        }
        return "\(day)\(suffix)"
    }

    /// A date in exactly `format`: the spec writes period dates day first, unlike en_US.
    private static func fixed(_ format: String, _ dayKey: String) -> String {
        guard let date = DayKey.date(from: dayKey) else { return dayKey }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language == .ja ? "ja_JP" : "en_US")
        formatter.timeZone = KakeiboCore.timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    private static func formatter(template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language == .ja ? "ja_JP" : "en_US")
        formatter.timeZone = KakeiboCore.timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }

    private static let japaneseWeekday: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.timeZone = KakeiboCore.timeZone
        formatter.dateFormat = "EEEEE"   // 土
        return formatter
    }()
}

extension EnvironmentValues {
    /// Every period's dates, from `LedgerModel.periods`; set once in `ContentView`. Screens use
    /// `isCalendarMonth(_:)` to choose between "this month" / 今月 and "this period" / 今期 (PD-06).
    @Entry var periods: PeriodCalendar = .calendarMonths
}

extension PaymentMethod {
    /// Short name for ledger rows, from Core: `交通系IC` / `IC card`.
    var shortLabel: String { displayName(for: LedgerFormat.language) }

    /// Both languages for pickers, from Core: `現金 · Cash` / `Cash · 現金`.
    var label: String { pairedName(for: LedgerFormat.language) }
}
