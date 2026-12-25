import KakeiboCore
import KakeiboStore
import SwiftUI

/// "Month starts on" (月の開始日) in Settings › Preferences (PD-05): the day, how it works, and the
/// dates it gives. `PayCycleForm` holds the logic; `PayCyclePanel` confirms the change.
struct PayCycleCard: View {
    /// The Save button, for scrolling to it.
    static let saveID = "payCycle.save"

    @Bindable var form: PayCycleForm

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SettingsRow("payCycle.title", systemImage: "calendar", detail: Text("payCycle.detail")) {
                if !form.loadFailed {
                    CompactMenu(title: "payCycle.title", options: PayCycleForm.options, selection: $form.selection,
                                label: LedgerFormat.startDay, shortLabel: LedgerFormat.startDay)
                        .accessibilityIdentifier("payCycle.day")
                }
            }
            if form.loadFailed {
                Text("payCycle.loadFailed")
                    .font(.footnote)
                    .foregroundStyle(Theme.warningText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("payCycle.loadFailed")
            } else {
                Text("payCycle.rules")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Divider().overlay(Theme.divider)
                preview
                if form.hasChanges {
                    Button { form.requestSave() } label: { Text("payCycle.save") }
                        .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                        .accessibilityIdentifier("payCycle.save")
                        .id(Self.saveID)
                }
            }
        }
        .card(padding: Spacing.m)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("payCycle.card")
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(form.hasChanges ? "payCycle.preview.unsaved" : "payCycle.preview.current")
                .eyebrow(uppercase: false)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("payCycle.preview.title")
            ForEach(Array(form.preview.enumerated()), id: \.element.id) { index, period in
                PeriodLine(period: period, isCurrent: index == 0)
                    .accessibilityIdentifier("payCycle.preview.\(index)")
            }
        }
    }
}

/// "December  Wed 25 Nov – Thu 24 Dec". VoiceOver reads full dates.
private struct PeriodLine: View {
    let period: PayPeriod
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            AdaptiveStack(spacing: Spacing.xs) {
                Text(verbatim: LedgerFormat.periodName(period.month))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                if isCurrent { Tag("payCycle.preview.now") }
            }
            Text(verbatim: LedgerFormat.periodDates(period.range))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private var spoken: String {
        let dates = LedgerFormat.spokenPeriod(period.month, period.range)
        guard isCurrent else { return dates }
        return String(localized: "payCycle.preview.now") + (LedgerFormat.language == .ja ? "、" : ": ") + dates
    }
}

/// The confirmation or failure panel, over the whole screen. Empty when there is none.
struct PayCyclePanel: View {
    let form: PayCycleForm

    var body: some View {
        ZStack {
            switch form.panel {
            case .confirm(let plan):
                ConfirmPanel(
                    systemImage: "calendar",
                    title: "payCycle.confirm.title",
                    message: "payCycle.confirm.message",
                    confirmTitle: "payCycle.confirm.action",
                    keepTitle: "payCycle.confirm.cancel",
                    isPrincipal: true,
                    onConfirm: { form.confirm() },
                    onCancel: { form.closePanel() }
                ) {
                    summary(plan)
                }
            case .failed:
                FailurePanel(kind: .payCycle, summary: EmptyView(),
                             onRetry: { form.retry() }, onBack: { form.closePanel() })
            case nil:
                EmptyView()
            }
        }
    }

    private func summary(_ plan: PayCyclePlan) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 4) {
                Text("payCycle.confirm.period").eyebrow(uppercase: false)
                PeriodLine(period: plan.currentPeriod, isCurrent: false)
                    .accessibilityIdentifier("payCycle.confirm.period")
            }
            Divider().overlay(Theme.divider)
            budget(plan)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("payCycle.confirm.budget")
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }

    private func budget(_ plan: PayCyclePlan) -> Text {
        let period = LedgerFormat.periodName(plan.currentPeriod.month)
        switch plan.budget {
        case .none:
            return Text("payCycle.confirm.noBudget")
        case .moves(let yen):
            return Text("payCycle.confirm.moves \(LedgerFormat.yen(yen)) \(period)")
                .accessibilityLabel(Text("payCycle.confirm.moves \(LedgerFormat.spokenYen(yen)) \(period)"))
        case .applies(let yen):
            return Text("payCycle.confirm.applies \(LedgerFormat.yen(yen)) \(period)")
                .accessibilityLabel(Text("payCycle.confirm.applies \(LedgerFormat.spokenYen(yen)) \(period)"))
        }
    }
}
