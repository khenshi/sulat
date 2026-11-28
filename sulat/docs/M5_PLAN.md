# M5 — Memories and Insights implementation plan

Status: owner approved with “proceed” on 2026-11-30. M5 functionality is implemented and ready for owner review; overview and scrolled XXXL checks pass with the two owner-approved offscreen audit exceptions. See M5_IMPLEMENTATION for verification and remaining limits. M4 implementation/build/install evidence remains in M4_IMPLEMENTATION and DEVELOPMENT; installing the phone build did not complete deferred physical media tests.

## Intended outcome

Replace the existing Memories and Insights placeholders with useful, private views of the unified journal: monthly/yearly recaps, milestones, favorites, photo collections, optional saved places/map, emotion patterns, journaling frequency and optional streaks. Open every result through the existing entry editor/attachment preview. Keep intelligence quiet: deterministic summaries and descriptive counts, with no chatbot, generated psychological interpretation or AI integration.

Retain iPhone-first/iOS 17, existing encrypted envelopes, native typography, five themes and Apple frameworks. No dependencies, account, subscription, backend or paid API. M6 reflections/notifications, M7 complete authentication/sync/restore/export, M8 widgets and M10 AI are outside M5. Do not add these to fill a Memories/Insights card.

## Verified baseline and constraints

- AppTabs currently routes Memories/Insights to FoundationDestination placeholders. JournalSession owns detached entry/mood/template values and explicit successful-save publication; reuse it rather than opening another store or maintaining another journal history.
- JournalEntry currently has encrypted event date/timezone, immutable creation date, modified date, favorite, drafts/tombstones, guided responses and attachment descriptors. It has no location, milestone or per-entry lock field. Add location/milestone values inside encrypted payloads; do not pretend individually protected entries already work.
- JournalEntry.dayKey uses Gregorian components in the stored event timezone. Existing query Date intervals compare instants. Analytics/recaps need explicit civil-day selection; silently reusing instant filters would misgroup travel and midnight records.
- Emotion-only and attachment-only entries are ordinary committed journal entries. M0's proposed exclusion of standalone moods from streaks predates unification and needs the decision below. Canonical mood UUIDs remain separate internal records and must never double the entry count.
- M4 provides encrypted thumbnails and native previews, but photo collections must not decrypt every original. Missing thumbnails/media must remain visible as unavailable items without discarding their entries.
- Xcode 26.4.1 (17E202) rechecked during planning. Installed iOS 17 simulator and paired iPhone evidence is recorded in DEVELOPMENT. No new M5 runtime/API/permission tests were run for this document.

## Proposed decisions covered by plan approval

1. Count every active committed unified entry, including emotion-only and attachment-only entries, toward entry totals, recorded days and streaks. Exclude drafts/deleted entries; multiple entries on one day count as one recorded day. Do not label this metric writing days.
2. Preserve recorded civil days in each entry's stored timezone. Use Gregorian day keys for recaps, frequency and streak adjacency; changing device timezone never rewrites historical keys. Current streak is anchored to the device's current Gregorian today/yesterday, so its current value can change when the device's civil date changes during travel. Backdating/edit/delete recomputes results.
3. Use level distributions and labeled daily mean/sample count for the ordinal 1–5 emotion scale. A period mean is the mean of its daily means (each rated day equally weighted), accompanied by rated-day and check-in counts. No missing-as-neutral values, precision beyond one decimal, diagnosis or causation.
4. Show streaks only after the user enables a persistent Show streaks preference (default off). Include current and longest in Insights and a compact Today summary when enabled; no pressure, reminders, rewards or broken-streak warnings.
5. Store location only after an explicit entry action. Default to approximate/device-reduced accuracy; round saved coordinates to three decimal places for both device and manual pins. This is reduced precision, not anonymity. Allow a private text label without coordinates or permission. No background tracking, EXIF extraction, automatic location capture, place search or reverse geocoding.
6. Apple map loading is optional, disabled initially and enabled through a clear user choice. MapKit map rendering is a service/network exception to otherwise local summaries. Provide a usable local places list without map consent, network or location permission. No journal text, labels or entry titles in search/geocoding requests or map annotation titles.

Owner approval covers these proposed product rules. M4's physical-test deferral does not automatically authorize M5 implementation or location access.

## 1. Add compatible entry metadata

Likely files: Core/Models/JournalModels.swift, a focused location value file, JournalLibrary validation, JournalSession save/duplicate operations and JournalEditorView details.

Add an optional milestone flag with explicit missing-field default false, plus optional EntryLocation. Suggested location values: optional private label, optional finite latitude/longitude pair, capture source (label-only/manual/device), captured time and reported accuracy when available. Require a nonempty trimmed label or a valid coordinate pair; latitude in [-90,90], longitude in [-180,180], finite nonnegative accuracy and supported source. Enforce length bounds on labels and valid timestamps. Do not persist an address, raw unrounded coordinate, altitude, route or absolute file URL. Label-only metadata has no fabricated coordinate/accuracy.

Keep payload extensions optional/backward-readable by the new client; no envelope-column or crypto-AAD change is needed. Test frozen M2/M3/M4 fixtures without rewriting/resetting them. Old clients cannot be relied on to preserve new metadata; downgrade remains unsupported. Entry creation date/event timezone, emotion identity, guided snapshots and attachment keys/order must survive metadata editing and duplication. Duplicating an entry copies its location/milestone values as an independent value snapshot. Deleting/unmarking a milestone never deletes its entry. Location/milestone alone do not make an otherwise empty entry valid.

Acceptance:
- Old bytes decode with absent metadata; save/reopen new metadata and scan store/sidecars for synthetic labels/coordinates. Sensitive values remain encrypted.
- Invalid coordinates, partial pairs, unsupported values and malformed metadata fail visibly without resetting files or publishing partial state.
- Save failure retains previous entry and all associations. Removing location clears the live metadata without claiming historical backups/SQLite pages were securely erased.

## 2. Establish one authorized, deterministic projection

Likely files: Core/Models or Features/Insights aggregation value types; JournalSession snapshot/invalidation boundary. Keep this a small pure aggregation layer, not a second persistence framework.

Produce immutable Sendable projections from authorized ordinary entries/moods and current vocabulary. Compute expensive aggregation off the main actor; return IDs/scalars for UI navigation, not live SwiftData models. Use one eligibility policy for recaps, counts, photos, map bounds, frequencies and streaks. Currently every ready-library ordinary entry is eligible; introduce an explicit allowed-entry-ID input seam and exclusion fixtures for M7 integration, not a cosmetic lock flag or fake authentication feature.

Clear derived UI state when the library leaves ready status. Recompute only after successful writes/taxonomy changes, selected range changes, relevant authorization changes, foreground/day/timezone transitions. Snapshot requests carry a generation/revision so a slow old computation cannot overwrite newer edits/range selections. Failed writes do not advance visible totals. No permanent plaintext summary/index/cache; only bounded authorized in-memory results/images. Do not hash private text into public identifiers or logs.

Eligibility rules:
- Entries: active, committed and authorized. One entry UUID contributes once; duplicated entries are independent intentional records.
- Moods: canonical active committed mood UUID once, with authorized parent eligibility. Draft-only moods are excluded. Do not create a separate mood history page.
- Legacy exception: a previously committed mood with pendingEntryID pointing to an active authorized draft remains one committed mood observation, consistent with M3 preservation. It contributes to mood statistics using its own timestamp/timezone, but not an extra committed entry/recorded day/streak. Drill-down opens its common draft editor with that distinction visible. Promotion/discard must not change its count to two. Do not silently migrate/demote these records in M5.
- Photos: active photo descriptors on eligible entries only; no video/drawing count masquerading as photos, no original media scan and no duplicated mood join.
- Unauthorized records affect no totals, labels, empty states, camera bounds or cached thumbnails. When future protected exclusions make an activity streak misleading, hide it rather than imply no journaling took place. M7 must wire its actual key/authorization domain into this seam before release.

Acceptance: synthetic authorization exclusions, mixed entry types, drafts/deletions, legacy pending cases, duplicate joins, rapid changes and failed saves all yield exact expected results; UI never publishes a stale projection.

## 3. Specify calendar and aggregation behavior

Represent a civil day as (Gregorian year, month, day), not a Date instant at local midnight. Order/advance keys with a Gregorian calendar in a neutral reference zone; never use fixed 86,400-second differences or compare different zones' midnight instants as equal days. Plotting proxies are display-only and cannot rewrite stored event dates.

Memories selects month/year by stored event-day components, with a whole-year view and month drill-down. Insights offers 7/30/90 days, calendar year and a custom range ending no later than current civil today. Defaults include today plus the previous 29 civil dates. Future day keys are excluded from Insights/streaks until that civil day arrives; future-dated journal entries remain available in Memories/Journal and are labeled accordingly. Explain this civil-day policy for date-line travel; do not mutate the source to force a match.

Daily mean: sum of eligible levels / eligible check-ins on that mood's recorded day. Unrated days have no mean. Period mean: average of available daily means, with rated-day count and total check-in count. Show scale labels/emojis and full 1–5 range; do not imply the ordinal scale is a clinical measurement. Missing days are gaps, never neutral/zero and never interpolated across a trend line. Show daily points for ranges up to 366 days; for longer custom ranges, show clearly labeled monthly means of daily means with rated-day/check-in counts and month gaps. Compute the period mean from the underlying daily means, not an equally weighted average of displayed monthly values.

Journaling frequency: eligible entry count, distinct recorded-day count and daily counts. Current streak walks backward from today if recorded, otherwise yesterday; neither means zero. Longest streak walks all eligible nonfuture distinct day keys, even when a chart's selected range is shorter. Show its all-history scope. Backdating can extend streaks; edits/deletion can shorten them. There is no anti-cheating or gamification rule.

Emotion frequency: number/percentage of eligible rated check-ins containing each stable emotion ID, with denominator shown. Multiple selected emotions can make percentages sum above 100%. Renaming/removing vocabulary follows M3's current label/unlink behavior, not invented historical labels.

Activity associations: per-activity check-in count and descriptive emotion distribution among those check-ins. No best/worst activity ranking, causal comparison, recommendation or significance claim. With fewer than three observations, show count and a plain insufficient-history message instead of a percentage/mean pattern summary. Three is a UI sparsity threshold, not evidence of statistical reliability. Missing activity tags do not mean no activity occurred.

Acceptance: fixtures for DST transitions, leap days/year boundaries, multiple zones on one date, international date-line travel, future records, backdating, empty windows, one rated day, unequal samples/day, custom labels and legacy pending links. All denominators/weighting/streak examples must be explicit in tests and UI explanations.

## 4. Build Memories with the existing editor/preview

Likely files: Features/Memories views, AppTabs routing, shared entry presentation/selection where existing views fit.

Default to a quiet monthly overview with year/month navigation. Provide deterministic recap facts (entries, recorded days, rated check-ins/distribution, favorites, milestones and photos), followed by a selectable entry list. Avoid invented narrative summaries or claiming growth from a score increase. Empty history stays a useful invitation, not a blank chart or generic success message.

Add Favorites, Milestones, Photos and Places views over the same eligible entries. Milestones are an optional toggle in entry details, independent of favorites. Photo collections use lazy paging (initial 50 items) and a bounded thumbnail working set/cache; reuse M4 encrypted thumbnails. Missing thumbnails get a placeholder and existing preview/retry route, not eager 100 MiB original decryption or automatic library rewrites. Selecting a photo opens the existing native preview with an entry navigation path; selecting a recap/favorite/milestone opens the common editor. Back navigation retains the selected period while this tab is open.

Acceptance:
- Every count and item matches the projection and journal editor; edits/delete/favorite/milestone changes refresh without duplicate entries or stale thumbnails.
- Emotion-only/attachment-only entries appear as normal memories with meaningful labels. Drafts and tombstones never appear in collections.
- Gallery paging, missing/corrupt media, cancellation and inactive-scene cleanup preserve original files. Memory use does not scale with all original media in the library.

## 5. Add optional location capture and map

Likely files: Features/Memories places/map views, a small Core Location adapter, entry details, AppPreferences and generated purpose strings/privacy review. Use native MapKit/CoreLocation only; no place database or map backend.

Entry details offers private label, manual coordinates/pin and Add current location. Request When In Use authorization only for that action. Respect reduced accuracy, set reduced accuracy as the default preference and do not escalate to temporary full accuracy. A one-shot request must validate freshness (proposed maximum age 120 seconds with small future-clock tolerance), finite values and nonnegative accuracy, round before persistence, then stop. Cancel/denial/revocation/timeout changes no entry and does not block journaling. No request on app launch or simply visiting Memories.

Maps are opt-in independently of Core Location permission. Before first enabling, explain that Apple supplies the map and viewing saved areas can disclose map regions to its service. Persist only the nonsensitive enable/disable preference; expose revocation in Settings. Do not instantiate a hidden map before consent, center on current GPS automatically or capture background positions. Manual labels/coordinate entry and the places list remain usable with maps disabled.

Use generic local annotation titles, no embedded journal titles/excerpts. Render details in Sulat's own selected-entry list. Bounds and grouping use only authorized points in the selected period; co-located records group without dropping entries. No route, directions, Apple Maps handoff, search completion, reverse geocoding or analytics requests. Map tiles/service availability may require network; cached offline tiles are not guaranteed. Provide a local list and truthful unavailable-map state. Do not cache/export Apple map tiles or make a wholly-offline-map claim.

Acceptance: simulator mock points (not the owner's actual location), permission allow/deny/reduced/revoked flows, stale/invalid fixes, cancellation/timeouts, no-location and label-only entries, rounding, co-located pins, antimeridian bounds, offline fallback, disabled-map zero creation/requests and consent revocation. Audit app-owned requests for journal content/labels and document limits of OS-managed map traffic. Physical location permission/precision behavior requires later owner-authorized device verification; do not reset physical privacy settings automatically.

## 6. Build Insights and optional streak UI

Likely files: Features/Insights, Today integration and Settings preference. Use native Swift Charts with accessible labels, native textual summaries and a complete list/table alternative for each chart. At large text, controls/legends wrap rather than shrink; color never carries the sole meaning. Use current primary/chart semantic token plus labels/markers; no new palette is required for this milestone.

Show frequency, emotion-level distribution/daily trend, selected emotions and activity associations in a calm reading order. Each section explains its sample scope; zero history differs from no mood history. Support range selection and drill-down to the exact source entries, with the legacy-pending distinction above. Averages are optional supporting descriptions, not a personal score. No goals, peer comparison, clinical language or automatic motivational advice.

Show current/all-history longest streak only when enabled; Today remains centered on its five immediate-save emoji and writing. Preference changes do not rewrite journal data and hiding streaks stops displaying associated counts without deleting history.

Acceptance: numbers match engine fixtures and drill-down records, selected ranges and empty/sparse data are truthful, all five themes/light-dark meet contrast, XXXL/VoiceOver/chart descriptions and Reduce Motion work. No chart caches leak excluded labels, counts or protected media. Shared editor/emotion/attachment/template flows remain unchanged.

## Ordered verification and handoff

1. Freeze older encrypted fixtures; add metadata decoding/validation tests before editing live models.
2. Implement/test pure eligibility, civil-day aggregation and streak rules before UI consumes them. Include out-of-order async completion and failed-save invalidation tests.
3. Implement metadata and Memories, then Insights; verify thumbnail memory/cancellation with synthetic media.
4. Implement opt-in place capture/map only after its privacy/range rules are approved; retain local fallback while service access is unavailable.
5. Run selected data/crypto/publication/recovery regressions and integrated M5 UI flows on the minimum iOS 17 simulator. Exercise all existing UI paths affected by tab routing, editor details and shared entry navigation. Update existing placeholder-navigation tests to assert real Memories/Insights behavior, never remove their assertions just to turn a run green.
6. Test real-device permission/map/rendering when owner/device is available. Owner's earlier simulator preference remains valid for ongoing local checks; label unexecuted physical cases and preserve release gates. Never use actual private journal/GPS content in fixtures.
7. Benchmark at least 1,000 mixed records across multiple years, with multiple moods/day and a large photo descriptor set. Record aggregation latency, generation cancellation and gallery memory with a bounded thumbnail working set; do not load originals to populate statistics. Capture actual figures rather than invent a guaranteed budget before measurement.
8. Run Release, project/privacy plist, documentation resource-exclusion, diff/whitespace and native typography/theme checks. Add M5_PLAN/M5_IMPLEMENTATION Markdown membership exceptions. Record exact commands/results and remaining manual limits in M5_IMPLEMENTATION/DEVELOPMENT. No commit/push without instruction.

## Risks, approval and stop condition

Primary risks: civil-day versus instant filtering; counting one emotion twice or excluding grandfathered committed logs; misleading sparse/ordinal summaries; stale async results; private-location exposure through map requests; gallery memory growth; unsupported downgrade; and adding misleading lock behavior before M7. The explicit rules above and regression/exclusion fixtures are required boundaries.

Owner approval covers M5 scope and the six product/privacy decisions above, especially unified streak eligibility, day-weighted means, optional hidden-by-default streaks and coarse opt-in locations/Apple map service use. AGENTS.md requires a scoped plan and explicit approval before implementing each milestone. If a native map/privacy/API limitation conflicts with the approved plan, report the specific finding before changing that policy.

M5 handoff requires functioning Memories/Insights and evidence for the acceptance criteria, with unexecuted device checks clearly retained. Stop before M6. Do not interpret plan preparation as production implementation approval.

## Primary-source validation notes

- Apple's Core Location guidance supports contextual authorization and reduced-accuracy handling. Proposed one-shot/rounding/staleness policies are Sulat decisions, not Apple guarantees: https://developer.apple.com/documentation/corelocation/requesting-authorization-to-use-location-services and https://developer.apple.com/documentation/corelocation/cllocationmanager/accuracyauthorization.
- Apple explains map-area/service data in its Maps privacy notice: https://www.apple.com/legal/privacy/data/en/apple-maps/. Apple's developer agreement states MapKit uses Apple Maps Service: https://developer.apple.com/support/downloads/terms/apple-developer-program/Apple-Developer-Program-License-Agreement-English.pdf. The precaution that viewing a saved area may disclose that area is an inference from service use, not a claim that Sulat uploads journal text or that every Maps-app feature applies identically to embedded MapKit. Verify actual implementation behavior.
- Swift Charts' native accessibility is a starting point; test the actual marks, summaries and alternatives: https://developer.apple.com/design/human-interface-guidelines/charts.
