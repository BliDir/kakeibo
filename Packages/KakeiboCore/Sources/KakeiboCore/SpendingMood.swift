/// The face beside a month's budget (issue 114): happy below 80%, worried from 80% through
/// exactly 100%, frustrated above it. Compared exactly in whole yen, never on the rounded
/// percentage, so 100.4% is over and 79.9% is not yet close.
public enum SpendingMood: String, Sendable, Equatable, CaseIterable {
    case happy, worried, frustrated

    /// Nil without a usable budget: there is nothing to be happy or worried about.
    public init?(spentYen: Int?, budgetYen: Int?) {
        guard let spentYen, let budgetYen, budgetYen > 0 else { return nil }
        if spentYen > budgetYen {
            self = .frustrated
        } else if BudgetAlertPolicy.reachedThresholds(spentYen: spentYen, budgetYen: budgetYen).contains(.eighty) {
            self = .worried
        } else {
            self = .happy
        }
    }
}

extension BudgetSummary {
    /// Nil unless the month has a budget with figures.
    public var mood: SpendingMood? {
        status == .active ? SpendingMood(spentYen: spentYen, budgetYen: budgetYen) : nil
    }
}
