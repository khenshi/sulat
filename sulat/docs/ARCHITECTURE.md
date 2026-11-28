# Proposed architecture — validate in M0
Swift + SwiftUI; feature-based MVVM with repositories/services where useful. SwiftData local persistence; optional CloudKit sync. Local store is the primary working store. No backend for core features. Use async/await, actor isolation and dependency injection where testability benefits.

## Native frameworks
SwiftData, CloudKit, LocalAuthentication, Keychain, CryptoKit, PhotosUI, AVKit, AVFoundation, PencilKit, UniformTypeIdentifiers, FileManager, MapKit, CoreLocation, Swift Charts, UserNotifications, BackgroundTasks, WidgetKit, App Intents, PDFKit/Core Graphics, Foundation Models (optional), Swift Testing/XCTest.

## Proposed layout (create in M1)
```
Sulat/
  App/
  Core/Models/
  Core/Persistence/
  Core/Repositories/
  Core/Services/
  Core/Security/
  Core/Utilities/
  Features/Onboarding/
  Features/Today/
  Features/Journal/
  Features/Mood/
  Features/Attachments/
  Features/Templates/
  Features/Memories/
  Features/Insights/
  Features/DailyReflections/
  Features/AIReflection/
  Features/Settings/
  DesignSystem/
  Resources/
SulatTests/
SulatUITests/
```
Adapt to Xcode target conventions; do not create empty abstractions unnecessarily.

## Technical validation
Determine deployment target from installed SDK and required APIs. Gate newer features at runtime. Prototype SwiftData/CloudKit schema compatibility, optional sync transitions, conflict handling, encrypted payload/key recovery and cross-device behavior, attachment sync and file protection. Local file paths alone do not sync media; design explicit asset transfer and lifecycle. Evaluate storage quotas, backup policy and migration. Define notification scheduling horizon and fallback. Validate Foundation Models availability and limitations. Document findings before schema commitment. No production scaffolding in M0.

## M0 review disposition — 2026-11-28

The native architecture remains a proposal. M0_VALIDATION documents platform evidence and tradeoffs; M1_PLAN defines the approval gate. Proposed iOS 17 core uses SwiftData locally with sync explicitly off, and optional Foundation Models is isolated to iOS 26+ later. Prefer the existing project over a second scaffold after approval; only create feature folders actually needed.

Before production schema commitment, approve and run disposable encryption/key-recovery, versioned-store and media/sync experiments. Automatic SwiftData CloudKit is the lowest-complexity candidate, not a verified fit for conflict preservation or optional transitions. Do not run it alongside custom sync ownership of the same records. CKSyncEngine is a separately reviewed fallback, not an added M1 dependency. Actor-isolated workers must keep media processing off the UI actor. No third-party package is proposed.

## M1 implementation disposition
The existing project is now iPhone-only, minimum iOS 17, Swift 6. UI preferences use an explicitly MainActor observable object with injected UserDefaults. Swift models/value types keep the default nonisolated context; MainActor is explicit for UI state rather than global for all work. Native SwiftUI views cover navigation, appearance and onboarding; no view-model/service hierarchy is needed for these simple flows. The local-only container factory is implemented, but versioned encrypted-envelope models are synthetic test fixtures only. No runtime journal ModelContainer is opened before the production recovery/schema gate passes. See M1_IMPLEMENTATION.

## Authentication direction — owner approved 2026-11-29
Use native LocalAuthentication/Keychain device authentication rather than a separate Sulat passcode. Keep recovery independent through a user-held code and encrypted key wrappers. The production journal schema remains gated on concrete key lifecycle and sync decisions; no custom PIN service/KDF or backend is introduced. Current test-only Keychain fixtures are isolated from the app composition and use no synchronization.

## M2 implemented local boundary
App composition owns AppPreferences and a MainActor observable JournalSession. JournalRepository owns the explicit local SwiftData context and transactions. It fetches encrypted value snapshots in 100-row batches; runtime CryptoKit/JSON decoding executes in a detached task, returning Sendable documents before the session publishes ready state. Live models never cross actor boundaries. Initial library loading is all-or-nothing on authentication failure. Entry writes are small explicit transactions on the owning actor; no third-party persistence/crypto packages.

Journal views edit detached value snapshots, not persistent models. DraftAutosave owns cancellable debounce work with an injectable wait function. Scene transition/disposal cancels stale work; explicit saves update observable snapshots only after disk success. Query filters run over authorized in-memory values, and rendered rows page by 50. Current text-only library loading decrypts the full library; the 1,000-entry synthetic benchmark is recorded in M2_IMPLEMENTATION. Larger libraries may require incremental authorized search and memory budgeting before media/large-history rollout.

## M4 attachment boundary — under verification

AttachmentStore is an actor owning immutable chunk-encrypted files and authenticated operation receipts. SwiftData continues to store only encrypted journal documents; entry descriptors refer to opaque object identities, not sandbox URLs. Files are published before the existing database transaction; authenticated startup reconciliation cleans only proven uncommitted objects and preserves referenced tombstones. UI imports update detached entry values, then use the shared autosave/explicit-save boundary. Media bytes are never included in full-library loading or search. AttachmentMedia uses native ImageIO/AVFoundation validation/conversion and bounded thumbnails; native file URL previews are temporary protected files. No cloud transport, general file framework or external dependency is introduced.


M5 implementation: JournalSession advances an observable revision only after successful publication. JournalProjection computes immutable allowed-ID analytics snapshots in a detached task and checks generation/cancellation before publication; scene changes clear reports. Civil-day aggregation is pure, with no new persistent index. Memories destinations recompute from current reports and resolve live entry IDs through the existing editor. Photos page through at most 50 descriptors and reuse encrypted thumbnails/previews. MapKit views exist only while the separate allowMaps preference is enabled; local labels/coordinates remain available without maps.


M6 implemented — approved 2026-12-01: a small injectable UserNotifications adapter and one serial, generation-checked reconciliation coordinator owns generic request IDs/budget/cancellation/readback. Private rule snapshots and encrypted selection history remain in the foreground ready-library domain; routing waits for readiness and defers while the common editor is open, using presentation-owner IDs without persisting UI state. Seven-day weekly generic requests supply fallback without BackgroundTasks registration, APNs, a backend or background decryption. OS queue and preference updates are not atomic; reconcile to durable desired state after interruption. M6_PLAN records the approved scope; M6_IMPLEMENTATION records verification limits.


M7 planning (2026-12-01): M7_PLAN proposes explicit authentication epochs/grants, authenticated key retrieval, a separate protected-entry domain, versioned keyring and verified generation publication, plus logical encrypted backup and native exports. Current single-key/all-document session and attachment reconciliation require deliberate changes; this is not implemented. CloudKit/iCloud Keychain are owner-deferred, with no cloud architecture selected.

## Integrated M7 local security (2026-12-03)

`JournalSession` owns epoch-scoped app/entry/ownership grants, mutation barriers and revocation. `JournalSecurityStorage` owns native key operations and verified transitions. `JournalGenerationStage` authenticates logical rows/media and optional retained-key custody; `JournalGenerationPublisher` serializes durable selection and forward-only retirement. Ordinary projections never receive opened sealed documents. A private selected editor uses a temporary encrypted store and only its selected content key; private label edits reseal into that bundle, while shared-template creation is unavailable in the private editing session.

`JournalBackupPackage` handles bounded logical ciphertext packages independently of SwiftData’s physical schema. Explicit replacement uses new roots and encrypted retention of previous key custody at original ciphertext paths. `JournalReadableExport` owns native TextKit PDF and inert Markdown/text output; root-owned native Files/share presentation carries the presenting epoch. `JournalDeletion` uses an authenticated sibling intent marker and cold-launch-only physical removal. Optional authenticated generation reset IDs make consent invalidation replayable after interruption. These services add no network, cloud entitlement, dependency, account or AI integration. See M7_IMPLEMENTATION for verification and open release gates.

## M8 proposal — planning only, 2026-12-03

M8_PLAN recommends one generic WidgetKit extension with no journal/key/shared-container access, app-bundle foreground capture intents, and a small typed request coordinator integrated with existing editor/security/notification ownership. Only pure route and theme values are shared as source. External emotion requests require in-app confirmation through existing atomic entry/emotion saves; no extension writer, schema migration or background decryption is proposed. Widget appearance is configured per instance rather than synchronized through app preferences. Current SDK foreground-mode compatibility and Personal Team installation/discovery require M8-A proof after approval. This is a proposed architecture, not implemented behavior.


M8 approved implementation checkpoint (2026-12-04): the generic WidgetKit target shares only pure theme/route source. App-only intents and strict URLs feed a memory-only bounded inbox. CaptureLifecycle arbitrates readiness, authorization and existing native/editor ownership; revocation and background clear requests. External emotion confirmation uses the existing atomic unified save path with stable IDs/time across retries. No persistence/key/schema change or shared container is added. Runtime and device limits are tracked in M8_IMPLEMENTATION.

M8 final routing boundary (2026-12-04): CaptureInbox owns the checked presentation transition; CaptureLifecycle supplies live scene/readiness/native-modal context. The same path is covered by the readiness, authorization, protected editing, ownership, expiry and cancellation matrix. Only pure CaptureAction and JournalTheme sources enter the extension; journal persistence and keys remain app-only. Explicit emotion confirmation uses stable unified-entry identity and confirmation-time timestamp. No schema or storage migration is needed.


M8 final widget boundary (2026-12-05): the extension shares only pure CaptureAction and JournalTheme definitions. Accented emoji rendering uses UIKit to create static native glyph images in memory, without journal/key/file access. Test-only Vision OCR reads actual native gallery screenshots; it is not shipped AI or a production dependency. The foreground app remains the sole journal writer. See M8_IMPLEMENTATION for runtime proof and physical exclusions.


## First-use initialization — 2026-12-05

The app composition explicitly enables JournalSession automatic setup. Only absent vault + absent store + absent secured generation permits fresh device-only initialization. Existing legacy verification/recovery and M7 pending/locked states retain their gates. `recoveryDeferred` is derived from actual vault format when loaded and cleared by adoption of a verified M7 security generation. It is not an authorization preference. Today links to existing Security & recovery; that flow verifies a proposed code and native ownership before performing the existing staged upgrade. UI tests of old v1 enrollment explicitly request the DEBUG legacy fixture inside a validated UUID namespace; new first-run tests use the production auto-setup path. Unit callers can continue testing explicit enrollment; the app opts in at composition. No release-accessible test switch or storage-sharing boundary was added.
