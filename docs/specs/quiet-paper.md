# Quiet Paper

The look of Kakeibo from issue [#114](https://github.com/BliDir/kakeibo/issues/114): warm paper, ink text, thin rules and one vermilion stamp. It follows the owner's prototype `kakeibo_final_design_quiet_paper_action_tiles.html` (themes "Kinari" for light and "Ink Dark" for dark). The file is not in the repository, because its sample data names real places; the comparison images use made-up shops.

Budget math, alerts, storage and exports are unchanged.

## Screens

| Prototype | App | Comparison |
|---|---|---|
| Ledger | `LedgerView`, `BudgetGauge`, `BudgetStrip`, `ScanEntryButtons` | [light](../design/quiet-paper/ledger.png), [dark](../design/quiet-paper/ledger-dark.png) |
| Summary | `SummaryView` | [light](../design/quiet-paper/summary.png), [dark](../design/quiet-paper/summary-dark.png) |
| Settings | `SettingsView`, `PayCycleCard` | [image](../design/quiet-paper/settings.png) |
| Add expense | `ReviewView` (manual) | [image](../design/quiet-paper/add-expense.png) |
| Check and save, "1 to check" and "All clear" | `ReviewView` (scan) | [image](../design/quiet-paper/check-and-save.png) |
| Already saved? | `DuplicatePanel` | [image](../design/quiet-paper/already-saved.png) |
| Edit budget | `BudgetSheet` | [image](../design/quiet-paper/budget.png) |
| Export expenses | `ExportSheet` | [image](../design/quiet-paper/export.png) |
| Receipt | `ExpenseDetailView` | [image](../design/quiet-paper/receipt.png) |

Screens the prototype does not show (budget analysis, budget review, scan progress, errors, confirmations) use the same tokens and components.

## Rules

- **Color:** all values are in `scripts/design-tokens.py`, which also checks contrast. The Scan tile and bars use the stamp color; links and selected items use a darker one that is readable as text. Destructive actions and "over budget" have their own red.
- **Type:** the system serif (New York, with a Mincho face for Japanese) for titles and yen amounts, the system font for the rest. Every size follows Dynamic Type.
- **Action tiles:** Scan (stamp, OCR), Photo (LIB), Manual (KEY), in that order. The codes are decoration and VoiceOver skips them. Each tile opens its flow over the ledger, so the shown period does not change.
- **Large text:** the strip stacks from the XXL text size, and tiles, category tiles and rows at the accessibility sizes.

### Spending face

The prototype has no face; it is designed from the issue's rules. It sits beside the gauge. [Image](../design/quiet-paper/spending-face.png).

| Spent, compared in whole yen | Face | Status text |
|---|---|---|
| Below 80% of the budget | Happy | "3% used" |
| 80% up to and including 100% | Worried | "86% used · close to budget"; at exactly 100%, "100% used · nothing left" |
| Above 100% | Frustrated | "103% used · over budget" |
| No budget | No face, gauge or strip | The "Set a monthly budget" card |

The rule is `SpendingMood` (Core), tested at each boundary. The state is always in words too, on screen and for VoiceOver.

## Intentional differences from the prototype

| Prototype | App | Why |
|---|---|---|
| Custom dock | Native iOS tab bar, tinted | Standard behavior and accessibility |
| Add and Check are sheets that a tap outside closes | Full-screen covers | An accidental tap would lose the draft |
| Tax rate buttons fill in the tax | The 8% and 10% tax fields stay | Tax worked out from a rate would be recorded as if it were on the receipt |
| Percent with one decimal | Whole percent | Same figure as the alerts and existing budget math |
| Less spending than last month in red | Green when lower, amber when higher | Red would read as a warning |
| Summary shows 4 categories | Every category | Nothing hidden from the total |
| Delete in the receipt's header | Edit in the header, Delete at the bottom, with a confirmation | Harder to delete by mistake |
| "Enter an amount to save" on the button | "Save", with the reason above it | The button keeps its name |
| Next period can be opened | Disabled | The app has no future periods |
| No unset budget, past period, insight or privacy information | Kept, in the new style | Needed by existing features |
| Weekly amount with no explanation | Explained in the VoiceOver label | Same figure as before |
| Faint grey labels and some category colors | Darker | At least 4.5:1 for text and 3:1 for symbols |
