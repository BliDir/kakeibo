import KakeiboCore
import KakeiboScan
import KakeiboStore
import SwiftUI

/// The ledger home screen (Quiet Paper, issue 114): the masthead with the month, the total with
/// the budget gauge and spending face, the three ways to add an expense, what is left, the top
/// category, the over-budget insight (BI-04), and the month's activity by day.
struct LedgerView: View {
    let model: LedgerModel
    let session: ScanSession
    let onSelect: (Expense) -> Void
    let onManual: () -> Void
    /// Debug builds only: opens the design system gallery.
    var onShowTokens: (() -> Void)?
    /// Budget alerts are on: a dot on the bell.
    var alertsOn = false
    /// The bell: opens the Settings tab, where the budget alerts are.
    var onOpenAlertSettings: () -> Void = {}
    /// The insight card's "See analysis" (v1.2, BI-04).
    var onSeeAnalysis: (() -> Void)?
    /// Optional on-device wording for the insight card (v1.2, BI-06).
    var summarizer: InsightSummarizer?

    /// The last model answer, with the facts it was asked about.
    @State private var modelSentence: (facts: InsightSummaryFacts, sentence: String?)?

    @State private var budgetForm: BudgetFormItem?
    @Environment(\.isAccessibilityTextSize) private var isAccessibilityTextSize

    /// The shown month is a pay period: "this period", not "this month" (PD-06).
    private var isPayPeriod: Bool { !model.periods.isCalendarMonth(model.month) }

    /// BI-02's figures for the card, in the UI language; nil when there is no summary to reword.
    private var summaryFacts: InsightSummaryFacts? {
        guard summarizer != nil, let analysis = model.overspend else { return nil }
        return InsightSummaryFacts(analysis, language: LedgerFormat.language, isPayPeriod: isPayPeriod)
    }

    private func sentence(for facts: InsightSummaryFacts?) -> String? {
        guard let facts else { return nil }
        if let modelSentence, modelSentence.facts == facts { return modelSentence.sentence }
        return summarizer?.cachedSentence(for: facts) ?? nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                masthead
                hero
                ScanEntryButtons(session: session, onManual: onManual)
                budgetSection
                if model.isEmpty {
                    emptyState
                } else {
                    topCategory
                }
                if let analysis = model.overspend, let onSeeAnalysis {
                    BudgetInsightCard(analysis: analysis, modelSentence: sentence(for: summaryFacts),
                                      onSeeAnalysis: onSeeAnalysis)
                }
                if !model.isEmpty { activity }
                if model.loadFailed {
                    Text("ledger.loadFailed").font(.caption).foregroundStyle(Theme.destructive)
                }
                if let onShowTokens {
                    Button(action: onShowTokens) { Image(systemName: "hammer") }
                        .buttonStyle(TextButtonStyle())
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(Text(verbatim: "Design system"))
                        .accessibilityIdentifier("debug.tokens")
                }
            }
            .screenInset()
            .padding(.top, Spacing.xs)
            .padding(.bottom, Spacing.l)
        }
        .background(Theme.groundLight.ignoresSafeArea())
        .task(id: summaryFacts) {
            // Template first; ask the model only for new facts, and drop the answer if they
            // change before it comes back (the task is cancelled).
            guard let facts = summaryFacts, let summarizer, summarizer.cachedSentence(for: facts) == nil else { return }
            let sentence = await summarizer.sentence(for: facts)
            guard !Task.isCancelled else { return }
            modelSentence = (facts, sentence)
        }
        .sheet(item: $budgetForm) { item in
            BudgetSheet(form: item.form)
                .presentationDetents([.large])
        }
    }

    // MARK: Masthead

    /// Edit budget, "kakeibo" over the month, and the alerts bell.
    private var masthead: some View {
        HStack(alignment: .top, spacing: 0) {
            Button { openBudgetSheet() } label: { Image(systemName: "slider.horizontal.3") }
                .buttonStyle(CircleButtonStyle())
                .disabled(!model.canEditBudget)
                .accessibilityLabel(Text("ledger.budget.button"))
                .accessibilityIdentifier("ledger.budget")
            VStack(spacing: 0) {
                Text(verbatim: "kakeibo")
                    .font(.system(.title2, design: .serif, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                MonthSwitcher(model: model, idPrefix: "ledger", isCompact: true)
            }
            .frame(maxWidth: .infinity)
            Button(action: onOpenAlertSettings) {
                Image(systemName: "bell")
                    .overlay(alignment: .topTrailing) {
                        if alertsOn {
                            Circle().fill(Theme.stamp).frame(width: 7, height: 7).offset(x: 2, y: -1)
                        }
                    }
            }
            .buttonStyle(CircleButtonStyle())
            .accessibilityLabel(Text("budget.alertSettings"))
            .accessibilityValue(Text(alertsOn ? "ledger.alerts.on" : "ledger.alerts.off"))
            .accessibilityIdentifier("ledger.alerts")
        }
        .ruledBelow()
    }

    // MARK: Hero

    /// "合計 TOTAL · 25 NOV – 24 DEC", the month's total, "4 receipts · Tax ¥259" and the gauge.
    private var hero: some View {
        VStack(spacing: 6) {
            heroLabel.eyebrow()
            HeroAmount(amount: model.summary.totalYen)
                .accessibilityIdentifier("ledger.total")
            AdaptiveStack(horizontalAlignment: .center, spacing: Spacing.xs) {
                Text("ledger.receipts \(model.summary.count)")
                    .accessibilityIdentifier("ledger.count")
                if !isAccessibilityTextSize {
                    Text(verbatim: "·").accessibilityHidden(true)
                }
                Text("ledger.tax \(LedgerFormat.yen(model.summary.taxYen))")
                    .accessibilityLabel(Text("ledger.tax \(LedgerFormat.spokenYen(model.summary.taxYen))"))
            }
            .font(.footnote)
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            // No budget: no gauge and no face, only the setup prompt below.
            if let budget = model.budgetSummary, budget.mood != nil {
                BudgetGauge(summary: budget, isCurrentMonth: model.canEditBudget, onEdit: openBudgetSheet)
                    .padding(.top, 6)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ledger.summary")
    }

    /// A pay period adds its dates. They are part of the month's own label, so not said twice.
    private var heroLabel: Text {
        guard isPayPeriod else { return Text("ledger.total.label") }
        let label = String(localized: "ledger.total.label")
        let dates = LedgerFormat.shortPeriodDates(model.periods.range(for: model.month))
        return Text(verbatim: "\(label) · \(dates)").accessibilityLabel(Text(verbatim: label))
    }

    // MARK: Top category

    /// "Groceries 食料品   ¥1,310 · 25%" over its share as a thin bar.
    @ViewBuilder private var topCategory: some View {
        if let top = model.summary.categories.first {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                AdaptiveStack(spacing: Spacing.xs) {
                    HStack(spacing: 6) {
                        Image(systemName: top.category.symbolName).foregroundStyle(top.category.color)
                        Text(verbatim: top.category.pairedLabel).foregroundStyle(Theme.text)
                    }
                    .font(.footnote.weight(.semibold))
                    Spacer(minLength: Spacing.xs)
                    Text(verbatim: "\(LedgerFormat.yen(top.totalYen)) · \(Int((top.share * 100).rounded()))%")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                .fixedSize(horizontal: false, vertical: true)
                ThinBar(fraction: top.share, color: top.category.color)
            }
            .padding(.bottom, Spacing.m)
            .ruledBelow()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: insightSpoken(top)))
            .accessibilityIdentifier("ledger.insight")
        }
    }

    private func insightSpoken(_ top: MonthSummary.CategoryTotal) -> String {
        let name = top.category.displayName(for: LedgerFormat.language)
        let percent = Int((top.share * 100).rounded())
        return String(localized: "ledger.insight.title \(name)") + ". "
            + String(localized: "ledger.insight.detail \(LedgerFormat.spokenYen(top.totalYen)) \(percent)")
    }

    // MARK: Budget (v1.1)

    /// Current month: a setup prompt, or the budget with Edit. Past months: the budget, view only.
    @ViewBuilder private var budgetSection: some View {
        if let budget = model.budgetSummary {
            if budget.budgetYen != nil {
                BudgetStrip(summary: budget, taxYen: model.summary.taxYen, isCurrentMonth: model.canEditBudget,
                            onEdit: openBudgetSheet)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("budget.card")
            } else if model.canEditBudget {
                budgetSetupPrompt
            }
        }
    }

    private var budgetSetupPrompt: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .top, spacing: Spacing.s) {
                Image(systemName: "chart.pie")
                    .font(.title3.weight(.medium))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Theme.accentTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(isPayPeriod ? "budget.cta.title.period" : "budget.cta.title")
                        .font(.headline).foregroundStyle(Theme.text)
                    Text(isPayPeriod ? "budget.cta.message.period" : "budget.cta.message")
                        .font(.footnote).foregroundStyle(Theme.secondaryText)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Button { openBudgetSheet() } label: {
                Text("budget.cta.button")
            }
            .buttonStyle(SecondaryButtonStyle(fullWidth: true))
            .accessibilityIdentifier("budget.cta.button")
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("budget.cta")
    }

    private func openBudgetSheet() {
        if let form = model.makeBudgetForm() { budgetForm = BudgetFormItem(form: form) }
    }

    // MARK: Activity

    private var activity: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            AdaptiveStack(spacing: Spacing.xs) {
                Text("ledger.activity")
                    .font(.sectionTitle)
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text("ledger.entries \(model.summary.count)")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
            ForEach(model.days, id: \.dayKey) { day in
                DaySection(day: day, onSelect: onSelect)
            }
        }
    }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: "doc.text.viewfinder")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 64, height: 64)
                .paperBox(fill: Theme.accentTint)
                .accessibilityHidden(true)
            Text("ledger.empty.title")
                .font(.sectionTitle)
                .foregroundStyle(Theme.text)
            Text(isPayPeriod ? "ledger.empty.message.period" : "ledger.empty.message")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Text("ledger.empty.footnote")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
                .padding(.top, 4)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.l)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ledger.empty")
    }
}

/// The month's total, large: a smaller ¥ before the digits in English, a smaller 円 after them
/// in Japanese. One text element; VoiceOver reads "5,198 yen" / "5,198円".
struct HeroAmount: View {
    let amount: Int
    @ScaledMetric(relativeTo: .largeTitle) private var digitsSize: CGFloat = 52
    @ScaledMetric(relativeTo: .largeTitle) private var symbolSize: CGFloat = 36

    var body: some View {
        // One attributed string with a font and color per part (Text `+` is deprecated in
        // iOS 26, and interpolating into Text would make it a String Catalog key).
        Text(styled)
            .tracking(-digitsSize * 0.03)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .accessibilityLabel(Text(verbatim: LedgerFormat.spokenYen(amount)))
    }

    private var styled: AttributedString {
        let (symbol, digits, symbolFirst) = Self.parts(of: amount)
        var symbolPart = AttributedString(symbol)
        symbolPart.font = .system(size: symbolSize, weight: .semibold, design: .serif)
        symbolPart.foregroundColor = Theme.secondaryText
        var digitsPart = AttributedString(digits)
        digitsPart.font = .system(size: digitsSize, weight: .semibold, design: .serif).monospacedDigit()
        digitsPart.foregroundColor = Theme.text
        return symbolFirst ? symbolPart + digitsPart : digitsPart + symbolPart
    }

    /// Splits "¥5,198", "-¥120" or "5,198円" into the symbol and the rest.
    static func parts(of amount: Int) -> (symbol: String, digits: String, symbolFirst: Bool) {
        let text = LedgerFormat.yen(amount)
        if text.hasSuffix("円") { return ("円", String(text.dropLast()), false) }
        guard let index = text.firstIndex(of: "¥") else { return ("", text, true) }
        let sign = String(text[..<index])
        return ("¥", sign + String(text[text.index(after: index)...]), true)
    }
}

/// The month and its era between previous and next buttons (no future months). A pay period
/// shows its name and dates ("December · 25 Nov – 24 Dec"). Shared by the ledger's masthead
/// (`isCompact`: small arrows and one line, the dates are over the total) and the Summary tab,
/// which show the same `LedgerModel` month.
/// Identifiers: `<prefix>.month`, `<prefix>.previous`, `<prefix>.next`.
struct MonthSwitcher: View {
    let model: LedgerModel
    let idPrefix: String
    var isCompact = false
    @Environment(\.isAccessibilityTextSize) private var isAccessibilityTextSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 274   // the masthead's on a 402 pt screen

    /// The compact title's month and era fit on one line.
    private var fitsOneLine: Bool { typeSize < .xLarge && width >= 265 }

    private var isPayPeriod: Bool { !model.periods.isCalendarMonth(model.month) }

    var body: some View {
        Group {
            if isAccessibilityTextSize {
                // Huge text: the month gets the full width, the arrows go below it.
                VStack(spacing: Spacing.xs) {
                    monthTitle.frame(maxWidth: .infinity)
                    HStack { previousButton; Spacer(); nextButton }
                }
            } else {
                HStack(spacing: 0) {
                    previousButton
                    Spacer(minLength: 0)
                    monthTitle
                    Spacer(minLength: 0)
                    nextButton
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// "January · 令和9年1月" in the masthead; elsewhere the title over the era. VoiceOver reads
    /// the full title and "令和9年1月 · Reiwa 9" in both.
    private var monthTitle: some View {
        Group {
            if isCompact {
                let layout = fitsOneLine
                    ? AnyLayout(HStackLayout(spacing: 4))
                    : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    name
                    if fitsOneLine { Text(verbatim: "·").accessibilityHidden(true) }
                    era
                }
                .padding(.bottom, fitsOneLine ? 0 : 6)
                .foregroundStyle(Theme.secondaryText)
            } else {
                VStack(spacing: 1) {
                    name
                    era.foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var name: some View {
        let title = isCompact && isPayPeriod ? LedgerFormat.periodName(model.month) : LedgerFormat.title(model.month, model.periods)
        return Text(verbatim: title)
            .font(isCompact ? .caption.weight(.medium) : .subheadline.weight(.semibold))
            .foregroundStyle(isCompact ? Theme.secondaryText : Theme.text)
            .accessibilityLabel(LedgerFormat.spokenTitle(model.month, model.periods))
            .accessibilityIdentifier("\(idPrefix).month")
    }

    private var era: some View {
        Text(verbatim: isCompact ? JapaneseEra.label(for: model.month) : LedgerFormat.eraSubtitle(model.month))
            .font(.caption)
            .accessibilityLabel(Text(verbatim: LedgerFormat.eraSubtitle(model.month)))
    }

    private var previousButton: some View {
        MonthButton(systemImage: "chevron.left", label: isPayPeriod ? "ledger.month.previous.period" : "ledger.month.previous", id: "\(idPrefix).previous", isPlain: isCompact) {
            model.showPrevious()
        }
    }

    private var nextButton: some View {
        // No future months: disabled on the current month.
        MonthButton(systemImage: "chevron.right", label: isPayPeriod ? "ledger.month.next.period" : "ledger.month.next", id: "\(idPrefix).next", isPlain: isCompact) {
            model.showNext()
        }
        .disabled(!model.canShowNext)
    }
}

/// Previous or next month, on the ledger and the Summary tab. Disabled: no future months.
struct MonthButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    let id: String
    /// Only the arrow, for the masthead.
    var isPlain = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: systemImage) }
            .buttonStyle(CircleButtonStyle(isPlain: isPlain))
            .accessibilityLabel(Text(label))
            .accessibilityIdentifier(id)
    }
}

/// One day: its date and subtotal over a dashed line, then its expenses between hairlines. Also used
/// by the filtered ledger.
struct DaySection: View {
    let day: DayGroup<Expense>
    let onSelect: (Expense) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AdaptiveStack {
                Text(verbatim: LedgerFormat.dayTitle(day.dayKey))
                Spacer(minLength: Spacing.xs)
                YenText(day.subtotalYen)
                    .monospacedDigit()
            }
            .eyebrow()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) { DashedLine() }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            ForEach(Array(day.items.enumerated()), id: \.element.id) { index, expense in
                if index > 0 { Hairline() }
                Button { onSelect(expense) } label: {
                    LedgerRow(expense: expense)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("ledger.row")
            }
        }
    }
}

/// Category stamp, store, "FamilyMart · Credit card · 6 items", amount.
private struct LedgerRow: View {
    let expense: Expense

    var body: some View {
        AdaptiveStack(spacing: Spacing.s) {
            CategoryBadge(category: expense.category)
            VStack(alignment: .leading, spacing: 1) {
                Group {
                    if expense.storeName.isEmpty {
                        Text("ledger.noStore").foregroundStyle(Theme.secondaryText)
                    } else {
                        Text(verbatim: expense.storeName).foregroundStyle(Theme.text)
                    }
                }
                .font(.bodyEmphasis)
                .lineLimit(2)
                details.font(.caption).foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            YenText(expense.totalYen)
                .font(.amount)
                .foregroundStyle(Theme.text)
        }
        .padding(.vertical, Spacing.s)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        // One element: "スターバックス, Starbucks, Dining out, Credit card, 1,078 yen, Thursday, November 5".
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenLabel))
    }

    private var spokenLabel: String {
        var parts: [String] = [expense.storeName.isEmpty ? String(localized: "ledger.noStore") : expense.storeName]
        if let english = expense.storeNameEn { parts.append(english) }
        parts.append(expense.category.displayName(for: LedgerFormat.language))
        parts.append(contentsOf: detailParts)
        parts.append(LedgerFormat.spokenYen(expense.totalYen))
        parts.append(LedgerFormat.spokenDay(expense.dayKey))
        return parts.joined(separator: ", ")
    }

    /// "FamilyMart · Credit card · 6 items", or the category when the store has no English name.
    private var details: Text {
        let first = expense.storeNameEn ?? expense.category.displayName(for: LedgerFormat.language)
        return Text(verbatim: ([first] + detailParts).joined(separator: " · "))
    }

    /// Payment, then the number of items or "Manual".
    private var detailParts: [String] {
        var parts = [expense.payment.shortLabel]
        if !expense.items.isEmpty {
            parts.append(String(localized: "ledger.items \(expense.items.count)"))
        } else if expense.source == .manual {
            parts.append(String(localized: "ledger.row.manual"))
        }
        return parts
    }
}

/// The budget form presented as a sheet.
struct BudgetFormItem: Identifiable {
    let id = UUID()
    let form: BudgetForm
}
