import Foundation
import KakeiboCore

/// Writes the ledger's CSV files for sharing.
@MainActor
public struct ExpenseExport {
    public let repository: ExpenseRepository
    /// Where files are written: a folder of their own with `.complete` protection. Delete a
    /// file with `remove(_:)` when its share sheet finishes, and everything with `removeAll()`
    /// when the export screen closes (see `ScratchFiles`).
    public let directory: URL

    public init(repository: ExpenseRepository, directory: URL = ScratchFiles.exportDirectory) {
        self.repository = repository
        self.directory = directory
    }

    /// A written file and what is in it, for the export screen's choices.
    public struct PreparedFile: Equatable, Sendable {
        public let url: URL
        /// Expenses in the file.
        public let count: Int
        /// Their total, as the ledger adds it (`MonthSpend.total`); nil if it overflows.
        public let totalYen: Int?

        /// Nothing to share: the file holds only the header.
        public var isEmpty: Bool { count == 0 }
    }

    /// Writes the period's file and returns it with its count and total, from one read. A period
    /// is a calendar month unless a payday is set (PD-04).
    public func prepare(period: LedgerMonth) throws -> PreparedFile {
        let expenses = try repository.expenses(in: period, periods: try repository.periods())
        let url = try write(expenses, name: ExpenseCSV.fileName(month: period))
        return PreparedFile(url: url, count: expenses.count, totalYen: MonthSpend.total(expenses))
    }

    /// Writes the file of the 12 periods named in `year` and returns it with its count and
    /// total, from one read.
    public func prepare(year: Int) throws -> PreparedFile {
        let expenses = try repository.expenses(inYear: year, periods: try repository.periods())
        let url = try write(expenses, name: ExpenseCSV.fileName(year: year))
        return PreparedFile(url: url, count: expenses.count, totalYen: MonthSpend.total(expenses))
    }

    /// `kakeibo-2026-11.csv` with the period's expenses.
    public func file(for period: LedgerMonth) throws -> URL {
        try prepare(period: period).url
    }

    /// `kakeibo-2026.csv` with the expenses of the year's 12 periods.
    public func file(forYear year: Int) throws -> URL {
        try prepare(year: year).url
    }

    public static func csv(_ expenses: [Expense]) -> Data {
        // The repository returns newest first; the CSV runs oldest first, and earlier saves
        // come first within a day.
        ExpenseCSV.document(expenses.reversed().map(\.csvRow))
    }

    /// Deletes one exported file (its share sheet has finished). A missing file is fine.
    public func remove(_ url: URL) throws {
        try ScratchFiles.remove(url)
    }

    /// Deletes every exported file (the export screen has closed).
    public func removeAll() throws {
        try ScratchFiles.empty(directory)
    }

    private func write(_ expenses: [Expense], name: String) throws -> URL {
        try ScratchFiles.prepare(directory)
        let url = directory.appendingPathComponent(name)
        try Self.csv(expenses).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}

extension Expense {
    var csvRow: CSVExpense {
        CSVExpense(
            dayKey: dayKey, storeName: storeName, category: category, payment: payment,
            totalYen: totalYen, tax10Yen: tax10Yen, tax8Yen: tax8Yen, invoiceNumber: invoiceNumber,
            items: orderedItems.map {
                LineItemDraft(name: $0.name, nameEn: $0.nameEn, priceYen: $0.priceYen, isReducedRate: $0.isReducedRate)
            },
            note: note
        )
    }
}
