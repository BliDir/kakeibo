# Kakeibo: Product & Architecture

Moved from Linear on 2026-12-25. The release statuses below are as last written in Linear on 2026-11-06.

## Purpose and document ownership

Kakeibo turns Japanese receipt photos into a household ledger, privately on the iPhone. Primary users are households in Japan and foreign residents using Japanese and English.

This document is the shared reference across releases; each release has its own plan in this folder. Documentation lives in this repository. Update this document after a release ships, with the release date and verified behavior. Do not treat planned functionality as shipped.

### Baseline from the v1.0 plan

The baseline below summarizes the existing design plan, not a fresh code audit or confirmation that v1.0 has shipped.

Scan → on-device OCR/extraction → review/correct → save locally. Browse monthly expenses, category totals, retain receipt photos, and export CSV. No login, server, analytics or bank connection.

[Full v1.0 release plan](v1.0-design-and-technical-plan.md)

### Architecture

Native SwiftUI, iPhone, iOS 26+. App depends on KakeiboScan and KakeiboStore, both depending on Foundation-only KakeiboCore.

* Core: domain models, parsing/normalization, date and money rules, summaries, CSV. New budget calculations belong here.
* Scan: VisionKit capture, Vision OCR, optional Foundation Models refinement.
* Store: SwiftData with versioned schema/migration, repository access, local JPEG photos.
* App: screens, navigation, localized UI, dependency wiring; notification integration belongs in the app/platform layer.

Money uses whole-yen Int values. Ledger dayKey uses yyyy-MM-dd in Asia/Tokyo. Keep calendar arithmetic separate from elapsed-hour calculations.

Existing repository instructions and code take precedence for actual symbols and commands; report discrepancies before changing the plan.

### Privacy and accessibility

Processing and data remain on device. Normal OS backups may contain app data. No tracking or collected data. Budget alerts will be local and optional, not server push. Avoid amounts or merchant names in lock-screen messages by default.

Japanese and English UI, VoiceOver, Dynamic Type, and light/dark appearance are required. Preserve the original green K identity; dark surfaces need a high-contrast reversed logo rather than dark lettering.

### Look

[Quiet Paper](quiet-paper.md) (issue #114) sets the look of every screen and replaces the green [visual refresh](visual-refresh.md).

### Release index

* v1.0: existing scan-to-ledger release plan above. Preserve as the release reference.
* v1.1: [Budgets & Alerts release plan and task index](v1.1-budgets-and-alerts.md). Planned, not shipped.
  The earlier v1.0 roadmap is historical intent. The v1.1 release document defines the narrowed scope: overall monthly budgets, weekly guidance and threshold alerts only.
* v1.2: [Budget Insights spec](v1.2-budget-insights.md). On-device only, no login. Planned, not shipped.
* v2.0: [Shared Household plan](v2.0-shared-household.md). Login, backend (Supabase candidate) and sync. Planned, not shipped.

### Implementation and documentation workflow

One GitHub issue per branch/PR (naming in `CLAUDE.md`). Keep shared architecture here and release-specific requirements in release documents. Issues link to the release plan and carry testable acceptance criteria and dependencies. When shipping, update this document's baseline and release index, retaining the historical release plans.

Baseline test commands from the v1.0 plan: `swift test --package-path Packages/KakeiboCore`; `xcodebuild test -scheme Kakeibo -destination 'platform=iOS Simulator,name=iPhone 17'`. Verify availability in the checkout.
