# Unified emotion and journal entries — 2026-11-29

Owner-requested M3 revision. This supersedes the earlier separate mood-history interface and the M3 defaults for mood retention/duplication. Implementation and verification are complete; ready for owner review. M4 has not started.

## Current behavior

- Today starts with five ordered emoji: 😞 🙁 😐 🙂 😄. Tapping one immediately saves a committed text-free journal entry and its emotion at the captured tap/save instant. No extra form or confirmation is required. Success appears only after the encrypted save succeeds.
- Emotion logs and written journals share the Journal timeline, date grouping, filters, favorites, duplication/deletion and editor. There is no separate mood-history page or separate create-check-in route.
- Every entry editor includes the optional five-emoji scale. An entry can contain text, an emotion, or both. Empty text without an emotion still cannot commit; supplied template prompts alone still do not count as authored content.
- Open an emotion-only entry later to add a title/body, change its emotion, add metadata or use the existing journal fields. Saving updates the same entry identity rather than creating another record. Existing emotion notes remain visible in previews and available in Emotion details; search includes those notes.
- Entry date editing also updates its emotion time. Historical differing entry/check-in timestamps are retained until an explicit entry date/timezone edit; merely opening an older linked record does not replace its recorded time.
- Deleting a unified entry deletes its associated emotion through encrypted tombstones. Duplication copies its emotion values into a fresh, independently editable identity. The old separate-log retain/delete-both choice is removed from Journal UI.
- Discarding a legacy draft with a previously committed pending check-in preserves that committed log as its own journal entry. Removing that old pending association likewise preserves the original committed record. Newly created draft-only emotions are discarded with their draft.

## Compatibility and storage

The existing encrypted entry/mood document format, IDs, key policy and SwiftData envelope remain in place; the UI treats the associated documents as one entry. This avoids a destructive rewrite of older records or loss of existing metadata.

After authenticating and validating a library, startup finds active committed mood documents without an entry or pending-entry link. It creates one text-free journal parent using the original event instant/timezone and creation/modification times, links the existing mood UUID, and saves the changes in one explicit transaction before publishing ready state. Existing linked/pending records already have a journal parent and are not duplicated. Deleted records stay deleted. Notes, emotion/activity IDs and the original mood identity remain intact.

The conversion is idempotent: persisted links prevent a second parent on reopen. A failed save rolls back without publishing partial results. Invalid or inaccessible libraries still fail visibly without reset. No key replacement, plaintext index or unencrypted draft store is introduced. Ordinary device backups retain the owner's previously approved encrypted-file inclusion policy.

Entry text emptiness and entry validity are separate: a committed text-free entry requires a valid associated active emotion. The joint validator enforces score range, identity, one-to-one links and matching draft state. Entry/emotion edits and removal save atomically. An emotion-only entry cannot lose its sole emotion unless text is added; failure preserves the prior stored version.

This is a forward upgrade. Older M3 builds reject committed text-free entries; do not downgrade a live library. Any rollback must keep the expanded reader/validator and preserve the new records. No destructive contraction or cloud synchronization is performed.

## Verification

- **42 physical unit/security/prototype tests pass**, `/tmp/sulat-unified-a11y-device.log`.
- **31 iOS 17 data tests pass**, `/tmp/sulat-unified-a11y-sim.log`.
- New domain tests cover captured timestamps, text-free creation, adding text without changing identity, optional emotion removal, prevention of truly empty commits, independent duplication, unified deletion, lossless/idempotent legacy conversion, failed migration rollback, pending legacy draft discard and explicit date alignment.
- Functional UI scenarios pass on simulator and phone in `/tmp/sulat-unified-sim.log` and `/tmp/sulat-unified-ui-device.log`: quick logging into Journal, later text/emotion edits and relaunch; emotion-only and text-only entry creation; custom-template historical-content regression. Those early overall runs failed their initial accessibility layout checks, so they are not reported as wholly green.
- Final home/editor XXXL audits pass on both devices in `/tmp/sulat-unified-a11y-{sim,device}.log`, keeping all contrast, detection, hit-region, description and clipping checks. Emoji labels/selection are accessible; the scale wraps at larger text sizes. Earlier Form/placeholder clipping was corrected without filtering assertions.
- All three existing journal UI regression scenarios pass on iOS 17: `/tmp/sulat-unified-regression.log` (metadata/favorites, XXXL editor/timeline, encrypted draft/search/delete/relaunch). Release passes `/tmp/sulat-unified-release.log`; project/privacy plists, diff and new-file whitespace checks pass, with no Markdown in the app bundle. Final phone home/editor screenshots were exported to `/tmp/sulat-unified-final-images` and visually reviewed. All test libraries/preferences/Keychain services remain isolated and synthetic.

Existing pre-release limits for app/individual-entry authentication, complete restore, sync, exports and exhaustive manual VoiceOver/privacy/performance QA remain unchanged. No new permission, external package, service or recurring cost.
