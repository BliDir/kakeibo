import Foundation
import KakeiboCore
import SwiftData
import Testing
@testable import KakeiboStore

private struct SaveFailed: Error {}

/// Payday Periods PD-05: "Month starts on" in Settings.
@MainActor
@Suite struct PayCycleFormTests {
    final class Clock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    static let nov = LedgerMonth(year: 2026, month: 11)
    static let dec = LedgerMonth(year: 2026, month: 12)
    static let payday25 = PayCycle.payday(.day(25))

    let container: ModelContainer
    let budgets: BudgetRepository
    let payCycles: PayCycleRepository
    /// 26 November 2026: the November calendar month, or the December period with payday 25.
    let clock = Clock(PayCycleRepositoryTests.tokyo(2026, 11, 26))
    let form: PayCycleForm

    init() throws {
        container = try KakeiboStore.makeContainer(inMemory: true)
        budgets = BudgetRepository(container: container)
        payCycles = PayCycleRepository(container: container)
        form = PayCycleForm(repository: payCycles, today: { [clock] in clock.now })
    }

    private var confirmation: PayCyclePlan? {
        if case .confirm(let plan) = form.panel { plan } else { nil }
    }

    @Test func offersEveryDayAndTheLastDay() {
        #expect(PayCycleForm.options.count == 32)
        #expect(Set(PayCycleForm.options).count == 32)
        #expect(PayCycleForm.options.first == .calendarMonth)
        #expect(PayCycleForm.options[24] == Self.payday25)
        #expect(PayCycleForm.options.last == .payday(.lastDay))
    }

    @Test func startsOnTheFirstWithNothingToSave() {
        #expect(form.selection == .calendarMonth)
        #expect(!form.hasChanges)
        form.requestSave()
        #expect(form.panel == nil)
    }

    @Test func previewsThreePeriodsWithoutSaving() throws {
        #expect(form.preview.map(\.month.key) == ["2026-11", "2026-12", "2027-01"])
        #expect(form.preview[0].range.startDayKey == "2026-11-01")

        form.selection = Self.payday25
        #expect(form.hasChanges)
        #expect(form.preview.map(\.month.key) == ["2026-12", "2027-01", "2027-02"])
        #expect(form.preview.map(\.range.startDayKey) == ["2026-11-25", "2026-12-25", "2027-01-25"])
        #expect(form.preview.map(\.range.endDayKey) == ["2026-12-24", "2027-01-24", "2027-02-24"])
        #expect(try payCycles.periods() == .calendarMonths)
    }

    @Test func missingDatesPreviewTheLastDay() {
        clock.now = PayCycleRepositoryTests.tokyo(2027, 1, 31)
        form.refresh()
        form.selection = .payday(.day(31))
        #expect(form.preview.map(\.range.startDayKey) == ["2027-01-31", "2027-02-28", "2027-03-31"])
    }

    @Test func confirmsWithTheNewPeriodAndTheMovedBudgetThenSaves() throws {
        try budgets.setBudget(180_000, for: Self.nov, now: clock.now)
        form.selection = Self.payday25
        form.requestSave()
        let plan = try #require(confirmation)
        #expect(plan.currentPeriod.month == Self.dec)
        #expect(plan.currentPeriod.range.startDayKey == "2026-11-25")
        #expect(plan.currentPeriod.range.endDayKey == "2026-12-24")
        #expect(plan.budget == .moves(yen: 180_000))
        #expect(try payCycles.periods() == .calendarMonths, "nothing stored before Confirm")

        form.confirm()
        #expect(form.panel == nil)
        #expect(!form.hasChanges)
        #expect(form.saved == Self.payday25)
        #expect(try payCycles.periods().period(containing: clock.now) == Self.dec)
        #expect(try budgets.row(for: Self.dec)?.budgetYen == 180_000)
    }

    @Test func choosingTheFirstRestoresCalendarMonths() throws {
        try budgets.setBudget(180_000, for: Self.nov, now: clock.now)
        try payCycles.save(Self.payday25, now: clock.now)
        form.refresh()
        #expect(form.selection == Self.payday25)
        form.selection = .calendarMonth
        form.requestSave()
        #expect(confirmation?.budget == .moves(yen: 180_000))
        #expect(confirmation?.currentPeriod.month == Self.nov)
        form.confirm()
        #expect(try payCycles.periods() == .calendarMonths)
        #expect(try budgets.row(for: Self.nov)?.budgetYen == 180_000)
    }

    /// The panel's promise about the budget matches what the save stores.
    @Test func theBudgetPlanMatchesTheSave() throws {
        // No budget.
        #expect(try payCycles.plan(Self.payday25, now: clock.now).budget == .none)
        // Same name: on 10 November both cycles are in the November period.
        clock.now = PayCycleRepositoryTests.tokyo(2026, 11, 10)
        try budgets.setBudget(90_000, for: Self.nov, now: clock.now)
        let plan = try payCycles.plan(Self.payday25, now: clock.now)
        #expect(plan.currentPeriod.month == Self.nov)
        #expect(plan.budget == .applies(yen: 90_000))
        try payCycles.save(Self.payday25, now: clock.now)
        #expect(try budgets.row(for: Self.nov)?.budgetYen == 90_000)
    }

    @Test func aRemovedBudgetIsNotPromised() throws {
        try budgets.saveBudget(90_000, for: Self.nov, useForFutureMonths: true, now: clock.now)
        try budgets.removeBudget(for: Self.nov, now: clock.now)
        #expect(try payCycles.plan(Self.payday25, now: clock.now).budget == .none)
    }

    @Test func aDueTemplateIsPromisedToTheNewPeriod() throws {
        // The template starts in December; November has no budget of its own.
        container.mainContext.insert(BudgetTemplate(amountYen: 70_000, startMonthKey: Self.dec.key,
                                                    createdAt: clock.now, updatedAt: clock.now))
        try container.mainContext.save()
        #expect(try payCycles.plan(Self.payday25, now: clock.now).budget == .applies(yen: 70_000))
        try payCycles.save(Self.payday25, now: clock.now)
        #expect(try budgets.row(for: Self.dec)?.budgetYen == 70_000)
    }

    @Test func cancelKeepsTheChoice() throws {
        form.selection = Self.payday25
        form.requestSave()
        form.closePanel()
        #expect(form.panel == nil)
        #expect(form.selection == Self.payday25)
        #expect(form.hasChanges)
        #expect(try payCycles.periods() == .calendarMonths)
    }

    @Test func aFailedSaveKeepsTheChoiceAndCanBeRetried() throws {
        payCycles.beforeSave = { throw SaveFailed() }
        form.selection = Self.payday25
        form.requestSave()
        form.confirm()
        #expect(form.panel == .failed)
        #expect(form.selection == Self.payday25)
        #expect(form.hasChanges)
        #expect(try payCycles.periods() == .calendarMonths)

        form.retry()
        #expect(form.panel == .failed)
        payCycles.beforeSave = nil
        form.retry()
        #expect(form.panel == nil)
        #expect(form.saved == Self.payday25)
    }

    /// Confirming after midnight would give other dates than the panel showed: ask again.
    @Test func confirmNeverSavesOtherDatesThanShown() throws {
        clock.now = PayCycleRepositoryTests.tokyo(2026, 11, 24)
        form.selection = Self.payday25
        form.requestSave()
        #expect(confirmation?.currentPeriod.month == Self.nov)

        clock.now = PayCycleRepositoryTests.tokyo(2026, 11, 25)
        form.confirm()
        #expect(confirmation?.currentPeriod.month == Self.dec)
        #expect(try payCycles.periods() == .calendarMonths)
        form.confirm()
        #expect(form.panel == nil)
        #expect(form.saved == Self.payday25)
    }

    @Test func retryAfterMidnightAsksAgain() throws {
        clock.now = PayCycleRepositoryTests.tokyo(2026, 11, 24)
        payCycles.beforeSave = { throw SaveFailed() }
        form.selection = Self.payday25
        form.requestSave()
        form.confirm()
        payCycles.beforeSave = nil
        clock.now = PayCycleRepositoryTests.tokyo(2026, 11, 25)
        form.retry()
        #expect(confirmation?.currentPeriod.month == Self.dec)
        #expect(try payCycles.periods() == .calendarMonths)
    }

    @Test func refreshFollowsTheDayAndKeepsAnUnsavedChoice() {
        form.selection = Self.payday25
        clock.now = PayCycleRepositoryTests.tokyo(2026, 12, 25)
        form.refresh()
        #expect(form.selection == Self.payday25)
        #expect(form.preview.first?.range.startDayKey == "2026-12-25")
    }
}
