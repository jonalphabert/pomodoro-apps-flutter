# FocusFlow — Phase 5 Implementation Report (Local Music Library)

Date: 2026-12-05 · Status: **for review. Implementation is complete, but the phase is NOT fully done.** Physical-device verification of every native path is **BLOCKED** because no phone was connected: MediaStore, permissions, SAF, removable storage, TalkBack and profiling. Do not start Phase 6 until this report has been reviewed.
Roles (AGENTS.md) were performed one after another by the primary agent: product-architect, flutter-implementer, android-platform, database-specialist, ui-accessibility-reviewer, security-reviewer, qa-performance-tester. One research subagent checked the `unorm_dart` package facts; no other subagents were used.
Feature design and rules: `docs/MUSIC_LIBRARY.md`.

## 1. Summary
FocusFlow now has an offline local music library on Android:
- **Discovery:** a version-aware permission flow, plus a pull-based MediaStore cursor that you can cancel and that scans each volume separately.
- **Manual import:** SAF MP3 import with verified persistable grants.
- **Catalogue:** stable identity (`volume:id` / `authority/documentId`) and validated, length-capped metadata. Each batch is upserted in its own transaction, and reconciliation is scoped so that a partial, cancelled, denied or unmounted scan never marks unseen songs missing.
- **Search and playlists:** literal search with a lazy list. Playlists are transactional, with Unicode case-folded unique names, contiguous order and accessible reordering.
- **Error states:** typed missing / denied / corrupt / unavailable states.
- **Setup integration:** optional focus-playlist selection on Setup. Its ordered track IDs go into the immutable session snapshot, and any music problem falls back to timer-only.

Nothing plays yet: Phase 6 owns playback. Original files are never modified.

Local gates passed in Docker: format, analyze, **548 tests**, 6 goldens without regeneration, and a debug APK. The APK's merged permissions are as intended.

## 2. Prerequisites (evidence-based)
| Item | Status | Evidence |
|---|---|---|
| Docker dev environment | PASSED | every command below ran with `docker compose run --rm -T dev …` (image `focusflow-dev`, Flutter 3.50.1 / Dart 3.14.0) |
| Phase 2–4 code and reports | PASSED (reviewed) | Phase 4 tests still pass. Two Phase 4/2 tests were changed on purpose (§8.3). |
| Schema v1 `tracks` / `playlists` / `playlist_tracks` / `settings.focus_playlist_id` | PASSED | already matched `Database_local.md` §2. Repositories were added, with no migration. |
| Design system (Phase 3) + prototype v0.2 | PASSED (reused) | existing tokens/components only (`TrackRow`, `AppCard`, `AppButton`, sheets). No new tokens. |
| Pomodoro engine (Phase 4) | PASSED (unchanged) | only `SetupController.start()` now fills the existing `playlistId`/`trackIds` config fields |
| Phase 1 experiment 7 (MediaStore PoC) | NOT TESTED (reference only) | `docs/TECHNICAL_FEASIBILITY.md` §5.1. The design was re-implemented with per-volume cursors and a broader MP3 rule. |
| Physical Android device | **BLOCKED** | `adb devices -l` → empty list; `flutter devices` → "No authorized devices detected" |
| `DEVELOPMENT_ROADMAP.md` | NOT PRESENT | `TRACKER.md` used for phase numbering (as in Phases 2–4) |
| Git | PRESENT | baseline `d233fef`. Changes are left uncommitted for review (nothing committed or pushed). |

## 3. Scope
Done:
- media permission policy and the Android adapter
- MediaStore scan (cancellable, per volume)
- SAF import and verification
- metadata validation and stable identity
- upsert and scoped reconciliation
- availability states and the resolve contract
- search and paging
- playlist CRUD, membership and reorder
- the playlist detail screen and the Add songs picker
- Setup focus-music selection and snapshot
- accessibility, tests and documentation

Not done (out of scope; no fake controls):
- playback, queue, mini/full player (Phase 6)
- audio arbitration, cues (Phase 7)
- DND / keep-awake (Phase 8)
- artwork, album/artist browsing
- a managed copy for imports without durable grants
- iOS import (T27)
- CI/CD

Library rows have no play action, and their semantics do not promise playback.

## 4. Implementation plan as executed
1. **Batch 1 — audit.** Read the docs, the Phase 1–4 reports, the schema, the PoC and the prototype. Defined the contracts and the permission strategy.
2. **Batch 2 — domain and repositories.** Domain models plus Drift track/playlist repositories, with 63 repository and domain tests. Gate: analyze clean.
3. **Batch 3 — Android adapter and UI.** `MediaLibraryChannel.kt`, `AndroidMediaLibrary`, permission UI and manifest. Gate: debug APK built. The device smoke test is **BLOCKED**.
4. **Batch 4 — scan coordinator.** `LibraryController` (cancellable scan, scoped reconciliation, SAF import/verify) with 30 tests. They first ran with 2 failures, both fixed:
   - a test helper paged only 500 rows;
   - `scan()` returned a new `Future` per call, so double taps did not share the same future, plus a logger read after dispose.
5. **Batch 5 — screens and Setup.** Library / playlist detail / add-songs / sheets / Setup tile, plus application and widget tests.
6. **Batch 6 — regression, build and docs.** Full regression, coverage, goldens, APK + aapt2, synthetic benchmarks (3 runs), security review, docs.

## 5. Files
New (production):
- `lib/features/music/domain/`: `track.dart`, `track_metadata.dart`, `media_mapping.dart`, `playlist.dart`, `track_repository.dart`, `playlist_repository.dart`, `media_library_port.dart`, `focus_music.dart`
- `lib/features/music/data/`: `drift_track_repository.dart`, `drift_playlist_repository.dart`, `platform_media_library.dart`
- `lib/features/music/application/`: `library_controller.dart`, `song_list_controller.dart`, `playlist_controllers.dart`, `source_resolver.dart`
- `lib/features/music/presentation/`: `music_sheets.dart`, `add_tracks_page.dart`, `playlist_detail_screen.dart`
- `lib/features/pomodoro/presentation/widgets/focus_music_tile.dart`
- `android/app/src/main/kotlin/dev/focusflow/focusflow/MediaLibraryChannel.kt`

Modified:
- `music_library_screen.dart`: rewritten from the placeholder.
- `music_widgets.dart`: nullable duration; no "Play" semantics without an action.
- `focus_setup_screen.dart`: the timer-only note was replaced by `FocusMusicTile`.
- `setup_controller.dart`: snapshot of the focus music.
- `settings_controller.dart`: added `reload()`.
- `providers.dart`, `app_router.dart`: playlist route → detail screen.
- `MainActivity.kt`: registers the channel and forwards permission/activity results.
- `AndroidManifest.xml`: two read permissions.
- `pubspec.yaml` / `pubspec.lock`.

Tests (new):
- `test/features/music/**`: 10 files, 141 tests.
- `test/helpers/fake_media_library.dart`, `test/helpers/music_fixtures.dart`.

Tests (modified): `test/app/app_shell_test.dart`, `test/features/pomodoro/presentation/session_flow_test.dart` (§8.3).

Docs: `docs/MUSIC_LIBRARY.md` (new), this report, and the status sections of `Database_local.md`, `Architecture.md`, `Testing.md`, `Design_System.md`, `Security.md`, `README.md`, `TRACKER.md`.

## 6. Dependencies
| Package | Version | Why | License / maintenance / platforms | Alternatives considered |
|---|---|---|---|---|
| `unorm_dart` | 0.3.3 (pinned, lockfile) | NFKC normalisation for playlist `name_key` (`Database_local.md` §5 requires Unicode normalisation; Dart core has none) | MIT · verified publisher codingfeline.com · pure Dart, no transitive dependencies · all platforms · Unicode 18 data from 0.3.3 | Hand-written tables (error-prone), ICU via FFI (heavy, platform-specific), `characters` (no normalisation) |

No other dependency was added. `just_audio` and `audio_service` were deliberately **not** added. MediaStore and SAF use a narrow Kotlin adapter (no plugin), as recommended in Phase 1 §6.

## 7. Decisions (reversible unless noted)
- **D1 — No schema change.** All behaviour fits schema v1. Suspicious MediaStore ID reuse is handled conservatively instead: the old row is marked missing and the new audio is not catalogued. A `source_version` column is only a *proposal*.
- **D2 — MediaStore `denied` is not persisted; a lost SAF grant is.** Permission is app state; a lost grant is a per-file condition that requires a new import.
- **D3 — Reconciliation is scoped per volume** and runs only after a complete enumeration, and after the permission and the volume list are checked again. SAF rows are never touched by MediaStore reconciliation.
- **D4 — Pull-based native cursor** (`openVolume` / `readBatch` / `closeVolume`) instead of streaming everything. Memory is bounded, cancellation works between batches, and each batch is its own transaction.
- **D5 — Snapshot all ordered members** when the selected playlist has at least one available track; otherwise timer-only. Availability at play time is Phase 6's job (resolve per track).
- **D6 — No managed copy** for SAF providers without durable grants. They are reported as "without lasting access". Copying needs an owner decision about storage.
- **D7 — Search stays on SQLite `LIKE`**, which folds ASCII case only. A normalised search column would need a schema change. Documented limitation.
- **D8 — Name rule:** 1–80 code points after trim; `name_key` = NFKC → upper→lower → `ß`→`ss` → NFKC.
- **D9 — The Focus music tile replaces the Phase 4 "Timer only" note.** Its copy says playback, cues and DND come later.
- **D10 — "Permanently denied" is not persisted.** It is detected again after the next request.

## 8. Acceptance mapping and tests

### 8.1 Results by ID
| Case | Status | Evidence (all deterministic, in-memory Drift, fake port) |
|---|---|---|
| T14 permission | **PARTIAL** (logic PASSED; API ≤32 / 33+ device behaviour **NOT TESTED**) | `library_controller_test` T14 group: no prompt on open, a single request on Scan, denial writes nothing, permanently denied + settings opened only on tap, revocation on resume keeps the catalogue. Unsupported platforms report capability. `music_screens_test`: the denied notice offers Open settings and Import; Focus never prompts. |
| T15 scan scale | PASSED (synthetic rows); native discovery **NOT TESTED** | 0 / 1 / 1000 / 10000 rows completed, without duplicates, in bounded 250-row batches; timings in §10 |
| T15 repeat | PASSED | repeated 10k scan keeps every UUID. Repository tests cover identity across rescans, imports and metadata updates (membership kept). |
| T15 partial | PASSED | cursor exception, cancellation after a committed batch, process death (disposed container + reopen), permission lost before finalisation, denied mid-scan, failed finalisation transaction (trigger → rollback). In every case unseen rows stay `available`. |
| T15 volumes | PASSED (fake volumes) | primary succeeds and secondary fails → only primary reconciled, SAF untouched; detached SD not treated as empty; unmounted before finalisation → not reconciled; invalid volume names ignored |
| T15 identity | PASSED | same filename from different sources kept separately; metadata update keeps membership; suspicious ID reuse flagged, not relinked |
| T15 restore | PASSED | a missing row that reappears → `available`, same UUID (scan and resolver) |
| T16 names | PASSED | empty / too long / code-point length / Unicode (NFKC, `ß`, Turkish/Greek samples) / case-folded duplicates / rename to own case / concurrent creates (one wins) / UNIQUE guard → `duplicateName` |
| T16 membership | PASSED | idempotent batch add with duplicates, a track in several playlists, empty playlist, unknown track rolls back |
| T16 ordering | PASSED | move first↔last, remove middle, stale order rejected, non-contiguous positions repaired, collision-free shifting, rollback on failure, parallel reorders serialised |
| T16 deletion | PASSED | only the playlist is removed; `focus_playlist_id` → NULL and in-memory settings reloaded (a later save does not resurrect it); tracks are RESTRICTed and never deleted; other playlists untouched |
| T17 resolution | **PARTIAL (resolve contract only)** | `source_resolver_test`: missing (persisted), MediaStore denied (not persisted), lost SAF grant → `revoked` (persisted), provider offline → `unavailable`, sticky corrupt, restore. **Playback skip and real corrupt-MP3 decoding remain Phase 6.** |
| T28 migration | PASSED (no change) | schema unchanged (v1); existing Phase 2 migration/snapshot tests pass; music repository rollback tests (trigger-forced failure) |
| Search | PASSED (host) | empty query, literal `%` / `_` / `\`, Unicode, ASCII-only case folding (documented), paging, query plan uses `tracks_title_idx`, debounce collapses typing, stale result discarded, revision reload, 10k p95 (§10) |
| UI | PASSED (widget level); TalkBack **NOT TESTED** | intro, denied, scanning + Cancel, completed, cancelled, no results + Clear search, unavailable rows with reason, accessible Move down, delete confirmation, Keep playlist, duplicate name inline error, Add songs picker; all five themes at 200% text on 320×568 with `androidTapTargetGuideline` + `labeledTapTargetGuideline` |
| Timer integration | PASSED | none / empty / unavailable / read failure → timer-only Start; selected playlist → ordered `trackIds` snapshot; later playlist edits do not change the running snapshot; nothing autoplays (no audio code) |
| Privacy | PASSED (static + tests) | §11 |

AC04 is **not** marked fully done. Playback, skipping and decoder failures are Phase 6. Device permission behaviour is unverified.

### 8.2 Test inventory (new)
`track_metadata_test` 18 · `drift_track_repository_test` 22 · `drift_playlist_repository_test` 23 · `platform_media_library_test` 9 · `music_benchmark_test` 3 · `library_controller_test` 30 · `song_list_controller_test` 6 · `source_resolver_test` 8 · `focus_music_setup_test` 6 · `music_screens_test` 16 = **141**.

### 8.3 Existing tests changed (intentional behaviour change, not weakened)
- `app_shell_test`: the Music tab now shows the real screen ("Use music you already own") instead of the placeholder text. An unknown playlist UUID now shows "Playlist not found" (real detail screen) instead of the placeholder title. The fake media port is overridden, because the real channel never answers under `flutter_test`.
- `session_flow_test`: the Phase 4 "Timer only…" note was replaced by the Focus music tile. The test now asserts the tile's timer-only semantics label and the note that playback, cues and DND come later.

## 9. Commands and results (all in Docker: `docker compose run --rm -T dev bash -lc '…'`; helper `build/phase5/run.sh`, logs in git-ignored `build/phase5/`)
| Command | Exit | Result |
|---|---|---|
| `dart format --output=none --set-exit-if-changed lib test integration_test` | 0 | 125 files, 0 changed |
| `flutter analyze` | 0 | No issues found |
| `flutter test --coverage` | 0 | **548 passed**, 0 failed (Phase 4 baseline: 407) |
| coverage (lcov, excluding `*.g.dart`) | — | total 91.3 % (4896/5360) (Phase 4: 94.4 %). The music data/domain layer is 100 % except entity boilerplate; `platform_media_library.dart` 83 %; screens 72–85 %. The drop comes from UI branches (error states) and adapter error paths. |
| `flutter test test/goldens` (no `--update-goldens`) | 0 | 6/6 pass, no regeneration |
| `flutter build apk --debug` | 0 | `app-debug.apk` built |
| `aapt2 dump badging/permissions` | 0 | `targetSdkVersion 36`; `READ_MEDIA_AUDIO`; `READ_EXTERNAL_STORAGE maxSdkVersion=32`; `INTERNET` (debug-only Flutter tooling, already present in Phase 4); no write / manage storage |
| `adb devices -l` | 0 | empty list → device steps **BLOCKED** |

The first full run had one failure: `session_flow_test` was looking for the removed note. It was fixed as described in §8.3. Earlier failing runs are described in §4.

## 10. Device / performance evidence
**No device measurements exist.** Profile-mode frame timings, TalkBack, real MediaStore discovery time, SAF grant persistence across a restart and memory under a large scan are all **NOT TESTED**. No 60 fps or UI p95 claim is made.

Synthetic micro-benchmarks: Dart VM in the Docker container on the development PC, in-memory SQLite, debug JIT. They measure repository and coordinator cost only, not native discovery or rendering.

| Benchmark | Run 1 | Run 2 | Run 3 |
|---|---|---|---|
| Scan coordinator, 10 000 fake rows, first scan (insert) | 570 ms | 511 ms | 573 ms |
| Same, repeat scan (all unchanged) | 387 ms | 388 ms | 334 ms |
| Search page + count on 10k rows, p95 of 30 queries | 6.1 ms | 4.7 ms | 8.3 ms |
| Deep page (offset 9900) | 1 ms | 1 ms | 1 ms |
| Playlist of 1000: add / reorder / remove middle | 32 / 116 / 93 ms | 32 / 114 / 96 ms | 36 / 115 / 122 ms |

Testing.md's proposed target (search p95 ≤ 250 ms after debounce on 10k) is met **on the host only**. It must be measured on a reference phone in profile mode, which belongs to Phase 9.

Static review:
- The scan never blocks the UI thread: the native work runs on a single background executor, and the Dart side awaits batches.
- Progress revisions are throttled to 1.5 s.
- List rows are built lazily (`SliverList.builder`), with 100-row pages.

## 11. Review findings (AGENTS.md severity)
- [High, blocker for "done"] Every Kotlin path is unverified on a device: permission dialogs on API ≤ 32 / 33+, `getExternalVolumeNames`, cursor cancellation, `takePersistableUriPermission` per provider, and `MediaMetadataRetriever`.
- [Medium] Suspicious ID reuse hides the new audio under a reused key until a schema change is approved (D1).
- [Medium] Search is ASCII-case-insensitive only (D7).
- [Low] "Permanently denied" is not remembered across restarts (D10). The denied notice appears only after a scan attempt in the same run.
- [Low] UI strings are English constants (no localisation yet). Some summary strings are built by concatenation.
- [Low] `platform_media_library.dart` maps the `invalid` / `failed` codes to `unexpected` (no user-visible difference).
- **Security** (Security.md):
  - Permissions are minimal and version-gated; there is no broad or write storage permission.
  - No file paths are read; only `content://` locators, opened read-only through `ContentResolver`.
  - Persisted grants are verified.
  - Platform values are type-checked and capped in Dart (keys 1024, text 200 code points, MIME 100); control and bidi characters are stripped.
  - Every SQL statement is parameterised (`LIKE` with `ESCAPE`).
  - No BLOBs, no network code, no telemetry.
  - Backups stay disabled (`allowBackup="false"` + data-extraction rules, unchanged), so non-portable locators and grants are not backed up.
  - Logs contain categories and counts only. Repository errors are wrapped in `AppFailure`, whose `toString` holds only the error type, so no SQL parameters (titles) reach the logs. The `AppLogger` redaction is still applied, and Kotlin does not log anything. A test asserts that the logs contain no titles, keys or URIs.
  - No original media is written, renamed, deleted or copied.
  - No critical findings.
- **Accessibility:**
  - All actions have labels.
  - Reordering does not need drag (Move up/down).
  - Notices are live regions.
  - Unavailable rows state the reason in text.
  - 48 dp targets are asserted in all five themes at 200 % text.
  - TalkBack itself is not tested.

## 12. Known limitations and technical debt
1. Device verification gap (§10, §11).
2. ID-reuse handling needs a schema proposal (D1).
3. Unicode-insensitive search needs a normalised column (D7).
4. No managed copy (D6).
5. There is no device integration test for the music flows yet. `integration_test/` has only the Phase 4 flows; a device-only MediaStore/SAF smoke test should be added when a phone is available.
6. Offset paging; keyset paging only if device measurements require it.
7. The v0.2 prototype scope (Quick start, history/Progress tab) is still a spec gap (unchanged).

## 13. Definition of Done
- [x] MediaStore scan of authorised indexed MP3s + manual import with durable-access handling (code + fake-port tests) — [ ] **on device: NOT TESTED**
- [x] Permission denial/revocation does not block the timer and explains the fallback (widget/application tests)
- [x] Repeated scans keep stable IDs and playlists; partial/cancelled/failed scans never falsely mark records missing
- [x] Missing/denied/corrupt handled; removable storage and suspicious ID reuse handled conservatively
- [x] Schema and constraints match `Database_local.md`; no media mutation, no audio BLOBs
- [x] Search, sorting, playlist create/rename/delete/add/remove/reorder work and persist (repository tests on Drift; restart persistence = same DB file semantics)
- [x] Playlist operations are transactional; contiguous positions; name/membership uniqueness enforced
- [x] Optional focus-playlist selection without changing the active session; timer-only flow works
- [x] Five themes, UI states and accessibility checked at widget level — [ ] TalkBack **NOT TESTED**
- [x] Unit/repository/widget tests, analysis and debug APK succeed — [ ] device/performance **BLOCKED**
- [x] No unnecessary permission, telemetry, playback engine or CI introduced
- [x] Report includes blockers, failures, performance evidence and decisions

**Phase 5 status: implementation complete, NOT fully done.** The mandatory device checks are blocked. AC04 and T17 remain partial until Phase 6 adds playback and skipping.

## 14. Recommended next steps (before Phase 6)
1. Owner review of this report, `docs/MUSIC_LIBRARY.md` and decisions D1–D10. In particular, decide on D1 (an ID-reuse schema proposal) and D6 (managed copy yes/no).
2. Connect a phone (ideally one API ≥ 33 and one ≤ 32). Then:
   - Scan with granted / denied / permanently denied permission, revoke in Settings, then resume.
   - Test an SD card and unmount it.
   - Import from Files / Downloads / a cloud provider, restart, then Refresh.
   - Delete a file and Refresh.
   - Run a 1000+ song library in profile mode.
   - Do a TalkBack pass on the library and playlist detail screens.
   - Record the results in a Phase 5 addendum.
3. Add `integration_test/music_library_test.dart` (device-only) for the flows above.
4. Then start Phase 6 (Standalone Music Player), using `SourceResolver` per track (`docs/MUSIC_LIBRARY.md` §11).
