# Design system
Apple-native minimalist editorial; warm, quiet, personal. Use native SwiftUI TabView, NavigationStack, sheets, menus, controls and SF Symbols. Generous whitespace, restrained decoration, no web-style dashboards. Use a 4-point spacing grid and native touch targets (normally at least 44 pt). Respect safe areas, keyboard, Reduce Motion, VoiceOver and Dynamic Type.

## Typography — native Apple only
Use SwiftUI semantic system text styles (.largeTitle, .title, .headline, .body, .callout, .footnote, .caption) and system weights. Default system design throughout; native system serif (.serif) may be used sparingly for editorial titles if approved in design review. No bundled fonts, external font dependencies or user-selectable font families. Avoid fixed sizes that defeat Dynamic Type.

## Themes
Users select a curated palette in Settings > Appearance, independently of System/Light/Dark mode. Default: Warm Paper. Provide preview swatches, immediate application, persistent selection and reset to default. No restart required. Themes affect all screens and widgets where appropriate, not semantic meaning. No arbitrary custom color picker initially.

Proposed palettes (background / surface / primary / accent / text / secondary / border):

| Theme | Light |
|---|---|
| Warm Paper | #F8F5F0 / #FFFFFF / #795548 / #C5A88E / #29231F / #74685F / #DED5CB |
| Sage | #F2F5EF / #FFFFFF / #496348 / #A8B99C / #222B22 / #586858 / #D5DED0 |
| Ocean | #F0F5F8 / #FFFFFF / #365E78 / #9CBACB / #202C35 / #536675 / #D4E0E7 |
| Rose | #FBF2F4 / #FFFFFF / #875467 / #D6A7B6 / #35242B / #795D68 / #E8D5DC |
| Graphite | #F4F4F5 / #FFFFFF / #45454D / #A3A3AD / #242429 / #64646D / #DADAE0 |

| Theme | Dark |
|---|---|
| Warm Paper | #191613 / #25211D / #C5A88E / #A68A72 / #F3EDE5 / #ADA198 / #3D352E |
| Sage | #151C16 / #202A21 / #A8C49E / #819B78 / #EAF2E8 / #A5B4A2 / #354538 |
| Ocean | #131C24 / #1E2B36 / #9CC7E0 / #759EB8 / #EAF3F9 / #A4B7C6 / #354654 |
| Rose | #21171C / #302129 / #E0A9BC / #B78396 / #F8EAF0 / #C5A6B2 / #49343E |
| Graphite | #18181B / #252529 / #C5C5CE / #9999A5 / #F2F2F5 / #B0B0BA / #3C3C43 |

Define semantic tokens including onPrimary, disabled, focus, destructive, separator and chart colors. Semantic status colors (starting points): success #648F79, warning #C49A5C, error #B77878, info #7895AE. Derive accessible foreground/background pairs per appearance; these proposed hex values are not contrast-certified. Never rely on color alone for mood/status. Use labels and icons. Test contrast and larger text across all themes.

## Layout
Four tabs: Today, Journal, Memories, Insights. Settings toolbar. Editor emphasizes writing; metadata in contextual sheets. Memories photo/editorial; Insights readable charts, not clinical. Include empty/loading/error/confirmation states, privacy-safe locked previews and native gestures. Figma designs if supplied guide layout, subject to native accessibility and behavior.

## M0 review — 2026-11-28

Native semantic typography and curated theme preferences are feasible without external fonts or dependencies. Palettes remain candidates, not contrast-certified assets. Proposed M1 uses default system design only; serif still requires design approval. M1_PLAN requires token-pair contrast checks (normal text 4.5:1, large text and meaningful controls 3:1), VoiceOver, increased contrast, accessibility text sizes and Reduce Motion verification across five themes and both appearances. No UI/design implementation was performed in M0.

## M1 implementation
JournalTheme provides all five documented palettes and centralized semantic roles in both appearances. Primary/onPrimary drives actions; accent swatches and separators are decorative. Focus/selection uses primary; disabled uses secondary; destructive has separate light/dark accessible colors. The chart role currently aliases primary because no chart exists. Do not invent a chart color scale until Insights needs one. No palettes were changed from the proposed hex values. Native controls retain their platform behavior; labels and a checkmark communicate selection independently of color. See M1_IMPLEMENTATION for test evidence and unverified accessibility areas.

Physical UI follow-up: both native UI tests passed on iPhone 14 Pro Max / iOS 27.0, including all five theme selections, dark appearance after relaunch and the unchanged XXXL accessibility audit. XXXL theme-picker and dark Settings screenshots were visually reviewed. Manual VoiceOver and exhaustive per-theme/per-appearance rendering remain pending.

Minimum-version follow-up (2026-11-29): the five fixed theme choices now use native buttons in a ScrollView/VStack, avoiding a repeatable iOS 17.0 List clipping-audit failure. Colors, labels, selection traits and theme behavior are preserved; separators are decorative and buttons retain at least 44 pt targets. The unchanged large-text accessibility audit passes on iOS 17.0 and physical iOS 27.0, and the final minimum-version screenshot was visually reviewed. This remains a screen-specific audit, not a certification of every app workflow or assistive technology.

M5 accessibility follow-up (2026-11-30): Memories/Insights set opaque semantic navigation/tab backgrounds within their tab content, where the native bars consume the preferences. The recap shares the page surface to avoid a decorative surface transition under scroll edges. Typography, palette values and control behavior are unchanged. Light/dark overview audits pass; the scrolled-state audit now passes with the two fully offscreen exceptions explicitly approved by the owner, documented in M5_IMPLEMENTATION. Native Form/lazy-stack experiments were reverted. Apple's toolbar-background API reference: https://developer.apple.com/documentation/swiftui/view/toolbarbackground(_:for:)-5ybst.

M8 widget proposal (2026-12-03; approval pending; see M8_PLAN): reuse the five semantic palettes and native system fonts through extension-safe source values. Configure theme per widget; follow system appearance and respect WidgetKit's Lock Screen/tinted rendering rather than forcing app appearance. Medium Home widgets can show five accessible emoji links; small/accessory families use one usable generic action. No history, private previews or personalized message snapshot is proposed. Validate fixed widget layouts, VoiceOver and actual rendering on the minimum OS; no palette/color retention or accessibility success is claimed by this plan.


M8 approved UI checkpoint (2026-12-04): app capture reuses native Form/NavigationStack, the existing five-level EmotionScale, theme tokens and common journal editor. Generic widgets use static per-instance themes from the same palette definitions. Native tint/vibrant rendering may override colors. Gallery, manual VoiceOver and full widget rendering remain unverified; see M8_IMPLEMENTATION.


M8 verified widget design (2026-12-05): actual native small/medium Home and circular/rectangular Lock widgets were inspected on iOS 17 and 26.4. All five medium palettes passed light/dark inspection; iOS 26.4 Tinted/Clear light/dark, XXXL and Reduce Motion were checked. Accented mode uses transparent in-memory images of native Apple emoji with full-color WidgetKit rendering, preserving distinguishable faces; ordinary/iOS 17 uses native Text. No custom font or external asset dependency. Spoken VoiceOver and hardware Always On remain physical release checks. This supersedes the earlier pending widget-rendering status; see M8_IMPLEMENTATION.


## Today layout revision — 2026-12-05

Owner requested custom mood faces with minimal labels and a separate writing card. Today now uses original theme-aware vector faces labeled Low, Down, Okay, Good and Great. Canonical five-level values and spoken labels remain unchanged. Only Today opts into this presentation; journal/editor and widget faces retain their existing rendering. Tapping still immediately saves a unified, editable emotion entry. Removed the emotion-card status sentence and template action. A separate “Write a new entry” card with a native pen illustration opens the existing Templates library, including Free writing and custom/guided templates. Save errors remain visible. No storage, security, notification or schema change. The previous writeWithTemplate accessibility-audit exception was removed with the control; no new exception was added.


## Welcome and recovery UX — 2026-12-05

Three native scrollable welcome screens use semantic system typography, theme colors and simple SF Symbol illustrations. Continue/Back and a 1-of-3 indicator provide navigation; Start journaling on the privacy screen persists completion. No notification, biometric or tracking permission is requested by the welcome tour. No new animation or font. Recovery setup is deferred with an explicit loss-risk explanation; Today offers a gentle Secure your recovery link to the existing Settings screen. Recovery words/code confirmation and native authentication appear only when the user elects that setup. Existing completed onboarding is not reset.

Welcome verification: the privacy page retains a short key-loss warning in the fixed action footer, independent of scroll position. Actual iOS 17 welcome/privacy screenshots and navigation/theme-persistence test pass; see DEVELOPMENT. Physical VoiceOver remains unverified.
