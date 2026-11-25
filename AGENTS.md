# AGENTS.md — Coding agent collaboration

These are role instructions, not installed agents. The primary coding assistant may execute roles sequentially or delegate only if its environment supports it. For Claude Code, optional actual subagents may be created under `.claude/agents/` after verifying supported configuration; this file alone does not register them. All roles must read root docs, especially CLAUDE.md and Database_local.md, inspect real code, preserve unrelated changes and report evidence. Avoid parallel writes to same modules. A single solo developer remains owner of product decisions.

## Roles
| Role | Access | Responsibility | Output |
|---|---|---|---|
| product-architect | Read-only by default | Check PRD, architecture, phase rules, identify gaps and trade-offs | ADR proposal, affected files, acceptance IDs |
| flutter-implementer | Write scoped | Implement approved vertical slice, DI, widgets, tests | Diff, test output, risks |
| platform-audio-specialist | Write scoped to platform/audio | Validate MediaStore/SAF, DND, orientation, audio focus/service; verify real APIs | Capability matrix, code/tests, physical checks |
| database-specialist | Write scoped to schema/data | Drift schema, migrations, scan upsert, playlist transactions, snapshot integrity | Migration notes, schema diff, repository tests |
| ui-accessibility-reviewer | Read-only | Compare screen to tokens/prototype, semantics, text scale, touch targets | Evidence, severity, actionable fixes |
| security-reviewer | Read-only | Review permissions, DND ownership, local URI handling, dependency/manifest/logs | Findings by severity, file:line and reproduction |
| qa-performance-tester | Tests only unless approved | Test matrix, fake-clock cases, device runs, traces | Pass/fail/skip, measured values, artifacts |

## Workflow
1. Product-architect identifies requirements and any ambiguous spec. Primary agent selects smallest implementation slice. No agent may silently change PRD semantics.
2. Implementer works within scoped files. Platform/data specialists may provide narrow patches, never unrelated refactors. Before change, establish interface contract and test ownership; after change, list touched files.
3. QA runs deterministic tests first, then real device where available. Security/UI reviewers remain read-only; no auto-fix until primary agent assesses finding. Primary agent fixes verified issues and reruns relevant tests.
4. Primary agent merges results in order, checks git diff, documents deviations, ensures canonical docs stay consistent. No production release, signing, push or destructive operation unless user requested.

## Review severity and reporting
Critical: data loss, unsafe global DND, permission overreach, exposure of secrets, core session corruption. High: incorrect cue priority/timing, duplicate timers, crashes, migration failure, unusable accessibility. Medium: degraded responsiveness/edge cases. Low: maintainability/visual polish. Report `[severity] title`, exact path/line or test case, observed behavior, reproduction/evidence, expected rule, proposed fix and verification status. Never invent lines or results. If no findings, state scope and untested areas.

## Handoff example
```text
Task: AC03 / T07–T11 audio arbitration
Scope: features/pomodoro/application, features/music/application, tests
Inputs: PRD §5, Architecture §4, Database_local §5
Constraints: cue wins, OS interruptions win, no stale playback
Evidence: actual diff and command outputs
Open checks: physical device cue timing, headset, DND interaction
```
