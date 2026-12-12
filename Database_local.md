# Local Database — FocusFlow

## 1. Decision
SQLite via Drift, local app-private database. Relational persistence is justified by playlists, stable queue references, settings and crash recovery. Do not store MP3 binaries or assume absolute paths remain valid. No backend, account or sync. Store UTC epoch milliseconds, durations in milliseconds unless explicitly named `_seconds`, UUID text IDs for app entities, stable theme string IDs. Enable foreign keys for every connection, use transactions for multi-row changes, migrations and background database isolate as supported. No per-frame writes.

## 2. Proposed v1 schema
This SQL is the logical schema; translate to Drift table classes and verify generated SQL/constraints with tests. Schema version 1. `settings` and `active_session` are singletons. All boolean INTEGER values use 0/1.

```sql
CREATE TABLE tracks (
  id TEXT PRIMARY KEY NOT NULL,
  source_kind TEXT NOT NULL CHECK(source_kind IN ('mediastore','saf','ios_bookmark','managed_import')),
  source_key TEXT NOT NULL,
  locator TEXT NOT NULL,
  title TEXT NOT NULL,
  artist TEXT,
  album TEXT,
  duration_ms INTEGER CHECK(duration_ms >= 0),
  mime_type TEXT,
  size_bytes INTEGER CHECK(size_bytes >= 0),
  modified_at_ms INTEGER,
  availability TEXT NOT NULL DEFAULT 'available' CHECK(availability IN ('available','missing','denied','corrupt')),
  last_seen_at_ms INTEGER NOT NULL,
  UNIQUE(source_kind, source_key)
);
CREATE INDEX tracks_title_idx ON tracks(title COLLATE NOCASE, id);
CREATE INDEX tracks_availability_idx ON tracks(availability);
CREATE TABLE playlists (
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL CHECK(length(trim(name)) BETWEEN 1 AND 80),
  name_key TEXT NOT NULL UNIQUE,
  created_at_ms INTEGER NOT NULL,
  updated_at_ms INTEGER NOT NULL
);
CREATE TABLE playlist_tracks (
  playlist_id TEXT NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
  track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE RESTRICT,
  position INTEGER NOT NULL CHECK(position >= 0),
  added_at_ms INTEGER NOT NULL,
  PRIMARY KEY(playlist_id, track_id),
  UNIQUE(playlist_id, position)
);
CREATE INDEX playlist_tracks_track_idx ON playlist_tracks(track_id);
CREATE TABLE settings (
  id INTEGER PRIMARY KEY CHECK(id = 1),
  theme_id TEXT NOT NULL DEFAULT 'light',
  preset_id TEXT NOT NULL DEFAULT 'classic' CHECK(preset_id IN ('classic','deep','custom')),
  focus_seconds INTEGER NOT NULL DEFAULT 1500 CHECK(focus_seconds BETWEEN 60 AND 10800 AND focus_seconds % 60 = 0),
  break_seconds INTEGER NOT NULL DEFAULT 300 CHECK(break_seconds BETWEEN 60 AND 3600 AND break_seconds % 60 = 0),
  cycles INTEGER NOT NULL DEFAULT 4 CHECK(cycles BETWEEN 1 AND 20),
  focus_playlist_id TEXT REFERENCES playlists(id) ON DELETE SET NULL,
  music_gain REAL NOT NULL DEFAULT 0.8 CHECK(music_gain BETWEEN 0 AND 1),
  cue_gain REAL NOT NULL DEFAULT 1 CHECK(cue_gain BETWEEN 0 AND 1),
  cue_enabled INTEGER NOT NULL DEFAULT 1 CHECK(cue_enabled IN (0,1)),
  haptic_enabled INTEGER NOT NULL DEFAULT 0 CHECK(haptic_enabled IN (0,1)),
  dnd_enabled INTEGER NOT NULL DEFAULT 0 CHECK(dnd_enabled IN (0,1)),
  keep_awake INTEGER NOT NULL DEFAULT 1 CHECK(keep_awake IN (0,1)),
  focus_shuffle INTEGER NOT NULL DEFAULT 0 CHECK(focus_shuffle IN (0,1))
);
CREATE TABLE active_session (
  singleton_id INTEGER PRIMARY KEY CHECK(singleton_id = 1),
  session_id TEXT NOT NULL UNIQUE,
  status TEXT NOT NULL CHECK(status IN ('running','paused','completed','cancelled')),
  config_json TEXT NOT NULL,
  config_version INTEGER NOT NULL DEFAULT 1,
  phase_ordinal INTEGER NOT NULL CHECK(phase_ordinal >= 0),
  deadline_utc_ms INTEGER,
  deadline_monotonic_ms INTEGER,
  boot_token TEXT,
  paused_remaining_ms INTEGER CHECK(paused_remaining_ms >= 0),
  last_cue_second INTEGER CHECK(last_cue_second BETWEEN 1 AND 5),
  revision INTEGER NOT NULL CHECK(revision >= 0),
  started_at_ms INTEGER NOT NULL,
  updated_at_ms INTEGER NOT NULL,
  CHECK(status != 'running' OR deadline_utc_ms IS NOT NULL),
  CHECK(status != 'paused' OR paused_remaining_ms IS NOT NULL)
);
CREATE TABLE session_effects (
  session_id TEXT PRIMARY KEY REFERENCES active_session(session_id) ON DELETE RESTRICT,
  dnd_rule_id TEXT,
  dnd_cleanup_pending INTEGER NOT NULL DEFAULT 0 CHECK(dnd_cleanup_pending IN (0,1)),
  reminder_cleanup_pending INTEGER NOT NULL DEFAULT 0 CHECK(reminder_cleanup_pending IN (0,1)),
  playback_snapshot_json TEXT,
  updated_at_ms INTEGER NOT NULL
);
INSERT INTO settings(id) VALUES (1);
```

Optional standalone playback resume (post-MVP): separate `player_state` singleton, not required to retain focus playlist. No session history, purchase entitlements or telemetry tables until corresponding PRD exists.

## 3. Logical relationships
```mermaid
erDiagram
  TRACKS ||--o{ PLAYLIST_TRACKS : contains
  PLAYLISTS ||--o{ PLAYLIST_TRACKS : orders
  PLAYLISTS o|--o{ SETTINGS : selects
  ACTIVE_SESSION ||--o| SESSION_EFFECTS : owns
```

## 4. URI and identity rules
MediaStore: source_key = volume + media ID (canonical encoding), locator = content:// URI. Detect suspicious ID reuse by changed metadata and confirm/relink where identity cannot be trusted. SAF: persist grant if provider supports it; key from normalized document URI/provider identity. iOS: security-scoped bookmark encoded in local locator or imported file relative path; use stable generated source key. Managed import: relative to app-owned directory, never trust `../` or arbitrary absolute paths. No automatic copy of all audio; explicit import may copy selected files with user-visible storage implications. Do not log locator, bookmark, source key or filenames. No artwork BLOBs; bounded cache of thumbnails outside DB.

Scanning: batch upsert by source identity; update metadata, preserve app ID and playlist entries. Mark missing only after successful complete scan for that source/volume; partial scan or permission denial must not falsely mark everything deleted. Do not merge different source keys by filename alone. Source ID change requires safe explicit relink or verified matching; duplicate copies can coexist. Resolve URI at play time and map exceptions to availability state. Deleting a playlist never deletes source tracks or files. Prune unreferenced unavailable tracks only via explicit maintenance, not on scan.

## 5. Transaction invariants
- Playlist name_key = trimmed Unicode-normalized case-folded name (define normalization consistently in Dart; SQLite NOCASE alone is ASCII-oriented). Reorder in transaction using temporary noncolliding positive positions then final contiguous zero-based positions; avoid UNIQUE collisions. Batch add de-duplicates existing members; update playlist timestamp.
- Session config JSON immutable versioned schema: focus/break seconds, cycles, selected playlist ID (nullable), ordered track IDs snapshot, shuffle order/seed if needed, DND/awake intent, cue options at start. No raw file bytes. Validate config and phase ordinal against 2×cycles. Avoid dangling FK on historical config references; resolution may fail gracefully.
- Persist phase transition/revision atomically, reset cue marker only on new phase. Record cue token before emitting for at-most-once recovery; crash between record and playback can omit a cue, acceptable. A single marker is sufficient because seconds strictly decrease within phase and resume never rewinds; serialize writes. Persist playback position at meaningful actions/phase transitions rather than every progress event.
- On terminal state set pending cleanup transactionally. Keep terminal record until cleanup done or user-visible unresolved DND/reminder recovery state is handled; do not overwrite pending cleanup with new session. If cleanup cannot succeed, disable app DND for subsequent session and preserve cleanup intent separately via documented migration/design before allowing overwrite. Simpler MVP: allow timer-only new session after archiving pending cleanup to a dedicated durable owned-rule record if implemented; otherwise prompt resolve cleanup, not silently drop it. Prefer global app-owned cleanup record if implementation needs independent lifetimes, update schema/ADR first.

## Implementation status (Phase 2)
Schema v1 is implemented verbatim in `lib/core/database/schema.drift` (Drift `.drift` file; ADR-0001), opened through `AppDatabase` (`drift_flutter`, app-private support directory, background isolate). `onCreate` creates all tables/indexes and inserts the single `settings` seed row; `beforeOpen` enables and verifies `PRAGMA foreign_keys`; there is no upgrade path yet (unknown upgrades and newer-than-supported files are refused, never reset). Only the settings repository is implemented; tracks/playlists/session tables exist but have no repositories until their phases. Tests: `test/core/database/app_database_test.dart`, `test/features/settings/settings_persistence_test.dart`. No schema change was made in Phase 2. Phase 3 (design system) also made no schema change: the selected theme is the existing `settings.theme_id` string; built-in theme definitions stay in app source, and unknown stored IDs are rendered as Light without being rewritten.

## Implementation status (Phase 4)
No schema change (still v1, no migration). `DriftSessionRepository` (`lib/features/pomodoro/data/`) implements the `active_session` singleton: plain INSERT inside a transaction that refuses when any row exists (never INSERT OR REPLACE); every UPDATE is optimistic on `(session_id, revision)` and writes phase, both deadlines, boot token, paused remainder, cue marker and revision together; rows are validated before SQL and on load (`config_json` version 1 strictly decoded; corrupt/unsupported rows are reported as invalid and kept until the user ends them). Storage mapping: running/paused/cancelled store the current zero-based ordinal; **completed stores `phase_ordinal = 2 × cycles`** and keeps the final deadline as the completion instant; paused stores only `paused_remaining_ms`; `boot_token` = `android-boot:<BOOT_COUNT>` or NULL. `revision` increments on every state change except cue-marker writes. Clearing a terminal or invalid row is refused while `session_effects` holds `dnd_cleanup_pending`, `reminder_cleanup_pending` or a `dnd_rule_id` for it; a row without obligations is deleted with the session. Phase 4 creates no `session_effects` rows. Tests: `test/features/pomodoro/data/drift_session_repository_test.dart`, `test/features/pomodoro/application/session_coordinator_test.dart`.

## Implementation status (Phase 5)
No schema change (still v1, no migration). Details: `docs/MUSIC_LIBRARY.md`.
- `DriftTrackRepository` and `DriftPlaylistRepository` live in `lib/features/music/data/`.
- **Identity:** MediaStore `source_key` = `<volume lower-case>:<_ID>`, locator `content://media/<volume>/audio/media/<_ID>`. SAF `source_key` = `<authority>/<documentId>`, locator = the picker's document URI.
- **Upsert:** idempotent on `UNIQUE(source_kind, source_key)`, chunked at ≤ 500 parameters, one transaction per batch.
  - The app UUID never changes; `missing`/`denied` rows that reappear are restored.
  - `corrupt` is kept while size and modified time are unchanged.
  - Suspicious ID reuse (duration differs by more than 2 s, or unknown duration with changed size and title) marks the old row `missing`, keeps its metadata, and does not catalogue the new audio. Relinking safely would need a new column (proposal only, not approved).
- **Missing detection:** `markMissingExcept(kind, keyPrefix, seenKeys)` runs only after a complete scan of that volume, in one transaction. No track row is ever deleted by scan, import or playlist deletion.
- **Availability:** MediaStore `denied` is not persisted (app permission state); a lost SAF grant is persisted as `denied`.
- **Playlists:**
  - `name_key` = NFKC → `toUpperCase().toLowerCase()` → `ß`→`ss` → NFKC (`unorm_dart`), with a name length of 1–80 code points after trim. Uniqueness is checked inside the transaction, and the UNIQUE index is the final guard.
  - Batch add deduplicates and verifies tracks, then appends after the current maximum position.
  - Reorder and remove use the shift-by-`max+1`-then-final-positions technique.
  - Delete relies on the FK cascade for memberships, RESTRICT for tracks and SET NULL for `settings.focus_playlist_id`. The settings controller reloads afterwards so a stale ID cannot be written back.
- **Search:** `LIKE ? ESCAPE '\'` on title/artist (ASCII-only case folding, documented), `ORDER BY title COLLATE NOCASE, id` using `tracks_title_idx`.
- **Tests:** `test/features/music/data/*`, `test/features/music/application/*`.

## Implementation status (Phase 6)
No schema change (still v1, no migration). Details: `docs/MUSIC_PLAYER.md`.
- **Queue:** runtime only. Queue, position, shuffle and repeat are not persisted, and nothing is restored after process death. Persisting them would need a new table or columns, which is not proposed.
- **New read:** `TrackRepository.orderedIds({query, limit = 20000})` is a single ID-only query with the same filter and order as the song list (`ORDER BY title COLLATE NOCASE, id`, `LIKE ? ESCAPE '\'`). It snapshots the queue for a library tap.
- **Writes:**
  - `settings.music_gain` is written through `SettingsController.change` once per slider release (finite 0..1; NaN/∞ rejected by `AppSettings` validation).
  - `tracks.availability` is set to `corrupt` through the existing `setAvailability` only when the decoder rejects a file that the resolver still reports as readable. Transient failures and permission-off mark nothing.

## Implementation status (Phase 7)
No schema change (still v1, no migration, no new table or column). Details: `docs/AUDIO_INTEGRATION.md` §11.
- **`active_session.config_json` version 2** (`config_version = 2` for new sessions) adds:
  - `cueGain`: finite 0..1, captured from `settings.cue_gain` at Start;
  - `shuffleSeed`: int or null, drawn at setup when shuffle is on and the session has more than one track.

  Version 1 rows remain readable (cue gain 1, no seed). The JSON `v` must equal the column. Unknown versions are rejected as invalid, never rewritten.
- **`session_effects.playback_snapshot_json`** now holds the focus playback checkpoint, `FocusPlaybackSnapshot` v1: `{v, sessionId, entry, trackId, positionMs ≤ 24 h, userHold, systemHold, seq, atMs}`.
  - Writes (`PlaybackSnapshotRepository.writePlaybackSnapshot`) are a transactional upsert. They succeed only while the stored session is the same id and `running`/`paused`; a terminal session is never resurrected by a late write.
  - A lower `seq` never overwrites a higher one.
  - Only `playback_snapshot_json` and `updated_at_ms` are written. DND and reminder columns are never touched.
  - At session end the column is set to NULL. A row without DND or reminder obligations is deleted together with the session, as already defined in Phase 4.
  - On load, the snapshot is strictly decoded against the session id and the recomputed focus order. An invalid snapshot falls back to entry 0 with the user hold set, and nothing is guessed.
- **Settings:** `cue_enabled` and `cue_gain` are now editable (Settings → Sound) through the existing repository. They apply from the next session.
- Standalone queue state is still not persisted.
- Tests:
  - `test/features/pomodoro/data/drift_session_repository_test.dart` (group "Phase 7 playback snapshot");
  - `test/features/pomodoro/domain/pomodoro_config_test.dart` (v2 round trip, v1 legacy read, strict cases);
  - `test/core/audio/focus_queue_test.dart`.

## Implementation status (Phase 8)
No schema change (still v1, no migration, no new table or column). Details: `docs/NATIVE_FOCUS_MODE.md` §5.
- **`session_effects.dnd_cleanup_pending` / `dnd_rule_id`** are now written through `DndEffectsRepository` (`DriftSessionRepository`):
  - `markDndPending`: a transactional upsert, only while the stored session is the same id and running/paused. It runs **before** any native call.
  - `recordDndRuleId`: only while `dnd_cleanup_pending = 1`, also after the session ended. Length ≤ 256.
  - `clearDndObligation`: sets pending 0 and the rule id NULL, only after native removal or absence was verified for the exact session identity.
  - `pendingDndObligations`: rows with pending = 1 or a rule id.
- These writes never touch `playback_snapshot_json` or `reminder_cleanup_pending`. There is no INSERT OR REPLACE and no write per tick.
- The existing Phase 4 rule is kept: `clear()` refuses while an obligation exists, so the terminal record is retained and Start stays blocked until cleanup resolves. Then `SessionCoordinator.retryCleanupClear()` deletes the terminal row together with its obligation-free effects row.
- `settings.dnd_enabled` (default 0) and `keep_awake` (default 1) are captured as `dndIntent` / `keepAwakeIntent` in `config_json` at Start (unchanged fields).
- `reminder_cleanup_pending` is still unused, because boundary reminders are deferred.
- A persisted per-session user override is **not** stored, since no column exists for it. As a consequence, recovered sessions never re-acquire DND.
- Tests: `test/features/pomodoro/data/drift_session_repository_test.dart` (group "Phase 8 DND obligation") and `test/app/focus/focus_mode_coordinator_test.dart`.

## 6. Migrations / lifecycle
Use Drift schema snapshots and migration tests; no destructive fallback on upgrade. Test empty install, upgrade with fixtures, transaction rollback, concurrent start and foreign key behavior. On DB corruption provide clear recovery/reset confirmation (settings reset alone not destructive); don't silently delete playlists. Session snapshots are local operational data, not long-term history. Reset settings preserves playlists and original media. Review OS backup exclusions for DB/locators/active state; restore cannot assume URI grants survive. See Security.md.
