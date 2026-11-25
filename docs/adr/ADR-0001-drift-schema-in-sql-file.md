# ADR-0001 — Define the Drift schema in a `.drift` SQL file

Status: accepted (Phase 2, 2026-11-25)

## Context
`Database_local.md` §2 defines the v1 schema as SQL with table-level CHECKs, composite UNIQUE/PK, FK actions and a `COLLATE NOCASE` index. Translating it into Drift Dart table classes risks subtle drift (custom constraints, naming) that is hard to review.

## Decision
Keep the schema in `lib/core/database/schema.drift`, textually identical to the spec SQL plus `AS <RowClass>` names. `AppDatabase` includes it; the single seed row (`INSERT INTO settings(id) VALUES (1)`) runs in `onCreate`. Foreign keys are enabled and verified in `beforeOpen`. Generated `*.g.dart` files are committed so a checkout builds without code generation; regenerate with `build_runner` after schema edits.

## Alternatives
- Dart table classes (`class Tracks extends Table`): type-safe builders, but CHECKs need `customConstraint` strings anyway and the spec diff becomes a translation.
- Raw `sqflite`: loses typed queries, migrations tooling and in-memory tests.

## Consequences
- Schema review = compare `schema.drift` to `Database_local.md` §2; tests assert table/index names, defaults and key constraint text.
- Booleans are `INTEGER` 0/1 in generated rows (as specified); repositories map to `bool`.
- Unknown upgrades throw instead of resetting; a DB from a newer app version is refused (no destructive fallback).

## Limitations
- No upgrade path exists yet (v1). The first schema change must add a `drift_schemas/` snapshot (`dart run drift_dev make-migrations`), a step migration and tests, together with a `Database_local.md` update.
