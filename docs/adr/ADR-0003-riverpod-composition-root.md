# ADR-0003 — Riverpod providers as the composition root

Status: accepted (Phase 2, 2026-11-25)

## Context
Architecture.md requires explicit DI via Riverpod, no service-locator globals, testable overrides, one database lifecycle.

## Decision
- `lib/app/providers.dart` is the only place concrete infrastructure is wired (`appConfigProvider`, `appLoggerProvider`, `appDatabaseProvider`, `settingsRepositoryProvider`). Feature providers live next to their owner (`settingsControllerProvider` in `features/settings/application`).
- Long-lived resources use plain (`keepAlive`) `Provider`s with `ref.onDispose` cleanup. `autoDispose` is reserved for screen-scoped state that should reset when no longer watched (none exist yet).
- `Provider` for immutable services/selectors; `NotifierProvider` for synchronous mutable state; `AsyncNotifierProvider` for state loaded/saved asynchronously (settings); `FutureProvider` for one-shot reads (startup readiness).
- Riverpod 3 automatic retry is disabled at the `ProviderScope` (`retry: (_, _) => null`) so failures surface deterministically as error UI with an explicit "Try again".
- Widgets observe narrow selectors (`effectiveThemeIdProvider`, `.select(...)`) to avoid unrelated rebuilds. No code generation (`riverpod_generator`) yet, to keep the toolchain small.

## Alternatives
`get_it` service locator (rejected: global mutable state); `riverpod_generator` (deferred: extra build step, no current need).

## Consequences
Tests override `appDatabaseProvider` with an in-memory DB or `settingsRepositoryProvider` with a fake. Startup reads settings once (`ref.read`) so later saves never rebuild the router.
