# ADR-0002 — Local quality gates only; CI/CD deferred to release preparation

Status: accepted (owner decision in the Phase 2 brief, 2026-11-25)

## Context
`IMPLEMENTATION_PROMPT.md` Phase 0 and `Architecture.md` §7 asked for "baseline CI". The approved Phase 2 scope explicitly excludes CI/CD, GitHub Actions, remote builds and deployment. The project is maintained by one developer and is not yet a git repository.

## Decision
All verification runs locally in the Docker dev container: `dart format`, `flutter analyze`, `flutter test`, `flutter build apk --debug`, plus manual physical-device checks. No workflow files are created.

## Alternatives
GitHub Actions on PR (rejected for now: no remote, no measurable benefit yet for a solo developer; adds maintenance).

## Consequences
- The same commands (README "Local quality gates") are the gate before each phase report.
- CI/CD is an optional improvement to reconsider in Phase 10 (Release & Deployment), e.g. for signed release builds in a protected pipeline.

## Limitations
No automatic enforcement; gates depend on the developer running them.
