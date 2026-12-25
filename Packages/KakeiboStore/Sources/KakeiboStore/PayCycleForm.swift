import Foundation
import KakeiboCore
import Observation

/// "Month starts on" in Settings (Payday Periods PD-05).
///
/// The view binds to `selection` and shows `preview`. Nothing is stored until the user confirms
/// the panel that `requestSave()` opens. A failed save changes nothing and keeps the selection.
@MainActor
@Observable
public final class PayCycleForm {
    /// The panel over the screen.
    public enum Panel: Equatable, Sendable {
        case confirm(PayCyclePlan)
        /// The change could not be saved, or its details could not be read.
        case failed
    }

    /// 1st (calendar months), 2nd to 31st, last day.
    public static let options: [PayCycle] =
        [.calendarMonth] + (2...31).map { .payday(.day($0)) } + [.payday(.lastDay)]

    /// The user's choice.
    public var selection: PayCycle = .calendarMonth
    public private(set) var panel: Panel?
    /// The stored periods. Nil when they could not be read: calendar months would be a guess.
    private var periods: PeriodCalendar?
    /// The plan the user confirmed when the save failed.
    private var confirmed: PayCyclePlan?
    /// The day the preview is for.
    private var now: Date

    private let repository: PayCycleRepository
    private let today: () -> Date

    public init(repository: PayCycleRepository, today: @escaping () -> Date = { .now }) {
        self.repository = repository
        self.today = today
        now = today()
        refresh()
    }

    public var loadFailed: Bool { periods == nil }

    /// The cycle in force today, or nil when it could not be read.
    public var saved: PayCycle? { periods.map { $0.cycle(for: $0.period(containing: now)) } }

    public var hasChanges: Bool { saved.map { $0 != selection } ?? false }

    /// The current and the next 2 periods with `selection`. Empty when `loadFailed`.
    public var preview: [PayPeriod] {
        guard let calendar = periods?.applying(selection, on: now).calendar else { return [] }
        let current = calendar.period(containing: now)
        return [current, current.next, current.next.next].map { PayPeriod($0, in: calendar) }
    }

    /// Reads the stored cycle and today's date again (screen shown, foreground, Tokyo midnight).
    /// An unsaved choice is kept, and an open confirmation shows the new day's dates.
    public func refresh() {
        let unsaved = hasChanges
        now = today()
        periods = try? repository.periods()
        if !unsaved, let saved { selection = saved }
        if case .confirm = panel { requestSave() }
    }

    /// Save: asks for confirmation first.
    public func requestSave() {
        guard hasChanges else { return panel = nil }
        now = today()
        do {
            panel = .confirm(try repository.plan(selection, now: now))
        } catch {
            panel = .failed
        }
    }

    /// Confirm.
    public func confirm() {
        guard case .confirm(let shown) = panel else { return }
        save(asShown: shown)
    }

    /// Try again after a failure.
    public func retry() {
        guard panel == .failed else { return }
        save(asShown: confirmed)
    }

    /// Cancel, or back from a failure: the choice stays.
    public func closePanel() {
        panel = nil
        confirmed = nil
    }

    /// Saves only what the user has seen and confirmed. When the plan is another one now (a new
    /// day), or was never shown, it opens the confirmation instead.
    private func save(asShown shown: PayCyclePlan?) {
        requestSave()
        guard let shown, panel == .confirm(shown) else { return }
        confirmed = shown
        do {
            periods = try repository.save(selection, now: now)
            panel = nil
        } catch {
            panel = .failed
        }
    }
}
