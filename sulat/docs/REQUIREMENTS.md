# Functional requirements

## Onboarding and Today
Introduce product, optional security, sync and reminder preferences. Ask permissions contextually; denial must not block unrelated features. Today shows date/greeting, a five-emoji emotion scale that immediately saves a timestamped journal entry, quick writing, recent unified entries, optional reflection and hideable streak.

## Journal
Multiple entries per day; optional title, free-form body, editable event date/time, optional mood/emotions, activities, location, category, tags, attachments, favorite, milestone, lock, creation/update timestamps. CRUD, duplication, backdating, autosave and draft recovery. Allow attachment-only entries; prevent accidental saved entries with neither authored text, a valid emotion nor a committed attachment. Timeline grouped by date; search and combined filters (date, mood, emotion, category, tags, attachment type, favorite). Locked data must not leak via previews/search. Editor is distraction-free; optional metadata via sheets or menus.

## Mood
Emotion logs and journals are one user-facing entry type. Five levels (very unpleasant, unpleasant, neutral, pleasant, very pleasant) appear as emoji on Today and optionally in the journal editor. A home tap commits an entry at that instant without requiring text; it appears in Journal and can later receive text and all journal metadata. Multiple entries per day are valid. Existing notes, mixed emotion/activity associations and timestamps are preserved. No separate mood-history page. Keep one canonical emotion association per entry and do not double-count its internal documents. See UNIFIED_JOURNAL for the owner-approved revision and migration/deletion rules.

## Attachments
Photos, videos, audio recording, documents, PencilKit drawings/handwriting and links. Import, preview, reorder, remove; validate files, generate thumbnails, manage compression and storage, safe deletion and orphan cleanup. Stream large files. Handle cancellation, denied permissions, interrupted imports and sync failures.

## Templates
Free writing, guided prompts, built-in daily/gratitude/growth/weekly/morning/evening/travel templates; custom template CRUD and duplication. Editing a template must not change historical entries.

## Memories and insights
Monthly/yearly recaps, milestones, photo collections, favorites and geographic map. Local recaps without AI. Mood trends, emotion frequency, activity associations, journaling frequency, current/longest streak and date filters. Missing mood is not neutral. Define aggregation, day boundaries, sample counts and streak rules in M0. No causal or diagnostic claims. Locked content excluded from derived surfaces unless explicitly authenticated and authorized.

## Daily Reflections
Optional morning greetings, afternoon encouragement, evening prompts, motivational messages, quotations, affirmations, weekly growth, milestone recognition and journal reminders. Configurable times/types/frequency; personalization opt-in. Bundle original or licensed/public-domain messages with attribution where required. Select messages locally using recent mood/emotion/activity/milestone history; avoid guilt, assumptions and repetition. Default to generic safe lock-screen previews. Schedule rolling local notifications on launch, save, mood changes and settings updates; reconcile pending requests, permission changes, time zones, DST and limits. Background refresh is opportunistic, not guaranteed. Generic fallback for stale or absent history. No server needed. Later optional on-device AI; validate generated messages before scheduling.

## Privacy, sync and export
See SECURITY.md. App lock, optional biometrics, native device passcode authentication (no separate Sulat passcode), auto-lock, individually protected entries and a user-held recovery code; optional iCloud sync with conflict/deletion handling and safe disabling. PDF, Markdown and plain text export of entries/collections, optional attachments, native share sheet and authentication for protected content. User-controlled deletion; clear consequences for synced copies and exports.

## Apple integrations
Home/lock-screen widgets, quick entry/mood App Intents, Siri and Shortcuts. Respect privacy and app lock. Future iPad/macOS/watchOS.

## AI (later)
Optional on-device summaries, emotional themes, personalized reflection questions, affirmations, motivational messages and meaningful follow-ups grounded in eligible previous entries, moods and experiences. Intelligence supports the journal quietly rather than making an AI chatbot the primary interface (owner direction, 2026-11-30). Explicit consent, user control over personalization/history, availability checks, non-AI fallback and clear generated-content labeling. No automatic locked-entry processing, external transmission, diagnosis or therapist claims. Morning intentions and evening reflections remain part of the journaling/reflection experience. Rule-based personalization can precede AI; milestone gates remain unchanged.

## Settings
Theme selection, light/dark/system appearance, security, iCloud, reminders, Daily Reflections, AI preferences, export, deletion and app information. No subscription UI.

## Quality
Offline core flows, reliable persistence and draft recovery, accessible UI, meaningful empty/error/loading states, no sensitive telemetry, responsive media handling, tested migration and sync. Validate on simulator and real devices as appropriate.


Authentication clarification (owner-approved 2026-11-29): use native device authentication, not a separate Sulat passcode; retain optional biometrics and a separately held recovery code. Encrypted backup data/wrappers are also necessary for recovery. See SECURITY and DECISIONS for the approved scope and remaining validation. Optional iCloud is deferred from current M7 work by owner direction on 2026-12-01; decide separately whether public release may precede it. No sync capability or validation is claimed.

M7 scope amendment (2026-12-01): owner requested the next plan without iCloud sync first. M7_PLAN covers local security/recovery/exports, with implementation pending approval. iCloud sync remains a future optional feature with its own plan; device iCloud Backup inclusion remains governed by the earlier encrypted-backup consent.

M8 planning clarification (2026-12-03): M8_PLAN proposes generic Home/Lock widgets and foreground app-only capture shortcuts. External emotion capture would require in-app confirmation, with no background writes or extension journal/key access; existing Today taps remain immediate. Per-widget themes would be configured independently. These are decisions awaiting owner approval, not a replacement of the approved in-app unified emotion behavior or an implemented feature.


M8 accepted implementation clarification (2026-12-05): generic widgets and foreground app-only Write/Choose Emotion shortcuts implement the approved plan. External emotion choices require explicit confirmation and create the same editable unified entry; existing Today taps remain immediate. Independent widget palettes expose no journal data. Simulator evidence and physical exclusions are recorded in M8_IMPLEMENTATION; earlier planning-only wording above is historical.


## Today layout revision — 2026-12-05

Owner requested custom mood faces with minimal labels and a separate writing card. Today now uses original theme-aware vector faces labeled Low, Down, Okay, Good and Great. Canonical five-level values and spoken labels remain unchanged. Only Today opts into this presentation; journal/editor and widget faces retain their existing rendering. Tapping still immediately saves a unified, editable emotion entry. Removed the emotion-card status sentence and template action. A separate “Write a new entry” card with a native pen illustration opens the existing Templates library, including Free writing and custom/guided templates. Save errors remain visible. No storage, security, notification or schema change. The previous writeWithTemplate accessibility-audit exception was removed with the control; no new exception was added.


## Approved first-use revision — 2026-12-05

New users see three welcome screens and can write immediately with automatic local encryption, without copying a recovery code. Recovery can be secured later through Today/Settings. Explain the loss-risk before starting and while recovery remains deferred. App lock/Face ID remain optional and configure through verified Security & recovery. Portable encrypted backup and readable export require completed recovery/security setup; standard encrypted device-backup inclusion remains separately owner-approved and is not a guarantee of recovery. Existing journals and interrupted setup retain their prior gates; never create an empty replacement when keys/files are missing. Existing users do not repeat the welcome tour automatically.
