# M3 — Mood and templates implementation

**Owner-requested revision:** UNIFIED_JOURNAL supersedes the separate mood-history UI and original retention/duplication defaults described historically below. Emotion-only and written entries now share Journal and its editor.
2026-11-29. Owner approved M3_PLAN. **M3 implementation complete against the approved local-first scope; ready for owner review.** No M4 work, commit or push.

## Delivered behavior

- Standalone and journal-linked five-level mood check-ins, date/timezone, optional notes, mixed emotion/activity selections, history editing/deletion and custom vocabulary CRUD. No default selected score or inferred neutral for missing mood.
- One canonical encrypted mood document owns its entry link. Draft-only check-ins stay outside committed history. Attaching an existing standalone check-in to a draft uses pendingEntryID; commit promotes atomically, discard clears the pending link and preserves the committed check-in. Default entry deletion retains committed mood standalone; explicit delete-both and mood-only deletion are separate operations. Entry duplication never shares a mood.
- Free writing and seven original built-ins (daily, gratitude, growth, weekly, morning, evening, travel), plus custom template create/edit/duplicate/delete. New guided entries retain independent prompt/name/revision snapshots and editable answers. Prompts alone cannot make an entry nonempty. Authored answers join authorized in-memory search.
- Native mood and template screens use system typography/themes, explicit save/cancel, accessible selection and privacy covers. Contextual details keep metadata out of the main mood selector. The shared M2 action-button style supports dynamic enabled/disabled controls without fixed navigation-bar text sizing.
- Template library owns its entry/custom-editor presentations. It remains open after an entry is saved or closed; Close returns to the underlying tab. Custom-template operations do not modify prior entry snapshots.

## Persistence and compatibility

SwiftData envelope schema, AES-GCM/AAD, vault format and key policy remain unchanged. JournalEntry adds optional guided data; JournalDocument adds mood/vocabulary/template cases. A frozen original M2 struct/enum fixture is encrypted into a real v1 store, opened with the new reader and checked for value preservation and unchanged ciphertext bytes. New sensitive metadata, labels, notes, links, prompts and answers stay inside encryption.

Repository transactions preserve document identity/type; attempts to overwrite an entry with a mood of the same UUID fail. Session candidate state validates link/cardinality/vocabulary invariants before one explicit transaction and observable publication. Failed saves roll back; unknown cases and broken links fail visibly without resetting or partially publishing a library. Vocabulary removal updates only affected check-ins. Ordinary entry body saves do not change an otherwise unedited mood's modification time.

This is a forward upgrade. An M2 binary cannot decode M3 document cases. Do not downgrade the live library; a code rollback must retain the compatible reader while disabling new feature writes. No destructive contraction, automatic old-binary rollback or mixed-version cloud compatibility is claimed. Existing M7 lock/restore/export/cloud gates remain.

## Verification

All inputs are synthetic; UI tests retain their isolated library/preferences/Keychain namespaces. Results are individual scenarios and focused runs where stated; historical mixed runs with failures are not reported as green.

| Check | Result and evidence |
|---|---|
| Full physical unit/security suite | **37 tests pass in seven suites**, `/tmp/sulat-m3-final-device.log`: all 27 M2 foundation/storage/crypto/protection/Keychain/prototype tests plus 10 ReflectionTests |
| Minimum-iOS data suite | **26 tests pass**, `/tmp/sulat-m3-final-sim.log`: 10 reflection, 13 storage and 3 cipher checks on iOS 17.0 |
| Guided draft before commit | Additional assertions recover a response-only encrypted draft in a reopened session before committing it. Ten focused tests pass on phone (`/tmp/sulat-m3-draft-final-device.log`) and simulator (`/tmp/sulat-m3-draft-owner-sim.log`). The test transfers writer ownership to the reopened session, matching relaunch |
| Compatibility/domain | Frozen original M2 encrypted disk record opens without changed ciphertext; reference/identity conflicts, invalid scores, failed transactions, type collisions, unknown cases and malformed startup state preserve prior files/state. Draft promotion, pending links, delete-both, duplication, vocabulary rename/remove and template history round-trips pass |
| Mixed-library scale/privacy | 500 entries + 500 linked moods + vocabulary; detached decode/validate measured about 0.164 s simulator / 0.057 s phone. Mood notes/custom labels and custom prompts/answers do not appear in scanned store/sidecars. Full decrypted library remains memory-resident; large-history limits remain pre-release QA |
| Linked UI / relaunch | Linked check-in edited through entry and history then unlinked; standalone mood and guided responses recover after relaunch. Pass on both devices in individual scenarios: `/tmp/sulat-m3-final-reflection-sim.log`, `/tmp/sulat-m3-owned-sheets-device.log` (overall runs also contain earlier failing custom-template cases) |
| Custom-template historical UI | Create source, start/answer/save entry, replace source prompt using native Select All, delete source, relaunch and retain original entry prompts/answers. **Pass on both devices**: `/tmp/sulat-m3-template-preservation-sim.log`, `/tmp/sulat-m3-template-preservation-device.log` |
| Large-text accessibility | Mood selector and template library audits pass on both, including final combined runs `/tmp/sulat-m3-final-sim.log` and `/tmp/sulat-m3-final-device.log`. Contrast, detection, hit-region, descriptions and clipping remain enabled. Phone XXXL screenshots exported to `/tmp/sulat-m3-reviewed-ui` and visually reviewed |
| Existing UI regression | All five M1/M2 foundation/journal scenarios pass individually on iOS 17 in `/tmp/sulat-m3-gate-sim.log`, including palette/appearance persistence, editor/timeline XXXL audit, category/tag/favorite filtering and encrypted draft/search/delete/relaunch. That historical mixed run was overall failing in early M3 custom-template navigation; no claim it was wholly green |
| Release/hygiene | Release build, project/privacy plists, resource membership, tracked diff and new-file whitespace checks pass. Final build log: `/tmp/sulat-m3-release-reviewed.log`. No Markdown ships in the app; no package dependency or signing-team change |

Final test commands use existing `sulat.xcodeproj`/`sulat` scheme, `-parallel-testing-enabled NO`, iOS 17 destination `7B44F226-8BF3-499C-B3FC-E31CBD51B622` and phone destination `00008120-000425223E6BC01E`; device runs add `-allowProvisioningUpdates`. Final physical selection: `-only-testing:SulatTests -only-testing:SulatUITests/ReflectionUITests/testMoodAndTemplateLargeTextAccessibility`. Simulator selection: ReflectionTests, JournalStorageTests, JournalCipherTests, and that same UI audit. Historical-preservation runs select `ReflectionUITests/testCustomTemplateCreationAndHistoricalPrompts`. See DEVELOPMENT for complete commands.

Manual VoiceOver and exhaustive per-theme rendering of every context/vocabulary/custom-editor screen are not certified by these screen-specific audits. Locked-device reads, restore and full app-switcher/privacy QA remain the existing pre-release gates.

## UI findings

Native empty multiline TextField focus and fixed Form layouts caused early failures. Prompts, answers and notes use native TextEditor; mood choices and template library use flexible scrolling layouts, with details separate and theme-aware actions. Template rows have explicit rectangular hit regions. UI tests scroll partially covered rows into view, dismiss keyboards explicitly and use native text selection rather than assume a caret position. Exploratory failing logs remain in `/tmp`; assertions are not filtered or weakened. An added simulator draft test initially wrote through an old SwiftData session after opening a second container and hit a configuration-identity error. The corrected test retains all assertions and commits through the reopened session, matching the application's single active writer; both device follow-ups pass.

## Scope limits

No attachments, insight charts, notification scheduling, complete app/entry authentication, cloud, export or AI. Built-in labels/prompts are original bundled resources; custom content is encrypted. No new framework dependency, service, permission, subscription or recurring cost. Physical file-protection metadata checks are not proof of locked-device reads or full restoration. Stop before M4 after this milestone is verified.
