# M6 — Daily Reflections and local reminders

Status: owner approved with “proceed” on 2026-12-01. Implementing and verifying M6 only; see M6_IMPLEMENTATION. M5's documented manual/device release gates remain. M7 has not started. The original planning proposal below records the adopted scope; no additional notification/privacy policy is inferred.

## Outcome and boundaries

Add a quiet Daily Reflections experience to Today, original local messages, opt-in rule-based personalization, configurable local reminders and reliable reconciliation. Reflections support writing through the common journal editor. Retain the four tabs, immediate five-emoji unified logging, native fonts/themes, iOS 17 and encrypted storage. Work offline without a server, dependency, paid membership or recurring service.

M7 owns full lock/authentication, optional CloudKit, restore/export; M8 owns widgets/Intents; M9 owns broad release QA; M10 owns optional AI. M6 adds no language model, chatbot, remote push, content download, background journal decryption or new entitlement/background mode. Permission and delivery are separate from in-app reflection access.

## Verified baseline

- Inspected AGENTS, README, NEXT_MILESTONE, relevant product/requirements/architecture/security/data/decision documents and M5 handoff. User directions after the historical M0-only prompt authorize subsequent milestones through their plan gates.
- Xcode 26.4.1 (17E202) and booted minimum iOS 17 simulator 7B44F226-8BF3-499C-B3FC-E31CBD51B622 rechecked. The UserNotifications SDK headers expose calendar triggers, nextTriggerDate and pending-request readback. No M6 scheduling, authorization or delivery experiment has run.
- JournalSession provides one encrypted repository, successful-save revisions, ready/recovery/failure states and detached values. M5 supplies canonical mood/calendar/allowed-ID eligibility rules. No notification coordinator, delegate, permission flow or DailyReflections feature exists.
- Morning, Evening, Weekly and other templates already capture historical prompt snapshots. Reuse their editor path; reading a reflection must not create another kind of journal record.
- JournalDocument currently has entry/catalog/mood/vocabulary/template cases. New encrypted reflection history needs compatible codec/load/validation changes, not a new plaintext table. Envelope schema and authenticated-encryption format remain unchanged.
- AppPreferences currently contains appearance, onboarding, optional streak and map settings. Settings currently states reminders are unavailable; update that copy only when M6 is working.
- M0 P11 (seven-day personalized one-shots, four deliveries/day, 48 pending requests plus fallback) remains a proposal. The scheduling refinement below requires approval; the archived 64-request limit is not a verified current-platform guarantee.

## Decisions covered by plan approval

| Decision | Proposed M6 rule |
|---|---|
| Defaults | Show a small Daily Reflections entry point on Today; user can hide it. Personalization, reminders and notification sound default off. No permission request on launch/onboarding. |
| Private personalization | Recent eligible mood/emotion/activity/milestone facts choose in-app messages only after consent. Every OS notification contains history-independent generic copy, even when personalization is on. Rich history-derived previews are outside M6. |
| Delivery pattern | Seven-day rotation using one repeating weekly calendar request per enabled slot/weekday, at most four slots and 28 owned requests. The same generic requests provide continued fallback; no overlapping daily fallback or private forecast in the OS queue. This replaces P11's proposed one-shot/fallback topology. |
| Budget | Enforce a 48 pending-local-request app budget before adding requests, counting other app requests. Four is a cap on configured daily opportunities, not a guarantee about when iOS displays delayed alerts. |
| History and repetition | Encrypted in-app selection/seen history; prefer not to repeat a message within seven civil days. Retain at most 60 days/512 records. Exhaustion uses the oldest eligible message, not unsupported claims of unlimited novelty. |
| Recovery/revocation | Turning personalization off clears its selections/history; unavailable keys defer physical cleanup while consent immediately gates all use. Library recovery/authorization-domain changes require reconfirmation. Delivery settings/consent are local and not CloudKit-synchronized. |

Approval adopts these rules only for M6. It does not waive device, security, restore or accessibility release gates, or approve M7/M10 implementation.

## 1. Original message catalog and local rules

Create a versioned catalog with stable IDs, category, display text, optional writing question, generic public notification copy, eligibility metadata and attribution. Cover morning greetings/intentions, afternoon encouragement, evening reflection, motivation, quotations, affirmations, weekly growth, milestone recognition and journal reminders. Include at least eight original variations in each of these nine categories (72 messages); review tone and eligibility independently of count. Mark original quotations/observations as Sulat originals. Avoid third-party quotations/licensing/network retrieval in M6.

Rules use an immutable minimal snapshot of the previous seven recorded civil dates, ending today. Reuse M5's calendar interpretation and canonical committed-mood/pending-draft exception. Exclude future records, drafts/deletions as applicable, unauthorized entries and draft-only moods. Missing mood/activity is unknown. For personalization also require eventDate no later than selection time; a later time within today is not treated as an experience that already occurred. This does not change M5 analytics. No body/note text, media, coordinates, arbitrary custom-label interpretation, embeddings or causal/diagnostic analysis. Custom or renamed vocabulary without an unchanged vetted semantic mapping uses a general fallback.

Examples: a recent eligible milestone permits an optional milestone question; a recent unpleasant check-in can prefer gentle language; weekly mode asks about the week without declaring improvement. Do not assert feelings, growth, achievements or habits that were not supplied. No guilt, missed-day pressure, scores, medical/therapist claims or inferred crisis notifications.

Within the selected category, the latest eligible canonical check-in supplies the optional level tier: 1–2 gentle, 3 general, 4–5 appreciation; timestamps then stable IDs break ties. Vetted emotion/activity IDs and recent milestones can qualify category-specific candidates, without inferring causes. Selection is deterministic for a given day/type/catalog and eligible candidate set. Keep the current pick while it remains eligible; user can explicitly request another. Before reuse, revalidate authorization and current eligibility. Prefer unused eligible candidates, then general candidates, then the oldest eligible item. Empty/stale/unavailable history, no consent, unsupported vocabulary or library-not-ready status yields a general original prompt. No personalized cache is shown while authorization is unavailable.

Acceptance: catalog IDs unique; required fields/categories/writing prompts valid; attribution present where required; synthetic fixtures for no consent, sparse/absent/stale/future history, custom labels, pending canonical moods, excluded IDs, milestone removal and finite-pool exhaustion. Same inputs produce stable choices; changed/excluded history cannot retain an ineligible private pick. No real private content in fixtures/logs.

## 2. Encrypted state and compatibility

Add an optional-by-presence ReflectionState document with a fixed noncolliding identity inside the existing encrypted envelope. Store bounded seen/selected message IDs, day/type and in-app shown timestamps. Such IDs can reveal why a prompt was chosen, so they stay encrypted. Do not store excerpts, coordinates or raw context snapshots. No record exists merely because the app starts.

Extend JournalDocument kind/ID handling, JournalLibrary validation, repository decoding and JournalSession load/candidate/save paths. Old M2–M5 documents decode without rewriting them; absent reflection state defaults to no history. Reject malformed/oversized/unsupported state versions without resetting the library. Well-formed old message IDs may remain historical; a removed catalog item cannot be displayed and falls back to the current catalog. Saved journal prompt snapshots remain independent. No SwiftData schema, key, AAD, attachment format or backup-policy change. Downgrading to a client that cannot decode the new document case is unsupported; preserve files on failure.

Persist a pick/seen record only when the user opens the reflection experience, not from notification scheduling or passive Today rendering. Publish after successful save; failed history writes leave previous history intact and fall back to a general message without blocking the journal. Do not call an OS-queued or delivered notification “seen.” Consent revocation immediately stops use; if encrypted cleanup cannot finish, keep a local cleanup-pending latch and purge before future personalized reuse. Deletion does not claim to erase old backups or already seen notifications.

Store delivery preferences separately in AppPreferences: master enabled flag, up to four stable random slot IDs, wall-clock hour/minute, weekday set, allowed types, sound, show-on-Today and personalization consent. No journal-derived strings/IDs in UserDefaults. Validate before activation; invalid/future preference formats fail visibly with scheduling off, not a silent reset of journal files. Restoring settings never grants OS authorization.

Acceptance: frozen older payloads load; private synthetic selection markers are absent from database/sidecars as plaintext; save failures preserve state and do not advance visible picks; duplicate document IDs and invalid bounds reject. No prompt-only accidental committed entries or attachment changes. New history writes must not cause a revision/reschedule/write loop.

## 3. In-app experience and writing

Add Daily Reflections after Today's immediate emotion/writing controls, with a local-time greeting and a hideable entry point. Open a native view with current reflection, category selection, optional “Another reflection,” a clear personalization control and “Write about this.” Keep the five emoji prominent. Settings links to reflection visibility, consent and reminder configuration.

Opening/reading/dismissing a reflection creates no journal entry. “Write about this” opens the existing editor with a captured guided prompt; only authored responses, optional emotion or a committed attachment can validate a saved entry. Reuse existing Morning/Evening/Weekly templates for their writing shortcuts. Catalog edits never change saved prompt snapshots. No separate reflection-answer timeline or duplicated mood history.

Own editor presentation outside changing result rows, following M5's autosave correction. Clear private projections on inactive/not-ready status while preserving normal editor/draft behavior and the global privacy cover. Use native text styles/tokens, wrapping controls and accessible labels. Text alternatives cover schedules and selection context without displaying an unauthorized entry. Keep the existing narrowly approved M5 audit exceptions unchanged; new findings are not automatically covered.

Acceptance: generic reflection works with notifications denied/off and personalization off; entry point can be hidden/restored; reading produces no entry; writing saves one ordinary unified entry with optional emotion/attachment; historical prompts remain stable; failed saves/relaunch preserve drafts; autosave does not dismiss the editor. Light/dark/XXXL, all palette token pairs and focused VoiceOver traversal are checked and limitations recorded.

## 4. Local scheduling and continued fallback

Expose at most four configurable slots. Suggested initial times are 08:00, 14:00, 20:00 and 21:00; all remain disabled until explicitly enabled. User chooses weekdays and allowed categories per slot. Weekly/milestone modes substitute an in-app message in an existing slot; they do not create surprise extra alerts. Reject overlapping enabled slots on the same weekday/minute, rather than double-delivering or silently moving a chosen time.

For each enabled slot/weekday, create one UNCalendarNotificationTrigger with repeats=true and weekday/hour/minute components. Keep fixed entry timezones out of triggers; validate device-local matching before shipping. IDs use a versioned owned prefix plus random slot ID/weekday, never entry, mood, message-selection or location IDs. Payloads contain only a fixed route/slot identifier and vetted generic copy. Generic variants rotate by weekday/slot/catalog, independent of history. Default sound/badge are absent; no time-sensitive/critical option or permission escalation.

Four daily slots use 28 weekly requests. Those requests continue repeating generic copy while the app stays closed; on foreground/settings/save changes, reconcile the next seven-day rotation. There is no second fallback stream to overlap it and no private history access at delivery time. Fresh personalized content is selected only after opening the app. No exact delivery or daily background refresh is promised.

Use native calendar matching for DST and show concrete upcoming dates from nextTriggerDate. Verify spring gaps, repeated hours and travel; document actual OS adjustment instead of promising a nonexistent minute. The intended plan contains one opportunity per slot/weekday, no immediate catch-up backlog. iOS can defer/coalesce alerts through Focus/Summary or other policy. Exact banner counts/times cannot be guaranteed by the scheduler. If native matching produces unsafe duplicate plans or cannot support the chosen local-time rule, report the finding before adopting another scheduling topology.

Before adding, read all pending local requests. Account for requests outside the owned namespace without deleting them. Refuse additions when the remaining 48-request budget is insufficient and show a truthful scheduling error; do not silently drop selected weekdays. No assumptions based solely on the legacy 64 limit. Read back the owned set after reconciliation and report partial failure/next retry honestly.

Acceptance: zero slots means zero owned requests; four daily slots produce 28, never 56 through fallback duplication. Stable IDs replace edited slots; category/time/weekday changes remove stale requests. Unrelated pending requests survive. Budget exhaustion is visible and creates no excess requests. Generic fallback remains after a week with the app closed. Payload/identifier/userInfo inspection finds no synthetic private markers, source IDs or private selected-message keys. Runtime calendar/timezone behavior is a required validation gate, not yet verified.

## 5. Authorization, reconciliation and routing

Use a small injectable UserNotifications adapter and a single serial coordinator. Request permission only after the explicit Enable reminders action and a generic-preview explanation. Request alert/sound capability as used, with sound off in content by default; no badges/provisional enrollment. Query current authorization and interaction settings before scheduling. Denial cancels owned requests and preserves in-app features/times. Re-enabling after denial offers system Settings, not a repeated permission prompt. Handle existing provisional/limited states truthfully and fail safely for unknown status.

Persist desired preferences before OS work. Coalesce launch/foreground, successful relevant journal writes, consent/settings edits and significant clock/timezone events; generation checks prevent stale work restoring disabled schedules. The notification plan is independent of private prompt selection, so ordinary history changes normally reconcile to no OS diff. Never persist seen history from reconciliation. Remove obsolete owned IDs, replace changed IDs, then read back; settings and the OS queue are not an atomic transaction, so interrupted/partial work converges on the next explicit/foreground reconciliation. Disabling must take priority over in-flight additions and verify cancellation.

Set the notification-center delegate early enough for cold-launch responses. Foreground callbacks suppress duplicate banners/sound. Default taps queue a fixed reflection route until UI/library readiness, then open the current eligible reflection. Do not deserialize arbitrary entry IDs, URLs or private context from payloads. Deleted/unknown slots use a safe current reflection route. Coalesce callbacks while navigation is pending/open; a later user tap can reopen it, and a weekly request ID is not deduplicated forever.

Turning reminders off removes owned pending and delivered notifications and clears pending routes; personalization off invalidates private picks and reconciles generic requests. Cleanup/disable does not require decrypting the journal. Already displayed alerts cannot be made unseen. Future full library deletion/lock/sync changes must call the same cancellation/authorization boundary in M7. No background task registration is needed for the chosen generic repeating fallback; opportunistic refresh may be added later only with evidence and its own scope.

Acceptance: permission not requested on launch; allow/deny/revoked/limited cases; disable during a suspended add; out-of-order completions; cancelled/failed add/readback; rapid saves/preferences; cold/foreground taps before ready; stale slot and untrusted route; no duplicate sheet/editor; no personal data read while keys are unavailable. “Scheduled” describes OS registration, not confirmed delivery/read status.

## Execution order, files and proof

1. Freeze older fixtures; add pure catalog/eligibility/repetition/calendar-plan tests and a failure-injecting notification adapter. Validate native calendar triggers/authorization/pending readback before committing UI scheduling behavior.
2. Add encrypted ReflectionState compatibility and bounded history; test rollback/reopen/cleanup. Likely files: Core/Models/JournalModels.swift, ReflectionModels.swift or focused ReflectionState.swift; Features/Journal/JournalSession.swift. Reuse JournalRepository/Cipher; do not alter their cryptographic format.
3. Add Features/DailyReflections catalog, rules/view model/view and the existing-editor bridge. Integrate JournalListView and SettingsView without changing the four-tab model.
4. Add a focused notification coordinator/adapter, delivery preferences and an early delegate bridge in sulatApp.swift; only minimal route state in AppTabs if needed. Core/AppPreferences and settings copy are updated. No separate scheduling framework or package.
5. Run minimum-iOS data/security-compatible regressions and focused DailyReflections/notification UI tests, then the nearest journal/template/editor/Today/Settings regressions. Keep device-only protection tests separate from simulator proof. Release, plist/privacy review, native typography, whitespace and documentation-resource exclusion checks complete the handoff.

Native notification tests must isolate the OS queue as well as the encrypted library. Production uses the owned app prefix; DEBUG native integration tests require the already validated test UUID in a separate request namespace and clean only that run's IDs. Ordinary UI/unit tests use a fake adapter. OS authorization is app-wide: use separate documented simulator permission preflights, never silently reset physical-device permissions or clear the owner's pending requests. If unrelated requests occupy the budget, report the blocked fixture instead of deleting them. Appearance fixtures restore their previous state.

Required proof groups:

| Area | Evidence |
|---|---|
| Pure rules | Stable selection, all modes, no/stale/future/excluded history, legacy canonical moods, repeated choices, day/date-line boundaries and vocabulary changes |
| Persistence | Old payloads, encrypted markers/sidecars, bounded history, failure/reopen, consent cleanup and no self-triggered save loop |
| Scheduler | Idempotent 0–28 desired set, global 48 budget, exact IDs, no overlapping fallback, cancellation priority, generation races, errors and readback |
| Calendar/native OS | UTC/Manila/DST zones, spring gap/fall repeat, travel, real next-trigger dates, permission transitions and generic closed-app delivery |
| UI/privacy | Five emoji still first, reflection reading vs writing, notification-off use, generic payload inspection, allowed-ID exclusion, taps/readiness, light/dark/XXXL/VoiceOver |
| Release | Relevant existing regressions, Release build, plist/privacy membership review, no bundled Markdown or added network/cloud capability |

Physical notification delivery, locked-device previews, Focus/Summary, sound, travel/timezone behavior and VoiceOver require appropriate owner/device access. Simulator/injected tests do not certify these. Continue simulator-first per the owner's current preference; record unexecuted physical gates for M9 rather than treating them as passed. No M6 runtime tests have run during this planning task.

## Dependencies, risks and stop condition

Dependencies are native UserNotifications/Foundation plus existing encrypted storage/templates and the M5 eligibility seam. No new paid account is required for local implementation. M7 must wire actual per-entry authorization, restore/new-device consent and complete deletion into these boundaries before release.

Primary risks: sensitive selection IDs escaping encryption; OS queue/state non-atomicity; duplicate schedules/fallback; actual delivery differing from next-trigger predictions; calendar travel/DST behavior; self-triggered history writes; consent cleanup while locked; unsupported downgrade; and falsely claiming personal growth or message delivery. The scoped choices and gates above address these without inventing unavailable background guarantees.

Stop after M6's approved features and scoped evidence are reviewable. Do not start M7, grant notification permission, schedule native requests, add dependencies, commit, push or update the phone during planning. If a validation gate conflicts with the approved privacy/scheduling policy, report the concrete limitation before changing it.

## Primary-source checks and unverified findings

- Apple requires contextual authorization and rechecking settings; later requests do not repeat the first system prompt. M6's defaults, lack of provisional enrollment and sound policy are Sulat decisions. [Asking permission](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications).
- Apple documents system delivery of pre-scheduled local requests and weekly repeating calendar examples, plus explicit cancellation. Seven-day rotation/28 requests, privacy-invariant copy and the budget are proposed Sulat policies, not Apple guarantees. [Local scheduling](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app).
- Calendar triggers support repeating components and nextTriggerDate. Precise DST/travel/closed-app behavior remains a native-runtime gate; no such experiment was run for this plan. [Calendar triggers](https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger).
- iOS chooses background refresh execution. M6 avoids depending on it; no BackgroundTasks registration is proposed. [Background strategies](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app).
- The 48 budget is deliberately an app policy. The historical 64 limit from UILocalNotification does not verify the current UserNotifications cap. Installed-OS pending readback/capacity behavior must be measured during M6.
