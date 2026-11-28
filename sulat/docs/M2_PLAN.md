# M2 — Encrypted local journaling plan

Prepared 2026-11-29. **Implementation approved by owner on 2026-11-29.** Owner approved the amended local-first M1 handoff and preparation of this plan. M1 is accepted against its amended scope; cloud/full device-restore validation remains a pre-release M7 gate.

## Outcome and boundary

Deliver offline text journaling: multiple entries daily, optional title/body, backdating, encrypted drafts and recovery, timeline, search, categories/tags, favorites, duplication and deletion. Today gains a working quick-entry action and recent entries. Keep other tabs clearly unavailable until their milestones.

No mood/attachment/template flows, insights, reminders, sync, exports, widgets, AI or complete app/individual-entry lock UI. These remain their owning milestones. No plaintext interim database, separate Sulat PIN, backend or external package. Individual protected-entry authorization must remain distinct from ordinary app access in the eventual security design.

## Ordered implementation and gates

### 1. Freeze the local storage/security contract before CRUD

Document the concrete schema and key/payload formats in DATA_MODELS and SECURITY before accepting journal content. Proposed baseline: a versioned SwiftData envelope with stable UUID, payload/key version identifiers, encrypted bytes and only justified lifecycle/revision metadata. Title, body, event instant/timezone, category/tag associations and favorite state belong inside authenticated encryption. Do not use plaintext search indexes or content logs. Explicitly configure CloudKit off; avoid store uniqueness constraints that would preclude the future sync candidate.

Use random CryptoKit keys and authenticated encryption, binding record identity and format version to ciphertext. Separate database schema version from crypto payload version. Device authentication uses native APIs; never collect the device passcode. Store local key material in appropriately protected, non-synchronizing Keychain items. Missing keys, denied authentication and corrupt data are separate failure states; preserve ciphertext, never silently create replacement keys over an existing library.

Before implementation of real journaling, resolve the exact ordinary-entry key-access policy, future protected-entry separation, initial key enrollment, interrupted enrollment recovery and recovery-artifact format. Existing tests prove primitives, not this production contract. Do not invent a custom crypto protocol or silently weaken recovery if a design cannot satisfy these requirements; return with the concrete unresolved decision.

Recovery requires a user-held high-entropy code, encrypted data and versioned wrapped keys. M2 must provide a concrete local recovery-material retention/verification design and tests before real content can be written; full device replacement/reinstall/export UX is completed and validated in M7. A code alone is not a backup. No claim of E2EE or automatic restoration.

Acceptance: synthetic production-format fixtures save/reopen and decrypt; wrong identity/key/version/tampering fail closed; invalid recovery material preserves data; key/store initialization failures are visible and non-destructive. No plaintext title/body in store, sidecars, draft files or caches. Validate duplicate IDs at the application boundary. Test a real versioned disk migration using an original-schema fixture, retaining decryptability and identity.

### 2. Add the persistence boundary and startup behavior

Likely files: Core/Models (versioned entry/envelope/payload types), Core/Persistence (container/migration), narrow Core/Security key/encryption helpers, one journal repository, app composition/startup recovery view. Extend the existing LocalStore factory rather than introduce a generic data framework.

UI state remains MainActor-isolated; hand value snapshots across isolation boundaries, not live SwiftData objects. Keep encryption/batch decoding off the main actor where measurement warrants it. Repository owns validation, explicit saves and transaction errors. Startup failure offers retry/recovery information without deleting or substituting an empty store.

Acceptance: disk round-trip and edit/delete/reopen work without a network; missing key/store failure cannot look like an empty library; tests inject temporary stores, isolated Keychain services and synthetic data. UI tests must use an isolated test library before any real entries are accepted, instead of modifying the owner's journal.

### 3. Implement editor, drafts and recovery

Likely files: Features/Journal editor/view model, repository draft operations and Today quick-entry integration. Native text controls, optional title/body, date/time sheet and contextual metadata. Do not expose unavailable attachment/mood controls as working features.

Proposed draft policy: debounce 750 ms, explicit save on dismissal and bounded background transition; retain the last successfully saved revision on failure/termination. Show saving/saved/error states truthfully. Cancel and explicit discard are distinct; confirm discarding a nonempty draft. Whitespace-only title/body with no committed attachment cannot become a saved entry. Attachment-only support arrives with M4, without removing the release requirement.

Acceptance: create/edit multiple entries per day, backdate, duplicate with a new identity, relaunch recovered drafts, handle interrupted saves, and surface save errors without losing the prior persisted revision. No guarantee of recovering unsaved keystrokes after abrupt termination. Inject a clock/debounce scheduler for deterministic tests.

### 4. Implement timeline, search and metadata

Journal shows date-grouped timeline and meaningful empty/loading/error states. Proposed date rule: persist event instant and timezone; group using stored event timezone so travel does not silently move historical entries. Preserve immutable createdAt and update modified time only on successful edits. Owner approval of M2 includes this proposed grouping rule; streak/mood aggregation remains M5 scope.

Implement text search and combined M2 filters (date, category, tags, favorite), plus category/tag CRUD and favorites. Mood/emotion/attachment filters wait for their data milestones. Search decrypted authorized snapshots in memory; no persistent plaintext index. Use deterministic sorting with a stable ID tie-breaker. Category/tag removal unlinks entries instead of deleting them; label privacy follows entry authorization. Duplication copies values, not identity or future mutable linked mood records.

Acceptance: combined filters/search return correct fixtures; multiple same-day entries remain distinct; dates around midnight/DST and timezone edits group consistently; unauthorized content cannot enter previews/search/counts. Seed no personal sample content. Test realistic fixture sizes and paging/batching before decoding the entire library indiscriminately.

### 5. Implement deliberate deletion and verify the feature slice

Confirm deletion; use a documented local deletion/tombstone policy compatible with later sync. Do not add physical media cleanup before M4. Preserve encrypted conflict/recovery data where required; never promise secure erasure of flash pages or copies outside the app. Define retention/compaction explicitly before exposing irreversible purge.

Acceptance: deleted entries leave active search/timeline; reopening preserves deletion; tag/category references remain consistent; failed delete preserves the prior state. Accessibility/theme checks cover editor/timeline/search/confirmation at normal and accessibility text sizes. No content in notifications, widgets, logs or background snapshots; mask sensitive app content during backgrounding before real journaling is enabled.

## Verification and completion

Run focused unit/integration checks for the production schema/crypto/recovery boundary, real-disk CRUD/migration/draft failure paths, date grouping and filtering. Run isolated UI tests on installed iOS 17.0 simulator and the paired iPhone, covering create/edit/relaunch/search/delete and theme/accessibility regression. Keep device-only protection/auth checks on hardware; do not skip assertions to turn simulator-only limitations green. Compile Release and review tracked plus untracked diffs.

Use the established `sulat.xcodeproj` / `sulat` scheme and destinations in DEVELOPMENT; discover current destinations before running. Record exact commands/results and unverified gates. Reuse the working M1 checks rather than rerunning unrelated probes after every edit.

M2 is complete only when the encrypted storage contract and local recovery requirements above are satisfied, offline journaling/draft recovery/search/metadata flows have evidence, and no silent data-loss or privacy bypass remains. Update documentation and stop before M3. No commit/push without authorization.

## Approval and execution

The owner approved M2 implementation, including draft/date semantics and the security-first storage gate. Key/recovery and backup contracts are recorded in SECURITY; encrypted files may be included in standard device backups.

Execution status: M2 implementation complete against this approved local-first scope. See M2_IMPLEMENTATION for exact verification evidence and remaining pre-release gates. Stop before M3.
