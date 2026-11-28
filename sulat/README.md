# Sulat — Personal Journal & Self-Reflection
A journal that doesn’t just remember your story, but helps you understand it.

A private, minimalist native Apple journal for personal reflection, emotional understanding and growth, with intelligence supporting the experience quietly in the background. One-time purchase, no recurring subscription. The baseline describes a documentation-first project. Inspection on 2026-11-28 found an existing Hello World Xcode template alongside these planning documents; That template predates the M1 foundation described below.

## Current checkout and next step
**M8 is complete for the approved Simulator-only scope (2026-12-05).** Generic Home/Lock widgets and foreground Write/Choose Emotion shortcuts are implemented. Verified: 143 functional tests, six capture UI cases on each of iOS 17 and 26.4, native widget gallery/placement/tap checks, theme/appearance checks and unsigned Release. See [M8_IMPLEMENTATION](docs/M8_IMPLEMENTATION.md) for exact evidence. Physical-device integration checks and M7's spare-device security/restore gates remain open; the owner's phone was not updated. iCloud and AI are deferred. M9 has not started and requires separate approval.

First-use update (2026-12-05): new journals encrypt automatically, with three welcome screens and recovery setup available later through Today/Settings. A persistent loss-risk reminder appears above Start journaling. Portable backup/readable export still require verified Security & recovery; existing journals and incomplete recovery setup keep their established gates. See [DEVELOPMENT](docs/DEVELOPMENT.md) and [SECURITY](docs/SECURITY.md) for evidence and device-key-loss limits. Installed on the phone and iOS 17 Simulator on 2026-12-05; phone launch awaits device unlock.

Today UI follow-up (2026-12-05): custom labeled mood faces and a separate writing/template card are implemented. Functional checks and iOS 17 build pass; the revised screen has an open XXXL native contrast-audit finding. See [DEVELOPMENT](docs/DEVELOPMENT.md) for exact evidence and limits. Installed on the phone and iOS 17 Simulator on 2026-12-05.

M7 security/recovery, app lock, encrypted backup/restore, readable exports and local deletion remain available through Settings. Existing journals remain compatible; no automatic owner-library security migration is performed.

The Git root is `/Users/khenshi/Documents/code/sulat/sulat`, containing `sulat.xcodeproj` and the nested `sulat/` source/documentation directory. Preserve this layout and existing uncommitted changes until an approved implementation plan requires otherwise. Do not copy or regenerate the starter kit over this checkout.

M1 execution was approved with “proceed” on 2026-11-28. The existing project now provides four native tabs, onboarding, Settings and five persistent color themes with independent System/Light/Dark appearance. M2 provides encrypted local text journaling with verified recovery-code enrollment, drafts, search, categories/tags and favorites. M3 adds emotions/activities and guided/custom templates. The owner-requested revision unifies emotion logs and journals: five emoji on Today save editable text-free entries directly into Journal. M7 now provides explicit security setup, app lock, protected entries, encrypted backup/restore, readable exports and safe local deletion. iCloud sync is deferred. See M2_IMPLEMENTATION for completed checks and pre-release limits.

Open `../sulat.xcodeproj` from this directory. No external package or signing team is required for the documented simulator checks. See `docs/M1_IMPLEMENTATION.md` for results and open gates, and `docs/DEVELOPMENT.md` for exact commands.

## Documentation
- `AGENTS.md`: mandatory agent workflow and conventions.
- `docs/PRODUCT.md`: product vision and scope.
- `docs/REQUIREMENTS.md`: functional requirements.
- `docs/ARCHITECTURE.md`: proposed native architecture.
- `docs/DATA_MODELS.md`: conceptual persistence design.
- `docs/DESIGN_SYSTEM.md`: themes, native typography and UI rules.
- `docs/SECURITY.md`: privacy and security requirements.
- `docs/ROADMAP.md`: milestone sequence and acceptance gates.
- `docs/DEVELOPMENT.md`: environment and verification workflow.
- `docs/DECISIONS.md`: approved requirements and open technical decisions.
- `docs/M0_VALIDATION.md`: dated evidence, feasibility, constraints and risks.
- `docs/M1_PLAN.md`: proposed implementation sequence, dependencies and acceptance criteria.

- `docs/M1_IMPLEMENTATION.md`: delivered foundation, verification and remaining gates.

Status: M1 accepted under its amended local-first scope; M2–M4 implemented against approved local-first scopes. M5 Memories/Insights is ready for review: light/dark and scrolled accessibility checks pass with two owner-approved, fully offscreen test exceptions. See docs/M5_IMPLEMENTATION.md for scoped evidence and remaining manual/device QA. Physical media, cloud/full restore and security release gates remain. M6_PLAN was approved on 2026-12-01; features are implemented and scoped verification passes, including the owner-approved two-viewport audit. M6 is ready for owner review; see docs/M6_IMPLEMENTATION.md for results and remaining manual/device gates.

- `docs/M2_PLAN.md`: approved encrypted local journaling scope and acceptance gates.
- `docs/M2_IMPLEMENTATION.md`: implementation status and verification evidence.

- `docs/M3_PLAN.md`: approved mood/emotion/activity and template milestone, with compatibility, relationship and acceptance gates.

- `docs/M3_IMPLEMENTATION.md`: delivered mood/templates behavior and verification status.

- `docs/UNIFIED_JOURNAL.md`: current unified emotion/journal behavior, compatibility migration and verification, superseding the earlier separate mood-history UI.

- `docs/M4_PLAN.md`: approved attachment scope, encrypted lifecycle, limits and acceptance gates.

2026-11-30: M4_PLAN approved with “proceed”. Encrypted local attachments are implemented and simulator-verified; see docs/M4_IMPLEMENTATION.md for results and deferred physical checks. M5 was subsequently approved; see the current M5 status below.

- `docs/M4_IMPLEMENTATION.md`: attachment implementation, recorded verification and remaining acceptance work.

- `docs/M5_PLAN.md`: approved Memories/Insights, calendar/streak rules and optional location/map privacy decisions.

2026-11-30: owner requested M5 preparation. Planning documentation only; no M5 feature code or new runtime tests.

M5 execution (2026-11-30): owner approved M5_PLAN with “proceed”. Memories/Insights, encrypted milestone/location metadata and optional maps/streaks are implemented; verified scope and remaining release gates are recorded in docs/M5_IMPLEMENTATION.md. M6 was subsequently approved; see M6_IMPLEMENTATION.

- `docs/M6_PLAN.md`: approved Daily Reflections, encrypted repetition history, generic notification privacy, seven-day calendar rotation and scoped acceptance criteria.

- `docs/M6_IMPLEMENTATION.md`: approved Daily Reflections/reminders implementation, exact verification evidence and remaining native/device checks. M7’s approved local implementation is complete; see M7_IMPLEMENTATION for evidence and open release gates.

- `docs/M7_PLAN.md`: prepared local security, protected-entry/recovery migration, encrypted backup/restore and PDF/Markdown/text export plan. At the owner's request, iCloud sync is deferred. M7 was subsequently approved and its local implementation is complete; see docs/M7_IMPLEMENTATION.md. Existing encrypted iPhone-backup consent remains unchanged.

- `docs/M7_IMPLEMENTATION.md`: approved local-only M7 checkpoint progress. Native phone lock/protection/Files/restore and physical protected-data checks pass, along with scoped data/UI/accessibility/Release verification. App lock, protected-entry editing, encrypted backup/replacement restore, readable export and restart-safe deletion are implemented and scoped verification is complete. No owner-library security migration has been performed.

- `docs/M8_PLAN.md`: proposed widgets/App Intents/Siri/Shortcuts scope, foreground capture/privacy decisions, current Apple platform findings, signing/isolation gates and acceptance criteria. Simulator-scoped implementation is complete; see M8_IMPLEMENTATION for evidence and deferred physical release gates.
