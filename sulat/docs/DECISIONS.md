# Decision log
## User requirements
- Sulat; general public; multiple entries per day; all attachment types and reflection modes in REQUIREMENTS.
- Native iOS, eventual Apple ecosystem expansion; complete core before release.
- Local storage with optional iCloud; biometrics, device authentication (device passcode, no separate Sulat passcode), individual entry locks and a user-held recovery code; PDF/Markdown/text export. Authentication/recovery clarification approved 2026-11-29.
- One-time payment, no subscription model.
- Personalized motivational notifications based on journal and mood history.
- User-selectable color themes; native Apple fonts only (supersedes earlier fixed-theme preference).

## Proposed defaults (review in M0)
- Paid App Store download, no separate account or ads; price undecided.
- Warm Paper default plus Sage, Ocean, Rose, Graphite; exact palettes and native serif usage subject to review.
- Four tabs and toolbar settings; SwiftUI, feature-based MVVM, SwiftData and CloudKit subject to feasibility.
- Rule-based Daily Reflections in v1; optional Foundation Models AI later; no paid external services.

## Open decisions
Deployment minimum is iOS 17; runtime execution on 17 remains unverified. Local bundle/signing is configured. Remaining decisions: production schema/cardinality/migration, key/recovery implementation, optional sync architecture, attachment transfer/storage limits, draft/date/analytics rules, notification horizon, AI availability and pricing. Native device authentication plus recovery code is approved below; concrete key lifecycle is still gated. Record evidence, alternatives, date and owner approval. M0_VALIDATION is the historical inspection; DEVELOPMENT records subsequent runtime tests.

## M0 proposals for owner review — 2026-11-28

This table records proposals at the M0 handoff; the subsequent M1 execution disposition below identifies what was adopted. Original user requirements above remain authoritative. Evidence/alternatives are in M0_VALIDATION and acceptance conditions in M1_PLAN.

| ID | Proposed decision / alternative | Approval and dependency |
|---|---|---|
| P01 | iOS 17 minimum; Swift 6; iPhone-first. Alternatives: iOS 18 for narrower testing or existing 26.4 minimum with much less reach | Before M1; installed runtime only 26.4.1; minimum-OS test access unresolved |
| P02 | Adapt existing project without replacing user edits; keep nested docs. Confirm `khenshi.sulat` or provide permanent bundle ID; signing team deferred for simulator work | Before project changes; no project regeneration or directory move assumed |
| P03 | SwiftUI pragmatic MVVM; local SwiftData, versioned minimal schema; no third-party packages/backend | Before M1; production journal schema gated on P05–P07 validation |
| P04 | Warm Paper plus four palette candidates, semantic tokens, native default system text styles; adjust inaccessible color pairs; serif deferred | M1 design approval; palette contrast still unverified |
| P05 | Sensitive data encrypted from first persistence, protected-entry payload boundary, authenticated per-file encryption; no plaintext protected index | Before durable schema commitment; approve disposable crypto/file experiments and security review |
| P06 | Device-protected key wrapper plus verified user-held recovery secret; evaluate separately consented iCloud Keychain wrapper. Clarify device-passcode fallback versus independent Sulat passcode | Historical M0 proposal; superseded on 2026-11-29 by approved device authentication plus recovery code. Production key lifecycle still requires validation |
| P07 | Try automatic SwiftData CloudKit with synthetic data; CKSyncEngine fallback only on evidence; off retains local/cloud data; account switch never silently uploads old account data | Approve isolated experiment and owner container/device access; no production cloud schema or E2EE claim |
| P08 | Optional entry↔mood one-to-one; standalone moods allowed; template snapshots; protected associations inside payload | Before M2/M3 schemas; detailed rules in DATA_MODELS |
| P09 | Calendar/event-timezone date rules and mood-per-day aggregation described in DATA_MODELS | Before M2/M5; no product rule adopted silently |
| P10 | Managed protected originals; regenerable caches; proposed 100 MiB/file, 250 MiB/import; durable library included in recoverable device backup strategy | Before M4; approve user-facing limits and backup/key policy after measurements |
| P11 | Seven-day personalized horizon, ≤4 deliveries/day, app-wide 48 pending-request budget plus generic fallback within that budget | Before M6; freshness while app remains closed cannot be guaranteed |
| P12 | M1 shell-only local features; no operative lock/sync permission flow; separately approved prototype gates before production persistence | Owner must approve M1 and specify prototype scope; deferred feasibility is not a pass |
| P13 | On-device AI only on supported iOS 26+ devices, runtime/language gating and non-AI fallback; no cloud fallback | Reconfirm at M10; no AI dependencies in M1 |

Owner approval record: owner said **“proceed”** after reviewing the M0 handoff (2026-11-28). M1 execution is authorized with the proposed local defaults. This does not grant credentials or approve later milestones.

### M1 execution disposition

- P01–P04 and the local portion of P12 adopted for M1: iOS 17 minimum, Swift 6, iPhone-only; adapt the existing project; retain `khenshi.sulat` for local development; SwiftUI/native typography, five themes and native local preferences; no external packages/backend. Keep final distribution identifier/signing review before provisioning.
- P03/P05–P07 validation: implement a throwing local-only container factory and run synthetic encrypted-envelope migration/failure tests in the test target. No production JournalEntry schema, production encryption/key implementation or operative journal persistence is committed until recovery/cloud gates pass. The runtime app currently stores preferences only.
- P06 updated by explicit owner choices on 2026-11-29: device authentication instead of a separate Sulat passcode, plus a user-held recovery code. Recovery format/backup/device migration and production key policy still need validation; no destructive recovery tradeoff is inferred.
- P07 cloud validation requires owner-controlled signing/container and two devices; no cloud capability, schema or records were created.
- P08–P11/P13 remain proposals for their owning milestones. No attachment limit, date rule, notification budget, pricing, AI feature or backup policy was implemented or silently finalized.

See M1_IMPLEMENTATION for evidence and outstanding acceptance gates.

M1 probe disposition: local key-wrapping mechanics passed; protected-file metadata did not (nil on installed simulator). This is evidence to seek physical-device validation, not approval to reduce protection. Full M1 remains open.

Physical probe update: after owner-selected signing and device trust, the full seven-test unit/prototype target passes on iPhone 14 Pro Max (iOS 27.0), including complete protection attributes for staged chunks. The local file-protection metadata gate is validated on that device; locked-device availability, production key recovery and optional sync decisions remain open.

### Owner decisions — 2026-11-29

| Decision | Owner response / scope |
|---|---|
| Authentication | “Use device passcode instead.” Supersedes the independent Sulat-passcode proposal; native optional biometrics and individual entry locks remain requirements |
| Recovery | “Keep a recovery code.” A separately held high-entropy secret must enable recovery with preserved encrypted data/wrappers; does not guarantee recovery without a backup |
| Cloud access | “No paid membership.” CloudKit experiments are blocked; do not create containers, add cloud entitlements, buy membership or replace sync with a backend |

Three new synthetic Keychain/recovery tests passed on the paired iPhone; see DEVELOPMENT. These choices authorize local validation, not an unreviewed production key format, scope expansion to M2 or a claim of completed iCloud recovery.

Minimum-version evidence: iOS 17.0 (21A328) is now installed and tested. Five foundation plus two UI checks pass across focused runs; iOS 17 remains the deployment minimum. A static ScrollView/native-button theme chooser avoids the List-associated audit failure demonstrated by a disposable minimal fixture. No testing exclusion was introduced to obtain the UI pass. The local-first M1 gate amendment is proposed, not approved; no production schema/sync decision is silently finalized.

Owner approval (2026-11-29): amended local-first M1 handoff accepted; M1 complete under that scope. CloudKit/full restore remain M7 pre-release gates. Preparation of M2_PLAN authorized; M2 implementation pending separate approval. No source implementation or additional tests were run for this documentation-only acceptance update.

## M2 execution approval — 2026-11-29
Owner explicitly approved M2 implementation and subsequently approved inclusion of encrypted journal database and recovery wrapper in standard device backups (including possible iCloud Backup). Recovery code remains separately held; CloudKit stays off. Ordinary local entries use WhenUnlockedThisDeviceOnly Keychain material; future individually protected content requires a distinct native-authentication key domain. Production schema/payload and interruption/recovery contract are recorded in DATA_MODELS and SECURITY. Implementation/test evidence belongs in M2_IMPLEMENTATION; no M3 authorization is implied.

M2 implementation completion recorded on 2026-11-29, with M2_IMPLEMENTATION evidence. No owner acceptance of later milestones, commit or push is implied. Full device restore, complete lock/auth lifecycle, optional cloud and export remain pre-release gates.

## M3 proposals — 2026-11-29, awaiting plan approval
M3_PLAN proposes canonical mood documents with a single persisted optional entry link, one-to-one active cardinality, encrypted draft lifecycle, default retention of committed mood after entry deletion, separate emotion/activity vocabulary, and immutable historical template prompts with editable authored answers. None is silently treated as an approved schema/product change. M2 compatibility and atomic transaction proof precede M3 UI implementation. No M3 feature code has started.

## M3 approval — 2026-11-29
Owner approved M3_PLAN. This accepts the concrete canonical link/pending-draft/deletion and historical template-snapshot semantics proposed there, superseding the earlier awaiting-approval status for those choices. No analytics weighting, attachment lifecycle, cloud or lock scope is silently added. M3_IMPLEMENTATION records evidence and remaining gates.

M3 completion recorded 2026-11-29: implementation and focused simulator/physical verification complete; see M3_IMPLEMENTATION for exact results and remaining release limitations. Template picker retains ownership of its entry/editor sheets, and relaunch uses the reopened session as the active writer. No M4 scope or commit/push authorization is implied.

## Unified emotion/journal — explicitly requested 2026-11-29
Owner requested one log experience, five immediate-save emoji on Today, text-free emotion entries in Journal, later text editing, and an optional scale in ordinary writing. This overrides earlier separate mood-history and empty-text constraints. UNIFIED_JOURNAL records the concrete preservation/atomic migration, unified deletion/duplication and draft edge-case decisions. This is an M3 revision, not M4 authorization.

## Product identity and reflection philosophy — owner supplied 2026-11-30

Adopt **Sulat — Personal Journal & Self-Reflection** as the product concept/title in project documentation. Primary tagline: **A journal that doesn’t just remember your story, but helps you understand it.** This supersedes the earlier “Life, one entry at a time.” tagline for product direction; runtime copy is unchanged in this documentation-only update.

Keep the owner's full objectives and philosophy in PRODUCT: private expression, consistent and meaningful reflection, emotional patterns/growth, personalized questions/affirmations/motivation, morning intentions/evening reflections, and a simple customizable native Apple experience. Intelligence operates quietly behind journaling rather than making Sulat an AI chatbot. Personalization must retain privacy, simplicity, consent and user control. One-time purchase with no recurring subscription remains confirmed; price is still undecided.

This refines future reflection/personalization acceptance criteria without advancing M4/M6/M10 or approving a cloud service, recurring cost, chatbot UI, or immediate model integration. Existing unified emotion/journal behavior remains approved. PRODUCT and REQUIREMENTS reflect this direction; historical M0 conversational-feasibility notes are not current product-interface requirements.

## M4 proposals — 2026-11-30, awaiting approval

M4_PLAN proposes local encrypted attachments for all required types, 100 MiB per file/20 attachments per entry, recording capped at 30 minutes or byte limit, explicit optional compression, no automatic link fetching, independent encrypted duplicates and retained encrypted tombstones/media. A recoverable file/database operation journal and authenticated chunk format must pass failure tests before media imports are enabled. These are proposed policies, not verified implementation or authorization to advance milestones.

M4 execution approval (2026-11-30): owner said “proceed” after reviewing M4_PLAN. The proposed size/count, recording duration, explicit compression, offline-link, retention and independent-duplication policies are approved. Implementation verification remains in progress; this supersedes the prior awaiting-approval status.

## M5 planning proposals — 2026-11-30, awaiting approval

M5_PLAN defines Memories/Insights and acceptance criteria. Proposed rules: all committed unified entry types count toward recorded days/streaks; stored Gregorian event-day keys remain stable across travel; period emotion means weight rated days equally and show samples; sparse activity summaries avoid inference; streaks default hidden. Optional encrypted location values use reduced/rounded coordinates and contextual one-shot permission; Apple map loading is separately opt-in with a local list fallback and no geocoding/search or journal-text requests. Grandfathered committed pending mood observations remain counted once without inventing another committed entry. These supersede historical proposals only upon approval. M0's standalone-mood streak exclusion predates unified journal behavior and is not silently adopted for M5. No M5 production implementation is authorized by preparing this document.


M5 approved decisions (2026-11-30): all committed unified entry types count as entries/recorded days/streak days. Gregorian civil dates use the stored timezone; future dates are excluded from current Insights/streaks. Period emotion means weight rated days equally, with check-in/rated-day denominators and gaps preserved. Streaks default off. Optional location is encrypted, explicitly captured, rounded to three decimals and supports label-only values. Apple maps default off with separate consent and a local places-list fallback. No background GPS, place search/geocoding or journal text in map annotations. M5_PLAN contains the complete approved rules.

M5 test exception approved (2026-11-30): owner said “proceed” to the reviewed offscreen-audit proposal. Only the expanded/scrolled UI test may handle contrast findings for constant identifiers memoryEntries/insightMean when a nonempty element frame has zero intersection with the nonempty reading viewport between native bars. Empty/null/infinite element frames are rejected; all visible/partially visible, other-element and non-contrast issues still fail. Overview light/dark audits stay unfiltered. No production accessibility element is hidden. This is scoped test-tool handling, not exhaustive accessibility certification; manual/device release gates remain.


M6 pending decisions (2026-11-30): M6_PLAN is prepared at the owner's request to advance after M5. Proposed defaults are a hideable Today entry point, personalization/reminders/sound off, original bundled messages, encrypted bounded seen history and generic OS payloads with personalization after opening. Proposed scheduling revises still-unapproved P11: seven weekday-specific repeating triggers per enabled daily slot (maximum 28), no overlapping fallback stream, app-wide 48 pending budget and at most four configured opportunities/day. OS delivery timing/counts are not guaranteed. The weekly generic pattern can continue while closed; fresh private selections require foreground readiness. These are proposals, not adopted product decisions or permission to send notifications. Approval of M6_PLAN is the next gate.

M6 execution approval (2026-12-01): owner said “proceed” after reviewing M6_PLAN. The plan's defaults/privacy, weekly rotation replacing unapproved P11 one-shot topology, four daily opportunities/48 pending budget and encrypted bounded history are adopted. This approves M6 only, not a guarantee of exact OS delivery timing, background refresh or release readiness. M7–M10 boundaries remain.

M6 pending test-policy decision (2026-12-01): M6_IMPLEMENTATION proposes a two-viewport contrast verification for the known tab-bar-occluded writeWithTemplate control, followed by strict fully visible control contrast verification with only a fully offscreen reflectionGreeting exception. Initial/editor text-clipping and other audit types remain strict. The extra scrolled diagnostic would become a dedicated contrast check; no unknown-element clipping issue is filtered. This is not covered by the M5 approval and is not applied. Owner approval and passing follow-up are required before M6 acceptance.

M6 test-policy approval (2026-12-01): owner said “proceed” in direct response to the reviewed two-viewport proposal. The initial contrast deferral is limited to writeWithTemplate crossing the bottom native reading boundary with otherwise valid geometry, followed by mandatory fully visible contrast verification. Only fully offscreen reflectionGreeting contrast may be handled in that follow-up. Initial/editor clipping and other audit types remain strict; unknown/invalid-frame issues fail. The extra scrolled diagnostic is now a dedicated contrast test. This authorizes the described M6 test change only; it does not expand the M5 exception or authorize M7. See M6_IMPLEMENTATION for results.

M6 approved audit result (2026-12-01): both focused tests passed in `/tmp/sulat-m6-approved-title-proof.log`. Only the approved offscreen greeting handling was exercised; the final initial viewport needed no exception. An additional offscreen Daily Reflections label was not suppressed: it received a stable child identifier and the follow-up asserts its navigation control fully visible for contrast verification. Release passed. M6 is ready for review; M7 remains unauthorized.

## M7 local-first scope amendment — owner requested 2026-12-01

Owner: “prapare it now dont have the icloud sync first.” Prepare M7 now; defer CloudKit, iCloud Keychain and cross-device synchronization. No membership purchase, container/entitlement, backend replacement or cloud experiment. Existing consent for encrypted files in standard device backups remains; app sync and OS iCloud Backup are distinct. The public-release sync requirement remains a later explicit decision.

M7_PLAN proposes local app authentication, optional Face ID/device-passcode policy, independent protected-entry grants/key domain, safe generation migration/rekeying, recovery-code rotation, encrypted portable backup/replace-restore, PDF/Markdown/text exports and authenticated local deletion. Defaults, key hierarchy/format review, protected metadata, conversion cost, package limits and replacement/rollback policies are proposals covered only by future plan approval. Existing M6/manual release gates remain. No implementation or destructive owner-device experiment is authorized by this planning request.

M7 execution approval (2026-12-01): owner said “proceed” after M7_PLAN. The local-only security/recovery/export plan and its proposed policies are approved, with format/migration/device gates preserved. iCloud remains deferred, and destructive owner-device experiments remain unauthorized. M7_IMPLEMENTATION records checkpoint progress; no live security claim follows from approval alone.

M7-A keyring refinement (2026-12-01): bind a reusable recovery wrapper to its maintenance-root creation generation, while domain wrappers/authenticated header bind the active storage generation. The optional authenticated recoveryGenerationID preserves the frozen initial v2 fixture and permits ordinary rekeying without persisting/re-entering the recovery secret. Full recovery-code rotation still requires fresh roots/content/media keys. Native authentication is not yet verified; this format is not installed over an owner vault. Hardware gates remain before M7-B.

M7 recovery/ownership implementation refinement (2026-12-03): preserve previous replacement-restore datasets at their original ciphertext paths; wrap their scoped key custody in an authenticated maintenance-domain retention blob before retiring old native keys. Do not copy an open SQLite database. Rewrap retained custody on later policy/root rotations. A retained copy is restored through a separately authenticated, validated replacement; it is not silently merged or included in the active journal’s portable backup. Previous datasets continue to use storage until explicit local deletion.

M7 deletion implementation refinement: an authenticated durable sibling intent marker authorizes a restart-safe operation. A warm SwiftData process never unlinks database files; the next cold launch requires fresh native authentication before removal. Pending/corrupt intent blocks automatic empty enrollment. Cancellation before removal preserves keys and ciphertext; explicit reconfirmation can replace a lost device-only deletion proof. No owner data is used for this test.

Owner hardware decision (2026-12-03): “No spare; keep those release gates open.” Passcode removal and actual full-device restore remain unresolved pre-release gates. Do not attempt them on the personal iPhone or substitute Simulator success as proof. This does not defer the remaining nondestructive M7 implementation and verification.

M7 implementation handoff (2026-12-03): local security/recovery/export implementation is complete with scoped physical/simulator/UI/Release evidence in M7_IMPLEMENTATION. Legacy lost-code setup requires fresh device-owner authorization and available native key material, with full root/media rotation; absent key plus absent code is not recoverable. Deletion marker v2 stabilizes binding after directory removal while retaining constrained v1 compatibility. New ownership views use existing theme tokens/native fonts. Light/dark audit fixtures follow M5's aligned device/app appearance rule, without a new exception. The no-spare destructive/full-device-restore gates remain open. This handoff does not authorize M8, sync or distribution.

## M8 planning request — 2026-12-03

Owner: “proceed planning”. M8_PLAN is prepared for review; implementation is not authorized. Proposed choices: generic-only Home/Lock widgets, explicit in-app confirmation for external emotion requests, app-only foreground Write/Choose Emotion intents with local-device authentication plus existing Sulat gates, no private Siri inputs/results/entities, per-widget static palette selection, and no App Group/shared journal or keys. Personal Team extension/discovery and an isolated physical validation variant are first implementation gates. Apple's current capability table lists free-account App Groups, but no entitlement/profile experiment was run and the design does not need them. No account purchase, owner-app uninstall, runtime integration test, URL registration or extension target was performed. M7 release limits and deferred sync remain independent. Approval of the plan is required before M8-A.


M8 execution approved with “proceed implementation” on 2026-12-03, adopting M8_PLAN. On 2026-12-04, owner chose “Continue with simulator only” when the paired phone was unavailable. Continue approved implementation and simulator proof, retaining physical gates explicitly. No paid membership, account replacement, owner-library test writes or expanded integration scope is authorized.

M8 acceptance amendment (2026-12-04): owner requested completion using Simulator, excluding phone app verification. M8_PLAN records the exact scope and retained release gates. Real Home widget placement, all five medium emotion links, cancellation/no-write, explicit unified save/edit and per-widget palette independence were verified on iOS 26.4 Simulator. Actual Lock Screen and remaining appearance/accessibility checks must retain their observed status in M8_IMPLEMENTATION. No M9, iCloud or AI approval follows from this amendment.


2026-12-05 — Preserve native emoji distinction in accented widgets using in-memory native glyph UIImages with WidgetKit full-color rendering on iOS 18+, retaining Text otherwise. Actual Tinted/Clear exposed identical silhouette circles; native inspection verifies the fix. No new dependency, persistence or access privilege. Honor the owner's Simulator-only M8 acceptance amendment; physical release evidence is deferred, never inferred. M9 requires separate approval.


## 2026-12-05 — Welcome flow and deferred recovery approved

Owner: “implement this, then also implement an app onboarding flow for welcome screens”. Adopt three native welcome screens (welcome, reflection/capture, privacy), automatic device-only encrypted setup for new journals, later recovery reminder and Settings enrollment. Do not fabricate a stored/verified recovery code. Existing journals/incomplete setup are preserved. Require the existing code-verification/native-authenticated security upgrade before optional app-lock settings and portable backup/readable export. This deliberately chooses a single existing security-upgrade path over adding a second key hierarchy solely for a first-run toggle. Explain device-key-loss risk before Start journaling. iCloud/AI and phone deployment remain outside this revision. Use a new vault format so older readers fail safely; do not silently rewrite or downgrade existing formats.
