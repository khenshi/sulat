# M3 — Mood check-ins and journal templates

**Owner-requested revision:** UNIFIED_JOURNAL supersedes the separate mood-history UI and original retention/duplication defaults described historically below. Emotion-only and written entries now share Journal and its editor.
Prepared 2026-11-29 following the owner's “proceed” after the M2 handoff. Owner explicitly approved this plan on 2026-11-29. M3 implementation is complete against this approved local-first scope; see M3_IMPLEMENTATION for evidence and remaining release gates. No M4 work is authorized.

## Outcome and boundaries

Add offline standalone and entry-linked mood check-ins, emotion/activity selection with custom labels, and guided/built-in/custom journal templates. Reuse the existing encrypted library, native navigation, semantic themes, system typography and isolated tests. Keep iOS 17, Swift 6 and the existing Xcode project. No new package, account, permission, cloud capability or paid service is needed.

Today gains a mood check-in action and recent mood history. Journal entry details gain a linked check-in action and mood/emotion filters. Activities remain contextual metadata and selectable during check-ins. Template selection starts a new entry; free writing remains available. Memories/Insights charts and statistics remain M5; Daily Reflections notifications M6; complete locks/sync/export M7. No attachments, AI, clinical scores, diagnosis or pressure-based engagement.

## Inspected baseline and dependencies

- M2 has an encrypted SwiftData envelope (UUID, key UUID, ciphertext), JournalDocument.entry/catalog, explicit transactions, detached decode, MainActor session and detached editor values. Existing key enrollment, recovery and non-destructive error behavior remain mandatory.
- JournalEntry presently has no mood link or template snapshot; JournalCatalog only represents category/tag labels. Repository decoding explicitly switches over both existing document cases and validates identity. Session startup, persistence, search, editor, duplication and deletion must all be updated when adding cases.
- Adding Swift fields alone does not establish compatibility: existing encoded entries lack the new fields. New optional fields need decoding behavior verified against original M2 bytes; defaults on nonoptional Codable properties are not a migration strategy.
- Xcode 26.4.1 (17E202) remains installed. This planning turn did not rerun simulator/device tests. Existing M2 evidence is in M2_IMPLEMENTATION. Device availability must be rediscovered before M3 verification.
- Current loading decrypts the complete text library into memory, with bounded encrypted fetches. Additional documents increase that cost; benchmark mixed journal/mood/template fixtures and retain detached decoding. Direct CloudKit mirroring is not validated; do not enable it as part of this work.

## Proposed product/data decisions included in approval

### Canonical mood and links

Use a MoodCheckIn value with stable UUID, event instant/timezone, immutable creation timestamp, successful-modification timestamp, level 1–5, emotion/activity IDs, optional note, optional entryID, draft/deletion state. Names for the levels follow REQUIREMENTS: very unpleasant, unpleasant, neutral, pleasant, very pleasant. Labels and symbols accompany color; no default selected level and no inferred neutral for missing data.

The mood document owns the only persisted entry link; derive an entry's mood by lookup rather than maintaining a second mutable backlink. Each check-in links to zero or one entry; each entry has zero or one active linked check-in. Multiple standalone check-ins and multiple same-day entries remain valid. Link creation/reassignment/unlinking and affected document updates are one explicit save. Reject duplicate identities, conflicting links, invalid levels, missing references and invalid timezones without partial publication or destructive repair.

Entry and check-in event times are separate values. A linked new check-in initially copies the entry's date/timezone; subsequent changes are explicit rather than silently changing a standalone check-in's history. Use the stored Gregorian event-day rule already accepted for M2.

Draft-linked check-ins remain encrypted draft data and do not enter committed mood history or future aggregates. Final entry save promotes its linked draft check-in atomically; discarded draft entries discard their draft-only check-in through tombstones. Attaching an existing committed standalone check-in must not silently demote or discard it. Specify and test its pending link handling before shipping the editor flow.

Deleting a committed entry defaults to unlinking and retaining its check-in as standalone; offer a separate explicit “delete both” choice. Deleting a check-in keeps the entry. Duplicating an entry never shares or duplicates its mutable mood record automatically. Future analytics count canonical active committed mood UUIDs once, regardless of entry links; no chart/aggregate feature is added in M3.

### Emotion/activity vocabulary

Bundle a small neutral, non-clinical starting vocabulary with stable resource IDs. Allow multiple emotions, including mixed emotions, and multiple activities. Custom label create/rename/remove is encrypted. Removing a custom label unlinks affected check-ins atomically and never deletes them. Keep this vocabulary separate from journal categories/tags. Built-ins are idempotent resources, not per-launch seeded UUID rows. No extra display-color customization is necessary for M3.

### Templates and historical content

Provide free writing plus original prompts for daily, gratitude, growth, weekly, morning, evening and travel templates. Built-ins are immutable resources with stable IDs and revisions; custom templates support create/edit/duplicate/delete. Custom template names, prompts and timestamps are encrypted.

Starting a guided entry captures the template name, source ID/revision, ordered prompt IDs/text and user responses in that entry. Prompt text is a historical snapshot; editing/deleting a source template does not rewrite existing entries or drafts. Use native text controls for responses and preserve the existing free-form title/body. Entry validity counts user-authored title/body/responses, never supplied prompts alone. Search includes authored answers without creating a disk index. Entry duplication copies snapshot/answer values with a fresh entry ID and no shared mutable template state.

M3 template selection starts a new draft. Do not replace an existing entry's text when a template is chosen. Applying or merging templates into an already populated entry would require a separately designed flow. Reject empty custom template names/prompts and duplicate prompt IDs; allow intentional repeated prompt text with different IDs. A blank guided draft cannot be accidentally committed merely because its prompts are nonempty.

## Ordered implementation

### 1. Establish compatible encrypted document contracts

Likely files: Core/Models/JournalModels.swift plus focused mood/template value files; Core/Persistence/JournalRepository.swift; Features/Journal/JournalSession.swift.

Add encrypted mood, vocabulary and custom-template document cases and optional guided-entry data. Keep crypto envelope version/AAD unchanged if its cryptographic meaning is unchanged; distinguish application payload evolution from cipher/schema versions. Do not bump the SwiftData schema merely to add encrypted document types when envelope columns are unchanged.

Define explicit supported document decoding and validate all identities/references before publishing a ready library. Preserve M2 entry/category/tag/favorite/draft/tombstone values. M3 is a forward upgrade: older M2 builds cannot decode new cases. Document unsupported downgrade and preserve files on unknown future data; do not promise old clients can read it. No rolling mixed-version cloud behavior is claimed.

Acceptance:
- Open original M2-format disk fixtures without rewriting/resetting the library; compare IDs, authored text, dates/timezones, labels, favorites, draft/deletion state and decryptability.
- Persist/reopen each new document; scan database/sidecars for synthetic mood notes, vocabulary labels, template names/prompts and responses. Wrong key/identity/version and tamper rejection remain intact.
- Unknown/malformed documents, duplicates and broken links cause visible non-destructive failure. No silently skipped document or partially loaded library.

### 2. Add atomic domain operations

Extend the existing repository transaction boundary for the specific mood/template/catalog operations; do not introduce a generic persistence framework. Keep validation in domain/session operations, not only view controls. Publish observable state after disk success; rollback on failure. Reuse tombstones and current file/key protection.

Acceptance:
- Standalone create/edit/delete/reopen works offline and validates level/timezone.
- Linking/relinking/replacing respects one-to-one cardinality; a failed save preserves all previous links and values.
- Entry deletion/unlink/delete-both, draft discard, check-in deletion and entry duplication follow the rules above.
- Canonical-ID enumeration yields one check-in for linked and standalone history, with no duplicate caused by entry lookup; deleted/draft records are excluded.
- Vocabulary rename/remove and custom template operations preserve unrelated records and entry snapshots.

### 3. Implement check-in and vocabulary UI

Likely files: Features/Mood views and small editor state; Today integration in App/AppTabs.swift or the existing JournalListView; JournalEditorView details; JournalQuery filters.

Use a native sheet for five labeled mood choices, date/timezone, multiple emotion/activity selections and optional note. Include explicit save/cancel and meaningful errors. Do not default to a score or persist a cancelled new standalone check-in. Confirm discard when appropriate. Existing entry draft autosave must preserve pending mood edits/recovery; distinguish draft check-ins from committed standalone records and test relaunch behavior. Selection uses text/icons/checkmarks as well as theme colors.

Acceptance:
- Today can save multiple same-day standalone check-ins and edit/delete history.
- Journal can create/select/edit/unlink a linked check-in; opening/editing through either route addresses the same canonical UUID.
- Combined text/date/category/tag/favorite/mood/emotion filters return the expected authorized entries; no invented neutral value for entries without mood.
- Save errors remain visible without reporting success; cancel/discard and relaunch do not orphan or duplicate committed check-ins.

### 4. Implement template library and guided writing

Likely files: Features/Templates, original built-in resources, JournalEditorView/new-entry routing, JournalEntry validity/search/duplication behavior.

Use native navigation and sheets for built-in/custom selection and management. Keep historical prompts immutable while responses are editable and saved with the entry. Reuse 750 ms encrypted draft debounce and explicit close/background saves; no second plaintext draft store.

Acceptance:
- Each required built-in opens the intended original prompt set; free writing still works.
- Custom template CRUD/duplication persists across relaunch; deletion preserves prior entry/draft snapshots.
- Prompt-only/whitespace-only entries cannot commit; a response-only entry can commit.
- Saved responses survive relaunch, edits, entry duplication and source-template edits/deletion. No changing source template can silently replace authored content.

### 5. Verify the integrated milestone and document handoff

Use current isolated test-library/preferences/Keychain namespaces; no personal sample content or destructive phone settings experiments. Run production-format compatibility, transaction failure, date/DST, link/draft lifecycle, vocabulary and template tests. Benchmark mixed fixtures, not just text-only entries.

Run iOS 17 simulator and paired-iPhone UI scenarios: standalone check-in/relaunch; linked check-in/edit/unlink/delete; combined filtering; custom template/create guided entry/recover draft/edit source/delete source; existing journal/appearance regression. Audit editor, mood selection and template screens at accessibility text sizes with all existing assertion categories intact. Check semantic contrast for five themes/both appearances, VoiceOver labels/selection/order, safe areas, keyboard dismissal and inactive-scene masking. Record manual checks as manual and unexecuted checks as unverified.

Run physical protection/recovery regressions, unsigned Release build, plist/resource-membership checks and diff/whitespace review. Add new planning/implementation Markdown files to the project's documentation membership exceptions so they do not ship. No release claim for full restore, locks, sync or export.

## Risks, approvals and stop condition

Primary risks are losing M2 compatibility through Codable evolution, partial cross-document saves, duplicate/dangling mood links, draft check-ins being counted prematurely, template edits mutating historical content, and native control accessibility/keyboard behavior on both OS generations. Tests above are required evidence, not optional cleanup.

Owner approved this M3 scope and the proposed link/draft/deletion/template semantics. Those choices are concrete product decisions; existing M2 approval did not settle them. AGENTS.md requires a scoped plan and explicit milestone approval before implementation. If an implementation cannot preserve the M2 encrypted library or satisfy a relationship invariant, stop at that boundary with the specific finding rather than reset data or silently change policy.

M3 is complete only after the acceptance checks pass and docs record exact results/limits. Stop before M4. Do not commit or push without authorization.
