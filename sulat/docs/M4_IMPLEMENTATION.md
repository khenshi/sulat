# M4 — Local attachments implementation handoff

Status (2026-11-30): local implementation and simulator acceptance delivered; ready for owner review. M4_PLAN was approved with “proceed”. The owner subsequently chose “Continue with simulator for now” after a locked iPhone blocked UI testing. Physical media follow-up remains unverified, not silently passed. M5 is not authorized by this handoff.

## Delivered behavior

The common journal editor has an Attachments button for photos/video, microphone recordings, documents, editable PencilKit drawings/handwriting and HTTP/HTTPS links. Attachments support preview/playback, ordering, removal and independent entry duplication with progress/cancellation. Timeline rows show attachment counts and support attachment-type filters; local search includes authorized display names/links without a plaintext index. Existing text, emotion, guided responses, metadata and original entry timestamps are preserved.

An entry can contain only attachments, only emotion, only authored text or any combination. Pending/failed imports cannot make an empty entry valid. Cancelling an untouched new entry does not create a draft. Removing the last content from a committed entry requires replacement content or explicit Keep as draft. Drawing replacement preserves active order and keeps the previous encrypted representation as a tombstone.

Approved limits: 100 MiB per stored file, 20 active attachments per entry; recordings stop at 30 minutes or the byte guard. Images/video preserve the imported representation by default. An explicit smaller-copy option uses ImageIO JPEG (up to 2,048 pixels, 80%) or AVFoundation medium-quality MP4; final stored size is displayed. Output size depends on source content; no exact pre-conversion size guarantee is claimed. Unsupported conversion can be retried with the original option. No automatic network requests for links; browser opening requires user action and confirmation. Camera capture, transcription and OCR are outside this milestone.

Removed encrypted media is retained through M4, including entry/draft tombstones. Removal does not immediately free storage; this is stated in the manager/Settings. Automatic reconciliation removes only receipt-proven uncommitted objects/staging and disposable previews. Unknown files are preserved. No permanent-purge or forensic secure-erasure claim is made.

## Storage and compatibility

JournalEntry optionally encodes ordered attachmentItems inside its existing encrypted payload. Missing fields decode as no attachments. Descriptors contain opaque IDs, kind, bounded name/UTType/URL, size, format version, per-object key, optional encrypted thumbnail and removal state. Absolute sandbox URLs are never persisted. Envelope columns, SwiftData schema and journal cipher AAD remain unchanged; frozen M2/M3 compatibility tests pass. Downgrading to clients that do not preserve attachments is unsupported.

AttachmentStore is an actor owning bounded file IO and immutable objects. Each object has a fresh random 256-bit AES-GCM key stored only inside the encrypted entry descriptor. Thumbnails are independently encrypted objects/keys. Media bytes are not loaded with the full journal library. Ordinary key/recovery policy is unchanged; no app/entry lock, CloudKit or external service is enabled.

File format 1: ASCII SLATMED1 (8 bytes), uppercase object UUID (36 bytes), big-endian UInt64 plaintext size, big-endian UInt32 chunk size (1 MiB). Each combined AES-GCM chunk has a fresh framework-generated nonce and authenticates domain sulat.attachment/1, the exact header, representation kind padded to 16 bytes and big-endian UInt32 chunk index. Kind comes from the encrypted descriptor and is not exposed in the file header. Chunk lengths derive from validated size. A mandatory empty terminal chunk binds completeness; trailing data fails. The 56-byte header and 28-byte per-chunk/terminal overhead are part of the format. Opaque filenames/counts and file lengths remain observable technical metadata; size hiding is not claimed.

An encrypted operation receipt precedes staging. Receipts use separate AAD sulat.attachment-operation/1/<operation UUID>/<journal key UUID> and bounded decoding. Completed encrypted files are synchronized, moved within the managed volume and their directory synchronized before a database descriptor can commit. New file references are checked for complete published size and safe paths at the session save boundary, not only by views. JournalRepository uses fresh read/transaction contexts so a failed SwiftData save cannot poison later reads with stale registered values.

There is no filesystem/database atomic-transaction claim. A failed database save leaves the prior journal revision plus potentially an unreferenced encrypted object. Authenticated startup reconciliation compares receipts with the entire validated library, retaining references including tombstones and cleaning only provably uncommitted artifacts. It is idempotent. A missing/corrupt previously referenced file shows unavailable preview without dropping its entry. Directory symlinks, nonregular receipt files, duplicate identities and invalid descriptors fail safely.

## Native media and privacy

PhotosPicker grants access only to selected assets; no broad Photos authorization is requested. File importer access is security-scoped while copying/validating. ImageIO downsamples thumbnails; AVFoundation validates tracks, converts optional smaller video and records AAC; AVKit handles playback. PencilKit supports finger drawing on iPhone. PDFKit previews PDFs, blocks nonlocal actions and edit-menu exports; other opaque documents remain stored with an honest unavailable-preview state. No share/export route is added. Player external playback is disabled.

Native file URL previews and transfer/conversion working files are Complete-protected and backup-excluded. Previews are cleaned on dismissal/inactivity/next launch; image state is cleared while inactive. Abandoned working files are cleaned at app launch, not whenever another JournalSession starts. Encrypted originals/receipts follow the approved device-backup inclusion policy. Cleanup is best effort after crashes, not secure erasure.

Completed audio capture is encrypted before review/save; successful encryption removes the plaintext capture. If device locking prevents encryption, the unsaved capture remains Complete-protected and backup-excluded until foreground retry/discard. Leaving the recording screen discards unsaved audio, as stated in the UI. No background recording or automatic resume is enabled. Privacy covers remain applied to presented SwiftUI surfaces; exhaustive native fullscreen/app-switcher testing remains a device gate.

## Verification evidence

All fixtures use synthetic content and isolated storage/preferences/Keychain services. No owner library was reset; no personal passcode/biometrics were changed. No commit or push was performed.

| Run | Actual result |
|---|---|
| /tmp/sulat-m4-storage-final.log | 48 selected iOS 17 data/security/model/native-media tests plus actual photo-picker import/document cancellation UI scenario passed |
| /tmp/sulat-m4-acceptance.log | Previous 47-test data suite and all five attachment UI scenarios passed together: XXXL audits, denied microphone fallback, drawing create/edit, link-only entry/reopen/text editing, photo import/document cancellation |
| /tmp/sulat-m4-final-focused.log | 46-test earlier data suite, five attachment UI scenarios and custom-template historical-content UI regression passed together |
| /tmp/sulat-m4-integrated.log | Eight other existing foundation/journal/reflection UI scenarios passed; overall run failed older versions of the three subsequently corrected UI tests, so this is not an all-green run |
| /tmp/sulat-m4-device-final.log | Earlier 51 physical unit/security tests passed, including Complete file protection and backup attributes; precedes final storage/UI refinements |
| /tmp/sulat-m4-media-device.log | Earlier 10 focused physical media/integrity tests passed, including synthetic image/audio/video/PDF validation and video conversion/thumbnail |
| /tmp/sulat-m4-release-handoff.log | Final Release build passed, including the accurate microphone purpose string |

Current data coverage includes wrong key/kind/identity/size, header/ciphertext tampering, reorder/truncation/trailing data, empty and 100 MiB objects, cancellation, injected failure at file lifecycle checkpoints, surviving partial staging, idempotent reconciliation, retained tombstones, database failure, missing publication, symlink redirection, ordering/replacement/limits, independent keys on duplication and frozen older document fixtures. Existing mood/template/draft/query/date/security regressions remain enabled.

The final 100 MiB encryption/decryption round trip took 0.231 seconds on the iOS 17 simulator in the recorded run; process maximum RSS before/after was 556,400,640 bytes. This is a process-lifetime high-water measurement including other fixture/framework allocations, not an isolated import peak or universal budget. Per-chunk autorelease pools corrected avoidable accumulation seen in an earlier run. Further profiling of large native conversions/drawings belongs to device/performance QA.

Material issues found and corrected: stale values after a failed SwiftData save; capped toolbar text/clipped labels at XXXL; iOS 17 empty multiline TextField accessibility; zero-size native canvas accessibility and unreliable synthetic drawing gesture; ambiguous modal Done selectors; an edit-menu-dependent template test; and a picker test that queried/tapped before the Apple service finished loading. Content/history assertions and every accessibility audit category were retained. Interrupted overlapping UI jobs and earlier failed runs are not passing evidence.

## Remaining gates

The owner deferred remaining iPhone UI testing. Real microphone capture/interruption/route changes, physical native picker/playback, native fullscreen/privacy snapshots, exhaustive VoiceOver/landscape/theme coverage and real low-storage/provider failures still need device/manual validation. Fault injection verifies controlled failure paths, not every OS termination/power-loss scenario. Release readiness is not claimed.

M7 retains complete app/entry authentication, lock-time reads/key lifecycle, full backup restore, optional CloudKit/conflict/disable behavior and exports; membership remains unavailable for CloudKit validation. M9 retains broader QA/performance/App Store gates. M5 and later require their own scoped plan and explicit approval.

Final packaging checks: project/privacy plists, all documentation membership exceptions, absence of Markdown in the Release bundle, and source/document whitespace checks passed. The final normal simulator build passed (/tmp/sulat-m4-review-build.log) and was installed/launched without test-library arguments for owner review. Simulator microphone authorization was reset to its initial undetermined state after denial testing; no physical permissions were reset.
