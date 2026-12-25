# Kakeibo Visual Refresh: Design & Implementation

Moved from Linear on 2026-12-25. `DAI-…` numbers are old Linear IDs. The design board (a ZIP attached to DAI-485) and the documents linked to linear.app below are still in Linear.

Release organization update: this visual refresh ships in v1.1. Issues DAI-485–DAI-491 are now in Kakeibo iOS v1.1 under the Visual Refresh milestone. The existing design board remains attached to DAI-485.

## Approved direction — 5 November 2026

Implement the modern Kakeibo screen board in native SwiftUI. This is a visual refresh, not a new finance feature release.

### Final button decision

**Solid green primary buttons (Scan, Save, principal confirmations); subtle soft-glass secondary buttons (Photo, Manual, secondary actions) in light mode.** Labels and icons remain fully opaque. Do not apply whole-view opacity. Dark-theme buttons retain the reviewed opaque styling. Destructive actions retain clear semantic styling; do not turn Delete green merely because the mockup uses the generic primary class.

### System appearance

Follow the iPhone system appearance automatically, including live changes. Do not force a color scheme or add an in-app theme override for this scope. The board's theme selector is a review tool, not a product setting.

Light: background #FFFFFF, secondary surface #F5F6F7, text #111815, secondary text #64706A, border #E8ECE9, primary green #174D37 with white labels. Secondary glass starting point: RGB(236,242,238) at 64% with subtle green border; native materials may differ, validate rendered contrast.

Dark: background #0B100D, surface #18201B, text #F2F6EF, secondary #A2B2A5, border #29392D, accent #C0E6A6 with #142C1C labels.

Use semantic asset tokens generated through `scripts/design-tokens.py` and add contrast pairs. Preserve category identity across modes. Honor Reduce Transparency with an opaque surface fallback and Increased Contrast. Never blur text or lower label opacity.

### Layout system

Retain approved modern Ledger: prominent total, clean activity rows, visible Scan / Photo / Manual actions, floating-style Ledger / Summary / Settings navigation. Use shared 24pt screen inset (adaptive 16–20pt on compact widths), 8/12/16/24 spacing steps, 20–22pt cards, 44pt minimum tap targets, scalable type and monospaced amount digits. Exact HTML font pixels are visual guidance, not fixed SwiftUI sizes. Stack complex rows at accessibility sizes.

Retain the original green folded-K logo; the mockup K glyph is a placeholder. Use existing branding assets attached to DAI-430. Provide an ivory reversed logo in dark appearance if shown. Don't rasterize UI or ship HTML.

### Screen coverage

* **Core:** Ledger, Monthly summary, Settings, Empty ledger.
* **Capture:** Scan entry/native camera, Photo import/native picker, Reading receipt, Review/check and save, Manual entry, Saved expense detail, Edit expense, Original receipt, CSV export.
* **States:** Camera permission denied, Read error, Duplicate warning, Discard confirmation, Delete confirmation, Save failure, Saved banner.
* **Planned v1.1:** Budget overview, Monthly budget setup, Budget alerts. Keep feature behavior and dependencies in the v1.1 plan; this project owns styling only.

Use native VisionKit camera, PhotosPicker, zoomable receipt view and iOS share sheet. Mockup sample receipt illustrations and preview buttons are not replacements for these APIs.

Restore all real requirements even where the board simplifies them: month previous/next with no future months; nine categories; confidence hints; editable amount, store/date/payment/category/tax/note; OCR disclosure; items, invoice and time where present; saved-photo zoom; duplicate actions View saved / Save anyway / Cancel; validation and rollback; language via iOS per-app settings; version/build and storage. Keep existing business rules.

Confirmation screens are state references; implement appropriate native/in-app presentation rather than navigating to a new root page for every state. Preserve drafts when cancelling overlays.

### Handoff and source of truth

The visual board and editable fragment will be attached to the foundation issue in this project. Download via Linear Resources; get_attachment format=url returns a fresh signed download URL. The board has illustrative data and preview-only interactions, not complete production behavior or verified accessibility. This written specification overrides mockup omissions and sample values.

* [Shared architecture](https://linear.app/blidir/document/kakeibo-product-and-architecture-382f050dc529) (Linear)
* [v1.0 plan](v1.0-design-and-technical-plan.md)
* [v1.1 plan](https://linear.app/blidir/document/kakeibo-ios-v11-budgets-and-alerts-56d1743f0cc8) (Linear)

No existing version issues are moved or duplicated. No v1.2 shared-household behavior is added.

### Implementation and acceptance

Inspect current main and repository instructions before coding; the earlier audit may be stale. One issue/branch/PR. Foundation first, screen groups next, cross-screen verification last. Include before/after evidence from actual native builds in light and dark, Japanese/English, compact iPhone and accessibility sizes. Test live system appearance changes, VoiceOver order, contrast against actual glass backgrounds and Reduce Transparency. Retain scan/review/save/edit/delete/export regression checks, migration and parser behavior. Final owner visual acceptance on device is required before calling the refresh complete; don't mark shipped based on mockups.

### Implementation issues

* DAI-485 — [UI-01] Build shared design system and automatic light/dark themes
* DAI-486 — [UI-02] Refresh Ledger, navigation and expense entry actions
* DAI-487 — [UI-03] Refresh scan, photo import and receipt reading states
* DAI-488 — [UI-04] Refresh review, manual entry, editing and confirmations
* DAI-489 — [UI-05] Refresh monthly summary, export and settings
* DAI-490 — [UI-06] Apply visual system to v1.1 budget screens
* DAI-491 — [UI-07] Verify visual consistency, accessibility and native regressions

The ZIP with the standalone board and editable source is attached to DAI-485. Open screen-board.html to review; it may load bundled viewer resources from the internet. The fragment is also included for exact source inspection. All mock data and preview-only interactions must be replaced by existing native app behavior.

UI-06 is blocked by the existing v1.1 budget setup, progress and integration issues. UI-07 verifies the core refresh; validate the same checklist again for UI-06 when the budget work becomes ready. No due dates or agent assignments have been set.
