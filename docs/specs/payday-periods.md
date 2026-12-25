# Kakeibo iOS: Payday Periods spec

This file is the source of truth for the spec. It was moved from Linear on 2026-12-25.

## Purpose

Many households in Japan plan money from payday (給料日) to payday, not from the 1st. The user enters a payday, and Kakeibo counts each "month" as a **pay period**: from payday to the day before the next payday. The whole app follows it.

Everything stays on device. No network, no API, nothing from the v2.0 Supabase work. With "1st of the month" selected (the default), the app behaves exactly as v1.2.

Builds on v1.1 Budgets & Alerts and v1.2 Budget Insights.

## Decisions

| Topic | Decision |
| -- | -- |
| Scope | Whole app: ledger, summary, budget, alerts, insights, budget review, export |
| Weekend or holiday payday | The start date does not move |
| Name of a period | The month it ends in: 25 Nov – 24 Dec is the December period (12月分) |
| Default | "1st of the month" (calendar months), identical to v1.2 |
| Network | None |

## Pay cycle setting

Settings › **Month starts on**:

* A day from 1 to 31, or **Last day of the month** (月末). The default is the 1st, on install and on upgrade. Selecting the 1st restores calendar months.
* A day past the end of a short month means that month's last day, for that month only (31: Jan 31, Feb 28 or 29, Mar 31).

The setting explains that missing dates use the last day of that month, and that weekends and holidays keep their dates.

## Period rules

### Period dates

* Period **M** (named after month M) starts on the chosen day in month S, where S = M for day 1, otherwise S = the month before M.
* Start dates are fixed: weekends and holidays never move them. If month S does not have the chosen day, the period starts on that month's last day.
* Each period ends the day before the next period starts. Periods never overlap or leave gaps.

Examples with payday 25:

| Period | Dates | Note |
| -- | -- | -- |
| November 2026 (11月分) | Sun 25 Oct – Tue 24 Nov | Starts on a Sunday |
| December 2026 (12月分) | Wed 25 Nov – Thu 24 Dec |  |
| January 2027 (1月分) | Fri 25 Dec – Sun 24 Jan |  |
| May 2027 (5月分) | Sun 25 Apr – Mon 24 May | Starts on a Sunday |

Other cases: payday "last day" in January 2027 starts on Sun 31 Jan. Payday 31 in December 2026 starts on Thu 31 Dec (a bank holiday). Payday 22 in March 2027 starts on Mon 22 Mar (a substitute holiday). Payday 31 in February 2027 starts on Sun 28 Feb, and in February 2028 on Tue 29 Feb.

### The current period

The current period is the one containing today (Asia/Tokyo). The month switcher never goes past it, as today.

## Changing the setting

The pay cycle is stored as a list of changes, each with the first period it applies to. Past periods keep the dates they had, so a payday change after a job change does not move old history.

When the user saves a new setting on day D:

1. The new setting applies from **K**, the period containing D under the new setting.
2. The period before K keeps its start date and ends the day before K starts. It may be shorter or longer than usual (a transition period).
3. If that would leave the period before K with less than 1 day, the new setting applies from the period after K instead, and the old setting covers today.
4. **Budget:** the current period's budget amount moves to K if K has a different name. Thresholds K has already reached are marked handled, so switching never fires an alert. Handled thresholds and pending alerts for any period after K are cleared.
   * A budget the user removed stays removed in K. If the current period has neither a budget nor a removal, the future-month template applies to K when it is due.
   * When K has an earlier name than the current period (switching back), the current period has not started yet under the new setting, so its budget record is deleted, and a template that would start later than the period after K starts there instead. Switching back on the same day therefore leaves budgets, handled thresholds and the template as they were.
5. All of this is one save. A failed save changes nothing.

Before saving, a confirmation panel shows the new current period's dates and where the budget goes, for example: "Your ¥180,000 budget moves to the December period (25 Nov – 24 Dec)." Without a budget it says that none moves. Confirm saves only what the panel showed: if the day has changed since, the panel shows the new dates and asks again.

## Effect on each area

All math stays in KakeiboCore and takes a period (start and end day) instead of a calendar month. Calendar mode passes calendar months, so existing results do not change.

* **Ledger and summary:** show the period's expenses (by `dayKey`, start to end inclusive). The month switcher shows the name and the dates. Tokyo midnight refresh moves to a new period on its start day.
* **Budget (B-01, B-05):** one budget per period, stored under the period's name key (`yyyy-MM`), so the existing `BudgetMonth` rows keep working. The template applies from the next period. The weekly amount works on weeks from Monday, clipped to the period's end.
* **Alerts (B-03, B-07):** only the current period raises 80% and 100% alerts. Request IDs stay `budget-<yyyy-MM>-<80|100>` using the period's name.
* **Insights (BI-01 to BI-03):** "days in month" becomes days in the period, and "day 5" becomes the period's 5th day. Baselines use the last 3 periods with expenses. Periods whose length differs from the analysed period by more than 7 days are left out of baselines and the suggested budget (this never happens in calendar mode). They are skipped like empty periods, so an earlier comparable period takes their place.
* **History reads:** "the 12 months before" becomes the 12 periods before.
* **Export:** "This period" exports the period (file `kakeibo-yyyy-MM.csv` with the period's name). "Full year" exports the 12 periods named in that year. Columns are unchanged.
* **Notifications:** copy stays generic. A tap opens the current period.

## Screens and wording

* Month switcher, period mode: "December · 25 Nov – 24 Dec" / 「12月分 · 11/25〜12/24」. Calendar mode is unchanged. A period whose dates are exactly a calendar month, such as one from before the payday was set, keeps the calendar wording. The transition period before a change shows its dates.
* Budget card, analysis, budget review and export say "this period" / 「今期」 in period mode, and "this month" / 「今月」 in calendar mode.
* Settings › Preferences, **Month starts on** (月の開始日): days 1–31 and Last day (月末), the missing-date and weekend explanation, and a preview of the current and the next 2 periods with weekdays.
* All strings in `Localizable.xcstrings` with `ja` and `en`. VoiceOver reads full dates ("25 November to 24 December"). Dynamic Type up to AX5.

## Storage

* New SwiftData schema `KakeiboSchemaV4` with `PayCycleChange` (first period key, mode, payday). No rows means calendar mode. Migration V3 → V4 adds no rows, and a `v3-store` fixture is added as CLAUDE.md describes.
* Stored in SwiftData, not UserDefaults, so a setting change and its budget move are one save, protected and backed up with the ledger.
* Expenses are not changed. Periods are derived from `dayKey`, so switching back to "1st of the month" restores calendar months exactly.

## Privacy

No new data collection, no network, no new required-reason APIs. The privacy manifest stays as it is.

## Open questions

* For an early payday (for example the 5th), "the month it ends in" names a period that is mostly in the month before. The dates are always shown next to the name. Revisit if this confuses testers.
* A one-time date change for a single period (company pays early in December) is out of scope for now.

## Out of scope

Per-period manual dates, a "move later" rule, multiple incomes or paydays, bonuses, salary amounts, bank data, cloud sync, and anything Supabase.

## Task index

* M1 Period rules: PD-01 business-day calendar ([#95](https://github.com/BliDir/kakeibo/issues/95), closed: not needed with fixed start dates), PD-02 pay cycle and period dates ([#96](https://github.com/BliDir/kakeibo/issues/96)), PD-03 period-aware budget, alert and insight math ([#97](https://github.com/BliDir/kakeibo/issues/97)).
* M2 Period experience: PD-04 storage, switching and wiring ([#98](https://github.com/BliDir/kakeibo/issues/98)), then in parallel PD-05 Settings pay cycle card ([#99](https://github.com/BliDir/kakeibo/issues/99)) and PD-06 period labels across screens and export ([#100](https://github.com/BliDir/kakeibo/issues/100)).
* M3 Release verification: PD-07 ([#101](https://github.com/BliDir/kakeibo/issues/101)).

The backlog item BI-09 (monthly reflection, [#88](https://github.com/BliDir/kakeibo/issues/88)) should follow periods when it is built.
