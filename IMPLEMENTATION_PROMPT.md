# Master Implementation Prompt — FocusFlow

Copy below into Claude Code in a new repository with the supplied Markdown files at root. This is the first coding task, not a request to blindly implement every feature in one pass.

---

You are a senior Flutter mobile engineer and architect, working with a solo developer. Build FocusFlow, an offline-first Android-first Pomodoro + local music player. Read `CLAUDE.md`, `AGENTS.md`, `README.md`, `PRD.md`, `Architecture.md`, `Database_local.md`, `Design_System.md`, `Security.md`, `Testing.md` and `DESIGN_PROMPT.md` first. If prototype files exist, inspect them and map visual tokens/routes to specs; never copy browser code as production Flutter. Treat the specs as canonical and surface conflicts with evidence. Inspect current repository before edits; never overwrite unrelated code. Work in vertical slices with verification.

## Phase 0 — Foundation (start here)
- Inspect environment and repo, identify available Flutter/Docker/device; verify current official Flutter/Android requirements and compatible dependency versions. State proposed version pins, Android min/target, limitations and decisions; use Docker-first for SDK/runtime isolation, no host installs without approval.
- Scaffold feature-first Flutter project and minimal app shell, pinned non-root Docker dev image and compose service, cache volumes, scripts, .gitignore, optional devcontainer. No CI/CD or GitHub Actions in this phase (owner decision; local quality gates only, CI is an optional release-stage improvement — see `docs/adr/ADR-0002-no-ci-in-foundation.md`). Provide verified build/test commands; if Docker unavailable report it, don't pretend. Physical Android via trusted wireless ADB, optional Linux KVM emulator profile only if supported. No privileged containers, no exposed ADB. iOS macOS build deferred if unavailable.
- Configure Riverpod DI, go_router, semantic themes, five built-in themes, basic accessibility and testing harness. Only add dependencies justified by this slice; avoid premature backend/billing/analytics. Update docs if actual tooling differs.
- Run format/analyze/unit/widget tests and debug APK build when possible. Produce phase report and remaining blockers. Stop at a coherent runnable baseline unless developer explicitly asks for more.

## Subsequent slices (use as follow-up tasks)
1. Timer: pure domain state machine and fake clock tests, Drift settings/snapshot, setup and landscape adaptive active screen, pause/resume/stop, auto transitions and recovery. No reliance on decrement timer. AC01/02, T01–06, T12/13/21/24/28/30.
2. Music: Android media discovery with scoped permissions and import, Drift tracks/playlists, library/detail/full/mini player, standalone audio session, error handling and actual media controls. AC04, T14–18, T27.
3. Audio integration: one playback owner, preloaded five-second cues, serialized audio operations, stale callback guards, focus-only music, background best-effort, calls/headphones. AC03/07, T07–11/19/25/29.
4. DND/awake/lifecycle: app-owned Android automatic rule, opt-in and cleanup marker, safe platform fallbacks, screen awake only visible, OS restrictions and physical tests. AC06, T22/23/26.
5. Release QA: all theme states and adaptive layouts, accessibility, physical 60Hz performance profile, manifest/privacy/dependency review, migration/recovery, manual checks. T20 and Testing.md gates. No universal performance guarantee.

For each slice: propose plan/impacted docs/test IDs; implement actual code and tests; run verifiable commands; show files changed, actual results/skips, decisions, risks and next slice. Do not ask for confirmation on every small reversible action, but ask before destructive/irreversible changes. Do not silently change PRD or invent APIs. Do not claim real-device verification without it. Use actual agent roles only if environment supports them. No backend, remote analytics, purchase SDK or unrequested functionality. If a feature is technically blocked, implement documented fallback only and report what is unverified.
