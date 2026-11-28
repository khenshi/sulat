# M1 — Local foundation implementation

Date: 2026-11-28 (Asia/Manila). Owner authorization: “proceed” after the M0 handoff. **M1 accepted and complete against the owner-approved amended local-foundation scope (2026-11-29).** Historical references below to the original expanded gate are superseded by this acceptance. No M2 implementation, commit, push, production cloud schema or paid dependency.

## Delivered

- Adapted the existing Xcode project to iPhone-only, iOS 17 minimum, Swift 6. Retained `khenshi.sulat` for local development, with no invented signing team. Removed macOS/visionOS target settings. Added a shared scheme and unit/UI test targets.
- Four native tabs and toolbar Settings navigation; nonfunctional future destinations clearly describe this foundation build. Existing indented ContentView header edit is preserved.
- Onboarding completion, five theme choices, System/Light/Dark appearance and appearance reset persist through native UserDefaults. Unknown values fall back to Warm Paper/System. No permission prompts, account requirement or sample journal content.
- Centralized light/dark palettes and semantic colors, native typography, Dynamic Type, selection checkmarks and accessibility labels. No custom font, decorative animation or external library. Settings details hide the tab bar so large text stays clear of its overlay.
- Throwing, explicitly local-only SwiftData container factory. There is deliberately **no runtime journal store or JournalEntry schema** while security/recovery/sync feasibility is unresolved. Runtime persistence currently covers preferences only.
- Synthetic test-only versioned envelopes exercise disk save/reopen, additive migration, authenticated AES-GCM ciphertext, wrong key/tampering/wrong-record failure, absent plaintext fixture bytes in store files, read-only save failure and preservation of an existing file on initialization failure. Ephemeral test keys are not a production vault/recovery solution.
- App-local UserDefaults privacy manifest, no tracking/collection in this build; local build/user state ignored by Git. Markdown planning/instruction files are excluded from the app bundle.

## Implementation ownership

| Files | Responsibility |
|---|---|
| `sulat.xcodeproj/project.pbxproj`, shared `sulat.xcscheme`, `.gitignore` | Platform settings, test targets and reproducible local workflow |
| `sulat/sulatApp.swift`, `sulat/ContentView.swift`, `sulat/App/AppTabs.swift` | App composition, onboarding routing and native navigation |
| `sulat/Core/AppPreferences.swift` | MainActor observable preferences with injectable UserDefaults |
| `sulat/DesignSystem/JournalTheme.swift` | Palettes, semantic roles and native appearance propagation |
| `sulat/Features/Onboarding/OnboardingView.swift`, `sulat/Features/Settings/SettingsView.swift` | First-run introduction and working appearance controls |
| `sulat/Core/Persistence/LocalStore.swift` | Throwing local-only container factory, no silent store replacement |
| `sulat/PrivacyInfo.xcprivacy` | Current app privacy/API declaration |
| `SulatTests/FoundationTests.swift`, `SulatTests/ValidationPrototypes.swift`, `SulatUITests/FoundationUITests.swift` | Synthetic store/crypto/prefs/contrast tests and UI acceptance checks |
| README and architecture/model/security/design/decision/development/roadmap/plan docs | Approval disposition, actual behavior and unresolved gates |

## Verification

**Latest physical test status: PASS, twelve individual tests across focused unit/UI runs.** All seven unit/prototype tests passed on the paired iPhone 14 Pro Max (device-reported iOS 27.0, build 24A437), including complete file-protection attributes for the 100 MiB staged fixture. Debug/Release builds and the earlier two simulator UI tests passed. Both physical UI tests also passed, including onboarding/navigation/relaunch and the large-text accessibility audit. The simulator protection probe still returns `nil` and fails there; the assertion remains enabled. Do not describe every destination as green or treat protection attributes as proof of locked-device access behavior.

The staging probe reached 100 MiB in 100 one-MiB chunks, authenticated/decrypted each chunk, rejected wrong chunk-associated data, and checked staging cleanup/source retention. Those assertions produced no failures; this does not establish protected-data lock behavior, crash recovery, disk-full handling or a production attachment format. No process RSS benchmark was performed. The recovery probe verifies high-entropy key-wrapping mechanics and retaining an old wrapper during rotation only, not Keychain enrollment or human recovery UX.

See DEVELOPMENT for exact commands, logs and final results. The first test build hit a compiler type-check timeout in a test luminance expression; splitting the expression resolved it. Initial numerical contrast checks passed, but a rendered accessibility audit found the long footer under the tab-bar overlay. The targeted UI correction hides the tab bar in Settings details and shortens the footer; the audit is retained unchanged. The final rerun passed all five foundation unit tests and both UI tests, including the unchanged contrast/hit-region/description/clipping audit.

Tests intentionally provoke SwiftData/Core Data store errors using synthetic paths. These framework diagnostics are expected in failure tests and contain no personal journal content. AppIntents metadata extraction warns that there is no dependency; no App Intents feature is part of M1. The simulator also reports duplicate system accessibility classes and debugger-version diagnostics; distinguish them from actual assertion failures.

## Remaining gates and required inputs

| Gate | Actual limitation / next action |
|---|---|
| Minimum-OS runtime | Cleared for this foundation: five unit tests and two UI tests pass on installed iOS 17.0 (21A328), across focused runs. Full future-feature/release matrix remains required |
| Production journal persistence | Test-only encrypted envelope is not a finalized schema; settle key recovery and conflict handling, then approve the concrete production schema before storing real journal data |
| Authentication and recovery | Owner approved device authentication (no separate Sulat passcode) plus recovery code on 2026-11-29. Three synthetic Keychain/recovery tests pass; production wrappers, recovery UX, backup and device migration remain open |
| Key/device tests | Signed physical hardware is available; biometric/passcode removal, new-device restore, reinstall, backup and production key rotation remain untested; no production key implementation created |
| Optional CloudKit | Signing team selected, but owner has no paid membership. CloudKit validation needs membership, an authorized development container/capabilities and two signed devices/account access; execute opt-in/off, conflicts, deletions, quota and missing-key/asset tests before claiming compatibility |
| Protected media | 100 MiB chunk processing, decrypt/cleanup and complete protection attributes pass on physical iPhone. Simulator lacks the reported attribute. Locked-device unavailability, interruption/disk-full, thumbnails, backups and CKAsset transfer remain open; no production lifecycle or limits shipped |
| Accessibility hardware/manual | Numerical palette and automated UI checks do not replace manual VoiceOver reading order, increased contrast, Reduce Motion or physical-device review across all themes |

The runtime shell is useful for design review without accepting real diary data prematurely. This is a **partial M1 foundation**, not a completed security/sync validation. Finish these gates within M1; proceeding to M2 still requires explicit approval.

## Latest completed device verification

Seven unit/prototype tests and two UI tests passed on the paired iPhone 14 Pro Max, iOS 27.0 (24A437), in separate targeted runs. Physical UI test result: exit 0, 2 tests, 0 failures, 43.231 seconds. Both XXXL theme-picker and dark Settings screenshots were exported and visually reviewed. No application or test code was changed to obtain these passes.

This supersedes the earlier signing/trust and physical-protection-metadata blockers. It does not complete M1’s production schema, recovery, locked-device access, minimum-OS or two-device sync acceptance gates. Simulator-only protection metadata still fails there; no assertion was skipped. M2 remains unapproved.

## Additional local security validation — 2026-11-29

Owner confirmed device authentication plus a user-held recovery code, and no paid Developer membership. Added only `SulatTests/KeychainValidationTests.swift`; no production app/security flow, real journal schema, permissions or cloud capability was added. Three focused tests pass on iPhone 14 Pro Max (iOS 27.0):

- Synthetic device-only Keychain item add/read/update, duplicate detection, exact-item deletion and missing-key detection; ciphertext still decrypts with the separately retained fixture key.
- A passcode-constrained item returns `errSecInteractionNotAllowed` and no data when authentication interaction is disabled. No password prompt is automated or bypassed.
- A serialized 32-byte recovery secret restores the encrypted fixture after its synthetic device Keychain item is deleted; wrong recovery key fails and ciphertext is unchanged.

Each test uses a unique service/account query and cleans up only its own items. This validates prototype behavior, not successful interactive auth, background/device-lock access, reinstall or backup restoration. Earlier nine-test physical results remain valid for unchanged app code. Minimum-OS execution now succeeds for the five foundation and two UI tests; see the completed follow-up below.

## Completed minimum-version and regression checks — 2026-11-29

Installed Apple’s iOS 17.0 runtime (21A328) and created `Sulat M1 iOS 17` (iPhone 14 Pro Max). Five foundation tests passed: preferences, theme contrast, disk persistence/additive migration/authentication, non-destructive store initialization failure and read-only save failure. Both UI tests passed after the theme-picker container change. These seven applicable checks passed across the initial foundation run and final UI rerun; device-only Keychain/file-protection probes were not claimed as simulator passes.

The initial iOS 17 UI audit reported Text clipped without identifying an element. Row height, redundant button labeling and footer-position candidates did not resolve it and were reverted. A disposable copy outside the repository reproduced the failure in a native SwiftUI List of ordinary buttons; plain VStack text and native buttons outside List passed. This evidence supports a List-associated audit/layout problem on this toolchain/runtime, not a claim that all SwiftUI Lists are broken. Inspector did not expose a usable app-process target in this setup.

The actual fix changes only ThemePickerView’s five static choices from List to ScrollView/VStack with the same native buttons, theme previews, selection traits, semantic colors and minimum touch targets. No audit category, assertion, callback filter or deployment target was weakened. Both iOS 17 UI tests, both paired-iPhone UI regression tests and the final unsigned Release build pass. The temporary diagnostic handler was removed, and the isolated fixture project does not ship.

Current result: twelve individual physical checks passed across focused runs (including the new three-test Keychain suite), seven applicable minimum-iOS checks passed across focused runs, and Release compilation passed. M1 remains partial under the original expanded production-schema/recovery/cloud gates. The proposed local-first gate amendment in M1_PLAN is **awaiting owner approval**. No M2 work, Git commit or push occurred.

## Owner acceptance — 2026-11-29

Owner approved the proposed local-first handoff. M1 is complete against the amended gate, with CloudKit/full restore validation retained in M7 and production encrypted entry storage planned at the start of M2. This does not claim those deferred checks passed. M2_PLAN is prepared; implementation awaits separate approval.
