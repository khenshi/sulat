# Data models — roadmap concepts and M2 local schema
Use stable IDs, timestamps, explicit optionality and migration strategy. Validate CloudKit restrictions before choosing uniqueness constraints, relationship defaults and deletion rules.

| Entity | Proposed fields / relationships |
|---|---|
| JournalEntry | ID, optional title/body, event date, created/updated, category, tags, attachments, optional linked mood, location, favorite, milestone, lock state, draft state |
| MoodCheckIn | ID, timestamp, level 1–5, emotions, activities, optional note and entry link |
| Emotion / Activity | Stable ID, label, predefined/custom status |
| Attachment | ID, entry ID, type, managed file reference or URL, MIME/UTType, size, order, thumbnail reference, sync state |
| Category / Tag | ID, name, optional display metadata; category optional per entry, tags many-to-many |
| JournalTemplate | ID, name, prompt structure, built-in/custom, timestamps |
| Milestone | Entry reference or dedicated entity if justified; avoid duplicate flags |
| Reminder / NotificationPreferences | Schedule, enabled types, personalization consent, privacy mode |
| ReflectionMessage | Local library ID, category, text, attribution, eligibility; generated message history only if necessary |
| ReflectionSession | Optional later AI session, consent scope, retention/deletion policy |
| UserPreferences | Theme ID, appearance, reminders, sync and privacy settings; secrets in Keychain only |

Define whether linked mood is one-to-one or another explicit cardinality; analytics must count each check-in once. Define cascade behavior and orphan cleanup. Use derived recaps and analytics unless caching is justified. Specify protected payload boundaries and exclude sensitive indexes/previews. Define attachment import atomicity, draft recovery, tombstones, conflict resolution, timezone semantics and migration tests in M0.

## M0 schema proposal — not frozen (2026-11-28)

Production schema commitment depends on encryption/recovery/sync validation; see M0_VALIDATION. Conceptual entities do not all become M1 models. Start only the minimum approved versioned entry envelope; separate payload and database schema versions. Stable UUIDs are application identity, not CloudKit uniqueness constraints.

| Area | Proposed invariant / deletion behavior |
|---|---|
| Entry envelope | Opaque ID, revision/base revision, created/updated transport timestamps, encrypted payload + format/key ID, lifecycle state; minimize clear metadata and never log it |
| Protected payload | Title/body, event timestamp/timezone, category/tags, location, mood link/note, favorite/milestone and attachment descriptors; no leaked plaintext query/index fields |
| Mood | Each check-in is one canonical UUID with level 1–5; zero or one linked entry, and each entry zero or one linked check-in; multiple standalone check-ins daily. Enforce cardinality in application validation and reconcile duplicates |
| Taxonomies | Stable IDs; custom labels may reveal sensitive information. Deleting category/tag unlinks rather than deleting entries; built-ins use stable resource IDs with idempotent reconciliation, not per-device duplicate seeds |
| Entry deletion | Tombstone first; unlink mood and retain standalone check-in by default, with a separate explicit choice to delete both. Reconcile attachments asynchronously; duplicate entry gets new IDs and no shared mutable mood record |
| Attachment | Opaque managed relative file ID; type, byte count, order, cipher/manifest version, key ID, transfer/availability and deletion state; sensitive descriptors encrypted. Never persist absolute sandbox URLs |
| Template | Built-in stable ID or custom UUID plus revision; entry stores its prompt/content snapshot, so edits/deletion do not rewrite history |
| Draft | Same protected payload/lifecycle as entry; explicit saved revision and recovered state. Attachment-only valid when at least one attachment is committed; empty text without committed media does not create a saved entry |
| Preferences | Local theme/appearance/onboarding and consent settings; secrets only in approved Keychain wrappers. Sync consent/device notification authorization are not silently synchronized across devices |
| Derived data | Recaps, streaks and insights computed from authorized canonical records; no permanent sensitive cache unless justified and equivalently protected |

Suggested save behavior for M2: debounce editor changes (initial candidate 750 ms), explicitly save on editor dismissal/background with error reporting, and recover the last successful revision after interruption. Do not promise recovery of unsaved keystrokes after abrupt termination. Inject a clock for tests; a bounded background save must handle expiration. These timing choices require acceptance in M2.

### Proposed calendar and aggregation rules (owner approval pending)

- Store event instants as Date, plus capture/edit timezone identifier; createdAt remains immutable, updatedAt advances after successful edits. For legacy unknown zones, use an explicit fallback and migration rule, not an invented historic zone.
- Group entries/recaps by Gregorian day in the stored event timezone; travel does not silently move historic entries to different days. Changing the event date/timezone intentionally changes grouping. Notifications follow the device’s current local calendar/timezone.
- A streak is consecutive distinct eligible event-day keys with at least one non-draft journal entry. Multiple entries count once; standalone mood is excluded. Current streak may end today or yesterday, avoiding a morning reset; longest streak uses the full eligible history. Backdating/edit/delete recomputes it. Hide streak if privacy exclusions would make it misleading. Revisit midnight/DST/travel behavior with fixtures before adoption.
- Count canonical mood UUIDs once, including linked and standalone check-ins. Missing mood is absent, never zero/neutral. Show daily mean plus sample count for the ordinal 1–5 scale, clearly labeled as a descriptive summary; do not infer precision/diagnosis. Trend windows aggregate daily means with explicit weighting. Activity associations state sample size and association only, never causation.
- Locked entries and linked protected mood do not contribute to unauthenticated search, counts, recaps, charts, widgets or AI. Standalone mood sensitivity and custom taxonomy labels follow the same authorization policy. Authenticated inclusion is explicit and temporary.

### Migration, conflicts and cleanup

No deny rule or store uniqueness constraint in a mirroring candidate. Optional inverse relationships must tolerate transient partial sync; validate before display. Cross-record mood/entry linkage is not guaranteed atomic by CloudKit. For explicit encrypted links, reconciliation is application-owned and must wait for keys/related records rather than deleting apparently orphaned data immediately.

File and database consistency uses staged operations and startup recovery; soft deletion precedes file cleanup. Tombstone compaction requires a resync policy for stale devices. Concurrent content edits preserve both revisions, and delete/edit conflicts require recoverable handling; no unverified automatic last-writer-wins guarantee. Test original-schema fixtures, duplicate IDs, old-client compatibility, missing keys, orphan recovery and interrupted migration before release.

## M1 validation boundary
FixtureV1/FixtureV2 in SulatTests are disposable synthetic encrypted-envelope schemas used to test disk persistence and additive migration. They are not the JournalEntry schema, do not ship as app models and do not establish CloudKit or key recovery compatibility. App runtime persists only theme, appearance and onboarding preferences. Production model/cardinality/date decisions above remain proposed until their acceptance gates pass.

## M2 local schema v1 — 2026-11-29
Production local schema is JournalSchemaV1.Envelope: stable UUID, key UUID, and encoded authenticated ciphertext. No uniqueness constraint or plaintext lifecycle/search fields. JournalDocument contains an entry or the single canonical encrypted catalog; entry identity is checked after decryption. Event timezone, created/modified timestamps, draft/favorite/deletion state, category/tag references and all labels are encrypted. Catalog unlink and affected entries save in one explicit context transaction; failures roll back. Deleted records are encrypted tombstones retained indefinitely in M2; there is no purge UI or secure-erasure claim. CloudKit remains off. Current v1 has no predecessor production schema; future migrations must preserve this disk format and authenticated identities.


## M3 approved payload extension — 2026-11-29
SwiftData envelope schema and crypto AAD/version remain v1. JournalDocument gains mood, vocabulary and custom-template cases; JournalEntry gains optional guided data (absent in original M2 JSON). Frozen M2-format encrypted disk fixtures verify forward reading without rewriting old bytes. M2 binaries cannot read new cases: do not downgrade a live M3 library. A code rollback must retain the expanded compatible reader and preserve files while disabling new feature writes; no destructive format contraction or mixed-version sync is supported.

Mood owns the sole optional entryID. A committed standalone mood attached to a draft retains its committed history status and stores pendingEntryID instead; final entry commit promotes that link atomically, while draft discard clears it without deleting the standalone mood. New draft-only moods use entryID and draft=true; commit promotes, discard tombstones. Entry deletion keeps committed mood standalone by default, or explicitly tombstones both. Link conflicts/missing records fail before save. Startup validates the full detached library before ready-state publication.

MoodVocabulary has a fixed encrypted catalog identity and custom string IDs; built-in emotion/activity IDs are stable resources. GuidedSnapshot stores source UUID/revision/name and ordered prompt UUID/text/response values. Snapshot text remains historical; responses are editable. Prompt-only entries are empty for commit purposes. Template deletion is a tombstone and never rewrites snapshots. All sensitive values and links remain inside authenticated ciphertext.

## Unified journal revision — owner requested 2026-11-29
See UNIFIED_JOURNAL. Active committed orphan mood records gain one journal parent through an atomic, idempotent startup conversion. Existing linked/pending records retain their links; notes and original timestamps/IDs remain intact. Text-free committed entries require a valid associated emotion. New writes use a single entry/emotion save boundary; journal deletion removes both, duplication creates independent emotion values, and legacy committed pending logs survive draft discard as their own entries. The encryption/envelope schema is unchanged; older validators cannot read the new text-free committed entries safely. `JournalEntry.isEmpty` describes authored text only, not full entry validity.

## M4 approved extension — implementation under verification

M4_PLAN was approved 2026-11-30. Entry payloads optionally contain ordered attachment descriptors; absent fields decode as empty. Each descriptor carries an opaque object UUID, kind, UTType, bounded encrypted display name/URL, byte count, format version, per-object key, optional separately encrypted thumbnail and removal tombstone. All remain inside entry ciphertext. File objects are immutable and not shared by entry duplicates. Library validation rejects duplicate attachment/object identities, invalid descriptors and more than 20 active items. Committed validity is authored text OR valid emotion OR a committed attachment; pending imports never satisfy it. `isEmpty` still describes authored text only. No envelope column/schema change is required. Downgrading to older clients is unsupported: they do not preserve attachment payloads.

## M5 pending decisions

M5_PLAN proposes optional encrypted milestone/location metadata, explicit authorized projections and Gregorian civil-day metrics. Existing historical aggregation/streak proposals above remain unapproved where not settled by M2/M3. In particular, emotion-only entries are now ordinary journal entries; M5 proposes including them in entry/day/streak metrics. Review the plan's pending-legacy-mood exception, day-weighted means, future-day treatment and sparse-activity denominators before implementation. No model, schema, cache or runtime rule changed in this planning update.


M5 additive payload values: JournalEntry.location is optional EntryLocation (private label, optional rounded JournalPoint, source, capture timestamp and optional device accuracy); milestoneFlag is optional and computes false when absent. Values live only inside the existing encrypted entry envelope. They cannot alone make an empty entry valid. New-client decoding preserves old payloads without schema/AAD changes; downgrade preservation is unsupported. Derived AnalyticsInput/Report values are transient authorized-ID snapshots, with no persistent plaintext summary cache. Canonical mood IDs remain separate internally and are counted once.


M6 implemented — approved 2026-12-01: a versioned encrypted ReflectionState is added document with fixed noncolliding identity for bounded selected/seen message IDs and in-app shown times (60 days/512 records). Older documents need no new fields; unsupported state versions fail closed without resetting files. Existing envelope schema/AAD/key/backup policy remains. Delivery slots/consent live in local preferences without journal-derived strings; OS payloads carry only generic copy/fixed route and random slot identifiers. Neither a pending request nor an OS-delivered alert is an in-app seen record. See M6_PLAN and M6_IMPLEMENTATION for compatibility, revocation/recovery and verification evidence.


M7 planning (2026-12-01): M7_PLAN proposes manifest v2, a nested sealed entry/emotion/media-descriptor bundle and authenticated generation/inventory metadata while retaining old payload/AAD readers. Protecting historical content requires addressing old SQLite pages, old unrestricted keys and media keys; a Boolean lock flag is insufficient. Key hierarchy, limits and migration/restore protocols require plan approval and format validation. No schema/data conversion has run; sync is deferred.

## M7 implemented representations (2026-12-03)

`JournalDocument.sealed` stores an opaque ID and authenticated protected-entry bundle inside its ordinary encrypted envelope. The bundle contains the full `JournalEntry`, linked/pending emotions, captured labels/vocabulary and attachment descriptors; there is no parallel ordinary entry or emotion. A fresh per-entry content key is wrapped by the protected root. Protect/unprotect and duplication publish verified replacement generations; all ordinary M2–M6 logical readers remain compatible.

Generation completion v2 binds library/generation/key IDs, exact initial row count/digest, media digest and optional retained-custody digest; optional privacy-reset IDs are authenticated in the same completion payload. The immutable completion snapshot gates initial activation/resumption. Later active edits authenticate records and relationships without falsely comparing mutable data to its original snapshot. Maintenance checks retained custody against its immutable digest.

Portable backup v1 uses fixed `records`, `objects` and `protected-objects` directories, a versioned wrapped-key header and maintenance-key-authenticated encrypted inventory. Logical records retain JournalCipher v1 identity/AAD. The package does not contain live SQLite or native keys. `retention.json` is local maintenance-domain custody for previous datasets and is intentionally excluded from portable backups. Deletion markers contain authenticated intent and a separate device-only proof-key ID, never journal text or an arbitrary deletion path.

Deletion intent marker v2 authenticates the canonical surviving parent plus fixed library basename, so retry after removal does not depend on changing `/var` path aliases. The reader retains constrained v1 compatibility for the same trusted root; no arbitrary marker-supplied path is used. The physical interrupted-removal and fresh-controller legacy-marker fixtures pass.


## First-use vault format — 2026-12-05

New automatic setup writes `JournalVault.Manifest(version: 2, keyID: <fresh UUID>, wrappedKey: <empty Data>, verified: true, libraryCreated: false)` after storing the scoped device key; libraryCreated becomes true after the encrypted store opens. Here verified denotes completed device-key enrollment, not verification of a nonexistent recovery code. v2 accepts only a verified manifest with an empty wrapper. Existing v1 recovery wrappers and existing M7 generation/keyring readers/writers remain unchanged. New deferred-recovery journals can upgrade through existing verified M7 publication; no logical document/entry schema or ciphertext AAD changes. Old apps reject this vault version; rollback to an old reader is unsupported until a separately validated compatible recovery/export strategy exists. No downgrade/contraction or existing owner-library conversion is performed.
