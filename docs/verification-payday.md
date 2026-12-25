# Kakeibo Payday Periods: release verification (PD-07)

Run on 2026-12-25 against `main` at `962b9a0` (PD-01 to PD-06) plus this branch. Everything ran on the Mac or the iOS Simulator (iPhone 17, iOS 26); nothing ran on a physical iPhone. What needs one is the owner's checklist in [`release-payday.md`](release-payday.md). This branch changes no app code: only tests, scripts and docs.

## Results

| Area | How | Result |
|---|---|---|
| Test plan, English, calendar mode | package tests; UI tests; accessibility audits (three runs) | 772 + 76 + 41 passed, 0 failed |
| Test plan, Japanese, calendar mode | package tests and `SmokeTests` in one run | 773 passed, 0 failed |
| `SmokeTests` on payday 25 | `TEST_RUNNER_KAKEIBO_PAYDAY=25`, English and Japanese | passed in both |
| Core and Store in other time zones | `TZ=America/Los_Angeles` and `TZ=Pacific/Kiritimati` `swift test` | Core 428, Store 274: all passed in each |
| Upgrade from v1.2 | `scripts/upgrade-check.sh 428d4ee` | same data, calendar mode (below) |
| Release script, with the app's clock moved | `PaydayVerificationTests` | passed, twice (below) |
| Screenshots | `ScreenshotTourTests`, payday card and period labels: ja and en, light and dark, default, XXXL and AX5 | 204 screenshots, looked through (below) |
| Offline | code, build and running app | no network use (below) |

Skipped tests are the opt-in ones (screenshot tour, photo picker, fixture writers, this release script), those that need Apple Intelligence, and, in Japanese, the UI tests that force English.

## Dates

| Rule | Checked by |
|---|---|
| The 1st by default | `startsWithCalendarMonths`, `startsOnTheFirstWithNothingToSave`; release script step 1 |
| A saved 25th after a relaunch is 25 Dec – 24 Jan | release script steps 4 and 6, on the store file |
| Weekends and holidays do not move the date | `fixedDates` (a Sunday, a substitute holiday, a bank holiday, Constitution Day, New Year's Day) |
| 31 Jan → 28 or 29 Feb → 31 Mar | `february` (2027 and 2028), `missingDatesPreviewTheLastDay` |
| Every expense counts exactly once | `contiguousOverTenYears` and `everySwitchStaysContiguous` (no gap or overlap, every payday), `readsByPeriodRange`, `exportsCountThePeriodAndTheYearsTwelvePeriods`; release script step 3 |

## Upgrade from v1.2

`428d4ee` is the last commit before Payday Periods, so it is v1.2 with its later fixes (B-14 to B-16). The script installs it with a populated store (`v3-store`) and a receipt photo, launches it, installs the current build over it and launches that. It now also compares the data before and after, and fails on any difference.

| | v1.2 | after the update |
|---|---|---|
| Expenses and items | 2 and 2, with a receipt number and a photo | the same, photo file kept |
| Budgets | October ¥100,000 (80% handled), November and December ¥180,000 (from the template) | the same |
| Template and alerts | ¥180,000 from November; October's 80% alert delivered | the same, nothing raised again |
| Pay cycle | — | no rows: calendar months |

The default v1.0 upgrade (`0a410e6`) was run again too: 3 expenses, 2 items and the photo are the same, with no budget and calendar months.

## Release script

`PaydayVerificationTests` runs these steps on a real store file, closing and reopening the app between them. The simulator always follows the Mac's clock, so `scripts/fake-clock.c` moves the app's own clock; the app code is unchanged, and midnight passes in real time.

1. **24 and 25 Nov:** a new install starts on calendar months. Add ¥100 on 24 November and ¥200 on 25 November.
2. **27 Nov:** set a ¥10,000 budget and add ¥8,500. November is at ¥8,800 and its 80% alert shows.
3. **Payday 25, mid-month:** the panel says the ¥10,000 budget moves to December (25 Nov – 24 Dec). After confirming, December is at ¥8,700 (87%) and **no alert shows**. November (1 – 24 Nov) has ¥100: together ¥8,800, so nothing is lost or counted twice.
4. **24 Dec, 23:59:15:** the reopened app still has the 25th. Left open, the ledger **moves to January (25 Dec – 24 Jan) at Tokyo midnight**, at ¥0.
5. **25 Dec:** set ¥10,000 and add ¥8,000: "80% of January's budget used".
6. **26 Dec:** reopened, the 25th and 25 Dec – 24 Jan are kept, and the alert is not shown again.
7. **Back to the 1st:** the budget moves to December 2026 and no alert shows. December has ¥8,000 and November ¥8,800, as in calendar months. The same after reopening.

To run it again, on a new simulator:

```
xcrun --sdk iphonesimulator clang -arch arm64 -mios-simulator-version-min=26.0 -dynamiclib \
  -o /tmp/fake-clock.dylib scripts/fake-clock.c
TEST_RUNNER_KAKEIBO_CLOCK_LIB=/tmp/fake-clock.dylib xcodebuild test -scheme Kakeibo \
  -destination 'id=<new simulator>' -only-test-configuration English \
  -only-testing:KakeiboUITests/PaydayVerificationTests
```

## Screenshots and accessibility

- The Settings card, its confirmation and failure panels, and the period labels on the ledger, budget, Summary, export, insight, analysis and review screens have no clipped or cut-off text in the screenshots.
- At AX5 the export screenshot shows only the top of the sheet; the choices are below it. The export sheet passes the accessibility audit in light and dark, and its choices are visible at the default size and XXXL.
- **Minor, not from this release:** on Summary at XXXL, the small tax amounts by rate wrap inside the amount ("¥12 / 7", "72 / 円"). That layout is the same as in v1.2.

## Offline

- **Code:** no network API in `App/` or the packages, and no remote Swift packages.
- **Build:** no `URLSession`, `Network`, socket or WebKit symbols in the Debug build. Only Apple frameworks are linked.
- **Unchanged since v1.2:** `App/PrivacyInfo.xcprivacy`, `Config/` and `App/InfoPlist.xcstrings`. No new permissions.
- **Running app:** its open connections were sampled every second through the release script and `PayCycleUITests` (265 samples, 12 launches): none.
- **Airplane mode itself** does not exist on the simulator, so it is step 2 of the owner's checklist.

## Not covered here (owner, on a real iPhone)

A TestFlight update over v1.2, airplane mode, iOS's own notification, an actual night with the app open, and VoiceOver by ear. No failures were found, so no follow-up issues were created; the tax line above is the one thing to consider for later.
