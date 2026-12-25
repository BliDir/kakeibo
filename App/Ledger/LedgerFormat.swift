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

    /// "Wed 25 Nov – Thu 24 Dec" or "11/25(水)〜12/24(木)".
    static func periodDates(_ range: PeriodRange) -> String {
        let format = language == .ja ? "M/d(EEEEE)" : "EEE d MMM"
        return fixed(format, range.startDayKey) + (language == .ja ? "〜" : " – ") + fixed(format, range.endDayKey)
    }

    /// "December period, Wednesday 25 November to Thursday 24 December" or
    /// "12月分、11月25日水曜日から12月24日木曜日まで", for VoiceOver.
    static func spokenPeriod(_ month: LedgerMonth, _ range: PeriodRange) -> String {
        if language == .ja {
            let format = "M月d日EEEE"
            return "\(periodName(month))、\(fixed(format, range.startDayKey))から\(fixed(format, range.endDayKey))まで"
        }
        let format = "EEEE d MMMM"
        return "\(periodName(month)) period, \(fixed(format, range.startDayKey)) to \(fixed(format, range.endDayKey))"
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

extension PaymentMethod {
    /// Short name for ledger rows, from Core: `交通系IC` / `IC card`.
    var shortLabel: String { displayName(for: LedgerFormat.language) }

    /// Both languages for pickers, from Core: `現金 · Cash` / `Cash · 現金`.
    var label: String { pairedName(for: LedgerFormat.language) }
}
