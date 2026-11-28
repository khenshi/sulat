# M8 — Apple integrations implementation

**Status: M8 complete for the owner-approved Simulator-only scope, 2026-12-05.** The owner approved implementation on 2026-12-03 and explicitly excluded physical-device checks on 2026-12-04. All Simulator-supported acceptance is complete. Physical signing/isolation, device authentication/ACL, Siri speech/cross-device operation, spoken VoiceOver and hardware Always On remain deferred release gates, alongside M7's spare-device/passcode-removal/full-restore gates. No hardware success is inferred. M9, iCloud and AI remain unapproved.

Delivered: generic small/medium/circular/rectangular widgets with independent static themes, app-only foreground Write/Choose Emotion intents and Shortcuts discovery, strict bounded routes, ephemeral request arbitration, readiness/security/editor protection, explicit external emotion confirmation and common-editor handoff. Existing Today immediate emotion saves are unchanged. Native accented emoji rendering was corrected and verified. No journal/key/shared-container access exists in the widget; no schema, encryption or backup migration was introduced.

The dated checkpoint notes below preserve investigation history. Their earlier “open/in progress” statements are superseded by the final acceptance record at the end.

Evidence:

- `/tmp/sulat-m8-a-build.log` failed Swift 6 shared-mutable-static checks in initial AppEnum/configuration declarations. Changed immutable metadata declarations to `static let`; no concurrency setting was weakened.
- `/tmp/sulat-m8-a-build-fixed.log`: iOS 17 simulator app+embedded extension build passed.
- Extracted app metadata contains exactly Write/Choose Emotion actions, explicit local-device authentication and foreground execution. Extension metadata contains only its static appearance configuration, not capture actions or private entities. Metadata compilation does not prove system discovery.
- `/tmp/sulat-m8-a-validation-build.log` failed because the new validation app/extension lacked provisioning profiles. Automatic provisioning attempts, including `/tmp/sulat-m8-a-validation-account-retry.log` and `/tmp/sulat-m8-a-validation-account-verified.log` after the owner reported signing in, still returned “No Accounts” and missing profiles for both validation IDs. Native Xcode Accounts UI was checked: an account and Personal Team are visible with one provisioned device. Existing profiles confirm project team `96MK8949L5`; the mismatch is between GUI account availability and command-line provisioning, not evidence of a missing paid membership. The existing owner app/widget profiles do not cover the isolated validation IDs. Physical signing/isolation remains blocked; no validation app was installed and no owner app was uninstalled or overwritten.

The approved validation build uses separate bundle IDs `khenshi.sulat.m8validation` / `.widgets`, scheme `sulat-m8-validation` and display name Sulat Validation. Bundle-derived Keychain service preserves the owner's existing `khenshi.sulat.journal` while isolating the validation service. Both app containers and default Keychain access groups must be checked before physical writes. Runtime gallery, Shortcuts discovery, Siri, signed entitlements and isolation remain unverified until their gates run.


## Simulator continuation — 2026-12-04

Owner chose “Continue with simulator only” when the paired phone was unavailable. `/tmp/sulat-m8-a-signing-dec04.log` stops at destination discovery, before signing; it does not establish that the earlier “No Accounts” issue is resolved. Do not replace the owner's installed M7 app or use it for synthetic write tests. M8-A physical signing/isolation/discovery and the later hardware gates remain open.

### Implemented foreground path

- Strict URL requests and app-only intents use the same ephemeral inbox. Identical deliveries coalesce, a different request is rejected visibly, and a pending request expires after two minutes. Late dismissal is matched by request ID. Intent enqueue checks cancellation on the main actor.
- Capture waits for onboarding, ready journal access and an actual app grant when required. Ordinary/protected/resumed editing, security/data operations, reflections and native modal presentation take precedence. A pending capture has a generic status and Cancel action. Explicit capture takes precedence over a pending reminder when idle.
- Background or root-session revocation cancels capture. Revocation notifications now identify their originating session; existing attachment subscribers still receive every event. Capture filters to its root session, so closing a selected protected child does not discard the root's waiting request. No authorization checks, key ACLs or mutation barriers were weakened.
- Write opens the existing detached common editor without creating a blank draft. Emotion opens the existing five-level scale with optional preselection, requires explicit confirmation, saves one ordinary text-free unified entry and offers Add words through that same editor. Selection alone has no persistence side effect. Retry retains identity, choice and accepted-confirmation timestamp. Successful submission is idempotent within the presentation.
- Capture sheets use the existing app palette/appearance; widgets continue using their own static configuration. No schema, backup, encryption, key-service identity for the owner, network or shared-container migration is introduced.

### Verification and corrections

- `/tmp/sulat-m8-routes-dec04.log`: initial two parser/inbox tests passed on iOS 17.
- `/tmp/sulat-m8-capture-tests.log`: 18 focused capture/security/reminder cases passed at that checkpoint.
- Initial compile rejected calling the main-actor session from an unisolated confirmation value. The confirmation type is now explicitly `@MainActor`; Swift 6 checking remains enabled.
- `/tmp/sulat-m8-capture-ui.log`: cold confirmation/save/edit/relaunch passed, but the first warm test used `XCUIApplication.open`, which relaunches its target. The corrected test delivers a real warm URL through Safari.
- `/tmp/sulat-m8-capture-ui-retry.log`, `/tmp/sulat-m8-warm-route.log` and `/tmp/sulat-m8-warm-diagnosis.log` record the subsequent waiting failure. The failure hierarchy showed “waiting for Sulat to become active” after foreground return: the polling closure retained its earlier scene phase. Its task identity now includes active state. A synchronous root revocation notification is used instead of a delayed epoch observer that could clear a newly delivered return URL.
- `/tmp/sulat-m8-capture-ui-final.log`: warm editor preservation/deferral/background cancellation and cold confirmation/save/edit pass; the initial XXXL audit reported contrast. Capture now receives JournalAppearance, and an unselected chooser shows an instruction rather than a low-contrast disabled Save control. No audit exception was added.
- `/tmp/sulat-m8-capture-verified.log`: three capture UI cases plus four capture data cases passed at the theme/contrast checkpoint. This supersedes only those tested paths, not physical or system-gallery/Siri gates.
- `/tmp/sulat-m8-regression-final.log`: the new notification-origin test initially failed Swift 6 checking because it captured a Foundation Notification across actor isolation. It now extracts the sendable actor-isolated session reference before entering the main actor; no concurrency setting was weakened. The rerun is `/tmp/sulat-m8-regression-handoff.log`.
- `/tmp/sulat-m8-regression-handoff.log`: 19 focused data/security/reminder cases passed. All six selected UI tests also passed: capture confirmation/save/edit, warm preservation/deferral/background cancellation, strict light/dark XXXL confirmation audits, existing M7 protected editing/background revocation, M6 guided reflection reading/writing, and Today unified emotion editing. Total for this run: 19 data tests plus six UI tests (25 passing cases). Simulator security tests use the existing explicit isolated DEBUG fake backend and do not prove hardware ACLs.
- `/tmp/sulat-m8-release-handoff.log`: unsigned generic-iOS Release build passed. This does not prove device signing or installation. Release app and extension report minimum iOS 17, separate app/extension IDs, and the public production scheme. Packaged source/Markdown count is zero. App metadata contains only the two foreground/local-device-authentication capture actions; extension metadata contains only non-discoverable static appearance configuration. Neither contains private entities or queries. Actual signed entitlements remain a hardware/signing gate.

### Remaining acceptance work

No full M8 completion claim: physical Shortcuts discovery/foreground execution, Home/Lock gallery placement and taps, per-widget palette/tint rendering, manual VoiceOver/Reduce Motion, locked receiving-device Siri/cancellation and cross-device limits remain unverified. Broader busy/security/Files/recording/import and simultaneous notification combinations are not exhaustively exercised. A simulator build, extracted metadata and generic Release do not establish these results. Physical save tests still require separately signed app/widget identities, distinct URL scheme, container and default Keychain access group verified before any confirmation. Keep M7's no-spare passcode-removal/full-device-restore release gates open; stop before M9, iCloud and AI.

Shortcuts discovery checkpoint: `/tmp/sulat-m8-shortcuts-discovery.log` passed `testSimulatorShortcutsDiscoversBothGenericActions` on iOS 17, selecting Sulat in the real Shortcuts app and finding Write and Choose Emotion. This is one additional distinct passing UI case beyond the 25-case regression run. Desktop CUA inspection could not find a Simulator window (`cgWindowNotFound`), so dedicated XCUITest inspection supplied the system UI evidence. Discovery does not prove native device authentication, receiving-phone Siri or foreground invocation; the separate invocation attempt is recorded next.


## System invocation and gallery exploration

`/tmp/sulat-m8-shortcuts-runtime.log` passed real Shortcuts discovery plus the initial read-only Write launch. The expanded Choose Emotion check in `/tmp/sulat-m8-system-surfaces.log`, `-retry.log`, `-final.log` and `/tmp/sulat-m8-system-diagnosis.log` exposed an OS dialog covering Sulat's Cancel control. A screenshot (`/tmp/sulat-m8-shortcut-screen/71FC0259-0B33-4868-B8C5-0FBB6732ACEE.png`) shows the `ProvidesDialog` response and its system Done button over the chooser. The first attempted explicit inbox cancellation could not address intercepted input; it remains a valid immediate owner-state update, but was not the root fix. Both intents now return plain `.result()` with no redundant response dialog or saved-content result. Foreground mode and local-device authentication policy are unchanged. Sulat itself explains confirmation and save state.

In `/tmp/sulat-m8-system-no-dialog.log`, the expanded real-Shortcuts test passes: Write opens the existing isolated app editor, Close leaves Journal empty; Choose Emotion opens an unselected chooser, Cancel returns with Journal still empty. This is warm simulator invocation, not a cold isolated physical launch or actual native phone/Siri authorization claim.

The same exploratory run fails its separate SpringBoard gallery probe. Initial icon queries were ambiguous; a visible element query then hit an iOS 17 AX `SBWidgetIcon` Other/Icon type mismatch. Using an any-type query reached a long-press context whose recorded hierarchy offers only Delete App, with no Edit Home Screen/Add control. No deletion was selected and no widget was placed or removed. CUA also lacked a Simulator window. The diagnostic probe never reached or asserted Sulat's gallery rendering; its code is preserved below as an investigation artifact, outside the maintained app acceptance suite. This is not a passing widget test or a waived acceptance criterion. Actual Home/Lock gallery placement, taps and appearance remain manual/platform gates. No existing app behavior assertion or accessibility audit was removed or weakened.

```swift
    func testInspectSimulatorWidgetGallery() throws {
        _ = enrolled()
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        var visible: XCUIElement?
        for _ in 0..<5 {
            visible = home.descendants(matching: .any).matching(identifier: "Sulat").allElementsBoundByIndex.first { $0.isHittable }
            if visible != nil { break }
            home.swipeLeft()
        }
        let icon = try XCTUnwrap(visible, "Sulat must have a visible Home Screen icon")
        icon.press(forDuration: 1)
        let edit = home.buttons["Edit Home Screen"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5)); edit.tap()
        let add = home.buttons["Add Widget"].exists ? home.buttons["Add Widget"] : home.buttons["Add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5)); add.tap()
        let state = XCTAttachment(string: home.debugDescription); state.name = "M8 widget gallery inspection"; state.lifetime = .keepAlways; self.add(state)
        let image = XCTAttachment(screenshot: home.screenshot()); image.name = "M8 widget gallery inspection"; image.lifetime = .keepAlways; self.add(image)
        if home.buttons["Cancel"].exists { home.buttons["Cancel"].tap() }
        if home.buttons["Done"].exists { home.buttons["Done"].tap() }
    }
```


## Final simulator handoff — 2026-12-04

- `/tmp/sulat-m8-final-capture.log`: **passed**, five capture data cases and five maintained UI cases. UI covers cold external confirmation/cancel/save/edit/relaunch; warm editor preservation and deferral; background revocation; strict light/dark XXXL audits; real Shortcuts discovery; and both real Shortcuts warm invocations without saving content. The no-save assertions verify an empty Journal after closing Write and cancelling the unselected chooser. The obsolete dialog cleanup used during exploration was removed before this final run.
- The broader `/tmp/sulat-m8-regression-handoff.log` remains the scoped M7/M6/unified-log regression evidence (19 data cases and six UI cases). Counting overlap once, these runs cover **19 distinct data cases and eight distinct maintained UI cases**. The one-off gallery/inspection probes are excluded from these passing counts and their failures are retained above.
- `/tmp/sulat-m8-final-release.log`: final unsigned generic-iOS Release **passed** after the plain-result/cancellation changes. Reinspection confirms iOS 17 minimum for app/extension; expected separate bundle IDs and production URL scheme; zero packaged Swift/Markdown files; no private entities/queries; app intent local-device authentication policy 2 and foreground execution; and extension-only background/static appearance configuration. These are unsigned package observations, not native entitlement or phone results.
- The maintained CaptureUITests suite is now Simulator-only, so an ordinary owner-bundle phone test command cannot run these synthetic external capture writes. A dedicated physical validation suite remains gated on separately signed and verified app/widget identity, URL scheme, container and default Keychain access group. This preserves the physical isolation requirement rather than relying on cold-launch arguments.
- `/tmp/sulat-m8-final-fixture-build.log` records compilation after that Simulator-only test boundary; no app behavior changes followed the passing capture run. Existing M5/M6 audit exceptions and policies were unchanged. App/extension/project plist validation, tracked diff whitespace and explicit integration-source whitespace checks pass.

M8 is **in progress, not complete**. Remaining: actual Home/Lock gallery addition/taps and family/theme/tint rendering; manual accessibility/motion checks; exhaustive busy/security/ownership/notification combinations; isolated physical signing/cold-launch saves; actual receiving-device authentication/cancellation and Siri recognition. No phone app installation/update, owner journal inspection/mutation, account replacement, paid membership purchase, commit or push occurred in this continuation. iCloud, AI and M9 remain deferred. The user's existing M7 release gates remain open.


## Completion continuation — 2026-12-04

Owner explicitly requested M8 completion with phone verification excluded; M8_PLAN records the acceptance amendment. Completion work is in progress against available simulator capabilities. Native CUA inspection now works after opening the iOS 26.4 Simulator window explicitly. A real small Home widget was added from Sulat's native gallery; tapping it reached the journal setup gate and queued capture without writing. Native resize produced the medium widget with Write and five emojis. The native WidgetKit configuration picker lists all five palettes; Warm Paper, Sage, Ocean, Rose and Graphite were applied and their actual medium-widget light rendering visually verified, plus Graphite dark rendering. Configuration persists independently of app preferences. These observations supersede the earlier unavailable-gallery tooling limitation for the newer simulator, not the earlier failure logs. Further links/Lock Screen/security and compatibility checks follow below.


### Final capture boundary verification

Presentation arbitration now lives in the existing memory-only CaptureInbox so the actual production checks can be tested directly. The view passes live scene, onboarding, reflection and native-modal context; no security condition or ordering was removed. Eleven focused capture tests pass (`/tmp/sulat-m8-capture-final-matrix.log`): strict URL parsing, duplicate/expiry/ownership behavior, invalid typed emotion rejection, cancelled intents before enqueue, all five stable unified saves/retry semantics, notification origin isolation, and blocked setup/app authorization/protected editing/security ownership/native modal contexts. Actual root authorization is required; Simulator fake key fixtures prove application routing, not device ACLs.

The parser additionally requires the visible canonical authority prefix. iOS 17 Foundation normalizes an empty port delimiter away before delivery (`capture:/v1` becomes `capture/v1`); the app accepts the resulting canonical URL because that raw distinction is no longer observable. Retained noncanonical authorities, credentials, numeric ports, encoded paths/hosts, extra parameters and namespace/private-action attempts remain rejected. The normalization-specific test documents this platform boundary.

`/tmp/sulat-m8-reminder-arbitration.log` passes the real UI startup arbitration case: a queued external emotion request presents ahead of a pending reminder; cancellation then hands off to the reflection and leaves Journal empty. No dismissal-delay workaround was necessary. Onboarding copy now accurately describes available M7 security controls.

### Native widget checks performed

On the iOS 26.4 Simulator, each of the medium widget’s five actual emoji links opened the matching preselected level. Cancelling all five left the isolated synthetic Journal empty. Explicitly confirming the fifth created one text-free Very pleasant entry at confirmation time; Add words opened the common Edit entry flow, and Journal showed the single unified entry. The medium Write link opened the empty common editor without a selected emotion; closing it created no extra entry. The five light palettes and Graphite dark were observed in the actual native widget, independently of the app’s appearance. These are native WidgetKit observations, separate from direct URL tests.

The Lock Screen editor and native Add Widgets picker opened, but the available desktop automation’s scroll/drag gestures did not advance the picker list to Sulat. No Lock Screen family was placed or certified from this attempt. Manual Simulator assistance was requested; no physical phone action is needed. Remaining family, appearance, accessibility and platform checks are tracked explicitly rather than inferred from successful compilation.

`/tmp/sulat-m8-completion-release.log`: unsigned generic-iOS Release passed after the final production changes. Package reinspection confirms minimum iOS 17 for app and embedded extension, expected distinct IDs, production URL scheme, zero packaged Swift/Markdown, only two app capture actions with local-device authentication and foreground execution, no private entities/queries, and only static widget appearance configuration in the extension. Plist/project/privacy syntax and tracked diff whitespace checks pass. Unsigned output does not establish physical signing or entitlement acceptance.


### Final minimum-OS run

`/tmp/sulat-m8-final17.log` passes **143 functional tests in 26 suites plus all six maintained CaptureUITests** on iOS 17 after the final production changes. Hardware-only suites retain the pre-existing M7 Simulator exclusions: AttachmentDeviceTests, JournalDeviceProtectionTests, M7DeviceSecurityTests, ValidationPrototypes and the actual passcode-protected Keychain read case. These are not hardware acceptance claims. The new reminder arbitration UI test is included.

The first final iOS 26.4 run (`/tmp/sulat-m8-final26.log`) passed strict light/dark XXXL confirmation audits, then failed waiting for the setup form after a native tap. Its retained hierarchy shows the unchanged setup gate, not a missing recovery control inside the form (`/tmp/sulat-m8-final26-failures`). Manual widget assistance overlapped that run; the run was explicitly interrupted before further interference, so it is not a passing suite. The automated rerun uses a separate newly created, empty Simulator (`4412B0C0-D84D-4B82-ABD0-A6B7500860B4`, Sulat M8 Automated iOS 26), leaving the original iPhone 17 window available for manual native widget inspection. No test assertion was relaxed.


### Automated verification complete; native acceptance remains open

`/tmp/sulat-m8-final26-isolated.log` stalled before test execution during the first empty-Simulator build/boot. Boot status eventually completed; that stalled process was interrupted. Reusing the compiled product with `test-without-building` successfully launched the runner. **All six CaptureUITests passed on iOS 26.4** (`/tmp/sulat-m8-final26-runtime.log`), including strict light/dark XXXL audits, warm editor preservation/background cancellation through real Shortcuts, confirmation/save/edit/relaunch, pending-reminder arbitration, both real Shortcuts no-save invocations and discovery. No source/assertion correction was needed for this rerun. The earlier native setup-tap failure is retained rather than attributed conclusively to an application bug.

Final automated evidence: **143 functional cases on iOS 17; six capture UI cases on each of iOS 17 and iOS 26.4 (12 executions of six distinct cases); unsigned Release passed.** Earlier M7/M6/unified UI regressions remain separately recorded above. Do not add overlapping runs to inflate distinct-case counts.

The owner's first “Sulat widget options are open” reply overlapped the original iOS 26.4 test run, which closed that system picker. Automation was stopped, the original iPhone 17 Lock Screen Add Widgets picker was reopened, and a second manual selection was requested. Subsequent automated tests used the separate empty Simulator, leaving the original window reserved for manual inspection. Automated scrolling in the native accessory list still did not advance it. **Actual accessory circular/rectangular placement/rendering/taps remain unverified**, as do the full widget dark/tint/VoiceOver/Reduce Motion matrix and minimum-OS native gallery checks. These have not been waived by the Simulator-only amendment. Physical verification stays deferred as explicitly authorized.

M8 implementation and automated capture verification are complete, but **full amended M8 acceptance remains open** for the native checks above. Do not proceed to M9, iCloud or AI. No owner-phone update, owner-data change, commit or push occurred.


## Simulator acceptance continuation — 2026-12-05

Owner again explicitly requested completion except physical-device checks. Existing 143 functional tests, six capture UI cases on both supported test runtimes, native Home widget observations and unsigned Release evidence remain applicable: no production source changes have followed them. The remaining native widget checks are being completed separately, without rerunning automated UI tests against the same window used for manual assistance.

Platform boundaries verified against current Apple documentation:

- [Performing accessibility testing for your app](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app) explicitly requires a physical device for VoiceOver because VoiceOver is unavailable in Simulator. Simulator hierarchy/labels and strict accessibility audits are valid evidence for those checks; spoken VoiceOver navigation remains a deferred physical check. It is not an unimplemented app feature or a failed Simulator toggle.
- [Evaluating your app’s integration with Siri](https://developer.apple.com/documentation/SiriEvaluations/evaluating-your-apps-integration-with-siri) states Siri evaluations require a physical device with Siri configured and do not run in Simulator. Actual Shortcuts discovery and invocation already pass on both runtimes; speech recognition, native receiving-device authentication and cross-device operation remain deferred physical checks.
- [Preparing widgets for additional platforms, contexts, and appearances](https://developer.apple.com/documentation/widgetkit/preparing-widgets-for-additional-contexts-and-appearances) describes system rendering modes. Static configured palette does not guarantee preservation of its full colors when the system applies accenting/vibrancy. Available native tint/clear renderings still need direct visual inspection.

The native iPhone 17 Simulator window was selected through Simulator’s Window menu. Its accessory picker remains at Batteries–News; another supported drag of the sheet grabber left the native list unchanged. A manual Simulator-only selection of Sulat was requested before further interactions with that window. No physical device was accessed.


Minimum-OS gallery proof added in `SulatUITests/WidgetGalleryUITests.swift`: Simulator-only, opening Home Screen edit mode via wallpaper, then the native gallery/search. It neither opens a journal nor confirms content. The initial `/tmp/sulat-m8-gallery17-runtime.log` reached the search result but failed because the test requested a Button. Retained XCTest hierarchy `/tmp/sulat-m8-gallery17-artifacts/269B2F65-7983-42D3-8F0B-665790EDA66A.txt` identifies Sulat as a Cell at (0,228,430,72). The selector was corrected to that actual Cell; no feature assertion was weakened. Compilation succeeded before the run; startup used `test-without-building` after the original build/test process stalled before execution. The corrected run is tracked separately.


### Native accessory and appearance gates resolved

The owner asked the agent to perform the remaining UI work and questioned the three Simulator windows. One device was the iOS 17 compatibility fixture; the others were iPhone 17 hardware profiles running iOS 26.4 (the hardware name is not the OS version). Extra windows/devices were closed/shut down; checks now run one Simulator at a time. No phone operation followed.

Native accessory navigation is now working through public XCTest touch gestures. Investigation found three distinct harness issues: iOS 17 gallery results are Cells rather than Buttons; SpringBoard/PosterBoard expose hidden miniature/previous editor controls; and UIKit's UIScreen.main inside this UI-test runner reports a fallback 320×480 instead of the actual 402×874 device window. Gesture geometry now uses the target window, and visible text is located using local Vision recognition of actual screenshots. This is test-only native OCR, with no app AI feature, network request or new dependency in the shipping app. The prior failed runs remain in `/tmp/sulat-m8-gallery17-*.log` and `/tmp/sulat-m8-accessory26-*.log`; they are not passing acceptance counts.

`/tmp/sulat-m8-accessory26-screen.log` passes the actual native accessory gallery navigation, including scrolling to Sulat and opening its options. Retained screenshot `/tmp/sulat-m8-accessory26-screen-artifacts/283E1668-6D42-41DD-AF76-A51AA4F15802.png` shows both Circular and Rectangular options. CUA then added Circular beside the already placed Rectangular, saved the layout, and verified both actual Lock Screen renders and taps. Each opened Sulat at onboarding with “Capture is waiting for journal access”; cancellation returned without enrollment or a content save. Both are generic pen/Write actions, readable under native vibrant rendering. No physical unlock or ACL result is inferred.

All five actual medium-widget palettes have now been visually verified in both light and dark appearance. The native per-widget picker retains independent configuration. Graphite was restored after the dark checks; Default Home appearance was restored after system-mode checks.

### Accented emoji defect and focused fix

Actual iOS 26.4 Tinted and Clear modes exposed a product defect: Text emoji became five identical white circles because system accenting used their silhouettes. The widget alone now renders the same native Apple emoji into transparent in-memory UIImages in accented mode on iOS 18+, applying WidgetKit's supported `.widgetAccentedRenderingMode(.fullColor)`. Native text remains the iOS 17/non-accented path. ScaledMetric preserves the original Dynamic Type relationship; existing 44-point Link targets, five accessibility labels, destinations and foreground confirmation are unchanged. Only static glyph pixels are generated; no file, journal, preference or key is read or written.

The Debug Simulator build passes (`/tmp/sulat-m8-accent-fix-build.log`) and was installed only into the Simulator. Actual native Tinted light/dark and Clear light/dark now show all five distinct faces while the system continues styling the widget background/text. Default and accented rendering at system extra-extra-extra-large text size are unclipped and readable. System content size was queried as large before the check and restored to large afterward.

Reduce Motion was enabled in the Simulator's actual Settings → Accessibility → Motion. The actual widget remained static/readable with its controls intact; the original disabled value was restored. Sulat supplies no custom widget animation and its timeline uses `.never`. VoiceOver speech remains a physical-only check per Apple's guidance, while app confirmation audits and static widget labels retain their separately recorded proof.

Unsigned generic-iOS Release after the glyph fix passes (`/tmp/sulat-m8-accent-release.log`). The remaining minimum-OS gallery harness is being finalized against the same actual rendered-text/window-geometry findings; no app routing, storage, authorization or schema change was made.


### Minimum-OS native completion evidence

Both Circular and Rectangular widgets were added, saved, visually inspected and tapped on iOS 17 through native Simulator controls. Each opened Sulat at the journal-readiness gate with capture waiting; Cancel performed no enrollment or save. A later cold launch uses the normal Simulator root after XCTest terminates its isolated fixture, so this observation proves readiness gating, not authentication or a successful isolated cold save. No recovery setup was changed.

The medium iOS 17 gallery carousel required a native touch at its actual preview height. Earlier page-control and drag attempts are retained as failures. SpringBoard keeps stale page indicators: the correct medium preview rendered while the first indicator still reported page 1. The maintained test verifies the medium-only visible footer in both gallery and installed widget, then taps that installed widget. This preserves the product assertion instead of relying on hidden system controls.


## Final acceptance — 2026-12-05

M8 is complete within the explicitly amended Simulator scope; physical release checks are deferred, not waived or passed.

| Acceptance area | Verified result |
|---|---|
| Functional/security/routing | 143 cases in 26 suites pass on iOS 17 (`/tmp/sulat-m8-final17.log`); no application/shared routing/storage changes followed this run. |
| Foreground capture and actual Shortcuts | Six maintained CaptureUITests pass on iOS 17 and iOS 26.4 (12 executions, six distinct cases), including confirmation/save/edit/relaunch, warm editor preservation/background cancellation, strict light/dark XXXL audits, reminder arbitration and both native Shortcuts actions. Logs: `/tmp/sulat-m8-final17.log`, `/tmp/sulat-m8-final26-runtime.log`. |
| iOS 17 native Home gallery | Small gallery/place/tap passes (`/tmp/sulat-m8-gallery17-isolated.log`). Medium gallery/place/tap passes (`/tmp/sulat-m8-home17-medium-verified.log`); medium-only visible footer required before and after placement. Owned UUID fixture stops at onboarding with capture waiting; Cancel saves nothing. |
| Native Lock galleries | iOS 17 discovery passes (`/tmp/sulat-m8-accessory17-reticle.log`); final current-source iOS 26.4 discovery passes (`/tmp/sulat-m8-accessory26-final.log`). Both Circular/Rectangular options actually rendered, added, saved and tapped through native controls on both runtimes. Gallery tests prove discovery; placement/tap evidence is separate native observation. |
| Medium destinations | All five choices open correct confirmation levels; cancel creates no entry. Explicit confirmation creates one unified editable entry with confirmation-time timestamp; Write opens the common editor without an accidental save. Native observations and maintained app tests are recorded above. |
| Widget appearance/accessibility | All five actual palettes light/dark; vibrant accessories; iOS 26.4 Tinted/Clear light/dark; XXXL default/accented; Reduce Motion enabled. Five faces remain distinct after the focused widget-only fix. Static accessible labels and app audits checked; spoken VoiceOver remains physical-only. |
| Build/package | Debug and unsigned generic-iOS Release pass after widget fix (`/tmp/sulat-m8-accent-fix-build.log`, `/tmp/sulat-m8-accent-release.log`). App and embedded extension minimum OS 17.0; zero packaged Swift/Markdown files. Metadata has only app capture actions and extension appearance configuration, no private entities/queries. Project/plist/privacy lint, tracked diff check and explicit new-source/documentation whitespace check pass. |

Earlier failed harness runs remain recorded; stale system page indicators were replaced with actual rendered medium-only text assertions, not relaxed product expectations. No broad regression rerun was required after the final widget-only glyph correction; native appearance checks and builds cover that correction, and unchanged app/shared sources retain the recorded functional/UI results.

Remaining release verification: provision the separate validation app/widget identities and inspect signed container/Keychain isolation before physical writes; verify receiving-device locked/cold authentication and ACL behavior, Siri recognition/cross-device handoff, VoiceOver speech and hardware Always On. M7 destructive security/full-device restore checks still require a spare phone. No owner-phone install/update, real journal mutation, account purchase, commit or push occurred. One iOS 26.4 Simulator is left active; other fixtures are shut down. The next milestone is M9 planning, requiring separate owner approval.


## Owner-requested phone update — 2026-12-05

After Simulator-scoped M8 completion, the owner explicitly requested updating the phone build. The connected iPhone 14 Pro Max accepted an in-place Debug update of `khenshi.sulat` with embedded `khenshi.sulat.widgets`, signed by existing team `96MK8949L5`. Build passed (`/tmp/sulat-m8-phone-update-build.log`); installation and normal launch without test arguments succeeded (`/tmp/sulat-m8-phone-install.log`, `/tmp/sulat-m8-phone-launch.log`, corresponding JSON results). Actual signed application identifiers match the existing owner identity and widget identity; no App Group entitlement was added. No uninstall, data/Keychain deletion, permission reset, test fixture, synthetic journal write or validation-identity install was performed. This confirms build/install/process launch only, not the deferred physical authentication, notification, Siri, widget interaction or accessibility gates. Earlier statements that no phone update occurred describe the Simulator acceptance checkpoint and are superseded for deployment only by this update.
