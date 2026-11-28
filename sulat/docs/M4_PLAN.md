# M4 — Attachments implementation plan

Status: owner approved with “proceed” on 2026-11-30; implementation and verification in progress. Approval covers the bounded policies below; it does not authorize M5, sync, export or release.

## Outcome and scope

Add photos, videos, microphone recordings, documents, editable PencilKit drawings/handwriting and links to the existing unified journal. Support import/create, preview/playback, reorder, remove, draft recovery and independent entry duplication. Keep text and emotion optional: at least one committed attachment also makes an entry valid. Preserve Today’s immediate emotion logging, guided responses and all existing metadata.

Use existing SwiftUI editor/session/repository, native Apple frameworks and semantic themes. Keep iOS 17 minimum, offline operation, device-only Keychain key and recovery wrapper. No third-party packages, paid service or membership is needed for local media. CloudKit remains disabled; complete locks, restore/export and optional sync remain M7 gates. Quiet personalization remains M6/M10, without a chatbot or AI work here.

## Findings and dependencies

The current encrypted SwiftData envelope can carry new optional payload fields without changing its columns or cryptographic AAD. Existing entries have no attachment field; decoding missing fields must explicitly produce an empty collection. Current `isEmpty` measures authored text only; committed-entry validation must instead consider text, valid emotion or committed attachment. All session save/delete/duplicate/draft and startup validation paths need the same rule.

Existing AES-GCM/recovery code and the test-only 100 MiB chunk probe are useful foundations. The probe does not establish a production streaming format, crash consistency, memory bound or safe preview lifecycle. Production attachment encryption and transaction recovery must pass before enabling import. M2/M3 full-library loading must load descriptors only, never media bytes.

Xcode/OS evidence in DEVELOPMENT is historical; recheck toolchain, simulator and paired-device availability at implementation start. Native APIs must be compiled and exercised on iOS 17 and the available phone. No fresh environment or runtime test is claimed by this planning update.

## Approved policies

- Limit each file to 100 MiB of stored plaintext and each entry to 20 attachments, including links. Reject explicitly, never truncate. Audio recording stops at 30 minutes or the byte limit, whichever comes first, with a review/save choice. Check real streamed byte counts rather than trusting provider metadata. No total-library quota; show local usage and actionable low-space errors.
- Preserve imported originals by default. Offer an explicit smaller image/video copy with a size estimate; never silently replace an original. Cancel compression without losing the existing entry. Unsupported conversion can retain an otherwise supported original within limits.
- Links accept validated HTTP/HTTPS URLs and an optional user title, encrypted in the entry. No automatic web requests or rich-preview fetching. Open externally only after a user action; warn that the destination receives a normal browser request. Links require no local media file.
- Removal uses encrypted tombstones and retains encrypted media through M4, consistent with current journal retention. Explain that removal does not immediately free storage. No permanent-delete or secure-erasure claim. Automatic cleanup removes only demonstrably uncommitted staging/cache artifacts; uncertain or referenced files are preserved. Retention/purge and synced deletion require later review.
- Entry duplication creates new attachment identities and independent file keys/ciphertext, preserving source files. A cancelled/failed copy leaves the original unchanged and publishes no partial duplicate.

## 1. Define compatible descriptors and encrypted storage

Add a versioned attachment descriptor inside the encrypted entry: stable attachment ID, kind, order, original display name, UTType, byte count, managed relative object ID, file-format version, wrapped/embedded content key, optional encrypted thumbnail descriptor, drawing revision and deletion state. Store no absolute sandbox paths or plaintext filenames, URLs, captions or media metadata. Validate bounded names, allowed kinds, unique identities, ownership and relative paths. Reject traversal and symlinks escaping the managed root.

Use fresh random 256-bit per-object keys, stored only inside the encrypted descriptor protected by the existing vault key. Use CryptoKit AES-GCM with fresh framework-generated nonces for independently authenticated bounded chunks. Specify canonical header encoding and AAD including format version, attachment/object identity, representation kind, chunk index and declared total size/count. Authenticate header/terminal completeness; reject reorder, duplication, substitution, truncation, oversized lengths and trailing bytes before treating an object as valid. Thumbnail objects have separate identities/keys. Do not reuse the test prototype format without this specification and review.

Use an actor-owned file service for bounded reads/encryption/decryption and serialized lifecycle operations. Do heavy work off the UI actor; do not pass SwiftData models across actors. Default chunk size proposal: 1 MiB, with bounded concurrency and backpressure. Large files must not be loaded into one Data value. Ciphertext has opaque filenames; all managed directories/files, including staging and transient previews, receive Complete file protection. Encrypted originals and required descriptors follow the approved device-backup inclusion policy; disposable caches are excluded.

Acceptance: frozen M2/M3 fixtures reopen unchanged; descriptor round trips preserve all values; unknown formats fail visibly without resetting data. Tamper/wrong-key/identity/header/chunk/truncation tests reject safely. Synthetic sensitive names/URLs/content do not appear in persistent plaintext. Measure memory with 100 MiB imports; document actual peaks and bounded processing rather than claiming constant total process memory.

## 2. Make file/database operations recoverable

A filesystem rename and SwiftData save are not one atomic transaction. Use an encrypted, protected operation journal containing intended entry/revision and object IDs. Import into an operation-owned staging area, finish/authenticate encrypted objects, publish them by same-volume moves, then commit the entry descriptor in the existing explicit database transaction. Publish UI success only after both sides succeed. Persist operation state before each irreversible boundary; reconcile interrupted operations before exposing affected entries. Retain enough prior state to retry or roll back without deleting referenced data.

Serialize competing save/remove/import operations against entry revisions. A late task must not overwrite newer text, emotion or attachment edits. Cancellation closes security-scoped resources, file handles and transcoders, and cleans only its own uncommitted artifacts. Storage errors leave the previous committed revision usable. Background expiration/device lock interrupts safely; promise foreground retry, not guaranteed background completion.

Acceptance: inject failure/termination before and after staging, final move, database commit and cleanup. Relaunch yields the prior complete revision or the new complete revision, never a saved descriptor pointing to an incomplete object. Repeated reconciliation is idempotent. Missing/corrupt referenced objects produce visible unavailable/retry states without silently removing entries. Recover valid text/emotion even when media cannot be opened. Draft discard and duplication obey the retention policy above.

## 3. Implement native creation, import and preview

- Photos/video: PhotosPicker with bounded selection and file-backed transfer; support provider/iCloud-download delay, cancel and per-item errors. No broad library permission solely for picker use. Use ImageIO downsampling for thumbnails and AVFoundation/AVKit for video validation, optional conversion and playback. Camera capture is outside this bounded milestone; importing captured photos/video is included.
- Audio: AVFoundation recording with contextual microphone permission, visible elapsed time/size, explicit stop/review/save/discard and interruption/route-change handling. Denial must preserve ordinary writing. Do not silently resume recording after interruption.
- Documents: native file importer/security-scoped access; copy validated content into managed storage before releasing access. Preserve supported opaque documents and report when a preview is unavailable. Do not execute imported content. Use bounded native PDF/image previews or Quick Look where appropriate.
- Drawing: native PencilKit canvas usable by finger on iPhone, save editable PKDrawing data and encrypted rendered thumbnail. Editing produces a new committed representation without destroying the last saved drawing on failure. No Apple Pencil requirement on iPhone.
- Links: native validated URL/title form; tap-to-open only. No network metadata fetch or embedded remote content.

Some native preview/player APIs require plaintext file URLs. Use short-lived, Complete-protected, backup-excluded files only when required, never persistent plaintext thumbnails. Clean on dismissal, interruption, inactive scene and next launch after crashes. Cancel playback and cover every presented surface when inactive. Clearly document that cleanup is best effort until relaunch after a crash; no claim of forensic secure erasure. Assess native preview caching and avoid an API if its retention cannot meet policy. Never log provider URLs, filenames or contents.

Acceptance: every type creates/imports, previews, reorders, removes and reopens offline; drawing remains editable. Unsupported/corrupt/oversize files, revoked provider access, low disk, denied mic, interruption and cancellation show useful errors without losing other successful items or journal edits. Native previews expose no share/export action that bypasses the deferred export policy.

## 4. Integrate the unified journal experience

Add a compact attachment section/menu to the common editor, accessible progress/cancel controls and per-item preview/error actions. Use the established fonts, semantic colors, privacy covers, 44-point controls and native reorder accessibility actions. Avoid media payload loading in the timeline; use bounded decrypted thumbnails only for visible items. Add attachment-type filtering and a meaningful attachment-only row label. Keep search local over authorized text/descriptors, with no OCR/transcription or disk plaintext index.

Acceptance: text-only, emotion-only, attachment-only and mixed entries all persist/reopen. A pending/failed import alone cannot commit an empty entry. Removing the last valid attachment requires text/emotion, retaining a draft or explicit discard; no invalid committed state. Autosave/relaunch/reorder/remove/duplicate retain exact IDs, order, timestamps and metadata as specified. Existing Home emotion, template, search, category/tag/favorite and draft flows regress unchanged.

## 5. Verify and hand off

Use synthetic fixtures and isolated test storage/preferences/Keychain only. Run compatibility, cryptographic format and transaction fault tests before UI work depends on them. Exercise all six types on iOS 17 simulator and paired iPhone, including real microphone permission/recording and native drawing. Re-run relevant journal/reflection/security regressions, XXXL accessibility audits and theme contrast checks. Verify file-protection metadata on hardware; distinguish it from lock-time availability. Record manual VoiceOver/native preview/cache checks separately and keep unexecuted cases explicit.

Build Release; validate privacy purpose strings/manifest and project plist. Check docs membership exceptions, no Markdown in app resources, diff and whitespace. Record exact commands/results, media memory/timing evidence, remaining release gates and supported preview formats in M4_IMPLEMENTATION and DEVELOPMENT. Do not call M4 complete with a missing attachment type, unresolved integrity/loss bug or bypassed assertion.

## Risks and stop condition

Highest risks are crash windows across file/database stores, plaintext native-preview remnants, key/backup consistency, unbounded provider/transcode memory, iOS-version differences and concurrent autosave overwrites. Crypto-format/operation-journal review and fault injection are required evidence. If a native API cannot satisfy the privacy/lifecycle policy, stop at the specific boundary and propose the smallest scoped alternative; do not silently weaken encryption or remove a required type.

Owner approval includes this plan and its size/retention/link/duplication policies. Stop after verified M4 handoff. No M5, commit or push is authorized.

Validation update (2026-11-30): owner chose simulator continuation when physical UI testing was blocked by a locked phone. Record remaining physical media checks explicitly; this does not declare them passed or remove release security/restore gates.
