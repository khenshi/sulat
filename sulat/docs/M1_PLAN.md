# M1 — Foundation implementation plan (execution approved)

Prepared 2026-11-28. Depends on owner review of M0_VALIDATION and DECISIONS. The owner approved proceeding after the M0 handoff with “proceed” on 2026-11-28. This authorizes the proposed M1 implementation and local validation; signing/device access and unresolved recovery/cloud decisions remain gated. See M1_IMPLEMENTATION for actual results.

## Outcome and scope

A buildable iPhone foundation with native navigation, accessible persistent themes, local persistence initialization, onboarding/settings shells and meaningful tests. No journal CRUD/editor, media import, mood flows, reminders, cloud sync, authentication screens, exports, widgets or AI feature implementation. Shell destinations explain their current unavailable state; settings must never imply an unimplemented lock or sync feature is active.

Preserve the pre-existing ContentView edit. Prefer adapting the existing Xcode project in place after approval, rather than creating a second project. Confirm the proposed iPhone-only scope and project identifiers first. Documentation remains in its current nested location; do not move the starter kit automatically.

## Required decisions before starting

1. Approve iOS 17 minimum, Swift 6 mode and an iPhone-only target; minimum-OS runtime/device coverage must be arranged. Existing target minimum is 26.4 and includes other platforms.
2. Approve reuse/adaptation of the existing project. Confirm whether `khenshi.sulat` is the intended permanent bundle ID. M1 simulator work can defer device signing, but identifiers must be settled before iCloud setup; never invent a Team ID.
3. Approve default system typography and five palette candidates subject to accessibility adjustments. Serif is deferred to design review.
4. Approve local-only M1, no external packages, and no operative security/sync toggles. User requirements for protected entries and optional sync remain release requirements.
5. Choose validation scope: approve disposable schema/crypto/key/media/sync experiments below, or explicitly defer them and restrict M1 persistence to a test-only foundation with no production journal schema commitment. This is a partial foundation and must not be reported as full schema validation.

## Ordered work and acceptance

| Step | Work / likely files | Acceptance evidence |
|---|---|---|
| 1. Baseline project | Existing project settings, app entry point, shared scheme, test targets, `.gitignore` if absent | iPhone simulator builds; minimum 17.0 configured; no macOS/visionOS target scope; Swift 6 checks pass; app and tests discoverable; local user data/build files excluded without deleting existing files |
| 2. Validation gate | Separately approved disposable fixtures/experiments, docs only in deliverable | Results below recorded; no production schema until encryption/persistence boundary is settled; return to owner on unresolved loss/conflict/recovery behavior |
| 3. App composition and navigation | `App/`, existing ContentView adapted, four feature destinations | Today/Journal/Memories/Insights tabs and Settings toolbar navigate with native back/sheet behavior; no sample personal content or false feature success; app works offline |
| 4. Theme foundation | `DesignSystem/` semantic tokens, `Features/Settings/` appearance preferences | All five themes, System/Light/Dark independent controls, previews, reset, immediate updates and persisted relaunch; invalid preference safely defaults; no external fonts; accessibility evidence below |
| 5. Local persistence foundation | `Core/Models/`, `Core/Persistence/`, app container injection | Explicit local-only configuration, versioned minimal approved envelope, temporary/in-memory test configurations; durable save/reopen and non-destructive failure behavior proven; no runtime sample-entry creation |
| 6. Onboarding/settings shell | `Features/Onboarding/`, `Features/Settings/` | Local first-run completion survives relaunch; appearance usable; privacy/sync plans clearly unavailable; no permission prompts, account requirement or active lock/sync claims |
| 7. Verification and handoff | `SulatTests/`, `SulatUITests/`, DEVELOPMENT/ROADMAP/DECISIONS | Exact build/test commands/results, accessibility checklist, diff review and open device gates recorded; stop before M2 |

Names/paths are proposals relative to `sulat/`; avoid gratuitous folder creation or renaming the current app target. The source tree needs only folders used by M1. Persistent settings should use simple native preferences, not a new settings database or dependency injection library.

## Disposable validation experiments — separate approval required

Use synthetic fixtures only, disposable locations outside the production source target, and no production CloudKit schema. Do not commit/push experiments unless separately requested. Run the local subset first; cloud tests require membership, owner-authorized container and two signed devices. Missing access blocks a claim of sync validation, not unrelated theme work.

| Experiment | Pass conditions | Failure action |
|---|---|---|
| Versioned local store | Write/reopen stable UUID + encrypted fixture; reopen after additive version migration; preserve original on failure; duplicate identity handling; validate defaults/optional relationships for CloudKit candidate | Reassess schema before real user data; never delete the store to pass |
| Encryption and access | Fixture plaintext absent from store/sidecars/temp files; decrypt succeeds only through correct key policy; tamper/wrong key/truncation fail closed; lock policy hides metadata; distinguish authentication failure from missing key | Revise payload/key design and seek review; no production crypto claim |
| Recovery | New-device enrollment, biometric change/device passcode removal, reinstall/backup restoration and missing iCloud Keychain show correct recover/preserve behavior; recovery secret actually restores fixtures; interrupted rotation retains old data | Stop schema commitment; present concrete recovery tradeoff for approval |
| File lifecycle | 100 MiB synthetic file imported with bounded memory; cancelled/interrupted writes/disk-full leave recoverable state; thumbnails inherit protection; protected data unavailable is handled | Adjust file storage/protection/limits with measurements |
| Sync candidate | Two-device consent enable/disable/re-enable, concurrent edit preservation, edit/delete, remote-only assets, offline replay, account switch, quotas and keys all meet M0 semantics | Reject automatic mirroring if insufficient; propose scoped CKSyncEngine alternative rather than implementing it silently |

Prototype results can change a recommendation, but they cannot silently change product requirements. If cloud access is unavailable and the owner elects to proceed with shell-only M1, record the persistence limitation and do not mark the entire M1 gate complete until its chosen acceptance conditions are met. A test-only store must not be presented as validated production journal persistence.

## Persistence acceptance details

After approving the privacy envelope, persist only a minimal versioned JournalEntry envelope needed by the foundation; the full conceptual model remains a later milestone dependency. Fields outside encryption must be justified. Keep encryption format independent of SwiftData version. No index of protected plaintext and no untested automatic reset on key/store error.

Tests must demonstrate: temporary disk save→close→reopen with stable identity/payload; explicit save error surfaced; startup failure does not replace/delete store; an original-schema fixture can migrate to a test next schema without losing identity or decryptability. In-memory-only tests are insufficient for durability/migration. Use no real diary text. Model configuration has sync explicitly off and needs no cloud credentials to run.

Production key recovery and lock UI are not to be implemented as foundation scope creep. If they are prerequisites for safe schema commitment, finish approved disposable validation and bring the specific resulting decision back for approval first. Do not store real journaling data in an unresolved schema between M1 and M7.

## UI/accessibility acceptance details

- Every theme covers background/surface/text/secondary/primary/onPrimary/accent/separator/focus/disabled/destructive tokens in both appearances; status meaning also has text/icon cues. Automatic tests calculate contrast for actual text/control pairs; decorative swatches are identified separately.
- At least 4.5:1 normal text, 3:1 large text and meaningful control contrast; any changed palette pair is documented for review.
- Native semantic text styles scale through accessibility sizes without clipping essential text or hiding Settings. Interactive controls use appropriate labels and normally at least 44 pt targets.
- Manual VoiceOver reading/focus order, Reduce Motion, increased contrast and light/dark/system switching checked on the available simulator; physical-device gaps reported accurately.
- Relaunch proves onboarding/theme persistence. Reset restores Warm Paper plus System appearance. Unknown IDs use documented defaults. No permission request on first launch.

## Planned verification commands (not executed in M0)

Run from `/Users/khenshi/Documents/code/sulat/sulat` after project changes and approval; rediscover scheme and destination before use. Current candidate simulator is iPhone 17 Pro, ID `02AD6339-DCA2-45FC-A8E9-2E09B1A3CC9B`.

```sh
xcodebuild -list -project sulat.xcodeproj
xcodebuild -showdestinations -project sulat.xcodeproj -scheme sulat
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS Simulator,id=02AD6339-DCA2-45FC-A8E9-2E09B1A3CC9B' -derivedDataPath /tmp/sulat-m1-derived build CODE_SIGNING_ALLOWED=NO
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS Simulator,id=02AD6339-DCA2-45FC-A8E9-2E09B1A3CC9B' -derivedDataPath /tmp/sulat-m1-derived test CODE_SIGNING_ALLOWED=NO
git diff --check
git diff --stat
git status --short
```

Build/test Debug on the available runtime and a real iOS 17 destination when available; also compile Release for a generic iOS destination without signing to catch configuration gaps. No installed third-party linter is assumed: compiler diagnostics, tests and focused diff review are required. Review newly created/untracked files explicitly because ordinary Git diff omits them. Record any unavailable minimum-OS test as a blocking release-validation gap, not a pass. A simulator cannot prove biometric security, durable key recovery, CloudKit, notification delivery or AI performance.

## Dependencies on later milestones

| Milestone | Foundation dependency / risk |
|---|---|
| M2 | Durable entry envelope, protected draft policy and migration gate before user CRUD; search must honor encryption |
| M3 | Approved one-to-one optional mood link, stable taxonomy IDs, template snapshot semantics |
| M4 | Validated protected file lifecycle, asset transport and recovery; media tests must precede promising attachment sync |
| M5 | Approved timezone/streak/aggregation rules and authorization exclusions; encrypted data constrains query strategy |
| M6 | Consent, licensed library, notification budget/timezone tests; no promise of closed-app personalization refresh |
| M7 | Complete security/export and two-device sync validation; must not be the first time encryption/recovery is tested |
| M8 | App-group snapshot/key-access policy and explicit authenticated App Intent behavior |
| M9 | Minimum/current OS matrix, physical-device tests, accessibility, migration/recovery and privacy disclosures; all core gates |
| M10/M11 | Conditional AI and broader platforms only after core; no OS minimum bump or cloud fallback implied |

## Completion boundary

M1 is complete only when its approved foundation acceptance criteria have evidence, all unresolved dependencies are named and no silent data-loss/privacy behavior remains in the delivered foundation. Report actual changed files and commands. Do not advance to M2, deploy schema, commit or push. M1 execution is approved; final acceptance and the M2 approval gate remain open.


## Execution clarification — 2026-11-29

The owner approved replacing a separate Sulat passcode with native device authentication and keeping a user-held recovery code. No custom app PIN/KDF is planned. Local synthetic Keychain/recovery experiments are authorized and executed; production key/backup/entry authorization remains a review gate. Owner reports no paid Developer membership, so the CloudKit experiment is blocked rather than passed or removed from release scope. Do not treat this constraint as approval for M2 or a silent change to the original full M1 acceptance gate.

## Proposed gate amendment for owner approval — 2026-11-29

Status: **approved by the owner on 2026-11-29** (“approved” after the amended-handoff request). The owner has no paid Developer membership, so the original expanded M1 CloudKit gate cannot be executed. The original ROADMAP places complete sync/security/export work in M7. Proposed adjustment:

1. Accept M1 as the local foundation: iPhone project, native navigation/onboarding/settings, persistent accessible themes, throwing local-only SwiftData factory, synthetic versioned disk/migration/failure tests, and physical Keychain/protection/recovery probes. The runtime app remains preferences-only; no production JournalEntry schema is claimed. Minimum-iOS execution results are documented separately and must pass before being claimed.
2. Move production JournalEntry schema and runtime store setup to the **start of the separately planned M2**. Its plan must include encryption from first write, approved native device-authentication/recovery direction, key/payload versions, failure preservation and protected-data boundaries before real diary data is accepted. No plaintext interim journal or silent key reset is allowed. This amendment is not M2 implementation approval.
3. Retain two-device CloudKit compatibility/consent/conflict/asset tests and complete security/restore/export gates in M7, before any sync/protected-content release. They remain required, not passed or removed. Destructive passcode-removal/restore experiments need dedicated test hardware and explicit authorization, not the owner’s personal phone by default.
4. Keep all original v1 release requirements. No cloud entitlement, container, subscription, backend, paid API or membership purchase is authorized by this amendment. No E2EE or backup-recovery guarantee is made from local probes.

If approved, M1 can be accepted against this local foundation scope once its applicable checks pass. Otherwise it remains partial under its original expanded gates. Record the owner’s actual response before changing status or planning M2 implementation.

Owner acceptance: M1 is complete against the amended local-foundation scope. Preparation of M2_PLAN is authorized; M2 implementation is not yet approved.
