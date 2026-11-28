# Development workflow
Use a Mac with Xcode and an available iOS SDK. Inspect `xcodebuild -version`, `xcode-select -p`, `swift --version`, `xcrun simctl list devices available`, and `git status --short`. Do not assume tools, signing, simulators or entitlements are configured. On non-Mac hosts, document inability to build native iOS.

M0: inspect only, document feasibility and proposed plan. Use isolated disposable prototypes only with approval; no production scaffolding. M1: create Xcode project after approval. Establish bundle ID, deployment target, scheme, test targets and signing plan. Never invent team IDs or credentials.

After project exists, discover actual schemes with `xcodebuild -list` and destinations with `xcodebuild -showdestinations -scheme <scheme>`. Record working build/test commands here; use actual project/workspace and available simulator. Do not treat placeholder commands as executed. Real device checks needed for biometrics, iCloud, notifications and AI as applicable.

Use Swift Testing/XCTest, in-memory stores and temporary file directories for tests. Test migrations with fixtures, time-dependent logic with injected clocks, notifications with testable scheduling interfaces. Check accessibility, themes, offline behavior and privacy. Report exact results and blockers. Keep generated build outputs and local credentials out of Git.

## M0 environment evidence — 2026-11-28

Inspection root: `/Users/khenshi/Documents/code/sulat/sulat`. Xcode 26.4.1 (17E202), Swift 6.3.1, iOS SDK 26.4, installed runtime iOS 26.4.1. Existing project/scheme: `sulat.xcodeproj` / `sulat`; no test target. Simulator candidate: iPhone 17 Pro, `02AD6339-DCA2-45FC-A8E9-2E09B1A3CC9B`. No physical iPhone destination listed. Minimum iOS 17 execution, signing, entitlements and cloud access unverified.

Exact inspection commands/results and a destination warning are recorded in M0_VALIDATION. Build/test commands in M1_PLAN are future commands and were not executed. No executable prototypes, build, test, simulator boot or hardware validation occurred. Approval is required before any disposable prototype or M1 implementation.

Documentation verification: Python checks read all Markdown files as UTF-8, validate relative file links in the two new plans, check proposal/status wording and verify source/project SHA-256 values against the pre-edit capture. `git diff --check` checks tracked changes only; baseline docs are untracked, so a separate whitespace check covers those files. These are documentation checks, not app tests. Re-run and record failures before handoff.

M0 verification result: **PASS** — 15 Markdown files decoded successfully, no trailing whitespace or broken relative Markdown links, approval gates present, and 10 source/project/instruction/prompt/asset hashes matched the pre-edit capture. `git diff --check` exited 0. `git diff --stat` still reports only the pre-existing two-line ContentView diff; documentation remains untracked and must be reviewed explicitly before any future commit. No commit or push performed.

## M1 verification — 2026-11-28

M1 execution was authorized by the owner’s “proceed”. Scheme `sulat` now includes `SulatTests` and `SulatUITests`. No development team, CloudKit entitlement or external package was configured. Commands below ran from `/Users/khenshi/Documents/code/sulat/sulat`.

```sh
plutil -lint sulat.xcodeproj/project.pbxproj
plutil -lint sulat/PrivacyInfo.xcprivacy
xcodebuild -list -project sulat.xcodeproj
xcodebuild -showdestinations -project sulat.xcodeproj -scheme sulat
xcrun simctl boot 02AD6339-DCA2-45FC-A8E9-2E09B1A3CC9B
xcrun simctl bootstatus 02AD6339-DCA2-45FC-A8E9-2E09B1A3CC9B
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS Simulator,id=02AD6339-DCA2-45FC-A8E9-2E09B1A3CC9B' -derivedDataPath /tmp/sulat-m1-derived build CODE_SIGNING_ALLOWED=NO
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS Simulator,id=02AD6339-DCA2-45FC-A8E9-2E09B1A3CC9B' -derivedDataPath /tmp/sulat-m1-derived -parallel-testing-enabled NO test CODE_SIGNING_ALLOWED=NO
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Release -destination 'generic/platform=iOS' -derivedDataPath /tmp/sulat-m1-release build CODE_SIGNING_ALLOWED=NO
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS Simulator,id=02AD6339-DCA2-45FC-A8E9-2E09B1A3CC9B' -derivedDataPath /tmp/sulat-m1-probes -parallel-testing-enabled NO -only-testing:SulatTests/ValidationPrototypes test CODE_SIGNING_ALLOWED=NO
git diff --check
git diff --stat
git status --short
```

Debug and final Release builds: **PASS** (iOS 17 deployment compilation, not iOS 17 runtime execution). Full foundation test rerun: **PASS**, five unit tests plus two UI tests on iPhone 17 Pro / iOS 26.4.1. Test results: `/tmp/sulat-m1-derived/Logs/Test/Test-sulat-2026.11.28_23-09-21-+0800.xcresult`. Final build/test logs are `/tmp/sulat-m1-build.log`, `/tmp/sulat-m1-final-tests.log` and `/tmp/sulat-m1-release-final.log`. The Debug build was subsequently rebuilt by the full test run after UI corrections.

An initial test compile failed due to a type-check timeout in a chained numerical helper; a direct loop resolved it. A separate first accessibility run failed contrast for a long footer under the tab bar; fixed Settings detail navigation and copy, retaining the audit. Final screenshots were exported with `xcrun xcresulttool export attachments --path /tmp/sulat-m1-derived/Logs/Test/Test-sulat-2026.11.28_23-09-21-+0800.xcresult --output-path /tmp/sulat-m1-final-attachments` and visually inspected (XXXL theme picker and dark Settings). Numerical foreground-pair checks cover all five palettes in both appearances. The rendered audit covers the large-text theme-picker screen, not every screen/appearance combination.

Python checks cover Swift whitespace, the preserved pre-existing ContentView header edit and explicit Markdown resource exclusions; plist lint and `git diff --check` passed. Bundle inspection verifies planning Markdown is absent; no dependencies or signing credentials were added. No third-party linter was installed. Manual VoiceOver, Reduce Motion/increased contrast, iOS 17 execution, full protected-file lifecycle, real-device key recovery and two-device sync are unverified. M1 acceptance remains open; see M1_IMPLEMENTATION.


### Feasibility probe result and current suite status

`-only-testing:SulatTests/ValidationPrototypes` was executed twice: initial failure, then a targeted correction to compare Foundation’s returned protection attribute as a String. **Final result: FAIL (exit 65)**, one recovery-wrapper test passed, one 100 MiB staging test failed with 100 file-protection assertions (`nil` attribute, expected `NSFileProtectionComplete`). Other streaming/decryption/wrong-chunk/cleanup assertions in that probe produced no failures. The assertion remains enabled and unchanged in strength. No test was skipped or relaxed to make the simulator green.

Final probe log: `/tmp/sulat-m1-probes-final.log`; result bundle: `/tmp/sulat-m1-probes/Logs/Test/Test-sulat-2026.11.28_23-12-56-+0800.xcresult`. The successful seven-test foundation run predates adding the two probes. The current unfiltered suite is **not green** until protection passes on an appropriate device. Thus eight individual tests passed across the recorded runs, one remains failing. Do not interpret the Debug/Release build results as complete M1 acceptance.

Markdown bundle checks passed for Debug, Release and the probe build. No planning documents ship in the app. Final source/documentation whitespace and `git diff --check` pass. These do not clear the device/security gates.

### Physical device reported by owner

Owner reports an iPhone 14 Pro Max running iOS 27.2.1. Hardware/OS have not yet been read from a paired device. Rechecking `xcodebuild -version` confirms Xcode 26.4.1; `xcrun devicectl list devices` still reports “No provider was found” and “No devices found.” Pairing/tool-provider health and actual device compatibility therefore remain unresolved; do not infer that the SDK version alone requires an Xcode upgrade. Next: connect/unlock/trust the phone and inspect Xcode’s device status and signing requirements.

### Paired-device verification — 2026-11-28

After owner pairing, `xcrun devicectl list devices` reports a connected iPhone 14 Pro Max, and `xcodebuild -showdestinations -project sulat.xcodeproj -scheme sulat` lists it as an available iOS destination. Device details report Developer Mode enabled, DDI services available, iOS **27.0**, build **24A437** (different from the owner-reported 27.2.1). The nonfatal CoreDevice “No provider was found” warning still appears; it no longer prevents device discovery.

Attempted `xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS,id=00008120-000425223E6BC01E' -derivedDataPath /tmp/sulat-m1-device -parallel-testing-enabled NO -only-testing:SulatTests test`. Result: **exit 65, build failed before test execution** because `sulat`, `SulatTests` and `SulatUITests` each require a development team. Log: `/tmp/sulat-m1-device-tests.log`. No app/test was installed by this run, and no physical file-protection pass is claimed. Next input: owner selects the intended signing team for all three targets in Xcode; no Team ID was guessed or credentials changed.

### Owner-selected signing team follow-up

The owner selected a development team for all three targets. A first physical test retry failed because app/runner provisioning profiles were absent (`/tmp/sulat-m1-device-tests-signed.log`, exit 65). Rerunning the same unit-test command with `-allowProvisioningUpdates` obtained provisioning profiles and reached code signing (`/tmp/sulat-m1-device-tests-provisioned.log`). At the last inspection, codesign processes were waiting and SecurityAgent had launched concurrently; a local Keychain authorization prompt is suspected, not observed directly. No keychain ACL was modified or password requested through chat. The test process remains running awaiting local authorization; no test result is claimed yet.

### Owner-requested retry

The earlier provisioned run ended with `errSecInternalComponent` during CodeSign, exit 65; no tests executed. On the owner’s “retry”, the same physical unit-test command with `-allowProvisioningUpdates` was restarted (log `/tmp/sulat-m1-device-retry.log`). At last inspection it remains at CodeSign with SecurityAgent active; no completed device test is claimed. Local Keychain authorization remains required; no authentication or security setting was bypassed.

### Signing cleared; device certificate trust pending

The first retry progressed through signing but failed to launch the test host because the iPhone did not trust the selected Developer App certificate. The owner-requested second retry used the same physical unit-test command and again exited 65 before tests (`/tmp/sulat-m1-device-retry2.log`). Xcode explicitly directs the owner to iPhone Settings > General > VPN & Device Management > Developer App and to trust their selected development certificate. Keychain/signing is no longer the observed blocker. No device test pass is claimed; no trust or security policy was changed by the agent.

### Physical unit/prototype test pass — 2026-11-28

After owner device-certificate trust, the third retry succeeded. Command: `xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS,id=00008120-000425223E6BC01E' -derivedDataPath /tmp/sulat-m1-device -parallel-testing-enabled NO -only-testing:SulatTests -allowProvisioningUpdates test`. Result **exit 0, 7 tests passed in 2 suites** on iPhone 14 Pro Max, device-reported iOS 27.0 (24A437). Log: `/tmp/sulat-m1-device-retry3.log`. Result bundle: `/tmp/sulat-m1-device/Logs/Test/Test-sulat-2026.11.28_23-47-50-+0800.xcresult`.

Passing tests cover preferences/reset/fallback, all palette foreground pairs, encrypted fixture disk reopening/additive migration and wrong-key/tamper authentication, non-destructive initialization failure, surfaced read-only save errors, synthetic recovery wrappers, and 100 MiB staged processing with complete file-protection attributes. This clears the previously failing probe on this physical device without altering/skipping the assertion. It does not validate reads after device lock, biometrics, production recovery, sync or minimum iOS 17 execution. The simulator’s nil protection metadata remains a destination-specific failure; earlier red simulator records are retained as history.

### Physical UI test pass — 2026-11-28

Executed `xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS,id=00008120-000425223E6BC01E' -derivedDataPath /tmp/sulat-m1-device -parallel-testing-enabled NO -only-testing:SulatUITests -allowProvisioningUpdates test`. Result: **exit 0, 2 tests, 0 failures**. Both onboarding/navigation/appearance relaunch and themes/XXXL accessibility tests passed. Log: `/tmp/sulat-m1-device-ui-tests.log`; results: `/tmp/sulat-m1-device/Logs/Test/Test-sulat-2026.11.28_23-48-12-+0800.xcresult`. Together with the seven physical unit/prototype tests, all nine current tests have passed on the iPhone in separate targeted runs. No source/test edits were made during these successful retries.

Exported screenshots using `xcrun xcresulttool export attachments --path /tmp/sulat-m1-device/Logs/Test/Test-sulat-2026.11.28_23-48-12-+0800.xcresult --output-path /tmp/sulat-m1-device-attachments`. Visually inspected XXXL theme-picker and dark Settings images. The device followed dark system appearance during the XXXL audit; this is not an exhaustive all-theme/all-appearance audit or a manual VoiceOver reading-order test. No app code, signing policies or test assertions were relaxed. `git diff --check` and Markdown whitespace checks pass after documenting results.

### Focused Keychain/recovery validation — 2026-11-29

Executed `xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS,id=00008120-000425223E6BC01E' -derivedDataPath /tmp/sulat-m1-device -parallel-testing-enabled NO -only-testing:SulatTests/KeychainValidationTests -allowProvisioningUpdates test`. Result **exit 0, 3 tests passed** on the paired iPhone. Log: `/tmp/sulat-m1-keychain-recovery-tests.log`; earlier two-test run: `/tmp/sulat-m1-keychain-tests.log`. Exact result-bundle path is retained in those logs. These are the three new checks in addition to the earlier nine passing physical tests; the unchanged app/UI checks were not unnecessarily repeated.

No real credentials were used: only random test key bytes and unique `sulat.m1.validation.<UUID>` service items, with exact scoped cleanup. Keychain synchronization was explicitly false. The test that denies authentication uses a new LAContext with `interactionNotAllowed = true`; it asserts error plus no returned data, without suppressing a security requirement. Interactive success and device-state transitions remain unverified.

Minimum-version follow-up: `xcrun simctl list runtimes` still showed only iOS 26.4.1, so requested Apple’s iOS 17.0 runtime with `xcodebuild -downloadPlatform iOS -buildVersion 17.0 -exportPath /tmp/sulat-m1-ios17` (log `/tmp/sulat-m1-ios17-download.log`). The catalog offers build 21A328, a 7.56 GB universal runtime; download was started. A runtime download is not a successful install or a test pass. Subsequent outcome must be recorded before claiming minimum-OS support.

Focused security rerun after preventing assertion output from displaying generated key bytes: five tests passed (KeychainValidationTests + ValidationPrototypes), exit 0. Command adds `-only-testing:SulatTests/ValidationPrototypes` to the focused Keychain command above. Log: `/tmp/sulat-m1-security-final.log`; results: `/tmp/sulat-m1-device/Logs/Test/Test-sulat-2026.11.29_11-04-58-+0800.xcresult`. Assertions compare the same key values through Boolean results; no security condition was weakened, skipped or removed. Product code is unchanged. Device details were re-read today and still report iPhone 14 Pro Max, iOS 27.0 (24A437), Developer Mode enabled.

### Completed iOS 17.0 setup and checks — 2026-11-29

The runtime download/install command exited 0. Installed runtime: `com.apple.CoreSimulator.SimRuntime.iOS-17-0`, build 21A328. Export: `/tmp/sulat-m1-ios17/iphonesimulator_17.0_21A328.dmg` (7.56 GB). Created an isolated simulator:

```sh
xcrun simctl create 'Sulat M1 iOS 17' com.apple.CoreSimulator.SimDeviceType.iPhone-14-Pro-Max com.apple.CoreSimulator.SimRuntime.iOS-17-0
xcrun simctl boot 7B44F226-8BF3-499C-B3FC-E31CBD51B622
xcrun simctl bootstatus 7B44F226-8BF3-499C-B3FC-E31CBD51B622 -b
```

First boot completed after 2 minutes 9 seconds. Initial test command:

```sh
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS Simulator,id=7B44F226-8BF3-499C-B3FC-E31CBD51B622' -derivedDataPath /tmp/sulat-m1-ios17-derived -parallel-testing-enabled NO -only-testing:SulatTests/FoundationTests -only-testing:SulatUITests test CODE_SIGNING_ALLOWED=NO
```

Initial result: exit 65; **five foundation tests and onboarding/navigation UI test passed**, but the large-text audit failed Text clipped. Log: `/tmp/sulat-m1-ios17-tests.log`; result: `/tmp/sulat-m1-ios17-derived/Logs/Test/Test-sulat-2026.11.29_11-12-34-+0800.xcresult`. Deliberately provoked Core Data errors in the failure tests were expected; they are not additional test failures.

Diagnosis: speculative row-height, label and footer adjustments failed and were rolled back. A temporary audit callback captured the hierarchy and returned false for every issue, preserving failures; it was subsequently removed. Local Inspector inspection could not select the app as a process target. Minimal fixture copy: `/var/folders/b8/mt9_6vyx6yd3j_xywb36tlf00000gn/T/sulat-ios17-audit-ttyl1kyn`; setup script `/tmp/sulat_make_audit_repro.py`. It is outside Git and does not ship. On iOS 17.0, ordinary native List buttons failed the clipping audit, including navigation/footer/swatches removal variants. Plain VStack text and native buttons outside List passed. Diagnostic logs: `/tmp/sulat-m1-audit-repro.log`, `/tmp/sulat-m1-native-buttons.log`. These expected diagnostic failures are not production acceptance passes.

Final ThemePickerView uses ScrollView/VStack for five static native buttons. Final commands/results:

```sh
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS Simulator,id=7B44F226-8BF3-499C-B3FC-E31CBD51B622' -derivedDataPath /tmp/sulat-m1-ios17-derived -parallel-testing-enabled NO -only-testing:SulatUITests test CODE_SIGNING_ALLOWED=NO
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS,id=00008120-000425223E6BC01E' -derivedDataPath /tmp/sulat-m1-device -parallel-testing-enabled NO -only-testing:SulatUITests -allowProvisioningUpdates test
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Release -destination 'generic/platform=iOS' -derivedDataPath /tmp/sulat-m1-release build CODE_SIGNING_ALLOWED=NO
```

- **PASS, exit 0:** both iOS 17 UI tests, including the unchanged clipping/contrast/description/hit-region audit. Log `/tmp/sulat-m1-ios17-scroll-buttons.log`; result `/tmp/sulat-m1-ios17-derived/Logs/Test/Test-sulat-2026.11.29_11-39-54-+0800.xcresult`.
- **PASS, exit 0:** both iPhone UI regression tests. Log `/tmp/sulat-m1-device-ui-20261129.log`; result `/tmp/sulat-m1-device/Logs/Test/Test-sulat-2026.11.29_11-42-17-+0800.xcresult`.
- **PASS, exit 0:** final unsigned Release build. Log `/tmp/sulat-m1-release-20261129.log`.
- Exported and visually inspected the final iOS 17 XXXL theme-picker screenshot under `/tmp/sulat-m1-ios17-final-attachments`. Existing five foundation test results remain valid for unchanged persistence/preferences code; all seven applicable iOS 17 checks passed across focused runs. No claim that the device-only probes pass on simulator.

The final original-project UI run replaced the temporary fixture app in the simulator. No audit check or assertion was removed/skipped. The repository keeps no diagnostic callback or fixture-only UI route. No M2, production journal schema, paid membership, CloudKit container, commit or push was performed.

Owner approval (2026-11-29): amended local-first M1 handoff accepted; M1 complete under that scope. CloudKit/full restore remain M7 pre-release gates. Preparation of M2_PLAN authorized; M2 implementation pending separate approval. No source implementation or additional tests were run for this documentation-only acceptance update.

## M2 verification workflow
Keychain-backed simulator tests require normal local signing. Do not pass `CODE_SIGNING_ALLOWED=NO` for these tests: unsigned apps get -34018, not evidence of a crypto failure. Normal simulator signing uses Xcode “Sign to Run Locally”; no paid membership is needed. Unsigned Release compilation remains useful separately.

```sh
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS Simulator,id=7B44F226-8BF3-499C-B3FC-E31CBD51B622' -derivedDataPath /tmp/sulat-m1-ios17-derived -parallel-testing-enabled NO -only-testing:SulatTests/JournalStorageTests -only-testing:SulatTests/JournalCipherTests -only-testing:SulatUITests/JournalUITests test
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Debug -destination 'platform=iOS,id=00008120-000425223E6BC01E' -derivedDataPath /tmp/sulat-m1-device -parallel-testing-enabled NO -allowProvisioningUpdates test
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Release -destination 'generic/platform=iOS' -derivedDataPath /tmp/sulat-m1-release build CODE_SIGNING_ALLOWED=NO
```
Run from the Git root. The full device run includes production store/manifest/sidecar Data Protection metadata assertions; those remain device checks because the simulator does not supply the required metadata. Assertions are not weakened. Paired iPhone must be unlocked to launch tests. UI tests use explicit Debug UUID isolation arguments; never remove those arguments when running against a personal library. No Keychain deletion outside the test's unique service namespace.

See M2_IMPLEMENTATION for dated outcomes; commands alone do not indicate a passing run. Locked-device reads, destructive passcode/biometric experiments and full restore are not covered by ordinary device test success.

M2 completion evidence: 16 cipher/storage checks pass on iOS 17; 27 distinct unit/prototype/security checks pass on the phone across focused runs. Three journal UI scenarios pass individually on both devices (enrollment/drafts/search/delete, persistent metadata/combined filters, XXXL accessibility); M1's two foundation UI scenarios also passed during M2. Latest accessibility logs: `/tmp/sulat-m2-accessibility-final-sim.log` and `/tmp/sulat-m2-accessibility-final-device.log`. Metadata logs: `/tmp/sulat-m2-toggle-sim.log` and `/tmp/sulat-m2-toggle-device.log`. Release: `/tmp/sulat-m2-release-verified.log`. These are aggregate individual results, not a claim that every historical mixed-suite run passed. See M2_IMPLEMENTATION for selectors, failure investigations and limitations.

## M3 final verification (2026-11-29)

Run from the Git root with normal simulator signing for Keychain access:

```sh
xcodebuild -project sulat.xcodeproj -scheme sulat -destination 'platform=iOS Simulator,id=7B44F226-8BF3-499C-B3FC-E31CBD51B622' -derivedDataPath /tmp/sulat-m1-ios17-derived -parallel-testing-enabled NO -only-testing:SulatTests/ReflectionTests -only-testing:SulatTests/JournalStorageTests -only-testing:SulatTests/JournalCipherTests -only-testing:SulatUITests/ReflectionUITests/testMoodAndTemplateLargeTextAccessibility test
xcodebuild -project sulat.xcodeproj -scheme sulat -destination 'platform=iOS,id=00008120-000425223E6BC01E' -derivedDataPath /tmp/sulat-m1-device -parallel-testing-enabled NO -allowProvisioningUpdates -only-testing:SulatTests -only-testing:SulatUITests/ReflectionUITests/testMoodAndTemplateLargeTextAccessibility test
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Release -destination 'generic/platform=iOS' -derivedDataPath /tmp/sulat-m1-release build CODE_SIGNING_ALLOWED=NO
```

Results: 26 simulator data tests, 37 physical unit/security/prototype tests, plus the mood/template XXXL UI scenario pass in `/tmp/sulat-m3-final-sim.log` and `/tmp/sulat-m3-final-device.log`. Source-template edit/delete and historical entry preservation pass independently on both devices in `/tmp/sulat-m3-template-preservation-{sim,device}.log`. Other linked/relaunch scenarios and M1/M2 UI regression are mapped in M3_IMPLEMENTATION, with earlier failing mixed runs identified honestly. Final Release log is `/tmp/sulat-m3-release-reviewed.log`; no Markdown ships. Ten focused ReflectionTests additionally verify successful guided-draft reopen before commit: phone log `/tmp/sulat-m3-draft-final-device.log`, corrected simulator log `/tmp/sulat-m3-draft-owner-sim.log`. Reopen transfers writes to the new session; the earlier simulator follow-up retained the old writer after creating a second container and failed a SwiftData configuration-identity check. Do not report that earlier failing log as green.

Native multiline editing uses TextEditor. Tests scroll controls fully above the footer and use the system Select All command for deterministic replacement; a visible or partially hit-testable control is not assumed to have an unobstructed center. All accessibility assertion categories remain enabled. Physical metadata assertions remain physical checks rather than being weakened for simulator limitations. Manual VoiceOver/full restore/locked-device/privacy and larger-history QA remain explicit pre-release gates.


## Unified journal revision verification — 2026-11-29
Same existing project/scheme/destinations and normal simulator signing. Final selections:
- Simulator: ReflectionTests, JournalStorageTests, JournalCipherTests and `ReflectionUITests/testUnifiedEmotionScaleAtLargeText`; **31 data checks + UI audit pass**, `/tmp/sulat-unified-a11y-sim.log`.
- Physical: `-only-testing:SulatTests -only-testing:SulatUITests/ReflectionUITests/testUnifiedEmotionScaleAtLargeText` with `-allowProvisioningUpdates`; **42 unit/security/prototype checks + UI audit pass**, `/tmp/sulat-unified-a11y-device.log`.
- Functional new UI scenarios (quick emotion → Journal → later text/emotion editing/relaunch, emotion-only/text-only creation, template preservation) pass individually in `/tmp/sulat-unified-sim.log` and `/tmp/sulat-unified-ui-device.log`; those earlier overall runs failed initial layout audits, subsequently corrected in the final audit runs.
- Existing `-only-testing:SulatUITests/JournalUITests` regression passes: `/tmp/sulat-unified-regression.log`.
- Standard unsigned Release build passes: `/tmp/sulat-unified-release.log`. Project/privacy plist checks, `git diff --check`, new-file whitespace and Markdown resource-exclusion checks pass.

UNIFIED_JOURNAL contains current behavior and supersedes the retired separate mood-history UI tests. Tests now assert the explicitly requested unified contract; no test is skipped to hide an old expectation. Existing scoped synthetic fixtures preserve validation of original M3 standalone records and their idempotent conversion. Physical screenshots at XXXL in `/tmp/sulat-unified-final-images` were visually reviewed. Manual VoiceOver/full restore/sync/locked-device tests retain their prior pre-release gates.


## M4 handoff verification — 2026-11-30

Run from /Users/khenshi/Documents/code/sulat/sulat. Xcode 26.4.1 (17E202) was rechecked. iOS 17 simulator destination remains 7B44F226-8BF3-499C-B3FC-E31CBD51B622. Earlier physical unit/media evidence is in M4_IMPLEMENTATION. Physical UI launch failed on the locked device; owner explicitly chose simulator continuation. No assertions were skipped/weakened to manufacture device success.

Final data/photo command (passed, 48 data tests and one UI scenario):

```sh
xcodebuild -project sulat.xcodeproj -scheme sulat   -destination 'platform=iOS Simulator,id=7B44F226-8BF3-499C-B3FC-E31CBD51B622'   -derivedDataPath /tmp/sulat-m1-ios17-derived -parallel-testing-enabled NO   -only-testing:SulatTests/AttachmentTests   -only-testing:SulatTests/AttachmentMediaTests   -only-testing:SulatTests/ReflectionTests   -only-testing:SulatTests/JournalStorageTests   -only-testing:SulatTests/JournalCipherTests   -only-testing:SulatTests/FoundationTests   -only-testing:SulatUITests/AttachmentUITests/testPhotoPickerImportAndDocumentCancellation test
```

Log: /tmp/sulat-m4-storage-final.log. Result: /tmp/sulat-m1-ios17-derived/Logs/Test/Test-sulat-2026.11.30_17-39-02-+0800.xcresult.

The same command selecting the entire SulatUITests/AttachmentUITests suite passed its five UI cases with the previous 47-test data suite: /tmp/sulat-m4-acceptance.log. A prior focused run also selected SulatUITests/ReflectionUITests/testCustomTemplateCreationAndHistoricalPrompts and passed all six selected UI cases: /tmp/sulat-m4-final-focused.log. The eight other existing UI cases passed in /tmp/sulat-m4-integrated.log; that earlier overall run was red because it still used old picker/permission/edit-menu test logic. See M4_IMPLEMENTATION; do not aggregate these logs into a claim that that entire earlier run passed.

For microphone-denial testing, the simulator-only preflight was `xcrun simctl privacy 7B44F226-8BF3-499C-B3FC-E31CBD51B622 reset microphone khenshi.sulat`. The test handles an already denied state and still asserts the denial message plus successful journaling. Do not reset the owner's physical-device permissions automatically. Photos picker tests wait for a real Photo image node (up to 60 seconds) while the Apple service loads; no coordinate workaround remains. Template replacement uses native paragraph selection and retains exact replacement/history assertions. Test-only validated UUID launches disable the idle timer while foregrounded.

Final Release compile (passed):

```sh
xcodebuild -project sulat.xcodeproj -scheme sulat -configuration Release   -destination 'generic/platform=iOS' -derivedDataPath /tmp/sulat-m1-release   build CODE_SIGNING_ALLOWED=NO
```

Log: /tmp/sulat-m4-release-handoff.log, including the final accurate microphone purpose string. A normal signed-to-run-locally simulator build also passed: /tmp/sulat-m4-review-build.log. No unsigned simulator Keychain test was used. Project/privacy plist, Markdown resource-exclusion and whitespace checks are recorded in the handoff; native full restore/lock-time reads and physical media QA remain unverified.


M4 phone update (2026-11-30, 18:48 Asia/Manila): at owner request, the latest Debug device build passed (/tmp/sulat-phone-update-build.log), was installed in place on the paired iPhone 14 Pro Max with devicectl, and launched successfully as khenshi.sulat without test-library arguments. No uninstall, data reset or physical permission reset was performed. This verifies build/install/launch, not the deferred physical media UI, lock-time or restore tests.


M5 execution checkpoint (2026-11-30): owner approved M5_PLAN. The minimum-version simulator aggregation regression passed 63 tests in eight suites in 7.868 seconds (`/tmp/sulat-m5-integrated.log`, UI regression still running). Exact selected data suites: AnalyticsTests, MemoriesTests, AttachmentTests, AttachmentMediaTests, ReflectionTests, JournalStorageTests, JournalCipherTests, FoundationTests. Use `-parallel-testing-enabled NO`, the existing minimum-iOS simulator destination and `/tmp/sulat-m1-ios17-derived`; select each with `-only-testing:SulatTests/<suite>`, plus `-only-testing:SulatUITests` for integration. Device-only tests are intentionally separate because simulator cannot prove file protection/passcode authentication. The earlier mistakenly broad `/tmp/sulat-m5-final-test.log` failed four device/prototype tests and the new XXXL UI audit; it is not a passing run. See M5_IMPLEMENTATION for unresolved audit details. Release passed in `/tmp/sulat-m5-release.log`; actual built Info.plist contains boolean NSLocationDefaultAccuracyReduced=true. No M5 phone update has been performed.


M5 final checkpoint: `/tmp/sulat-m5-integrated.log` finished with 63 data tests passing and 18/19 UI cases passing; the XXXL audit case recorded two contrast failures, so overall TEST FAILED. `/tmp/sulat-m5-native-probe.log` then reproduced permission-alert cancellation and autosave sheet dismissal. Their focused corrections pass in `/tmp/sulat-m5-native-fix2.log` (15 data + 2 native UI), followed by `/tmp/sulat-m5-location-denied.log` (1 UI). Final Release passes in `/tmp/sulat-m5-release-final.log`. M5_IMPLEMENTATION records exact result paths and the required separate simulator permission preflights. Simulation was cleared, simulator location permission reset to undetermined, and the current Debug app installed/launched without test arguments. No M5 physical-device update or data reset. M5 acceptance remains open for the XXXL finding; M6 has not started.


M5 accessibility follow-up (2026-11-30): `/tmp/sulat-m5-overview-handoff.log` passed five FoundationTests and four UI cases: testLargeTextMemoriesAndInsightsAudits, testDarkLargeTextMemoriesAndInsightsAudits, testUnifiedEntriesBecomeMemoriesAndInsightsWithOptionalStreaks, testMemoryEditorStaysOpenAcrossAutosave. Command uses the existing minimum-iOS simulator/derived-data destination, `-parallel-testing-enabled NO`, the corresponding `-only-testing:SulatTests/FoundationTests` and `-only-testing:SulatUITests/MemoriesUITests/<case>` selectors, then `test`. Result: `/tmp/sulat-m1-ios17-derived/Logs/Test/Test-sulat-2026.11.30_22-43-44-+0800.xcresult`. Release passed `/tmp/sulat-m5-overview-release.log`. The XCTest appearance fixtures now control/restore XCUIDevice.appearance. System appearance is light after cleanup. Expanded/scrolled contrast issues sample fully obscured/offscreen elements and remain strict failures; M5_IMPLEMENTATION records a narrow exception proposal awaiting owner approval, not applied. Do not run these as if a full UI suite had passed. Physical/native QA release gates remain.


M5 approved exception verification (2026-11-30): owner approved the narrowly scoped offscreen handler. `/tmp/sulat-m5-approved-audit.log` passed the expanded/scrolled case and exercised exactly both approved identifiers outside the viewport. Final `/tmp/sulat-m5-approved-final.log` passed five FoundationTests and three UI cases: testLargeTextMemoriesAndInsightsAudits, testDarkLargeTextMemoriesAndInsightsAudits, testExpandedRecapAndEmotionChartAtLargeText. Use the existing iOS 17 simulator destination/derived-data directory, `-parallel-testing-enabled NO`, `-only-testing:SulatTests/FoundationTests` and those three `-only-testing:SulatUITests/MemoriesUITests/<case>` selectors with `xcodebuild test`. Result: `/tmp/sulat-m1-ios17-derived/Logs/Test/Test-sulat-2026.11.30_22-53-00-+0800.xcresult`. The final combined run needed only the insightMean exception; both overview audits were unfiltered. Release passed `/tmp/sulat-m5-approved-release.log`. No exception broadening or expected-failure annotation. M5 ready for review; manual/device QA release gates remain and M6 has not started.


M6 planning check (2026-11-30): re-read project workflow/product/security/data decisions and inspected JournalSession, JournalDocument, Today, templates, Settings, app entry point and project resource membership. `xcodebuild -version` returned Xcode 26.4.1 / 17E202; `xcrun simctl list devices booted` showed the minimum iOS 17 simulator 7B44F226-8BF3-499C-B3FC-E31CBD51B622. Installed UserNotifications headers and current Apple primary documentation confirm relevant calendar/permission/pending-request APIs. M6_PLAN documents unverified runtime limits, proposals and tests; no notification was requested/scheduled, permission changed, production feature added, runtime test executed or phone updated. M6_PLAN is excluded from synchronized app resources. Plan approval is required before implementation.


## M6 approved implementation — 2026-12-01

Use the iOS 17 simulator destination above and `-parallel-testing-enabled NO`. Data selection adds `-only-testing:SulatTests/DailyReflectionTests -only-testing:SulatTests/ReminderTests` to the ten-suite set recorded in M6_IMPLEMENTATION. UI selectors are `SulatUITests/DailyReflectionUITests` (fake adapter) and `SulatUITests/NativeReminderUITests` (real UserNotifications under a validated test UUID). Tests create synthetic isolated libraries; never substitute owner data. Native tests explicitly enable permission if necessary and remove only their own requests through teardown. Authorization is app-wide and may remain granted on the simulator; do not reset permissions or uninstall the app to hide this fact.

The native fixture schedules a generic one-shot 30 seconds ahead and backgrounds the running test app. The test accepts the OS surface where delivery appears (banner or Notification Center), then requires a real tap to preserve an existing editor and defer the reflection until that editor closes. This fixture is DEBUG-only and is not a production scheduling path. Actual OS cold launch is a manual gate: OS launches omit XCTest isolation arguments, so cold routing is injected into a fresh isolated launch in automated tests. Final evidence and known failed attempts are recorded in M6_IMPLEMENTATION. M7 remains unstarted.

M6 review checkpoint (2026-12-01): M6_IMPLEMENTATION records 77 passing data tests, passing native permission/registration/real background tap/editor preservation/disable/cleanup, passing functional flows and native Menu light/dark XXXL audits, and final passing Debug/Release builds (`/tmp/sulat-m6-review-debug.log`, `/tmp/sulat-m6-review-release.log`). Two Today viewport diagnostics remain strict and failing; no new filter is active. `/tmp/sulat-m6-layout-final.xcresult` contains the passing native case, `/tmp/sulat-m6-template-proof.xcresult` contains the current reflection screenshots, and `/tmp/sulat-m6-viewport-diagnostic.xcresult` contains scrolled findings. The proposed two-viewport contrast strategy needs explicit owner approval. Neither M6 acceptance nor M7 is inferred.

M6 final approval verification (2026-12-01): the owner approved the exact two-viewport policy. Use the simulator command above with `-only-testing:SulatUITests/ReflectionUITests/testUnifiedEmotionScaleAtLargeText -only-testing:SulatUITests/ReflectionUITests/testFullyVisibleTemplateAtLargeTextHasStrictContrast -resultBundlePath /tmp/sulat-m6-approved-title-proof.xcresult`. `/tmp/sulat-m6-approved-title-proof.log` passed both tests (55.523 seconds); full initial/editor audits remain strict except the approved initial known-control guard, and fully visible contrast follow-ups handled only the fully offscreen greeting. No new Daily Reflections exception was added. Final Release: `/tmp/sulat-m6-approved-review-release.log`. Reuse current earlier data/native/functional evidence in M6_IMPLEMENTATION. Normal simulator launch restored; no phone change. M6 ready for review, M7 unstarted.

M6 phone update (2026-12-01, Asia/Manila): at the owner's explicit request, the latest Debug build passed for the paired iPhone 14 Pro Max (`/tmp/sulat-m6-phone-update-build.log`) using the existing signing team and bundle ID. `devicectl device install app` installed `Debug-iphoneos/sulat.app` in place, and `devicectl device process launch` successfully launched `khenshi.sulat` without test arguments. Evidence: `/tmp/sulat-m6-phone-install.log`, `/tmp/sulat-m6-phone-install.json`, `/tmp/sulat-m6-phone-launch.log`, `/tmp/sulat-m6-phone-launch.json`. Device reports iOS 27.0 and Developer Mode enabled. No uninstall, journal reset, Keychain deletion or permission reset was performed. Build/install/launch verification is not a pass for deferred physical media, notification delivery, VoiceOver, locked-device or restore gates. M7 remains unstarted.


M7 planning (2026-12-01): inspected repository security/storage/session/attachment/projection/settings paths, requirements and prior decisions; rechecked Xcode 26.4.1 / 17E202 and the booted iOS 17 simulator; inspected the installed Security access-control header and current Apple/SQLite primary references. M7_PLAN is excluded from app resources. No M7 runtime test, authentication prompt, key change, export/restore, cloud operation or phone update. Local security/export implementation awaits explicit plan approval; destructive physical security experiments require a separate safe test environment/consent. See M7_PLAN for policies, checkpoints, acceptance matrix and unverified gates.

M7-A execution checkpoint (2026-12-01): native keyring/grant/protected-record format work is not yet connected to the live journal. `/tmp/sulat-m7-a-regression.log` passes 88 simulator data tests in 13 suites plus the native Files package round trip; `/tmp/sulat-m7-a-ready-simulator.log` passes the final 12 M7 tests plus the package round trip after the monotonic/export-scope refinements. Use the existing iOS 17 destination and derived data, `-parallel-testing-enabled NO`, `-only-testing:SulatTests/M7KeyringTests -only-testing:SulatTests/M7AuthorizationTests -only-testing:SulatTests/M7ProtectedEntryTests -only-testing:SulatUITests/M7CheckpointUITests/testNativePackageFilesRoundTrip test`. Physical selection is `SulatTests/M7DeviceSecurityTests` and `SulatUITests/M7CheckpointUITests/testNativePackageFilesRoundTrip`; it waited at locked-device preflight and was cancelled, so no device test pass is claimed. Interactive physical selectors in M7DeviceCheckpointUITests require the owner to respond only in Apple's UI. No owner-library migration or destructive device operation. See M7_IMPLEMENTATION for version/AAD details, exact evidence and remaining gates.

M7-A ready handoff: `/tmp/sulat-m7-a-ready-simulator.log` passes final 12 M7 tests (0.091 seconds) plus local package UI (23.433 seconds). `/tmp/sulat-m7-a-handoff-device-build.log` passes signed build-for-testing; `/tmp/sulat-m7-a-handoff-release.log` passes Release (only prior AppIntents metadata warning). Locked-device test preflight was interrupted, exit 75, before any device case ran. Reuse the ready build once the owner unlocks fully to Home Screen and keeps the phone awake. The normal simulator launch is restored without test flags; no owner data migration/reset, cloud capability or M7-B activation.

M7-A attended device follow-up (2026-12-01): owner unlocked and answered native prompts. The physical passcode ACL/duplicate-insertion case passed in `/tmp/sulat-m7-a-physical-resumed.log`; its combined Files case failed. Both attended passcode/background-cancellation and user-presence UI cases passed in `/tmp/sulat-m7-a-attended.log` (78.430 seconds). After evidence-based Files navigation corrections, the local package export/import/checksum case passed in `/tmp/sulat-m7-a-local-provider.log` (28.225 seconds). Native user-presence success does not distinguish Face ID from passcode fallback. Normal phone launch restored without test arguments. No owner data migration, destructive settings change, operational app-lock claim or iCloud work. M7_IMPLEMENTATION records failures, limitations and pending synthetic storage gates.

M7 isolated storage-stage checkpoint (2026-12-02): `JournalGenerationStage` now creates a new ordinary-key SwiftData generation in a separate owned directory, validates semantic equality after reopening, and authenticates the complete encrypted row set with a durable completion marker. It does not switch active storage, migrate the owner library or retire keys. Four new generation tests cover legacy-vault recovery preservation, checkpoint/ENOSPC injection, post-completion substitution/tamper and symlink-parent rejection. A genuine parent-resolution bug was found and corrected without weakening its assertion. Final `/tmp/sulat-m7-generation-parent-fix.log`: 29 tests in five suites pass (1.602 seconds). `/tmp/sulat-m7-generation-release-final.log`: Release passes. Plist and diff checks pass. PrivacyInfo adds C617.1 for owned-container file metadata validation. M7-B remains partial: protected storage/media ownership, active publication/recovery and retirement are next; no owner migration, app-lock availability or iCloud completion claim. See M7_IMPLEMENTATION for exact boundaries and failed exploratory evidence.

M7 ownership checkpoint (2026-12-02): reconciliation now accepts an explicit validated AttachmentOwnership snapshot. JournalSession supplies the full authenticated logical library. Unresolved protected ownership defers receipt/object/staging cleanup; tombstones and removed thumbnails retain ownership, unknown files without receipts remain untouched, and referenced receipt/entry mismatches fail closed. Three new ownership tests plus generation/attachment/media regressions pass: 19 cases, four suites, 3.090 seconds in `/tmp/sulat-m7-ownership.log`. Release passes in `/tmp/sulat-m7-ownership-release.log`; plist, whitespace and Markdown-resource checks pass. No phone update, owner migration, active-generation switch, key retirement or cloud work. M7-B remains incomplete; see M7_IMPLEMENTATION for the exact next boundaries.

M7 media-conversion checkpoint (2026-12-02): AttachmentStore reuses its chunk writer to authenticate/decrypt/re-encrypt media directly into an inactive separate receipt-key namespace, rotating primary/thumbnail object IDs and content keys while preserving entry/descriptor metadata, links and removed items. No plaintext previews are created by conversion, and source objects remain untouched. `/tmp/sulat-m7-media-domain-final.log` passes 26 regression cases (2.927 seconds); `/tmp/sulat-m7-media-conversion-five.log` passes the final five-case conversion suite (0.324 seconds), including thumbnail failure after primary publication and safe retry. These runs cover 27 distinct cases. The earlier single-case selector matched zero tests and is not counted. `/tmp/sulat-m7-media-domain-release.log` passes Release; plist, whitespace and documentation-resource checks pass. No owner conversion, phone update, active-generation publication, retirement or cloud work. M7-B remains incomplete; sealed-document storage and verified activation/recovery are next. See M7_IMPLEMENTATION for caller policy/barrier requirements.

### M7 continuous execution checks — 2026-12-03

`/tmp/sulat-m7-unit-regression.log` ran all unit suites on Simulator and failed only the six hardware-only cases (110 assertions/issues across real file-protection attributes and device-passcode ACL behavior). Assertions were not relaxed. Correct platform routing:

```sh
xcodebuild test -project sulat.xcodeproj -scheme sulat -destination 'platform=iOS Simulator,id=7B44F226-8BF3-499C-B3FC-E31CBD51B622' -derivedDataPath /tmp/sulat-m1-ios17-derived -only-testing:SulatTests -skip-testing:SulatTests/AttachmentDeviceTests -skip-testing:SulatTests/JournalDeviceProtectionTests -skip-testing:SulatTests/M7DeviceSecurityTests -skip-testing:SulatTests/ValidationPrototypes '-skip-testing:SulatTests/KeychainValidationTests/passcodeProtectedItemRejectsReadWithoutAuthentication()'
xcodebuild test -project sulat.xcodeproj -scheme sulat -destination 'platform=iOS,id=00008120-000425223E6BC01E' -derivedDataPath /tmp/sulat-m1-device -only-testing:SulatTests/JournalDeviceProtectionTests -only-testing:SulatTests/AttachmentDeviceTests -only-testing:SulatTests/KeychainValidationTests -only-testing:SulatTests/M7DeviceSecurityTests -only-testing:SulatTests/ValidationPrototypes
```

Results: `/tmp/sulat-m7-functional-regression.log` passes 122 tests/23 suites; `/tmp/sulat-m7-final-device-primitives.log` passes eight tests/five suites. The physical suite includes two Keychain cases also present in the simulator run; totals overlap. `/tmp/sulat-m7-security-e2e.log` passes the first isolated Simulator lock/protection/background UI flow. `/tmp/sulat-m7-ownership-release.log` passes unsigned generic-iOS Release. Later source/UI work requires final repeat checks; see M7_IMPLEMENTATION for current status.

The Simulator UI flag `--sulat-test-security-fake` requires a validated `--sulat-test-library UUID`; it uses a separate test library and native Keychain namespace. It is compiled only for DEBUG Simulator. Never use it as passcode/Face ID evidence. Physical tests use actual native ACLs and random synthetic namespaces. No destructive owner-data or passcode/restore experiment is authorized.

### Final M7 verification routing (2026-12-03)

The definitive physical data run is `/tmp/sulat-m7-all-device-final-fixed.log`:

```sh
xcodebuild test -project sulat.xcodeproj -scheme sulat -destination 'platform=iOS,id=00008120-000425223E6BC01E' -derivedDataPath /tmp/sulat-m7-native-fresh -parallel-testing-enabled NO -only-testing:SulatTests
```

All 137 cases/27 suites passed. The subsequent five-case `SulatTests/M7StorageControllerTests` device run adds the legacy lost-code regression while rechecking four existing controller cases. Native data/security coverage is 138 distinct passing cases across those two runs. The physical Files/restore selector is `SulatUITests/M7SecurityUITests/testEncryptedBackupFilesRoundTripAndReplacementRestore`. The explicit attended file-protection selector is `SulatUITests/M7DeviceCheckpointUITests/testPhysicalLockDeniesSyntheticCompleteFile`; it requires a validated test namespace, explicit DEBUG validation flag, and owner side-button lock for 20 seconds, never a passcode/settings change. The probe is excluded from Simulator and Release.

For UI use `-parallel-testing-enabled NO`. Preserve the M5 independent location preflights and M5/M6 audit policies. Dark accessibility fixtures must align `XCUIDevice.shared.appearance` with app appearance and restore the prior setting afterward. Do not introduce a new offscreen/title exception. Initial mixed-appearance title failures and all broad-run failures remain documented in M7_IMPLEMENTATION; scoped passing reruns supersede only their tested paths.

Final build logs: `/tmp/sulat-m7-phone-handoff-build.log` (signed device Debug) and `/tmp/sulat-m7-handoff-final-release.log` (unsigned generic-iOS Release) both pass. `/tmp/sulat-m7-theme-audit-aligned.log` passes strict light/dark XXXL Security/Your data audits without new exceptions. Release resource inspection finds no `.swift`/`.md` files or DEBUG fake/validation/probe strings. Plists and explicit whitespace checks pass. No commit/push is made.

Phone handoff completed: `devicectl device install app` installed the latest signed Debug bundle in place, then `devicectl device process launch --terminate-existing khenshi.sulat` launched normally without test arguments. No owner-data inspection, migration, restore or deletion was performed. Simulator mock location was cleared and its location permission reset to the documented undetermined baseline; physical permissions were unchanged.

### M8 planning evidence — 2026-12-03

Planning only: read the current baseline and M7 security/session/routing sources; inspected target/deployment/signing declarations; ran `xcodebuild -version` (26.4.1 / 17E202), `xcrun simctl list devices booted` (existing iOS 17 test simulator), and inspected the installed iPhoneOS26.4 AppIntents Swift interface. The SDK declares local-device intent authentication from iOS 16 and `supportedModes` from 26, with `openAppWhenRun` deprecated at 26. Reviewed current primary Apple widget/runtime/authentication/configuration/capability/Personal Team references linked in M8_PLAN, including HTML capability check indicators.

No build, runtime M8 test, prototype, widget target, URL registration, signing/account operation or phone change was run. Adding `docs/M8_PLAN.md` to the synchronized folder's resource-exception list is the sole project metadata edit; it prevents planning Markdown entering app resources. Project/plist/whitespace/reference checks verify this documentation update, not M8 feasibility. New capture behavior and the first isolated implementation experiments still require owner approval.


### M8 approved simulator checkpoint — 2026-12-04

See M8_IMPLEMENTATION for failures, corrections and remaining system/device gates. Owner explicitly chose simulator-only continuation. The separate physical build attempt currently cannot find the paired phone; earlier validation signing reported No Accounts despite a visible Personal Team. Do not use owner data as a workaround.

Focused simulator proof (19 data cases plus scoped UI selectors; use the recorded log for final results):

```sh
xcodebuild test -project sulat.xcodeproj -scheme sulat -configuration Debug \
  -destination 'platform=iOS Simulator,id=7B44F226-8BF3-499C-B3FC-E31CBD51B622' \
  -derivedDataPath /tmp/sulat-m8-derived -parallel-testing-enabled NO \
  -only-testing:SulatTests/CaptureRouteTests -only-testing:SulatTests/EmotionCaptureTests \
  -only-testing:SulatTests/M7SessionSecurityTests -only-testing:SulatTests/ReminderTests \
  -only-testing:SulatUITests/CaptureUITests \
  -only-testing:SulatUITests/M7SecurityUITests/testLockProtectedEditingExclusionAndBackgroundRevocation \
  -only-testing:SulatUITests/DailyReflectionUITests/testReadingCreatesNoEntryAndWritingCapturesOneGuidedEntry \
  -only-testing:SulatUITests/ReflectionUITests/testQuickEmotionAndJournalAreOneEditableEntry
```

Generic unsigned Release: `xcodebuild build -project sulat.xcodeproj -scheme sulat -configuration Release -destination 'generic/platform=iOS' -derivedDataPath /tmp/sulat-m8-release CODE_SIGNING_ALLOWED=NO`.

Physical variant (not installed): override `SULAT_APP_BUNDLE_ID=khenshi.sulat.m8validation`, `SULAT_CAPTURE_SCHEME=sulat-m8-validation`, `SULAT_APP_DISPLAY_NAME=Sulat Validation` with the paired-device destination and `-allowProvisioningUpdates`. These are build overrides; no duplicate app architecture or shared container is used. Verify actual entitlements/container/keychain isolation before confirming synthetic entries.


M8 handoff evidence: `M8_IMPLEMENTATION.md` records the passing 19-case data/eight-distinct-case UI coverage across scoped runs and the final unsigned Release package checks. CaptureUITests is Simulator-only pending verified physical validation identity. The experimental SpringBoard gallery probe is preserved in M8_IMPLEMENTATION with its failing native-control/type evidence; it did not reach a Sulat rendering assertion, and gallery acceptance stays open. Both real Shortcuts warm flows now pass without a blocking system result dialog. No phone update was performed.


### M8 final Simulator verification — 2026-12-04

M8_PLAN now records the owner's explicit Simulator-only completion amendment. The final iOS 17 run passes 143 functional cases in 26 suites and six maintained capture UI cases; unsigned generic-iOS Release and package/privacy/resource checks pass. See M8_IMPLEMENTATION for exact scope, retained failures and native widget observations. No phone verification is implied.

Reproducible functional/UI command (existing hardware-only exclusions retained):

```sh
xcodebuild test -project sulat.xcodeproj -scheme sulat -configuration Debug \
  -destination 'platform=iOS Simulator,id=7B44F226-8BF3-499C-B3FC-E31CBD51B622' \
  -derivedDataPath /tmp/sulat-m8-derived -parallel-testing-enabled NO \
  -only-testing:SulatTests -only-testing:SulatUITests/CaptureUITests \
  -skip-testing:SulatTests/AttachmentDeviceTests \
  -skip-testing:SulatTests/JournalDeviceProtectionTests \
  -skip-testing:SulatTests/M7DeviceSecurityTests \
  -skip-testing:SulatTests/ValidationPrototypes \
  '-skip-testing:SulatTests/KeychainValidationTests/passcodeProtectedItemRejectsReadWithoutAuthentication()'
```

Log: `/tmp/sulat-m8-final17.log`. Final unsigned Release: `/tmp/sulat-m8-completion-release.log`. Keep automation on a different Simulator from manual WidgetKit checks: interactive manipulation of the same device invalidates UI-run attribution. CaptureUITests remains Simulator-only; physical testing still requires separately signed, verified validation identities.

Final iOS 26.4 capture UI result: six cases passed in `/tmp/sulat-m8-final26-runtime.log`, using `xcodebuild test-without-building` with the same project/scheme/Debug/derived-data settings, destination `4412B0C0-D84D-4B82-ABD0-A6B7500860B4`, parallel testing disabled and `-only-testing:SulatUITests/CaptureUITests`. Native widget acceptance remains distinct and open; see M8_IMPLEMENTATION.


M8 native gallery acceptance (2026-12-05): `WidgetGalleryUITests` is Simulator-only and uses local Vision screenshot recognition where WidgetKit hides preview children. It requires actual rendered generic text rather than accepting placeholders. Run one Simulator at a time; use its actual target window geometry, since UIScreen.main in the runner may report fallback bounds. Native screenshots are retained as XCTest attachments. iOS 17 medium gallery/install/tap passes in `/tmp/sulat-m8-home17-medium-verified.log`; small passes in `/tmp/sulat-m8-gallery17-isolated.log`; accessory discovery passes in `/tmp/sulat-m8-accessory17-reticle.log`. The six maintained CaptureUITests pass on both runtimes and 143 functional cases pass on iOS 17; these are reused because app/shared routing/storage code did not change during final widget-only rendering work. Latest unsigned generic-iOS Release: `/tmp/sulat-m8-accent-release.log`. Logs in /tmp are session evidence, not durable repository artifacts; the acceptance summary lives in M8_IMPLEMENTATION.


## Owner-requested phone update — 2026-12-05

After Simulator-scoped M8 completion, the owner explicitly requested updating the phone build. The connected iPhone 14 Pro Max accepted an in-place Debug update of `khenshi.sulat` with embedded `khenshi.sulat.widgets`, signed by existing team `96MK8949L5`. Build passed (`/tmp/sulat-m8-phone-update-build.log`); installation and normal launch without test arguments succeeded (`/tmp/sulat-m8-phone-install.log`, `/tmp/sulat-m8-phone-launch.log`, corresponding JSON results). Actual signed application identifiers match the existing owner identity and widget identity; no App Group entitlement was added. No uninstall, data/Keychain deletion, permission reset, test fixture, synthetic journal write or validation-identity install was performed. This confirms build/install/process launch only, not the deferred physical authentication, notification, Siri, widget interaction or accessibility gates. Earlier statements that no phone update occurred describe the Simulator acceptance checkpoint and are superseded for deployment only by this update.


## Today UI revision — 2026-12-05

Owner-authorized focused revision changes JournalListView and EmotionScale only: custom vector faces and minimal labels on Today, separate Write a new entry card opening the existing template/free-writing library, removed emotion status/template controls. Canonical mood levels, immediate save behavior, common editor and data/security paths are unchanged. Original artwork uses SwiftUI Canvas and existing semantic palette; pen art is an SF Symbol. Labels use native Dynamic Type, switching to the existing adaptive grid when needed. The visible short captions are redundant accessibility children; each native button retains its canonical full spoken mood/action label, identifier and selected trait. Editor/widget faces retain their existing appearance.

Verification: iOS 26.4 Debug build and `testTodayWritingCardOffersFreeWritingAndTemplates` pass in `/tmp/sulat-today-accessible-ui.log`; all five native buttons are found and the card offers Free writing/Create template, with an empty writer unable to save. `testQuickEmotionAndJournalAreOneEditableEntry` passes in `/tmp/sulat-today-redesign.log`, covering immediate save, Journal editing and relaunch. No persistence code changed afterward. iOS 17 destination build passes in `/tmp/sulat-today-ios17-build.log`. Explicit new-file whitespace and tracked diff checks pass. Normal-size screenshot visually reviewed; all five faces/labels fit one row. Final screenshots: `/tmp/sulat-today-final-artifacts/CA3679C8-2C17-452A-ABDD-174904F1A4C0.png` (normal), `3FC57AAE-36A7-4BA4-B4B5-F0E5AE45B8B2.png` in the same folder (XXXL).

Open QA finding: `testUnifiedEmotionScaleAtLargeText` remains FAILED, with four native contrast findings in the latest run. The initial and scrolled viewport audits encounter mood labels behind native bars/offscreen as the taller grid scrolls. The actual XXXL screenshot shows intact single-line labels and scrollable content; this does not substitute for a passing audit. Earlier attempts and failures are retained in `/tmp/sulat-today-redesign.log`, `/tmp/sulat-today-layout-fixed.log`, `/tmp/sulat-today-final-ui.log`. The removed writeWithTemplate bottom-occlusion exception was deleted; no new audit exception, expected failure or relaxed assertion was introduced. An experimental accessibility grouping stripped native button identity and was reverted. Keep this new-screen QA finding open for M9; prior M8 acceptance is historical evidence for the pre-revision screen, not certification of this changed layout. Physical VoiceOver and this revision's phone rendering are unverified. No phone update, data reset, commit or push was performed for this revision.


## Automatic encryption / welcome implementation — 2026-12-05

Owner explicitly approved the convenience proposal and welcome flow. Delivered three native welcome screens with Back/Continue, progress, privacy/loss-risk explanation and persisted Start journaling. The app composition opts into automatic setup for absent libraries only. New vault format 2 commits an unlocked-device-only non-synchronizable Keychain key before publishing the manifest, with no recovery secret/wrapper. New sessions derive recoveryDeferred from this format; Today/Settings provide later recovery setup. Missing keys never trigger fresh enrollment or pretend code recovery. Existing v1 code verification and M7 security generations/pending transitions remain supported and untouched by onboarding. Recovery is created through existing verified, native-authenticated M7 staged upgrade; backup/readable export guards remain in UI, JournalSession and storage. See SECURITY/DATA_MODELS/DECISIONS for compatibility and key-loss limits.

Tests use isolated UUID namespaces only. Existing v1 UI fixtures explicitly pass `--sulat-test-legacy-enrollment` inside the existing DEBUG UUID branch, preserving coverage of that path; production is automatic. The unit app composition retains explicit-enrollment setup, while new direct-session tests explicitly opt into automatic setup. New first-run UI fixtures exercise production auto setup. The later-recovery UI test uses the existing explicit Simulator security adapter and real encrypted storage; it is not native ACL proof.

Evidence so far: `/tmp/sulat-auto-onboarding-initial.log` contains an initial compile failure (throwing short-circuit expression), fixed with explicit conditional assignment. `/tmp/sulat-auto-onboarding-proof.log` passes 16 JournalStorageTests and welcome/navigation/theme persistence. `/tmp/sulat-first-run-regression.log` passes all 146 functional cases in 26 suites and the external emotion capture and welcome UI cases. Its first later-recovery and legacy M7 UI attempts fail because Settings rows are outside the smaller Simulator viewport; existing/native scrolling reveals those rows without changing feature assertions. `/tmp/sulat-first-run-recovery-ui.log` then passes both later-recovery and legacy new-code setup cases. New later-recovery coverage verifies immediate emotion logging, backup disabled, absent old-code field, generated-code verification, completed upgrade, original entry preserved, reminder removed, and backup enabled.

The three added functional cases prove interrupted device-only initialization/relaunch, missing-key no-overwrite behavior, preservation of incomplete v1 setup, denial-before-publication and authenticated new-code upgrade with backup creation/validation. The tested Keychain policy is unchanged; Simulator evidence cannot certify phone ACLs/passcode removal/real restore. Unsigned generic-iOS Release passes in `/tmp/sulat-first-run-release.log`; actual app/extension minimum OS remains 17.0 and zero Swift/Markdown sources are packaged. Privacy/project/plist lint and whitespace checks pass. Minimum-OS welcome evidence follows below when completed. No phone install or owner-data change occurred. The prior Today XXXL offscreen/occlusion contrast finding remains open; this revision does not waive it or M7/M8 physical release gates.


Final first-run acceptance (2026-12-05): `/tmp/sulat-first-run-ios17.log` passes all 16 JournalStorageTests and welcome/navigation/theme persistence on iOS 17. After adding the always-visible loss-risk footer, `/tmp/sulat-first-run-welcome-final.log` passes the same welcome flow again, explicitly asserting that footer is hittable before Start journaling. This last change affects only welcome copy/layout, so unchanged storage/security regressions are reused. `/tmp/sulat-first-run-release-final.log` passes the final unsigned generic-iOS Release. The Release executable does not contain the legacy-enrollment test switch. The iOS 26.4 evidence above covers 146 functional cases and four distinct UI cases across passing scoped runs; the first failing Settings-selector run is retained and not counted as a full pass.

Actual iOS 17 welcome/privacy screenshots were exported and visually reviewed: `/tmp/sulat-welcome-final-artifacts/6791303B-73F3-4553-9C13-A6E00DD7AED0.png` (welcome), `2BA9A40E-B809-44A8-BA3D-4139B27371D1.png` (reflection), `FEFE6A18-DD34-4E20-A982-B1DC70E8F96D.png` (privacy) in the same folder. Detailed privacy copy scrolls; the short key-loss warning remains visible in the fixed footer directly above Start journaling. Physical VoiceOver/ACL/device-restore verification remains deferred. Existing Today XXXL contrast findings remain open for QA. Current Simulator scope is complete for this revision; no automatic M9, sync, AI, phone update, commit or push follows.


Owner-requested latest-build deployment (2026-12-05): signed Debug device build passes (`/tmp/sulat-first-run-phone-build.log`) and installs in place on the connected iPhone 14 Pro Max as `khenshi.sulat` with embedded widget (`/tmp/sulat-first-run-phone-install.log`, corresponding JSON). Normal launch without test arguments was attempted; `/tmp/sulat-first-run-phone-launch.log` records an OS denial because the phone is locked. Installation succeeded; phone process launch is unverified until the owner unlocks/opens Sulat. No uninstall, data/Keychain deletion, preference reset, test fixture or authentication bypass occurred. The final iOS 17 Simulator product was also installed and launched normally with `simctl launch --terminate-running-process` and no test arguments (PID 17066). Only that Simulator is booted. Existing onboarding completion and legacy recovery/security gates are preserved, so existing users are not forced through welcome screens again. This deployment supersedes earlier “not installed” notes for the Today/first-use revisions; physical security/release gates remain open.


Simulator recovery-screen diagnosis (2026-12-05): owner reported the legacy code-verification screen after deployment. Process arguments confirmed a normal launch (no test flags). Reading only normal-vault format/status metadata confirmed version=1, verified=false, libraryCreated=false: an existing incomplete setup, intentionally preserved by automatic initialization. No key/wrapper content or journal body was inspected. To demonstrate current first use without overwriting that state, launched a fresh validated UUID test namespace with completedOnboarding=NO and no legacy flag. Screenshot `/tmp/sulat-welcome-demo.png` visibly shows Welcome to Sulat; the new test vault reports version=2, verified=true, libraryCreated=true. The normal library was not reset or migrated; the Simulator is currently in that isolated demo session. No app code or phone state changed. Cold normal launches still retain their original recovery gate until explicitly completed or otherwise handled through authorized data flows.
