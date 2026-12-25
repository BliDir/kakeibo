import Foundation
import KakeiboCore
import SwiftData

/// How a stored pay cycle counts. Raw values are stored on disk; never rename.
public enum PayCycleMode: String, CaseIterable, Sendable {
    /// Calendar months.
    case calendarMonth
    /// A day from 1 to 31, in `PayCycleChange.payday`.
    case payday
    /// 月末.
    case lastDay
}

extension ModelContext {
    /// The stored pay cycle changes as Core's `PeriodCalendar`: the one place they are read, so
    /// the ledger, budgets, alerts and export always agree. No rows means calendar months.
    /// Throws when the store cannot be read; never fall back to calendar months then, or an
    /// expense could count toward the wrong period.
    func periodCalendar() throws -> PeriodCalendar {
        PeriodCalendar(changes: try fetch(FetchDescriptor<PayCycleChange>()).compactMap(\.change))
    }
}

/// One period and its dates.
public struct PayPeriod: Sendable, Hashable, Identifiable {
    /// The period's name.
    public let month: LedgerMonth
    public let range: PeriodRange

    public var id: LedgerMonth { month }

    init(_ month: LedgerMonth, in calendar: PeriodCalendar) {
        self.month = month
        range = calendar.range(for: month)
    }
}

/// What saving a pay cycle would do, for the confirmation before it (PD-05).
public struct PayCyclePlan: Sendable, Hashable {
    /// Where the current budget goes.
    public enum Budget: Sendable, Hashable {
        /// Not set, or removed by the user.
        case none
        /// The new current period has another name, and the current budget moves there.
        case moves(yen: Int)
        /// The new current period keeps the budget it has, or starts with the future-month amount.
        case applies(yen: Int)
    }

    public let cycle: PayCycle
    /// The period containing today after the change.
    public let currentPeriod: PayPeriod
    public let budget: Budget
}

/// Reads and saves the pay cycle ("Month starts on", Payday Periods PD-04).
///
/// Saving follows "Changing the setting" in `docs/specs/payday-periods.md`. P is the current
/// period before the change and K the one after. Everything is one save, or nothing:
/// 1. The change list: the new cycle from K on; earlier periods keep their start.
/// 2. If K has another name than P, P's budget moves to K: a set amount, or "removed". Without
///    either, the future-month template is applied to K if it is due.
/// 3. The thresholds K has already reached are marked handled, so the change raises no alert.
/// 4. Periods after K lose their handled thresholds and pending alerts. When P is one of them
///    (switching back to an earlier name) its row goes too: it has not started any more, so the
///    template must be able to apply when it does.
/// 5. A template that would start later than the period after K starts there.
///
/// Main actor, with the same context as the other repositories, whose `ModelContext.didSave`
/// observers (ledger and alerts) reload after it.
@MainActor
public final class PayCycleRepository {
    public let context: ModelContext
    /// Held so the container outlives its context.
    private let container: ModelContainer
    /// Tests (and Debug `KAKEIBO_FAIL_PAY_CYCLE_SAVES`): runs right before each save; throwing
    /// simulates a failed save.
    public var beforeSave: (() throws -> Void)?

    public init(container: ModelContainer) {
        context = container.mainContext
        self.container = container
    }

    /// Every period's dates. `calendar.cycle(for:)` gives the setting in force.
    public func periods() throws -> PeriodCalendar {
        try context.periodCalendar()
    }

    /// What `save(_:now:)` would do now. Stores nothing.
    public func plan(_ cycle: PayCycle, now: Date) throws -> PayCyclePlan {
        let old = try periods()
        let new = old.applying(cycle, on: now).calendar
        let previous = old.period(containing: now), current = new.period(containing: now)
        let carried = carriedBudget(from: previous, to: current,
                                    rows: try context.fetch(FetchDescriptor<BudgetMonth>()),
                                    template: try context.fetch(FetchDescriptor<BudgetTemplate>()).first)
        let budget: PayCyclePlan.Budget = switch (carried?.yen, carried?.period == current) {
        case (nil, _): .none
        case (let yen?, true): .applies(yen: yen)
        case (let yen?, false): .moves(yen: yen)
        }
        return PayCyclePlan(cycle: cycle, currentPeriod: PayPeriod(current, in: new), budget: budget)
    }

    /// The budget the new current period gets: the one of `previous` (its row, where nil yen means
    /// removed, or the template if due), else `current`'s own. Nil when neither has one.
    /// `period` is the one it comes from.
    private func carriedBudget(
        from previous: LedgerMonth, to current: LedgerMonth, rows: [BudgetMonth], template: BudgetTemplate?
    ) -> (yen: Int?, fromTemplate: Bool, period: LedgerMonth)? {
        for period in [previous, current] {
            if let row = rows.first(where: { $0.monthKey == period.key }) {
                return (row.budgetYen, row.appliedFromTemplate, period)
            }
            if let template, template.startMonthKey <= period.key { return (template.amountYen, true, period) }
        }
        return nil
    }

    /// Saves `cycle` from the period containing `now`. Choosing the cycle already in force
    /// stores nothing. `plan(_:now:)` tells what it will do.
    /// - Returns: the period calendar now in force.
    @discardableResult
    public func save(_ cycle: PayCycle, now: Date) throws -> PeriodCalendar {
        // Day 1 is calendar months.
        let cycle = cycle == .payday(.day(1)) ? .calendarMonth : cycle
        let old = try periods()
        let new = old.applying(cycle, on: now).calendar
        guard new != old else { return old }

        // Read everything first; change and save after, with nothing that can throw in between.
        let previous = old.period(containing: now), current = new.period(containing: now)
        let moves = previous != current
        let currentKey = current.key
        let storedChanges = try context.fetch(FetchDescriptor<PayCycleChange>())
        let budgetRows = try context.fetch(FetchDescriptor<BudgetMonth>())
        let previousRow = budgetRows.first { $0.monthKey == previous.key }
        let currentRow = budgetRows.first { $0.monthKey == currentKey }
        let template = try context.fetch(FetchDescriptor<BudgetTemplate>()).first
        let pendingRaw = BudgetAlertIntentState.pending.rawValue
        let pending = try context.fetch(FetchDescriptor<BudgetAlertIntent>(predicate: #Predicate { $0.stateRaw == pendingRaw }))

        let budget = carriedBudget(from: previous, to: current, rows: budgetRows, template: template)

        var reached: Set<BudgetThreshold> = []
        if let yen = budget?.yen,
           let spent = MonthSpend.total(try context.expenses(in: new.range(for: current))) {
            reached = BudgetAlertPolicy.reachedThresholds(spentYen: spent, budgetYen: yen)
        }

        store(new.changes, over: storedChanges, now: now)
        if let budget {
            let row = currentRow ?? {
                let row = BudgetMonth(monthKey: currentKey, createdAt: now, updatedAt: now)
                context.insert(row)
                return row
            }()
            row.budgetYen = budget.yen
            row.appliedFromTemplate = budget.fromTemplate
            if reached.contains(.eighty) { row.handledEighty = true }
            if reached.contains(.hundred) { row.handledHundred = true }
            row.updatedAt = now
        }
        for row in budgetRows where row.monthKey > currentKey {
            if row.monthKey == previous.key {
                context.delete(row)
            } else {
                row.handledEighty = false
                row.handledHundred = false
                row.updatedAt = now
            }
        }
        if previous < current, let previousRow {
            previousRow.budgetYen = nil
            previousRow.appliedFromTemplate = false
            previousRow.updatedAt = now
        }
        // After a move nothing decided under the old dates may still be sent.
        for intent in pending where moves || intent.monthKey > currentKey {
            intent.state = .cancelled
            intent.updatedAt = now
        }
        if let template, template.startMonthKey > current.next.key {
            template.startMonthKey = current.next.key
            template.updatedAt = now
        }

        do {
            try beforeSave?()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return new
    }

    /// Makes the stored rows match `changes`. Rows are updated in place, never deleted and
    /// inserted again under the same unique key.
    private func store(_ changes: [CycleChange], over stored: [PayCycleChange], now: Date) {
        let keys = Set(changes.map(\.firstPeriod.key))
        for row in stored where !keys.contains(row.firstPeriodKey) { context.delete(row) }
        for change in changes {
            if let row = stored.first(where: { $0.firstPeriodKey == change.firstPeriod.key }) {
                guard row.change != change else { continue }
                row.cycle = change.cycle
                row.updatedAt = now
            } else {
                context.insert(PayCycleChange(firstPeriod: change.firstPeriod, cycle: change.cycle,
                                              createdAt: now, updatedAt: now))
            }
        }
    }
}
