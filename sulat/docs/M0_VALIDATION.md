# M0 — Planning and technical validation

> Historical M0 snapshot. The owner subsequently authorized M1 execution with “proceed”; see M1_IMPLEMENTATION for current status. The runtime feasibility limitations below remain relevant.

Date: 2026-11-28 (Asia/Manila). Status: documentation review and environment inspection complete; technical proposals awaiting owner approval. No executable prototypes, app build, tests, signing changes or production implementation performed. M1 remains unapproved.

## Evidence and repository reconciliation

The actual Git root is `/Users/khenshi/Documents/code/sulat/sulat`; documentation and source are nested under `sulat/`. The supplied workspace path `/Users/khenshi/Documents/ChatGPT/sulat` is not the inspected checkout. All changes in this review target the user-specified code checkout.

Contrary to the original starter description, the repository already contains `sulat.xcodeproj`, `sulatApp.swift`, `ContentView.swift` and assets. The Swift files are a Hello World template, not implemented Sulat features. Initial Git state: modified `sulat/ContentView.swift`; untracked `sulat.xcodeproj/xcuserdata/`, README, AGENTS, docs and prompts. Preserve these changes. No move, deletion or regeneration is authorized by M0. README now describes this actual layout.

Read AGENTS, README, both prompts and all nine original docs. An ancestor `/Users/khenshi/Documents/code/AGENTS.md` describes an unrelated NestJS rental backend; the direct Sulat request and nearer Sulat instructions establish the native iOS scope. Its backend stack is not adopted.

| Verified local evidence | Finding |
|---|---|
| macOS / selected developer directory | macOS 26.3.1 (25D771280a); `/Applications/Xcode.app/Contents/Developer` |
| Xcode / Swift | Xcode 26.4.1 (17E202); Apple Swift 6.3.1; arm64 host |
| SDK / runtime | iOS and iOS Simulator SDK 26.4; one installed iOS runtime, 26.4.1 (23E254a) |
| Available simulators | iPhone 17, 17 Pro/Pro Max, 17e, Air; six iPads; all shutdown during inspection |
| Existing project | One target and scheme, `sulat`; Debug and Release; no test target or package dependency |
| Existing settings | iOS minimum 26.4; bundle ID `khenshi.sulat`; automatic signing without a development team in the project; Swift language mode 5.0, MainActor default isolation |
| Platform mismatch | Target includes iPhone/iPad, macOS and visionOS despite iPhone-first roadmap; visionOS destination is unavailable |
| API declaration inspection | Installed SwiftData `ModelContainer` declares iOS 17 availability; Foundation Models interfaces contain iOS 26 availability annotations |

`xcodebuild -showdestinations` lists the installed iPhones/iPads and generic iOS destinations, but also emits “Supported platforms for the buildables in the current scheme is empty.” Listing succeeds; a successful build is not established. Reassess platform settings after M1 approval. No physical iPhone destination was listed. Account membership, CloudKit container access, provisioning, usable device keys and Foundation Models runtime availability remain unverified; no credentials were inspected.

## Architecture and deployment proposal

**Proposed, not approved:** iPhone-first, iOS 17.0 minimum, current installed SDK for compilation, Swift 6 language mode with explicit actor boundaries. The SDK version does not determine the oldest supported OS. iOS 17 supports the proposed SwiftData foundation; iOS 18 would reduce the compatibility matrix but excludes more devices without a demonstrated requirement. iOS 26 solely for future AI would unnecessarily restrict the core. Availability checks and minimum-OS testing are required; no iOS 17 runtime/device is presently available here. If that runtime cannot be installed with this toolchain, arrange a compatible device or separate supported toolchain before claiming minimum-OS support.

Keep SwiftUI, feature-based MVVM where state warrants it, and native frameworks. Views may own simple presentation state; do not create a view model for every screen. MainActor owns UI/context access; media work and persistence batches use explicit isolated workers and value-type handoffs. Do not pass live SwiftData models across actors. Swift 6 plus the existing MainActor defaults can accidentally isolate expensive work; measure and declare worker isolation deliberately.

Use one app target, one unit-test target and one UI-test target. Start with App, DesignSystem, Core/Models, Core/Persistence, Features/Onboarding and Features/Settings plus tab destinations. Create other feature folders only when needed. No package dependencies, backend, app-group capability, widgets, AI SDK wrapper or generic repository framework in M1. Use built-in Swift Testing for logic/persistence and XCTest for UI. App composition injects a model container and preferences; add narrow service boundaries when a real behavior needs substitution.

## Persistence, schema and migration

**Proposed:** SwiftData local store, explicitly `cloudKitDatabase: .none` until consent and sync validation. Make persistence initialization throwing and visible: a store failure offers retry/support information, preserves files, and never falls back silently to an empty store. Use explicit saves at meaningful boundaries; autosave alone is not a durability promise.

Apple documents that automatic SwiftData/CloudKit sync disallows unique constraints, requires optional relationships and does not support the deny deletion rule. Use defaults or optional scalar fields, stable UUIDs, explicit inverse relationships and application-level validation/deduplication. These compatibility choices do not prove sync behavior. [Apple: SwiftData sync](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices)

The companion DATA_MODELS proposal defines cardinality, privacy boundaries, date rules and lifecycle. M1 should freeze only the minimum versioned entry envelope after the validation gate; do not implement every conceptual entity. Store schema version and encrypted payload format version separately. Start with VersionedSchema and SchemaMigrationPlan; future fixtures must be created with their original schema, reopened with the new version, and checked for IDs, timestamps, relationships and decryptability. Take a consistent recoverable store snapshot before a risky migration, not a live copy of SQLite without its sidecars. Failed migration preserves the original. Do not promise downgrade reopening; restore a compatible backup/export instead. [Apple: SchemaMigrationPlan](https://developer.apple.com/documentation/swiftdata/schemamigrationplan)

CloudKit production schema changes are additive; local migration success is insufficient to prove old/new client interoperability. Never deploy development schema during M0/M1 or reset a production container. [Apple: production schema](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema)

## Optional iCloud synchronization

Compare before choosing:

| Approach | Benefit | Principal limitation | Recommendation |
|---|---|---|---|
| SwiftData automatic CloudKit | Least sync implementation; aligns with baseline | Limited conflict control; opt-in/off transitions, encrypted envelope merge and external media need proof | First disposable candidate |
| Local SwiftData plus CKSyncEngine | Explicit record, conflict and asset lifecycle control | Must persist sync state/outbox and implement account changes, conflicts and deletions | Fallback only if first candidate cannot meet requirements |
| iCloud Drive file sync | Useful for user exports | Not a journal database conflict or relationship solution | Export only |

Use private user data, never public database records. Capabilities/account authorization are prerequisites for a real sync experiment. Automatic sync must never be enabled just by entitlement discovery. Do not have automatic SwiftData mirroring and custom CloudKit code own the same records. Apple’s CKSyncEngine handles scheduling but leaves application-specific conflicts and account-change handling to the app. [Apple: CKSyncEngine](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5)

Proposed semantics to test: off retains the complete local library and leaves remote data intact; deleting cloud data is a distinct authenticated operation. Enable performs a non-destructive merge, not an overwrite. Export/download outstanding remote assets before advertising a fully local library. Account switch isolates the former account and requires an explicit decision before uploading any local library into another account. Distinguish unavailable iCloud, quota exhaustion, pending upload, missing remote files and missing keys from an empty journal.

Never resolve concurrent prose edits by silent last-writer-wins. Preserve a conflict copy and both payloads; use stable revision IDs and base revision information where the chosen sync layer permits it. Same-ID duplicates require reconciliation. Explicit deletion/tombstones must beat stale replicas without erasing a concurrent edit silently; preserve a recoverable conflict where needed. Retain tombstones until a defined safe compaction/resync protocol; a fixed short TTL alone lets long-offline devices resurrect deleted entries. Sync is eventual and is not a backup.

**Unverified gate:** two signed devices using synthetic data must demonstrate off→on→off→on, concurrent edit/edit and edit/delete, offline replay, missing assets/keys, quota failure, interrupted transfers, account switch and reinstall recovery. Automatic mirroring may not expose enough revision/conflict information; if it fails, return with evidence and a revised plan before adopting CKSyncEngine. Do not leave this discovery until M7.

## Encryption, authentication and recovery

Threats: casual access to an unlocked device, lost device, screenshots/app-switcher previews, plaintext caches/exports, unauthorized extension surfaces, key loss, malicious/corrupt imports and accidental/synced deletion. Device compromise or an authorized recipient retaining an export cannot be solved by UI locks.

Data Protection protects files relative to device lock; LocalAuthentication authorizes an operation. Neither alone makes a per-entry lock cryptographic. Proposed locked envelope includes title/body, mood/note, tags/category, location, event time, template content and attachment descriptors. Keep only opaque identity, payload version, revision/key identifiers and necessary lifecycle fields outside it; even update timing and attachment sizes leak metadata. Locked entries must not enter plaintext indexes or derived caches. Encrypt sensitive payloads from initial persistence, including drafts, rather than attempting to erase old plaintext SQLite pages when an entry is later locked. Ordinary and individually locked entries need distinct key-access policy so app-wide access does not unlock protected entries implicitly.

Use CryptoKit authenticated encryption (candidate AES-GCM with random keys/nonces, authenticated record ID and payload version), plus per-attachment keys. Never reuse nonce/key pairs. Authenticate before releasing plaintext; fail closed on corruption, missing key or biometric failure. Stream/chunk large encrypted media with an authenticated manifest and unique per-chunk nonces; do not invent or ship a cryptographic file format without review and tamper/truncation/reorder tests. Export/decrypted playback temps require protection, cleanup and explicit lifetime management.

Key proposal needing validation: random data keys wrapped by a vault key; device access via a Keychain-protected wrapper; a separate user-held high-entropy recovery secret for recoverable export/cross-device enrollment. Decide whether an iCloud Keychain wrapper is permitted only with explicit sync consent. Do not treat a short app PIN as a data encryption key. A device passcode fallback is different from an independent Sulat passcode; approval must settle that requirement before authentication code.

Apple disallows combining synchronizable Keychain items with ThisDeviceOnly accessibility. WhenPasscodeSetThisDeviceOnly keys do not migrate and are deleted if the device passcode is removed. Thus one key setting cannot simultaneously provide device-only protection and transparent cross-device recovery. [Apple: synchronizable keys](https://developer.apple.com/documentation/security/ksecattrsynchronizable), [Apple: passcode-bound keys](https://developer.apple.com/documentation/security/ksecattraccessiblewhenpasscodesetthisdeviceonly)

Recommended recovery UX: user verifies a recovery secret before enabling protected sync; losing all accessible wrappers and the secret makes data unrecoverable, with no server reset. Missing keys must preserve ciphertext and show recovery, never regenerate keys over old data. Rotation must retain old wrappers until re-encryption and recovery are verified. Independent Sulat passcode, if retained, requires a reviewed password KDF with per-user salt, persistent retry/backoff and recovery; CryptoKit hashing is not a password KDF. No approval is implied for weakening the passcode requirement.

CloudKit encrypted fields and CKAsset encryption are platform features, not proof of Sulat’s end-to-end guarantees or its key lifecycle. References remain server-readable. Application-encrypted media is a separate decision. No E2EE claim until independent review and recovery tests. [Apple: encryptedValues](https://developer.apple.com/documentation/cloudkit/ckrecord/encryptedvalues)

Propose complete protection for local sensitive database, WAL/SHM, imported originals, thumbnails and staging files. Validate actual attributes and protected-data lock/unlock behavior on device; full protection can pause background persistence. Background sync may transfer ciphertext only if its storage policy permits that; do not weaken protection merely to keep background tasks running. [Apple: file protection](https://developer.apple.com/documentation/uikit/encrypting-your-app-s-files)

## Attachments and backup policy

Application Support holds managed originals under opaque relative IDs, not photo-library identifiers, absolute sandbox paths or expiring picker URLs. Capture security-scoped access only during copy. Validate UTType, file signatures where applicable, actual bytes and available disk space; sanitize display names, never execute documents or fetch link previews automatically. Keep originals unless the user knowingly chooses a compressed replacement; encoding can change metadata, orientation and quality.

Proposed lifecycle: protected staging → validation/encryption/thumbnail → atomic file move → saved attachment reference → pending sync → available. File and database writes are not one atomic transaction: retain an operation journal and reconcile interrupted states. Expose failure/cancellation; never report a completed attachment when its file is absent. Remove logically before asynchronous physical cleanup; do not delete a shared/remote asset until no live reference or recoverable conflict needs it. Allow thumbnails to be regenerated; never evict the sole original. Handle offline placeholders, interrupted audio/video, import cancellation, disk full and app termination.

A local file path does not sync bytes. Prototype explicit CKAsset transfer or proven managed binary storage, including large media, before selecting one. Avoid loading entire videos into Data or assuming SwiftData external storage gives every required lifecycle guarantee. Propose a reviewable initial per-file limit (100 MiB) and per-import budget (250 MiB), with clear errors, streaming and user-visible storage usage; these are product proposals, not platform limits. Measure before finalizing; never silently drop an attachment type or transcode a document.

Proposed backup default: include the local durable library and required recovery material in a deliberately tested recoverable backup strategy; exclude reproducible thumbnails/caches and transient plaintext exports. Sync-off does not automatically mean exclusion from the user’s device iCloud Backup; disclose the distinction and approve backup policy. Never exclude the only original assuming CloudKit has uploaded it. Restore keys and payloads together in validation; cloud sync and exports are separate copies with distinct deletion consequences.

## Notifications and personalization

Rule-based local selection is feasible with no server: explicitly opted-in history, only unlocked/authorized content, bundled original/licensed text, deterministic eligibility and repetition suppression. Do not persist mood names, journal excerpts or identifying payloads into notification request IDs/userInfo. Default lock-screen copy stays generic, even when private selection was personalized. Permission denial, no history and locked data all use safe fallback.

Propose a seven-day rolling horizon, at most four deliveries per day (28 one-shot requests), with room for generic repeating fallback and other reminders; enforce an app-wide budget of 48. These are proposed product budgets. Apple’s archived UILocalNotification documentation states a 64-request cap; treat it conservatively, not as a newly verified guarantee for current UserNotifications. Read back pending requests and verify the installed OS behavior in M6. [Apple: documented legacy limit](https://developer.apple.com/documentation/uikit/uilocalnotification)

Reconcile at launch/foreground, relevant saves and preference/time-zone changes using stable nonsensitive IDs; cancel stale personalized requests when consent is revoked. Calendar-based local schedules must handle DST skipped/repeated times, travel, disabled permissions, Focus and notification summaries. A generic repeating fallback may remain after the rolling horizon, but cannot dynamically personalize itself. Background refresh runs when iOS chooses, so fresh daily personalization while the app stays closed cannot be guaranteed. [Apple: background scheduling](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app)

## Themes, typography and future AI

Five curated palettes × system/light/dark is feasible through centralized semantic tokens. Use native TabView, NavigationStack and semantic system text styles; default system font only in M1. Native serif remains a separate design-review proposal. Persist local theme ID and appearance outside secret storage; unknown values fall back safely. Add onPrimary, separator, focus, disabled, destructive and chart tokens. Proposed colors are not approved accessible pairs: validate text at 4.5:1, large text at 3:1, meaningful controls at 3:1, plus VoiceOver, increased contrast, Reduce Motion and accessibility text sizes. Accent swatches are decorative until their foreground pairing is verified. Later widgets need an explicit shared preference/privacy snapshot rather than direct access to protected journal content.

Foundation Models is optional from iOS 26, separately gated by model availability, eligible hardware, enabled Apple Intelligence, downloaded model and supported language. Core remains useful without it. Availability must be checked at use time, not just app launch. [Apple: availability reasons](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/availability-swift.enum/unavailablereason), [Apple: framework availability](https://developer.apple.com/documentation/foundationmodels/updating-prompts-for-new-model-versions)

Apple documents a 4,096-token session context for the on-device model; full-history conversational journaling needs bounded retrieval/chunking and clear omissions. Treat this as version-specific and recheck at M10. Do not send content to a cloud model as an automatic fallback. Journal text is untrusted input; generation must have no autonomous tools or permission to change the library. Test refusals, unsupported language, hallucination, prompt injection, cancellation, memory/thermal pressure and model updates. Keep consent and generated-output retention explicit; locked data excluded by default. No model download or AI wrapper in M1. [Apple: context window](https://developer.apple.com/documentation/foundationmodels/managing-the-context-window)

## Dependencies, costs and approval gates

No external dependency is presently justified. Simulator-only M1 work needs no invented signing identity; physical device, iCloud and distribution depend on owner-controlled identifiers, entitlements and membership. Apple lists Developer Program membership at USD 99 annually (local pricing/eligibility varies), so a one-time app price does not eliminate recurring developer costs. Users may need paid iCloud storage for media; quota failures must remain recoverable. Message licensing, hardware, device testing and ongoing OS maintenance also have costs. No paid external API or dedicated backend is proposed. [Apple: enrollment](https://developer.apple.com/help/account/membership/program-enrollment/)

Approval decisions are enumerated in DECISIONS. High-risk validations need explicit permission to create disposable prototypes and, separately, owner-provided signing/container/device access. None were run in M0. Approving M1 foundations must not be interpreted as approving E2EE claims, recovery tradeoffs, a production cloud schema or later milestones. See M1_PLAN for the exact stop conditions.

## Executed checks and limits

Executed from the inspected checkout (2026-11-28):

- `pwd`; `ls -la`; `rg --files --hidden -g '!.git/**'`; reads of baseline documents, prompts, Swift template and project settings.
- `git status --short`; `git diff --stat`; `git log -1 --format='%h %s'` (initial commit `caa554b`).
- `xcode-select -p`; `xcodebuild -version`; `swift --version`; `sw_vers`.
- `xcodebuild -showsdks`; `xcrun simctl list runtimes`; `xcrun simctl list devices available`.
- `xcodebuild -list -project sulat.xcodeproj`; `xcodebuild -showdestinations -project sulat.xcodeproj -scheme sulat` (exit 0, warning noted above).
- `rg` and targeted Python reads of installed SwiftData/FoundationModels `.swiftinterface` declarations; SHA-256 capture of existing non-document source/project files for preservation verification.
- Read current Apple primary documentation linked above. Documentation evidence establishes constraints, not functioning app behavior.

No build, test, simulator boot, benchmark, encryption/sync prototype, migration, attachment import, notification delivery, accessibility certification or real-device validation was executed. Documentation integrity and source-preservation checks are recorded in DEVELOPMENT. M0 deliverables are ready for owner review; feasibility gates remain open.
