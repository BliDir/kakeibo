import KakeiboCore
import SwiftUI

/// A row of quick amounts under a yen field: "+¥100 … +¥5,000" adds to it, "¥150k … ¥300k"
/// sets it. Two rows of two at the accessibility text sizes.
struct QuickAmounts: View {
    enum Mode { case add, set }

    let amounts: [Int]
    let mode: Mode
    let idPrefix: String
    let action: (Int) -> Void
    @Environment(\.isAccessibilityTextSize) private var isAccessibilityTextSize

    var body: some View {
        if isAccessibilityTextSize {
            VStack(spacing: Spacing.xs) {
                row(amounts.prefix(2))
                row(amounts.dropFirst(2))
            }
        } else {
            row(amounts[...])
        }
    }

    private func row(_ amounts: ArraySlice<Int>) -> some View {
        HStack(spacing: Spacing.xs) {
            ForEach(amounts, id: \.self) { amount in
                Button { action(amount) } label: {
                    Text(verbatim: title(amount)).lineLimit(1).minimumScaleFactor(0.6)
                }
                .buttonStyle(ChipButtonStyle())
                .accessibilityLabel(spoken(amount))
                .accessibilityIdentifier("\(idPrefix).\(amount)")
            }
        }
    }

    /// "+¥500" / "+500円", "¥150k" / "15万円".
    private func title(_ amount: Int) -> String {
        switch mode {
        case .add: "+" + LedgerFormat.yen(amount)
        case .set: LedgerFormat.language == .ja ? "\(amount / 10_000)万円" : "¥\(amount / 1_000)k"
        }
    }

    private func spoken(_ amount: Int) -> Text {
        let yen = LedgerFormat.spokenYen(amount)
        return mode == .add ? Text("review.quick.add \(yen)") : Text("budget.preset.set \(yen)")
    }
}
