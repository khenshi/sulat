# Agent instructions — Sulat
Read README.md and all relevant docs before changing code. PRODUCT and REQUIREMENTS define scope; DESIGN_SYSTEM defines UI; SECURITY defines privacy constraints; ROADMAP defines milestone boundaries. Record conflicts and ask for clarification rather than silently overriding requirements.

## Workflow
- Inspect repository and environment first. Present a scoped plan, dependencies, risks and acceptance criteria; wait for explicit approval before implementing each milestone.
- Work only on the approved milestone. Do not automatically advance, commit, push, delete user data, or perform destructive Git operations without authorization.
- Prefer Swift, SwiftUI and native Apple frameworks. Use feature-based MVVM pragmatically; avoid needless abstractions and dependencies. Use structured concurrency and explicit error handling. Keep UI updates actor-safe and heavy work off the main actor.
- No subscriptions, paywalls, ads, separate account, paid external APIs or dedicated backend without explicit product approval.
- Use centralized semantic theme tokens and native Apple system fonts only. Support light/dark/system appearance, Dynamic Type, VoiceOver and accessible controls.
- Never log journal content, credentials, keys or sensitive metadata. No real personal data in fixtures. Never silently discard data.
- Implement real functionality, not placeholder success states; clearly label prototypes and previews.
- Build and run relevant tests after changes; report exact commands, results and untested areas. Never claim unexecuted checks passed.
- Update documentation and milestone status to reflect reality. Report changed files, decisions, blockers, remaining work and next recommended step.

M0 is planning and feasibility only. Do not scaffold the production app until M1 is approved. See prompts/INITIAL_PROMPT.md.
