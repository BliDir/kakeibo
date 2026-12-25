import Foundation
import Testing
@testable import KakeiboCore

struct SpendingMoodTests {
    @Test(arguments: [
        (0, SpendingMood.happy), (-500, .happy), (79_999, .happy),
        (80_000, .worried), (99_999, .worried), (100_000, .worried),
        (100_001, .frustrated), (100_400, .frustrated), (Int.max, .frustrated),
    ])
    func boundaries(spent: Int, expected: SpendingMood) {
        #expect(SpendingMood(spentYen: spent, budgetYen: 100_000) == expected)
    }

    /// 80% of ¥999 is ¥799.2: ¥799 is below it and ¥800 is not, with no rounding.
    @Test func comparesExactly() {
        #expect(SpendingMood(spentYen: 799, budgetYen: 999) == .happy)
        #expect(SpendingMood(spentYen: 800, budgetYen: 999) == .worried)
    }

    @Test func noFaceWithoutABudget() {
        #expect(SpendingMood(spentYen: 5_000, budgetYen: nil) == nil)
        #expect(SpendingMood(spentYen: 5_000, budgetYen: 0) == nil)
        #expect(SpendingMood(spentYen: nil, budgetYen: 5_000) == nil)
        let month = LedgerMonth(year: 2026, month: 12)
        #expect(BudgetSummary(month: month, budget: .unset, spentYen: 5_000, now: .now).mood == nil)
        #expect(BudgetSummary(month: month, budget: .invalid(.tooLarge), spentYen: 5_000, now: .now).mood == nil)
        #expect(BudgetSummary(month: month, budget: .yen(5_000), spentYen: 5_000, now: .now).mood == .worried)
    }
}
