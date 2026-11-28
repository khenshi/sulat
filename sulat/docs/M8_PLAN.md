# M8 — Widgets, App Intents, Siri and Shortcuts

**Status: implemented and accepted for the owner-approved Simulator-only scope, 2026-12-05.** Implementation was approved on 2026-12-03; the scope amendment below excludes physical-device verification. See M8_IMPLEMENTATION for final acceptance evidence and deferred physical release gates. The proposal below preserves the approved baseline and historical planning context. M9, iCloud and AI remain outside scope.

## Outcome and recommended scope

Make starting a journal entry or emotion capture convenient from the Home Screen, Lock Screen, Siri and Shortcuts, while preserving M7's actual key-access boundary. Retain iOS 17, Swift 6, the unified entry/emotion model, existing native typography/themes and offline in-app operation. No journal database or key material is shared with an extension.

| Surface | Proposed behavior |
|---|---|
| Small Home Screen widget | One generic Write action, opening Sulat's common editor. |
| Medium Home Screen widget | Write action and the five labeled emoji choices. An emoji opens a confirmation screen in Sulat with that level selected. |
| Lock Screen circular/rectangular widgets | One generic Write action; no five cramped controls or private information. |
| App Shortcut: Write in Sulat | Open the foreground app and start ordinary writing after its security gate. No body parameter or content output. |
| App Shortcut: Choose Emotion in Sulat | Open ordinary emotion capture with an optional static five-value emotion parameter. Confirm inside Sulat to save a text-free unified entry. Missing/unresolved input opens the chooser; never default silently to neutral. |

These names describe starting a flow, not a background save. Intent completion must not claim an entry was saved. A successful in-app confirmation creates one ordinary journal entry and its canonical emotion, editable later in the existing common editor. Date/time is captured at accepted confirmation, not from the widget timeline or the earlier voice request. Existing **Today emoji taps continue saving immediately**; this proposal changes only external integration behavior and needs approval.

Exclude recent entries, last emotion, streak/count/history widgets, private reflection messages, photos/maps, free-form dictation into journal fields, protected-entry shortcuts, read/search/export/delete/restore intents, automatic journal writes, background database access, Live Activities, Control Center controls, Spotlight content indexing, AI and broader-platform apps. iCloud remains deferred. M9 distribution and developer-program purchase are outside this approval.

## Verified baseline and platform findings

Inspected the existing app composition, AppTabs, JournalSession, authorization/lifecycle types, unified save path, theme source, notification route and project metadata. The project has app/unit/UI-test targets only; no widget target, App Intent implementation, URL entry point or configured shared-container entitlement was found. Journal access is owned by the foreground session and service-scoped Keychain, with selected protected editing, mutation barriers and authorization epochs. Reuse these boundaries rather than creating an extension repository.

Environment rechecked: Xcode 26.4.1 / 17E202, iPhone target minimum iOS 17.0, Swift 6, and booted iOS 17 simulator `7B44F226-8BF3-499C-B3FC-E31CBD51B622`. The owner has no paid membership; the paired iPhone 14 Pro Max was verified during M7 on reported iOS 27.0. Its M8 extension/Siri behavior has **not** been tested. SDK support does not certify forward-OS behavior.

Apple documentation and installed SDK inspection establish:

- Widgets are rendered from snapshots in another process; timelines and reloads are system-budgeted. Consequently, refresh requests cannot guarantee immediate removal of sensitive pixels. This plan renders only generic actions and static choices, with no journal-derived snapshot to revoke. [Widget lifecycle](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date/)
- Widget URLs can activate the containing app and identify a destination. For minimum-version reliability, use one destination on small/accessory widgets and reserve the multi-link emoji layout for medium. Current Apple articles differ in their historical family descriptions; prove the chosen layouts on iOS 17 instead of assuming newer examples apply unchanged. [Creating a widget](https://developer.apple.com/documentation/widgetkit/creating-a-widget-extension), [widget links](https://developer.apple.com/documentation/widgetkit/linking-to-specific-app-scenes-from-your-widget-or-live-activity)
- Foreground-capable App Intents belong in the app bundle; extension execution is background-only. The SDK declares `supportedModes`/foreground modes at iOS 26+, while `openAppWhenRun` remains the compatibility property and is deprecated at 26. Use availability-correct app-only implementations, verified on both deployment generations. Do not put foreground capture intents into the widget target. [Runtime behavior](https://developer.apple.com/documentation/appintents/configuring-the-runtime-behavior-of-your-app-intents), [compatibility property](https://developer.apple.com/documentation/appintents/appintent/openappwhenrun-7ggw4)
- `requiresLocalDeviceAuthentication` exists from iOS 16 in the installed SDK. Prefer it for capture intents. The weaker `requiresAuthentication` can accept an unlocked originating device, such as Apple Watch, while execution occurs on a locked phone. Neither setting substitutes for Sulat's authenticated Keychain access. [Authentication policy](https://developer.apple.com/documentation/appintents/intentauthenticationpolicy/requiresauthentication)
- Static widget settings can use an AppEnum in a WidgetConfigurationIntent. This permits a per-widget theme without sharing app preferences. [Configurable widgets](https://developer.apple.com/documentation/widgetkit/making-a-configurable-widget)
- Apple's current capability table lists App Groups for free Apple Developer accounts as well as program memberships; its classic Siri row does not list free-account support. The HTML check indicators were inspected because the text-only table loses them. This is **not** proof that the owner's current profiles can provision either feature. App Groups are unnecessary for this design. Modern app-bundle App Shortcuts must be validated separately from legacy SiriKit entitlement requirements; do not add a SiriKit extension or restricted entitlement as an assumed prerequisite. [Capability matrix](https://developer.apple.com/help/account/reference/supported-capabilities-ios/), [Siri entitlement scope](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.siri)
- Personal Team provisioning has app/device/App-ID limits and periodic expiration. Widget embedding, extra identifiers and actual Siri discovery remain an initial signing gate; do not promise they work solely because a simulator builds. [Personal Team limits](https://developer.apple.com/help/account/basics/about-your-developer-account)

No runtime M8 experiment or compile prototype was executed during planning. These findings support the proposal, not a claim that widgets/Shortcuts already work.

## Decisions proposed for approval

| Decision | Recommendation and tradeoff |
|---|---|
| External saves | Foreground capture plus explicit in-app confirmation for emotion. This adds a tap and excludes unattended logging, avoiding background key access and invocation-replay writes. |
| Extension access | No App Group, shared Keychain, journal cache or private projections. Widget source contains only generic UI, allowlisted route construction, theme values and static configuration. |
| Widget themes | Each widget chooses one of Sulat's five palettes, default Warm Paper; its appearance follows its system environment. No automatic following of app theme/forced appearance in M8. Apple Lock Screen/tinted rendering may override full colors. |
| Shortcut input/output | Only static action names and an optional five-value emotion enum. No text/title, entry IDs, labels, places, files, results or dynamic journal entities. No user-history donation. |
| Busy app | Preserve the current ordinary/protected editor, Files/share, recovery and security operations. Keep at most one pending capture; coalesce identical deliveries and visibly reject a different additional request rather than silently replacing one. |
| Pending lifetime | Memory only, maximum two minutes, no replay after termination. Revoke on a subsequent background/epoch change, cancellation, restore/deletion or failed authentication. Incoming locked-state requests may wait for deliberate unlock within that lifetime. |
| Signing | Validate the current Personal Team first. No membership purchase, account modifications, owner-app uninstall or weakened authentication as a workaround. Report a concrete blocked capability and request a scope decision if necessary. |
| Physical fixtures | Use a separately identified validation app/widget variant for tests that confirm saves across cold launch. Do not depend on volatile launch arguments to isolate a widget cold-start from the owner's library. |

Approval of this plan adopts these choices. If the owner wants instant external emotion logging, automatic widget theme following or richer Siri input, revise the corresponding storage/privacy/replay design first; those are not hidden additions to this scope.

## Architecture and lifecycle

### 1. Widget target with no private data

Add one small WidgetKit extension containing a WidgetBundle and the selected families, minimum iOS 17, application-extension-safe APIs and explicit file membership. App and extension share pure theme/route value code only. If the current theme file's app UI modifier prevents extension-safe compilation, split pure palette definitions from that modifier without changing colors or app behavior. Do not copy palette values into a parallel system.

Use a minimal timeline with generic entries and no frequent refresh dependency. Placeholder, gallery preview, snapshot and timeline output are equally generic. Do not read the app's defaults, Application Support, backups, keys or journal models. User-installed widgets can remain after local library deletion without retaining private pixels; tapping them goes to normal setup/security gates.

Widget configuration stores only a static palette choice in WidgetKit's own configuration. No historical emotion or current editor selection is persisted there. Respect native system typography, VoiceOver names for all five levels, Reduce Motion and OS rendering modes. Medium choices require usable touch targets; adapt labels without squeezing five controls into small/accessory families. Test tinted/accented/Always On/StandBy behavior as available without claiming full-color preservation. Additional OS-provided widget placements must remain generic; no iPad/Mac/Watch app support is implied.

### 2. Strict request parsing

Proposed production URL grammar: `sulat://capture/v1/write` and `sulat://capture/v1/emotion?level=1` through `5`; an omitted level opens the chooser. This grammar is a proposal, not a registered scheme today.

Allowlist the exact scheme, host, version, path and parameters. Bound the URL length (proposed 256 UTF-8 bytes), reject credentials, ports, fragments, duplicate/unknown query keys, extra path components, encoded-path ambiguities and out-of-range/noninteger levels. Never accept file paths, return URLs, entry/protected IDs, body/title text, test namespace switches or claimed authentication state. URLs are untrusted requests, not authority; custom schemes are not exclusive ownership proofs. No write occurs solely because another app or a repeated URL requested capture.

Use an app-local typed capture inbox/coordinator. Intent execution queues the same typed action directly in the containing app, instead of round-tripping journal input through a custom URL. Widget links use the allowlisted URL boundary. Only the public action and requested level cross those surfaces; no journal result returns through them.

### 3. Foreground arbitration and security

Consume a capture request only when the scene is active, the library is ready and existing M7 authorization permits ordinary access. Apple device-unlock policy does not create an app grant or a protected-entry grant. Respect enrollment, recovery, pending generation activation and deletion gates. Cancellation cannot create a draft or repeatedly reopen authentication. Do not have a widget/intent fetch K/P/M keys or instantiate JournalRepository.

Integrate with AppTabs' existing ordinary-editor resumption, protected editor, ownership sheets and M6 reminder routing. Current editing wins; an external action cannot dismiss it. If both a reminder and capture request are pending when the app becomes idle, prefer the explicit capture request and retain the reminder route for its normal later handling. Consume routes once with request/presentation owner and epoch checks; reject late callbacks after revocation.

Write capture opens the common editor with a detached empty value; existing autosave begins only after meaningful input. Emotion capture uses a small confirmation sheet that holds a selection only, without draft/autosave side effects. At confirmation, allocate/reuse fixed entry and emotion IDs for that logical save and call the existing atomic `saveEntry` path. Retain IDs and the accepted confirmation timestamp for a retry of an uncertain save; disable duplicate submission after success. Do not call a fresh-ID helper repeatedly on retry. Disk failure preserves the selection with a truthful retry state; cancellation before confirmation creates nothing. A saved emotion can open the common editor by its existing ID to add words.

No schema, keyring, cipher, attachment-domain or backup-format migration is proposed. Empty/deleted/protected visibility and unified emotion counting remain unchanged.

### 4. App Intents and system disclosure

Provide two app-bundle App Intents and one AppShortcutsProvider with concise static titles, descriptions, SF Symbols and phrases using the application's name. Use local-device authentication policy and foreground mode on supported OS versions, plus the minimum-version compatibility declaration. Metadata extraction and actual discovery are required acceptance checks. Do not add custom natural-language/chatbot processing or promise every phrasing/language/device can run the action.

Keep intent completion honest: the action starts a foreground flow; it does not await an arbitrary editor session or return a saved-entry result. If foreground presentation is unavailable, return an explicit continue-in-app/unavailable outcome and perform no journal work. No private snippets, searchable AppEntity instances, private parameter suggestions or content donations.

Siri/Shortcuts may process or retain speech, shortcut configurations and the deliberately supplied emotion choice under Apple's settings; they are not covered by Sulat's encrypted journal container. Apple also documents possible use of static App Shortcut metadata to improve its system. Include only generic metadata and static display values there. Do not claim Siri is always on-device or offline. Sulat adds no server, speech-upload code or third-party service. [App Shortcut metadata](https://developer.apple.com/documentation/appintents/appshortcut)

## Files and responsibility after approval

| Area | Expected touch points |
|---|---|
| Capture request/parser/coordinator/confirmation | Focused `sulat/Features/Integrations/` types; no new repository abstraction. |
| App Intent declarations | App-only files in that feature; widget theme configuration intent stays in the extension. |
| Presentation and inbound URLs | `sulatApp.swift`, ContentView/AppTabs; reuse existing session guards and reminder/editor ownership. |
| Atomic save boundary | Existing JournalSession APIs; add a narrow seam only if confirmation/retry requires one. No background writer. |
| Widget views/timeline | New sibling `SulatWidgets/` source group, excluded from the app's automatic source membership. |
| Theme reuse | Existing DesignSystem definitions, extension-safe subset only. |
| Project/metadata | One extension target, embedding/signing/deployment settings, URL declaration, App Intent metadata and safe shared-file membership; no shared-container entitlement. |
| Help and proof | Small Settings integration help; focused route/capture tests, widget layout/target-boundary tests and isolated UI/device fixtures; milestone docs. |

These paths are proposed; create only files the implementation actually uses. No generic integration framework, new package or backend.

## Execution checkpoints and acceptance criteria

### M8-A — Feasibility and isolation first

After approval, prove a minimal generic extension embeds/installs under the current team and that app-only actions are discovered in Shortcuts and can launch the foreground app. Verify iOS 17 compatibility and newer `supportedModes` behavior. Inspect actual signed entitlements and target membership. No journal writes or keys in the extension.

Before physical write tests, establish a validation build variant using separate app/widget bundle identifiers, URL scheme and private app container/default Keychain access group. Reuse source via build settings, not a copied app architecture. Verify it cannot resolve the owner's URL scheme/library; clearly label it. Account/App-ID/device app-slot headroom is unverified. Never uninstall the owner's app or reset its permissions to make room. Read-only launch checks may use the owner build, but no synthetic entry is confirmed there. If a cold-launch isolation/signing/discovery gate fails, stop that path and return with evidence; simulator-only work must not be labeled full M8 acceptance.

### M8-B — Capture routes and interaction

Prove parsing bounds/malformed inputs, duplicate delivery, expiry, cold/warm launch, incomplete setup, app lock on/off, unavailable keys, failed/cancelled authentication, protected editor open, resumed ordinary editor, recording/import, security transition, backup/share/restore/deletion and simultaneous notification tap.

Acceptance: no external request displaces unsaved work or bypasses security; no library write before explicit confirmation/meaningful writing; retries/double taps produce one entry; process death before save produces none; five levels produce text-free editable unified entries, counted once, timestamped at accepted confirmation. Unknown routes cannot switch namespaces or reach ownership/private actions.

### M8-C — Widgets and appearance

Verify supported Home/Lock families through gallery addition and actual taps on iOS 17 simulator and the phone. Exercise default and all five palette configurations, light/dark, available tinted/vibrant modes, XXXL where supported, VoiceOver order/labels and Reduce Motion. Keep previews generic during locked state, protected-entry edits, restore, deletion, terminated app and stale timeline. Do not weaken existing M5/M6 audit policies or use redaction/reload as a security substitute.

Acceptance: medium choices route to the correct level; small/accessory targets remain usable; no private value appears in source-generated timelines, shared files, system metadata, labels, screenshots or logs; app preferences and the owner's layout are preserved. Actual owner widget placement/removal is manual if the supported automation cannot perform it reliably.

### M8-D — Siri/Shortcuts and handoff

Verify both actions in Shortcuts, app-name phrases in the supported Siri setup, locked/cold receiving phone, cancellation and repeated invocation. Test unavailable/disabled Siri honestly; journal/widget tap flows remain usable. Any cross-device initiation must still require receiving-device unlock and Sulat's own gate, or be documented unsupported with no write. No HomePod/Watch-only completion promise.

Run focused M7 security/session/save regressions, unified emotion/editor and M6 route regressions, minimum-OS build/tests, signed app+extension device build and generic Release. Inspect packaged extensions, deployment targets, privacy manifests and entitlements; exclude docs/DEBUG fixtures. Recheck API reason declarations if new preferences/configuration APIs are used. Update implementation evidence and remaining release limits. Do not claim a compiler pass proves gallery, Siri recognition or locked-device operation.

M8 is complete only after these scoped paths pass or an explicit owner-approved scope amendment records a blocked platform capability. Stop before M9, iCloud or AI. M7's spare-device/full-restore gates remain open and independent.

## Planning verification and approval boundary

Executed: relevant documentation/source/project inspection, `xcodebuild -version`, booted simulator listing, installed AppIntents SDK declaration inspection and primary Apple documentation/capability-table review. Documentation/project-membership checks accompany this plan. No runtime integration tests, widget scaffolding, code implementation, signing experiment, phone change or account operation was performed. The sole project metadata change excludes this new Markdown plan from app resources.

**Approval was granted on 2026-12-03 before M8-A implementation**, adopting the external confirmation behavior, generic-only widgets, per-widget theme choice, restricted Shortcut inputs and isolation/signing gates above. On 2026-12-04 the owner chose simulator-only continuation while physical signing/isolation/discovery remain open; this does not establish full M8 acceptance.


## Owner acceptance amendment — 2026-12-04

Owner: “continue until m8 is done except for the phone app verification just use simulator”. This authorizes completion of M8 against simulator-supported implementation and verification, superseding the earlier requirement to keep the milestone open solely for physical-phone acceptance. Complete native gallery/rendering/link and capture/security tests using available iOS 17 and iOS 26.4 simulators. Actual signed phone installation/isolation, native device ACL/passcode/locked receiving-phone behavior, physical Siri recognition/cross-device initiation and hardware-only accessibility/Always On behavior remain deferred release verification, not passing claims. Simulator-unavailable system capabilities must be identified with evidence, not simulated as hardware success. No app functionality, authentication policy or data-isolation boundary is waived. M9, iCloud and AI remain outside scope.


Completion record (2026-12-05): all Simulator-supported M8 gates are complete under the amendment above. Final tests, native gallery/placement/tap and appearance evidence are in M8_IMPLEMENTATION. Physical gates remain open; M9 has not started.
