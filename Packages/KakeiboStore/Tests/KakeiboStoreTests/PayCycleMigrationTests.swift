import Foundation
import KakeiboCore
import SwiftData
import Testing
@testable import KakeiboStore

/// Upgrading to the pay cycle schema (V4) from a populated v1.2 store.
///
/// v1.1 and v1.2 ship with schema V3, so `Fixtures/v3-store` is the store their users have: two
/// expenses (one with items and a photo name), October and November budgets with handled
/// thresholds, the future-month template and alert intents, written by V3 only. Like the other
/// fixtures it is a checked-in file, never written during a normal test run (see
/// `SchemaMigrationTests` for why). To rewrite it (only if V3 data must change, which it should
/// not once shipped):
///
///     KAKEIBO_WRITE_V3_FIXTURE=1 swift test --package-path Packages/KakeiboStore --filter writeV3Fixture
@MainActor
@Suite struct PayCycleMigrationTests {
    static let created = Date(timeIntervalSince1970: 1_793_674_800)   // 2026-11-03 12:00 Tokyo
    static let ids = [
        UUID(uuidString: "5D1F8C2B-1C3E-4E6F-9021-2B3C4D5E6F01")!,
        UUID(uuidString: "5D1F8C2B-1C3E-4E6F-9021-2B3C4D5E6F02")!,
    ]

    @Test func populatedV1_2StoreKeepsEverythingInCalendarMode() throws {
        let fixture = try #require(Bundle.module.url(forResource: "Fixtures/v3-store", withExtension: nil),
                                   "v3-store fixture missing from the test bundle")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PayCycleMigration-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.copyItem(at: fixture, to: folder)

        let container = try KakeiboStore.makeContainer(url: folder.appendingPathComponent("Kakeibo.store"))
        let context = container.mainContext
        let november = LedgerMonth(year: 2026, month: 11), october = november.previous

        // No pay cycle: calendar months.
        #expect(try context.fetch(FetchDescriptor<PayCycleChange>()).isEmpty)
        let payCycles = PayCycleRepository(container: container)
        #expect(try payCycles.periods() == .calendarMonths)

        // Expenses, items, budgets, alert history and the template are unchanged.
        let all = try context.fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.dayKey)]))
        #expect(all.map(\.id) == [Self.ids[1], Self.ids[0]])
        #expect(all.map(\.totalYen) == [82_000, 378])
        let lawson = try #require(all.last)
        #expect(lawson.storeName == "ローソン")
        #expect(lawson.receiptNumber == "1/2345")
        #expect(lawson.photoFileName == "\(Self.ids[0]).jpg")
        #expect(lawson.orderedItems.map(\.name) == ["からあげクン", "緑茶"])
        let budgets = BudgetRepository(container: container)
        #expect(try budgets.budget(for: october, now: Self.created) == .yen(100_000))
        #expect(try budgets.handledThresholds(for: october) == [.eighty])
        #expect(try budgets.intent(for: october, threshold: .eighty)?.state == .delivered)
        #expect(try budgets.row(for: november)?.appliedFromTemplate == true)
        #expect(try budgets.budget(for: november, now: Self.created) == .yen(180_000))
        #expect(try budgets.template()?.startMonthKey == "2026-11")

        // And the upgraded store takes a pay cycle.
        try payCycles.save(.payday(.day(25)), now: Self.created)
        #expect(try payCycles.periods().range(for: november).startDayKey == "2026-10-25")
    }

    /// Writes `Fixtures/v3-store` with schema V3 only, as v1.1 and v1.2 of the app do.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KAKEIBO_WRITE_V3_FIXTURE"] == "1"))
    func writeV3Fixture() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/v3-store", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let schema = Schema(versionedSchema: KakeiboSchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, url: folder.appendingPathComponent("Kakeibo.store")))
        let context = ModelContext(container)
        let lawson = KakeiboSchemaV3.Expense(
            id: Self.ids[0], dayKey: "2026-11-03", time: "07:52", storeName: "ローソン", storeNameEn: "Lawson",
            totalYen: 378, tax8Yen: 28, payment: .icCard, category: .groceries,
            invoiceNumber: "T6666666666666", receiptNumber: "1/2345", note: "朝ごはん",
            photoFileName: "\(Self.ids[0]).jpg", ocrText: "ローソン\n合計 ¥378",
            source: .scan, confidence: .high, createdAt: Self.created, updatedAt: Self.created
        )
        context.insert(lawson)
        lawson.items = [
            KakeiboSchemaV3.LineItem(name: "からあげクン", priceYen: 238, isReducedRate: true, position: 0),
            KakeiboSchemaV3.LineItem(name: "緑茶", priceYen: 140, isReducedRate: true, position: 1),
        ]
        context.insert(KakeiboSchemaV3.Expense(
            id: Self.ids[1], dayKey: "2026-10-28", storeName: "ニトリ", totalYen: 82_000, tax10Yen: 7_454,
            payment: .credit, category: .household, source: .manual, confidence: .high,
            createdAt: Self.created, updatedAt: Self.created
        ))
        context.insert(KakeiboSchemaV3.BudgetMonth(
            monthKey: "2026-10", budgetYen: 100_000, handledEighty: true, createdAt: Self.created, updatedAt: Self.created))
        context.insert(KakeiboSchemaV3.BudgetMonth(
            monthKey: "2026-11", budgetYen: 180_000, appliedFromTemplate: true, createdAt: Self.created, updatedAt: Self.created))
        context.insert(KakeiboSchemaV3.BudgetTemplate(
            amountYen: 180_000, startMonthKey: "2026-11", createdAt: Self.created, updatedAt: Self.created))
        context.insert(KakeiboSchemaV3.BudgetAlertIntent(
            monthKey: "2026-10", threshold: .eighty, state: .delivered, createdAt: Self.created, updatedAt: Self.created))
        try context.save()
    }
}
