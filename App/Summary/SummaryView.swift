import Charts
import KakeiboCore
import KakeiboStore
import SwiftUI

/// The Summary tab (Quiet Paper, issue 114): where the month's money went. Shares `LedgerModel`
/// with the ledger, so both tabs show the same month and update after any save or delete.
/// Every number comes from `MonthSummary` / `MonthComparison`; this view only lays them out.
struct SummaryView: View {
    let model: LedgerModel

    @State private var showExport = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// "This period", not "this month" (PD-06).
    private var isPayPeriod: Bool { !model.periods.isCalendarMonth(model.month) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                ScreenHeader("tab.summary") {
                    Button { showExport = true } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .buttonStyle(CircleButtonStyle())
                    .accessibilityLabel(Text("export.button"))
                    .accessibilityIdentifier("summary.export")
                }
                MonthSwitcher(model: model, idPrefix: "summary")
                    .padding(.bottom, Spacing.s)
                    .ruledBelow()
                hero
                categoryCard
                taxCard
                Text("summary.note")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Button { showExport = true } label: {
                    Label(isPayPeriod ? "summary.exportMonth.period" : "summary.exportMonth", systemImage: "tablecells")
                }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                .accessibilityIdentifier("summary.exportMonth")
                if model.loadFailed {
                    Text("ledger.loadFailed").font(.caption).foregroundStyle(Theme.destructive)
                }
            }
            .screenInset()
            .padding(.top, Spacing.xs)
            .padding(.bottom, Spacing.l)
        }
        .background(Theme.groundLight.ignoresSafeArea())
        .sheet(isPresented: $showExport) {
            ExportSheet(month: model.month, repository: model.repository)
                .presentationDetents([.large])
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("summary")
    }

    // MARK: Hero: total and month-over-month

    /// "RECORDED SPENDING", the month's total, the receipts and the change from last month.
    private var hero: some View {
        VStack(spacing: 6) {
            Text("summary.recorded").eyebrow()
            HeroAmount(amount: model.summary.totalYen)
                .accessibilityIdentifier("summary.total")
            Text("ledger.receipts \(model.summary.count)")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityIdentifier("summary.count")
            if model.previousSummary.count > 0 { comparisonRow }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    /// "↑ +¥8,240 (4.6%)" and "October ¥178,180".
    private var comparisonRow: some View {
        let comparison = model.comparison
        let previousName = LedgerFormat.name(model.month.previous, model.periods)
        let difference = LedgerFormat.spokenYen(abs(comparison.differenceYen))
        return AdaptiveStack(horizontalAlignment: .center, spacing: Spacing.xs) {
            HStack(spacing: 4) {
                Image(systemName: comparison.direction == .down ? "arrow.down" : comparison.direction == .up ? "arrow.up" : "equal")
                    .font(.caption.weight(.bold))
                Text(verbatim: changeText(comparison))
                    .font(.amountSmall.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(comparison.direction == .up ? Theme.warningText : comparison.direction == .down ? Theme.success : Theme.secondaryText)
            Text(verbatim: "\(previousName) \(LedgerFormat.yen(comparison.previousYen))")
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnoteText)
        .frame(maxWidth: .infinity, minHeight: minimumTapTarget, alignment: .center)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(comparisonLabel(comparison.direction, difference: difference, month: previousName))
        .accessibilityIdentifier("summary.comparison")
    }

    private func changeText(_ comparison: MonthComparison) -> String {
        let sign = comparison.differenceYen > 0 ? "+" : ""
        let amount = sign + LedgerFormat.yen(comparison.differenceYen)
        guard let change = comparison.change else { return amount }
        return "\(amount) (\(abs(change).formatted(.percent.precision(.fractionLength(1)))))"
    }

    private func comparisonLabel(_ direction: MonthComparison.Direction, difference: String, month: String) -> Text {
        switch direction {
        case .up: Text("summary.change.up \(difference) \(month)")
        case .down: Text("summary.change.down \(difference) \(month)")
        case .same: Text("summary.change.same \(month)")
        }
    }

    // MARK: By category

    private var categoryCard: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text("summary.byCategory")
                    .font(.sectionTitle)
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if !model.summary.categories.isEmpty {
                    Text("summary.byCategory.columns")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .accessibilityHidden(true)
                }
            }
            if model.summary.categories.isEmpty {
                Text(isPayPeriod ? "summary.empty.period" : "summary.empty")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Spacing.l)
                    .accessibilityIdentifier("summary.empty")
            } else {
                // Beside the rows at normal text sizes, above them when the text is large.
                let layout = typeSize >= .xxLarge
                    ? AnyLayout(VStackLayout(spacing: Spacing.m))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.m))
                layout {
                    CategoryDonut(categories: model.summary.categories)
                    VStack(spacing: Spacing.m) {
                        ForEach(model.summary.categories, id: \.category) { entry in
                            CategoryRow(entry: entry)
                        }
                    }
                }
            }
        }
        .card()
    }

    // MARK: Tax

    /// "TAX INCLUDED ¥259", how it splits between 8% and 10%, and both amounts.
    private var taxCard: some View {
        let summary = model.summary
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            AdaptiveStack(spacing: Spacing.xs) {
                Text("summary.tax").eyebrow()
                Spacer(minLength: Spacing.xs)
                YenText(summary.taxYen)
                    .font(.amountFigure)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .accessibilityElement(children: .combine)
            TaxSplitBar(tax8Yen: summary.tax8Yen, tax10Yen: summary.tax10Yen)
            // Stacked when the text is large: squeezed, an amount broke between its digits.
            let layout = typeSize >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(spacing: Spacing.s))
            layout {
                taxItem(Text(verbatim: "8%"), summary.tax8Yen)
                Spacer(minLength: 0)
                taxItem(Text(verbatim: "10%"), summary.tax10Yen)
            }
            .font(.caption)
            .foregroundStyle(Theme.secondaryText)
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("summary.tax")
    }

    private func taxItem(_ label: Text, _ yen: Int) -> some View {
        HStack(spacing: 4) {
            label
            YenText(yen).font(.amountSmall).foregroundStyle(Theme.text)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One category: its name and amount, its bar in the category's color, then the other
/// language's name and the share ("食料品 · 38.8%").
private struct CategoryRow: View {
    let entry: MonthSummary.CategoryTotal

    var body: some View {
        let language = LedgerFormat.language
        let primary = entry.category.displayName(for: language)
        let secondary = entry.category.displayName(for: language == .ja ? .en : .ja)
        let share = entry.share.formatted(.percent.precision(.fractionLength(1)))

        VStack(alignment: .leading, spacing: 6) {
            AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    Circle().fill(entry.category.color).frame(width: 10, height: 10)
                    Text(verbatim: primary).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text)
                }
                Spacer(minLength: Spacing.xs)
                Text(verbatim: LedgerFormat.yen(entry.totalYen))
                    .font(.amount)
                    .foregroundStyle(Theme.text)
            }
            ThinBar(fraction: max(entry.barFraction, 0.02), color: entry.category.color)
            Text(verbatim: "\(secondary) · \(share)")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .fixedSize(horizontal: false, vertical: true)
        // VoiceOver reads "Groceries, 食料品: 72,380 yen, 38.8%".
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(primary), \(secondary)"))
        .accessibilityValue(Text(verbatim: "\(LedgerFormat.spokenYen(entry.totalYen)), \(share)"))
        .accessibilityIdentifier("summary.category.\(entry.category.rawValue)")
    }
}

/// The month's split as a ring, with the number of categories in the middle. Decorative: the
/// rows beside it say every name, amount and share.
private struct CategoryDonut: View {
    let categories: [MonthSummary.CategoryTotal]

    // Plain strings: the chart is hidden from VoiceOver, so these labels are never shown and
    // must not land in the String Catalog.
    private static let shareLabel = "share"

    var body: some View {
        Chart(categories, id: \.category) { entry in
            // A refund can make a category negative; it gets no slice.
            SectorMark(angle: .value(Self.shareLabel, max(entry.totalYen, 0)),
                       innerRadius: .ratio(0.74), angularInset: categories.count > 1 ? 1 : 0)
                .foregroundStyle(entry.category.color)
        }
        .chartLegend(.hidden)
        .overlay {
            VStack(spacing: 0) {
                Text(verbatim: "\(categories.count)").font(.amountFigure).foregroundStyle(Theme.text)
                Text(categories.count == 1 ? "summary.categories.one" : "summary.categories.other")
                    .font(.caption2).foregroundStyle(Theme.secondaryText)
            }
            // Inside a ring of fixed size, so it cannot grow with the largest text.
            .dynamicTypeSize(...DynamicTypeSize.large)
        }
        .frame(width: 96, height: 96)
        .accessibilityHidden(true)
    }
}

/// How the tax splits between the reduced (8%) and the standard rate (10%).
private struct TaxSplitBar: View {
    let tax8Yen: Int
    let tax10Yen: Int

    var body: some View {
        let reduced = Double(max(tax8Yen, 0)), standard = Double(max(tax10Yen, 0))
        GeometryReader { proxy in
            if reduced + standard > 0 {
                HStack(spacing: 2) {
                    Theme.stamp.frame(width: max(0, proxy.size.width - 2) * reduced / (reduced + standard))
                    Theme.secondaryText
                }
            } else {
                Theme.track
            }
        }
        .frame(height: 4)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}
