import KakeiboCore
import SwiftUI

/// The month's budget under the hero total (Quiet Paper, issue 114): the spending face, a thin
/// gauge, "3% used" and "of ¥200,000". Tapping it edits the current month's budget; the strip's
/// Edit button does the same for VoiceOver. Every figure comes from `BudgetSummary` (Core).
struct BudgetGauge: View {
    let summary: BudgetSummary
    /// True for the current month. Past months are view only.
    let isCurrentMonth: Bool
    let onEdit: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let budgetYen = summary.budgetYen, let spent = summary.spentYen, let mood = summary.mood {
            HStack(spacing: Spacing.s) {
                SpendingFace(mood: mood)
                VStack(alignment: .leading, spacing: 6) {
                    // Clamped to full; the percentage beside it is not.
                    ThinBar(fraction: summary.progressFraction ?? 0, color: barColor(mood))
                    let layout = typeSize >= .xLarge
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.xs))
                    layout {
                        status(mood)
                        Spacer(minLength: 0)
                        value(spent: spent, budgetYen: budgetYen)
                    }
                }
            }
            .frame(maxWidth: 300)
            .contentShape(Rectangle())
            .onTapGesture { if isCurrentMonth { onEdit() } }
        }
    }

    private func barColor(_ mood: SpendingMood) -> Color {
        switch mood {
        case .happy: Theme.stamp
        case .worried: Theme.warning
        case .frustrated: Theme.destructive
        }
    }

    /// "21% used", "82% used · close to budget", "102% used · over budget". Text, not only color.
    private func status(_ mood: SpendingMood) -> some View {
        let percent = summary.percentSpent ?? 0
        let text = switch mood {
        case .happy: isCurrentMonth ? Text("budget.progress.used \(percent)") : Text("budget.progress.within \(percent)")
        case .worried: summary.remainingYen == 0 ? Text("budget.progress.full \(percent)") : Text("budget.progress.near \(percent)")
        case .frustrated: Text("budget.progress.over \(percent)")
        }
        return text
            .font(.caption.weight(mood == .happy ? .regular : .semibold))
            .foregroundStyle(mood == .happy ? Theme.secondaryText : mood == .worried ? Theme.warningText : Theme.destructive)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("budget.status")
    }

    /// "of ¥200,000". VoiceOver: "5,198 yen spent of, 200,000 yen"; the budget comes last.
    private func value(spent: Int, budgetYen: Int) -> some View {
        Text("budget.gauge.of \(LedgerFormat.yen(budgetYen))")
            .font(.caption.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(Text(verbatim: String(localized: "budget.spentOf \(LedgerFormat.spokenYen(spent))")
                + ", " + LedgerFormat.spokenYen(budgetYen)))
            .accessibilityIdentifier("budget.value")
    }
}

/// Left (or over), this week and tax, between hairlines. Past months: saved (or over) and tax,
/// with a note that they are view only.
struct BudgetStrip: View {
    let summary: BudgetSummary
    let taxYen: Int
    let isCurrentMonth: Bool
    let onEdit: () -> Void

    @Environment(\.periods) private var periods
    private var isPayPeriod: Bool { !periods.isCalendarMonth(summary.month) }

    var body: some View {
        if let remaining = summary.remainingYen {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                RuledStrip {
                    left(remaining)
                    if isCurrentMonth, let week = summary.weeklyAllowance {
                        weekly(week, usedUp: remaining <= 0)
                    }
                    StripCell(title: "budget.strip.tax", yen: taxYen, detail: Text("budget.strip.tax.detail"))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("budget.tax")
                }
                if !isCurrentMonth {
                    Label(isPayPeriod ? "budget.closed.period" : "budget.closed", systemImage: "lock")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("budget.closed")
                }
            }
        }
    }

    /// "LEFT ¥194,802 · 31 days left" with Edit, "SAVED ¥1,722" or "OVER BY ¥198" in red.
    private func left(_ remaining: Int) -> some View {
        let over = remaining < 0
        let days = isCurrentMonth ? summary.weeklyAllowance?.daysLeftInMonth : nil
        let spokenTitle: LocalizedStringKey = over ? "budget.over" : !isCurrentMonth ? "budget.saved"
            : isPayPeriod ? "budget.left.period" : "budget.left"
        return StripCell(
            title: over ? "budget.strip.over" : isCurrentMonth ? "budget.strip.left" : "budget.saved",
            spokenTitle: spokenTitle,
            yen: over ? -remaining : remaining,
            detail: days.map { Text("budget.strip.daysLeft \($0)") },
            tint: over ? Theme.destructive : Theme.text,
            identifier: over ? "budget.over" : "budget.left",
            onEdit: isCurrentMonth ? onEdit : nil
        )
    }

    /// "THIS WEEK ¥18,636 · 25–27 Dec". VoiceOver also hears how it is worked out.
    private func weekly(_ week: WeeklyAllowance, usedUp: Bool) -> some View {
        StripCell(title: "budget.strip.week", yen: week.yen,
                  detail: Text(verbatim: LedgerFormat.shortDates(from: week.fromDayKey, through: week.throughDayKey)),
                  tint: usedUp ? Theme.secondaryText : Theme.text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken(week, usedUp: usedUp)))
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier("budget.week")
    }

    private func spoken(_ week: WeeklyAllowance, usedUp: Bool) -> String {
        let from = LedgerFormat.spokenDay(week.fromDayKey)
        let through = LedgerFormat.spokenDay(week.throughDayKey)
        let range = week.daysLeftInWeek == 1 ? from : String(localized: "budget.week.range \(from) \(through)")
        let days = String(localized: "budget.week.days \(week.daysLeftInWeek)")
        return [
            String(localized: "budget.week.title"),
            LedgerFormat.spokenYen(week.yen),
            String(localized: "budget.week.subtitle \("\(range) · \(days)")"),
            explanation(week, usedUp: usedUp),
        ].joined(separator: ", ")
    }

    private func explanation(_ week: WeeklyAllowance, usedUp: Bool) -> String {
        let month = summary.month
        let name = LedgerFormat.name(month, periods)
        if isPayPeriod {
            if usedUp {
                let next = LedgerFormat.shortDay(periods.range(for: month.next).startDayKey)
                return String(localized: "budget.week.usedUp.period \(name) \(next)")
            }
            if week.daysLeftInMonth == 1 { return String(localized: "budget.week.lastDay.period") }
            return String(localized: "budget.week.explain.period \(week.daysLeftInMonth)")
        }
        if usedUp {
            return String(localized: "budget.week.usedUp \(name) \(LedgerFormat.shortDay(month.next.key + "-01"))")
        }
        if week.daysLeftInMonth == 1 { return String(localized: "budget.week.lastDay \(name)") }
        return String(localized: "budget.week.explain \(week.daysLeftInMonth) \(name)")
    }
}

/// Key figures side by side between two hairlines, with thin rules between them; stacked
/// when the text is large, where a third of the screen is too narrow for a label and Edit.
struct RuledStrip<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group(subviews: content) { cells in
            if typeSize >= .xxLarge {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(cells.enumerated()), id: \.element.id) { index, cell in
                        if index > 0 { Hairline() }
                        cell.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Spacing.s)
                    }
                }
            } else {
                HStack(alignment: .top, spacing: Spacing.s) {
                    ForEach(Array(cells.enumerated()), id: \.element.id) { index, cell in
                        if index > 0 { Rectangle().fill(Theme.divider).frame(width: 1).accessibilityHidden(true) }
                        cell.frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Spacing.s)
            }
        }
        .overlay(alignment: .top) { Hairline() }
        .ruledBelow()
    }
}

/// One figure in a `RuledStrip`: a small label, the amount, and a detail line.
private struct StripCell: View {
    let title: LocalizedStringKey
    var spokenTitle: LocalizedStringKey?
    let yen: Int
    var detail: Text?
    var tint: Color = Theme.text
    /// For the figure as one element, when the cell also holds Edit.
    var identifier: String?
    var onEdit: (() -> Void)?

    var body: some View {
        if let identifier {
            figure
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(identifier)
                .overlay(alignment: .topTrailing) {
                    if let onEdit { editButton(onEdit) }
                }
        } else {
            figure
        }
    }

    private var figure: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).eyebrow()
                .accessibilityLabel(Text(spokenTitle ?? title))
            YenText(yen)
                .font(.amountFigure)
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let detail {
                detail.font(.caption).foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Beside the label, with a 44 pt tap area that reaches into the strip's padding.
    private func editButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text("budget.edit")
                Image(systemName: "chevron.right").imageScale(.small).accessibilityHidden(true)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .frame(minWidth: minimumTapTarget, minHeight: minimumTapTarget, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(y: -15)
        .accessibilityIdentifier("budget.edit")
    }
}
