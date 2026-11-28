# Roadmap
Status (2026-12-05): M1–M8 local implementation is delivered. M8 is complete under the owner-approved Simulator-only amendment; see M8_IMPLEMENTATION for exact automated/native evidence. Physical phone integration and M7 spare-device/destructive/full-device-restore gates remain deferred release checks. iCloud and AI remain deferred; M9–M11 are unapproved. Dated notes below are historical.

| Milestone | Scope | Acceptance gate |
|---|---|---|
| M0 | Planning, environment, architecture, schema, security/sync/media feasibility, deployment target | Document evidence, unresolved risks and approved plan; no production feature code |
| M1 | Xcode project, navigation, themes, native typography, persistence foundation, dependencies, onboarding/settings shell, tests | Builds; theme persistence and light/dark work; persistence smoke test |
| M2 | Journal CRUD, drafts, timeline, search, tags/categories/favorites | Offline CRUD and draft recovery tests; no empty accidental saves |
| M3 | Unified emotion/journal entries, emotions, activities, guided/custom templates | Immediate emoji entries; optional emotion in writing; no duplicate analytics; template tests |
| M4 | All attachment types, file lifecycle | Import/preview/delete tests, large media and cancellation handling |
| M5 | Memories, map, recaps, insights, streaks | Correct aggregation, missing data, privacy and date-boundary tests |
| M6 | Daily Reflections, local message library, rules, schedules | Permission, reschedule, deduplication, privacy and fallback tests |
| M7 | Local security, recovery/backup and exports; iCloud sync deferred by owner | Approved M7_PLAN; lock/key separation, migration, restore and export proven on appropriate devices; sync not counted as completed |
| M8 | Widgets, App Intents, Siri/Shortcuts | Quick actions and privacy verified |
| M9 | QA, accessibility, performance, TestFlight, App Store | Core release gates met; no unresolved critical data/security issues |
| M10 | Optional on-device AI | Consent, compatibility, fallback, safe output and no external API cost |
| M11 | iPad, Mac, Watch expansion | Platform-specific acceptance criteria defined before work |

Release: v1.0 after M9; AI later; no subscriptions. Timelines not committed until environment and complexity are assessed. Each milestone must include build/test evidence and documentation updates.

## M0 handoff and dependency clarification

Read M0_VALIDATION, M1_PLAN and the proposed-decision table in DECISIONS. The existing Xcode template predates this review and is not evidence of approved M1 implementation. No code was scaffolded or changed in M0.

M1 acceptance is expanded in M1_PLAN, subject to owner approval: reuse/adapt project, local-only persistence, versioned-store durability and failure tests, accessible persistent themes, onboarding/settings shell and explicit limits. Encryption/recovery and sync feasibility must precede production schema commitment; if the owner defers prototypes, record partial foundation status instead of marking untested persistence/security complete. M2–M6 depend on the model/date/privacy/file/notification proposals being approved; M7 retains complete sync/security/export implementation. No milestone or release scope is removed by these proposals.


## M1 actual disposition

M1_IMPLEMENTATION records the delivered native shell, preferences, tests and outstanding gates. No production journal schema or key lifecycle was committed. This is a partial M1 foundation, not a pass for all M1 acceptance conditions. Completing physical-device/cloud validation does not itself authorize M2.

Current verification is not fully green: eight individual checks passed across recorded runs; the protected-file probe remains failing on simulator. No test assertion was bypassed. See DEVELOPMENT for exact results.

Physical validation update: all seven unit/prototype tests now pass on iPhone 14 Pro Max (iOS 27.0), including the formerly failing staged-file protection metadata check. This supersedes the physical-device blocker, while the simulator-only failure and untested recovery/sync gates remain documented. Full M1 acceptance is still open.

Latest physical test status: **9 tests passed** (7 unit/prototype + 2 UI, separate runs). Onboarding, appearance persistence, native navigation, large text/accessibility and file-protection metadata are verified on the paired iPhone. Full M1 remains open for the production schema/recovery/sync/minimum-OS gates; no M2 work is authorized by this test success.

2026-11-29 follow-up: three additional synthetic Keychain/recovery tests pass (twelve individual physical checks across focused runs). Device authentication plus recovery code is now owner-approved. Optional sync validation is blocked by no paid membership; minimum-iOS runtime acquisition is underway. M1’s full gate remains open, and M2 has not started.

Minimum-version follow-up: five foundation and two UI checks pass on iOS 17.0 across focused runs; paired-iPhone UI regression and Release build also pass after the theme-picker container fix. The original expanded M1 cloud/recovery/schema boundary still prevents full acceptance. M1_PLAN contains a proposed local-first amendment, explicitly unapproved. M2 has not started.

Owner approval (2026-11-29): amended local-first M1 handoff accepted; M1 complete under that scope. CloudKit/full restore remain M7 pre-release gates. Preparation of M2_PLAN authorized; M2 implementation pending separate approval. No source implementation or additional tests were run for this documentation-only acceptance update.

M2 implementation approved by owner on 2026-11-29. Encrypted local journaling is under implementation/verification; see M2_IMPLEMENTATION. Backup inclusion was separately approved. M3 remains unauthorized.

M2 local-first implementation completed on 2026-11-29; ready for owner review. Encrypted journal/recovery, drafts, timeline/search/metadata and deliberate deletion are delivered with simulator/iPhone evidence in M2_IMPLEMENTATION. Deferred release security/sync/restore gates remain mandatory. Stop before M3 until explicitly approved.

M3 planning follow-up (2026-11-29): owner said “proceed” after M2. Prepared M3_PLAN with concrete mood linking/draft/deletion and template-snapshot proposals. Await explicit approval of that plan before M3 feature code.

M3 execution approval (2026-11-29): owner approved M3_PLAN including its link/draft/deletion/template semantics. Implementation evidence is in M3_IMPLEMENTATION. M4 remains unauthorized.

M3 completion (2026-11-29): local mood/emotion/activity and guided/custom templates delivered. 37 physical unit/security tests, 26 simulator data tests, new UI scenarios and XXXL audits pass in the documented runs. Release/resource checks pass. Stop before M4 pending separate plan approval; release security/sync/restore gates remain mandatory.

Owner-requested M3 revision completed (2026-11-29): emotion logs and journals are unified. Five emoji on Today create timestamped text-free entries, with optional emotion selection in the common editor. Existing logs are preserved through the documented atomic conversion. 42 physical unit/security tests, 31 simulator data tests, functional/UI regression and large-text checks pass; Release passes. See UNIFIED_JOURNAL. M4 remains unauthorized/not started.

2026-11-30: owner requested continued building. M4_PLAN prepared for all attachment types and encrypted file lifecycle. Proposed limits, retention and link policies require plan approval; no M4 production code has started.

2026-11-30 execution: owner approved M4_PLAN with “proceed”. Local attachment implementation/verification started; see M4_IMPLEMENTATION. M5 remains unapproved.

M4 handoff (2026-11-30): local attachment implementation delivered with 48 simulator data tests, five attachment UI scenarios, existing regressions and Release evidence in M4_IMPLEMENTATION/DEVELOPMENT. Remaining physical media UI checks were deferred by owner; release gates remain. Stop before M5; its scoped plan needs separate approval before implementation.

M5 planning (2026-11-30): M5_PLAN prepared at owner request. Unified entry counts/streaks, civil-day/day-weighted summaries, hidden-by-default optional streaks and coarse opt-in locations/map-service consent are proposals awaiting explicit approval. No M5 feature code has started.


M5 execution approval (2026-11-30): owner approved M5_PLAN with “proceed”, including all six proposed product/privacy decisions. M5 implementation and verification are in progress; see M5_IMPLEMENTATION. Stop before M6. Physical permission/media, full restore, authentication and sync release gates remain separate.

M5 handoff checkpoint (2026-11-30): features implemented; 63 simulator data tests, fourteen existing UI regressions, four M5 functional flows and three focused native permission/editor scenarios pass in documented runs. The new XXXL audit still has two contrast findings; M5 acceptance remains open. See M5_IMPLEMENTATION for native/manual release limits. M6 remains unapproved and unstarted.

M5 accessibility follow-up (2026-11-30): original overview findings resolved; light/dark XXXL audits, editor continuity, counts/streaks, five foundation tests and Release pass in scoped runs. Additional expanded/scrolled offscreen audit findings remain strict and under owner review; no exception applied. M5 acceptance remains open for that decision and documented release limits. M6 remains unstarted.

M5 approved audit handoff (2026-11-30): owner approved the two fully offscreen contrast exceptions with “proceed”. The guarded test handler is applied and verified. Five foundation tests, light/dark unfiltered overview audits, the expanded/scrolled audit and Release pass in the final scoped runs; see M5_IMPLEMENTATION. M5 is ready for owner review with documented manual/device pre-release gates. No automatic M6 work is authorized.

M6 planning (2026-11-30): owner requested the next milestone after M5. M6_PLAN now specifies Daily Reflections, original messages, private in-app rule personalization and configurable local reminders. Proposed defaults/privacy, seven-day repeating rotation (revising the unapproved P11 topology), four nominal daily slots, 48 pending budget and encrypted bounded history require plan approval. No M6 feature implementation, notification permission/delivery experiment or new runtime test has started. M5 manual/device gates remain; M7 is untouched.

M6 execution approval (2026-12-01): owner approved M6_PLAN with “proceed”, including generic OS payloads, private in-app personalization, seven-day repeating fallback and the bounded delivery/history policies. M6_IMPLEMENTATION records in-progress evidence. M7 remains unapproved/unstarted; prior manual/device gates remain.

M6 verification checkpoint (2026-12-01): 77 data tests, native reminder delivery/tap/editor preservation/cleanup, functional UI regressions and reflection light/dark XXXL checks pass in scoped runs. Today initial/scrolled audit findings remain strict and failing; the concrete viewport-verification proposal in M6_IMPLEMENTATION requires owner approval. M6 is not accepted, and M7 is unstarted.

M6 approved audit handoff (2026-12-01): owner approved the two-viewport test policy. Initial Today/editor audits and fully visible contrast follow-ups pass in the final two-test run, with only the approved offscreen greeting handling exercised. The additional Daily Reflections label received stable identification and mandatory visible verification, not a new exception. Final Release/diff checks pass. M6 is ready for owner review; manual/device release gates remain. Stop before M7.

M7 planning amendment (2026-12-01): owner requested preparation now without iCloud sync first. M7_PLAN proposes local authentication, protected entries, recovery/portable backup, readable exports and explicit local deletion, with migration/physical validation gates. CloudKit/iCloud Keychain and cross-device sync are deferred to separate approval; the public-release sync requirement is not silently waived. Planning only; no M7 feature, authentication request, migration or runtime test. Await plan approval before implementation.

M7-A checkpoint (2026-12-01): 12 focused security-format/authorization tests and native local Files round trip pass on iOS 17, with 77 existing data regressions passing at the unchanged integration boundary. Device validation was held at locked-device preflight and cancelled before unattended launch. M7-A is not complete; actual ACL/authentication/cancellation and physical package gates remain before M7-B/live migration. M8 and iCloud sync remain unstarted.

M7-A attended device follow-up (2026-12-01): owner unlocked and answered native prompts. The physical passcode ACL/duplicate-insertion case passed in `/tmp/sulat-m7-a-physical-resumed.log`; its combined Files case failed. Both attended passcode/background-cancellation and user-presence UI cases passed in `/tmp/sulat-m7-a-attended.log` (78.430 seconds). After evidence-based Files navigation corrections, the local package export/import/checksum case passed in `/tmp/sulat-m7-a-local-provider.log` (28.225 seconds). Native user-presence success does not distinguish Face ID from passcode fallback. Normal phone launch restored without test arguments. No owner data migration, destructive settings change, operational app-lock claim or iCloud work. M7_IMPLEMENTATION records failures, limitations and pending synthetic storage gates.

M7 isolated storage-stage checkpoint (2026-12-02): `JournalGenerationStage` now creates a new ordinary-key SwiftData generation in a separate owned directory, validates semantic equality after reopening, and authenticates the complete encrypted row set with a durable completion marker. It does not switch active storage, migrate the owner library or retire keys. Four new generation tests cover legacy-vault recovery preservation, checkpoint/ENOSPC injection, post-completion substitution/tamper and symlink-parent rejection. A genuine parent-resolution bug was found and corrected without weakening its assertion. Final `/tmp/sulat-m7-generation-parent-fix.log`: 29 tests in five suites pass (1.602 seconds). `/tmp/sulat-m7-generation-release-final.log`: Release passes. Plist and diff checks pass. PrivacyInfo adds C617.1 for owned-container file metadata validation. M7-B remains partial: protected storage/media ownership, active publication/recovery and retirement are next; no owner migration, app-lock availability or iCloud completion claim. See M7_IMPLEMENTATION for exact boundaries and failed exploratory evidence.

M7 ownership checkpoint (2026-12-02): reconciliation now accepts an explicit validated AttachmentOwnership snapshot. JournalSession supplies the full authenticated logical library. Unresolved protected ownership defers receipt/object/staging cleanup; tombstones and removed thumbnails retain ownership, unknown files without receipts remain untouched, and referenced receipt/entry mismatches fail closed. Three new ownership tests plus generation/attachment/media regressions pass: 19 cases, four suites, 3.090 seconds in `/tmp/sulat-m7-ownership.log`. Release passes in `/tmp/sulat-m7-ownership-release.log`; plist, whitespace and Markdown-resource checks pass. No phone update, owner migration, active-generation switch, key retirement or cloud work. M7-B remains incomplete; see M7_IMPLEMENTATION for the exact next boundaries.

M7 media-conversion checkpoint (2026-12-02): AttachmentStore reuses its chunk writer to authenticate/decrypt/re-encrypt media directly into an inactive separate receipt-key namespace, rotating primary/thumbnail object IDs and content keys while preserving entry/descriptor metadata, links and removed items. No plaintext previews are created by conversion, and source objects remain untouched. `/tmp/sulat-m7-media-domain-final.log` passes 26 regression cases (2.927 seconds); `/tmp/sulat-m7-media-conversion-five.log` passes the final five-case conversion suite (0.324 seconds), including thumbnail failure after primary publication and safe retry. These runs cover 27 distinct cases. The earlier single-case selector matched zero tests and is not counted. `/tmp/sulat-m7-media-domain-release.log` passes Release; plist, whitespace and documentation-resource checks pass. No owner conversion, phone update, active-generation publication, retirement or cloud work. M7-B remains incomplete; sealed-document storage and verified activation/recovery are next. See M7_IMPLEMENTATION for caller policy/barrier requirements.

2026-12-03 continuous M7 execution: authenticated generation publication, security policy/root transitions, per-entry session isolation/revocation, protected editing/exclusion, encrypted logical backup/replacement restore with retained previous-key custody, readable exports and restart-safe deletion are integrated. M7-D/E verification remains in progress. The iOS 17 functional regression passes 122 tests in 23 suites; the separate paired-iPhone primitive run passes eight tests in five suites. The initial lock/protected-editor/background-revocation simulator UI test passes. Release passes at the ownership checkpoint. Broader UI/Files/accessibility and final nondestructive native integration remain; no completion claim yet. The owner has no spare and explicitly keeps passcode-removal/full-device-restore release gates open. No iCloud sync or M8+ work is authorized.

**M7 handoff — 2026-12-03:** approved local M7-A–E implementation complete. Native phone app lock/protected editing/background revocation, encrypted Files backup/replacement restore and actual protected-data loss pass. The full physical data/security run passes 137 cases, with a subsequent five-case controller run adding one distinct lost-code legacy recovery case (138 distinct physical data/security cases across these runs). Focused affected UI regressions, native readable-share cancellation, restart-safe synthetic deletion and strict light/dark XXXL Security/Your data audits pass. Latest signed Debug and unsigned Release builds, resources/privacy and whitespace checks pass. M7_IMPLEMENTATION records failures, corrections, overlap and exact logs. No owner-library migration/deletion or destructive device experiment was performed. Passcode removal/full-device restore stay open by owner decision; wider manual/provider/resource QA remains pre-release. iCloud sync and M8+ remain deferred; stop before the next separately approved milestone.


M8 planning (2026-12-03): owner said “proceed planning”. M8_PLAN proposes generic Home/Lock widgets, app-only foreground Write/Choose Emotion shortcuts, explicit in-app confirmation for external mood capture, per-widget static themes and no extension journal/key access or App Group. Current Personal Team extension/discovery and safe physical cold-launch isolation are genuine first implementation gates. Existing Today instant emotion logging stays unchanged. No implementation, phone/signing/account action or runtime test ran; plan approval is required before M8-A.


M8 approved/in progress (2026-12-04): initial generic extension, App Intent metadata, route/inbox and foreground confirmation are implemented. Owner chose simulator-only continuation after the phone was unavailable. This permits simulator work, not full M8 acceptance; physical signing/isolation/gallery/Siri gates and M7 release limits remain. See M8_IMPLEMENTATION. M9, sync and AI remain unapproved.
