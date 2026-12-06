# FocusFlow — Local Music Library (Phase 5)

Status: implemented for review (2026-12-05). Unit, repository, application and widget tests all pass locally. **All native behaviour is unverified on a device**: MediaStore queries, permission dialogs, SAF grants, MediaMetadataRetriever and removable storage. No phone was connected.
Scope: discovering, cataloguing, searching and organising MP3s the user already has. Playback, background audio, cues and DND are **not** part of this phase (Phase 6–8).
Schema: unchanged `tracks`, `playlists`, `playlist_tracks`, `settings.focus_playlist_id` from `Database_local.md` §2 (v1, no migration).

## 1. Layers and public contracts

```
presentation  MusicLibraryScreen · PlaylistDetailScreen · AddTracksPage · music_sheets · FocusMusicTile (Setup)
application   LibraryController (scan/import/verify) · SongListController (search/paging)
              PlaylistCommands + playlistsProvider/playlistDetailProvider/focusMusicStatusProvider
              SourceResolver (resolve-at-play-time contract for Phase 6) · MusicRevision (change signal)
domain        Track/TrackCandidate · TrackMetadata (validation) · MediaMapping (untrusted row → candidate)
              PlaylistName (name_key) · Playlist/PlaylistSummary/PlaylistDetail/PlaylistFailure
              TrackRepository · PlaylistRepository · MediaLibraryPort · FocusMusicQuery/FocusMusicSnapshot
data          DriftTrackRepository · DriftPlaylistRepository (also FocusMusicQuery)
              AndroidMediaLibrary (MethodChannel `focusflow/media`) · UnsupportedMediaLibrary
android       MediaLibraryChannel.kt (MediaStore cursor, permission, SAF picker, checks)
```

Composition root (`lib/app/providers.dart`): `mediaLibraryProvider`, `trackRepositoryProvider`, `playlistRepositoryProvider`, `focusMusicQueryProvider`, `entityIdGeneratorProvider` (UUID v4), `wallClockMsProvider`. Other features use only these public pieces:

| Contract | Consumer | Guarantee |
|---|---|---|
| `FocusMusicQuery.snapshotFor(playlistId)` | Pomodoro `SetupController.start()` | Returns the ordered track IDs when the playlist exists and has ≥ 1 available track. Otherwise `timerOnly`. Read errors are caught by the caller and Start continues timer-only. |
| `SourceResolver.resolve(trackId)` | Phase 6 player (future) | Checks grant/permission + existence **now** and returns a `content://` URI, or throws a typed `MediaFailure` (`missing`, `denied`, `revoked`, `corrupt`, `unavailable`). Never opens or decodes audio. |
| `focusMusicStatusProvider` | Setup tile | `none / ready / empty / noPlayable`, recomputed after every catalog or settings change. |
| `MusicRevision.bump()` | Library widgets/providers | Raised only after a committed write (throttled to 1.5 s during scans, forced at the end). |

`MediaLibraryPort` (domain) is the only gateway to the platform. Its operations are `permissionStatus`, `requestPermission`, `openAppSettings`, `listVolumes`, `openVolume`, `readBatch`, `closeVolume`, `pickDocuments` and `check`. Tests use a scriptable `FakeMediaLibrary`. On iOS, desktop and web the app uses `UnsupportedMediaLibrary`, which reports `unsupported` and never pretends the library is empty.

## 2. Android permissions

| API | Permission | Manifest |
|---|---|---|
| ≥ 33 | `READ_MEDIA_AUDIO` | declared |
| ≤ 32 | `READ_EXTERNAL_STORAGE` | declared with `android:maxSdkVersion="32"` |

Not requested: `MANAGE_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES/VIDEO`, `READ_MEDIA_VISUAL_USER_SELECTED`. SAF import needs no permission. The merged debug APK (aapt2) lists `INTERNET` too. Flutter adds it to debug builds for tooling, and Phase 4 had it already. The app adds no network code.

Policy:
- Opening Music reads the permission **status** only (no dialog). Focus/Setup never prompts. A prompt happens only after the user taps Scan / Scan again / Try again.
- States: `granted`, `notGranted`, `denied`, `permanentlyDenied`, `unsupported`. "Permanently denied" means that right after a request in the same process, the system says no rationale should be shown. It is not persisted. After a restart the app shows `notGranted`, and the next Scan asks again. If Android no longer shows a dialog, the result is classified again.
- Denied: the screen says "Music access is off" and offers Try again, Open settings and Import files. It also says the timer still works. The cached catalogue stays visible.
- Revocation (status drops while the app is resumed) is detected on resume. Songs are kept, and no rows are marked missing because of a permission change.
- MediaStore `denied` is never persisted as track availability: it is a temporary state of the app, not of the file. A lost SAF grant **is** persisted as `denied`, because the user must import the file again.

## 3. MP3 candidate rules

Shared by Kotlin (query + `isMp3Candidate`) and Dart (`TrackMetadata.isMp3Candidate`, which validates every row again):
- MIME (trimmed, lower-case) is one of `audio/mpeg`, `audio/mp3`, `audio/mpeg3`, `audio/x-mpeg`, `audio/x-mp3`, `audio/x-mpeg-3`; **or**
- the display name ends in `.mp3` (any case) **and** the MIME is missing or generic (`""`, `application/octet-stream`, `audio/*`, `audio/unknown`).
- MediaStore rows are included when `IS_MUSIC != 0`, or when they are not ringtone/notification/alarm sounds. `IS_MUSIC` alone is not trusted.
- A file whose MIME says it is not an MP3 but whose name ends in `.mp3` (e.g. `audio/flac`) is rejected. This is a candidate filter, not decoding. Real playability is Phase 6.

## 4. Identity and locators

| Source | `source_key` | `locator` |
|---|---|---|
| MediaStore | `<volume lower-case>:<_ID>`, e.g. `external_primary:1234` | `content://media/<volume>/audio/media/<_ID>` |
| SAF import | `<authority>/<documentId>` (`DocumentsContract.getDocumentId`) | the document `content://` URI returned by the picker |

- `UNIQUE(source_kind, source_key)` makes repeated scans and imports idempotent. The app UUID (`tracks.id`) never changes for a key, so playlist membership survives every rescan.
- Volume names must match `^[a-z0-9_\-]{1,64}$`. Invalid names from the platform are ignored. Keys are capped at 1024 characters.
- Two files with the same name from different sources are separate tracks. Files are never merged by filename.
- No file paths (`DATA`) are read or stored. Locators are opened only through `ContentResolver`.

## 5. Metadata validation

`TrackMetadata.sanitize` applies to title, artist and album from MediaStore and from `MediaMetadataRetriever` (SAF):
- Removes C0/C1 control characters and bidi override/isolate characters (U+200E/F, U+202A–E, U+2066–9).
- Collapses whitespace and trims. Caps the value at 200 code points.
- Blank values and `<unknown>` become `null`.
- Title fallback: tag title → display name without extension → "Untitled track". Artist `null` is shown as "Unknown artist".
- Duration ≤ 0 or missing → `null`, shown as "–" and announced as "unknown length". MIME is trimmed, lower-cased and capped at 100 characters. Negative size or time → `null`.
- Tags are read only for local document providers (external storage, downloads, media). Other providers (e.g. cloud) are imported with display-name metadata only, if they grant durable read access. Virtual documents (`FLAG_VIRTUAL_DOCUMENT`) are reported as unavailable. Nothing is downloaded or opened offline to check them.
- No artwork is read or stored (no BLOBs).

## 6. Scan lifecycle and reconciliation

The scan is user-triggered (Scan/Refresh) and runs from `LibraryController.scan()`. A second tap joins the running scan (same `Future`). Import is rejected while a scan runs.

1. Check the permission status, and request it only if it is not granted.
2. `listVolumes()` and keep valid names. Known volumes that are not listed are counted as "not attached" and left untouched.
3. For each volume: `openVolume` creates a native cursor with a `CancellationSignal`, at most 4 open handles. Then `readBatch(max 250)` runs until `end`.
   - Each batch is mapped and validated in Dart, then upserted in **its own transaction** (`upsertBatch`).
   - The batch keys join the volume's *seen* set only after the commit.
   - Cancel, permission loss, a cursor exception or a stale run stops the loop before the next write, and the cursor is closed.
4. **Finalise a volume only if** its enumeration ended normally **and** `_scopeStillValid` passes. That check re-reads the permission status and confirms the volume is still listed. Then `markMissingExcept(kind: mediastore, keyPrefix: "<volume>:", seenKeys)` marks every unseen, available row **of that volume only** as `missing`, in one transaction. Rows are never deleted.
5. SAF verification: imported tracks are checked in pages of 200 through `check()`. This runs even without media permission. `available` restores the row (but never overrides `corrupt`). `missing` and lost grant (`denied`) are persisted. `unavailable` (provider offline) counts as unverified and changes nothing.
6. Result: `completed`, `partial` (some volume failed or was skipped), `cancelled`, `denied` or `failed`. Progress shows processed / added / updated / restored / marked missing / flagged / skipped and the volume counts.

Upsert rules (`DriftTrackRepository.upsertBatch`):
- New key → insert as `available` with a new UUID.
- Existing key → update metadata and `last_seen_at`. A `missing` or `denied` row becomes `available` again (counted as **restored**, same UUID).
- `corrupt` stays `corrupt` while size and modified time are unchanged.
- **Suspicious ID reuse** (`looksLikeDifferentAudio`): the duration differs by more than 2 s, or the duration is unknown and both size and title changed. The existing row is marked `missing`, its metadata is kept, and it is counted as *flagged*. The new audio under that key is **not** catalogued or linked to old playlists. This is a conservative limitation, see §11.
- A batch is deduplicated by key (last wins), the existing-row lookup is chunked (≤ 500 parameters), and mixed source kinds are rejected.

Process death mid-scan leaves the committed batches. No reconciliation has run, so no row is falsely marked missing. The next complete scan reconciles.

## 7. Manual import (SAF)

- `ACTION_OPEN_DOCUMENT`, `audio/*`, multi-select, at most 200 per pick (the rest are reported as failed).
- For each document: reject virtual documents, validate the MP3 candidate, then `takePersistableUriPermission(READ)`. The grant is verified through `persistedUriPermissions`. A provider that refuses a durable grant → `noDurableAccess`; the file is not catalogued.
- Results are upserted in one transaction. The summary shows added / already in library / not MP3 / without lasting access / online-only or unavailable / couldn't be read. Nothing is copied into app storage. A managed copy was not approved, see §11.
- Original files are opened read-only. The app never writes, renames, deletes or copies media.

## 8. Playlists

Invariants (enforced in `DriftPlaylistRepository`, each command one transaction):
- **Name:** trimmed. Length 1–80 code points. `name_key` = NFKC → `toUpperCase().toLowerCase()` → `ß`→`ss` → NFKC (package `unorm_dart`). Uniqueness is checked inside the transaction, and the `UNIQUE(name_key)` index is the final guard (it maps to `duplicateName`). Renaming to a different case of the same name is allowed.
- **Membership:** primary key `(playlist_id, track_id)`. Batch add deduplicates the input and existing members, verifies every track exists (otherwise `unknownTrack`, all rolled back), appends after the current max position and updates `updated_at`. A track can belong to many playlists.
- **Order:** positions are contiguous 0…n-1 with `UNIQUE(playlist_id, position)`. Reorder and remove shift every row to `position + max + 1`, then write the final positions. Each update must affect exactly one row. A reorder whose ID set or length differs from the stored order is rejected as `staleOrder`. The UI then reloads and shows the latest order.
- **Delete:** removes the playlist and its memberships only. `tracks` FK is `ON DELETE RESTRICT`, so songs are never deleted with a playlist. `settings.focus_playlist_id` becomes `NULL` (FK `SET NULL`), and `PlaylistCommands.delete` reloads the in-memory settings so a later save cannot write the stale ID back.
- **Summaries:** track count, available count, known total duration, unknown-duration count, `updated_at`. One aggregate query, sorted by `name COLLATE NOCASE, id`.

UI: create / rename sheets show the length and the uniqueness rule inline. The add-to-playlist sheet works from any song row and can create a new playlist. The Add songs picker disables existing members. Reordering has drag handles plus accessible **Move up / Move down** buttons; drag is not required. Delete is confirmed with non-destructive copy.

## 9. Search and sorting

- Literal substring match on title **or** artist: `LIKE ? ESCAPE '\'`, with `\`, `%` and `_` escaped. The query is trimmed, and an empty query lists everything.
- Case: SQLite `LIKE` folds **ASCII only**. "beyonce" finds "Beyoncé" only if the accent matches, and "É" vs "é" is case-sensitive. This is a documented limitation; a normalised search column would need a schema change.
- Order: `title COLLATE NOCASE, id`. This is deterministic and uses `tracks_title_idx` (asserted with `EXPLAIN QUERY PLAN` in tests).
- Offset paging, 100 rows per page, with lazy `SliverList.builder`. The next page loads when the list is within 20 rows of the end.
- 200 ms debounce. Every load carries a token, so a slower, older query never overwrites a newer result. Any catalog revision reloads the list.

## 10. Integration with Setup (Pomodoro)

- The Setup screen shows an optional **Focus music** tile. Values: "None · timer only", "X · N songs", "X is empty · starts timer-only" and "X: no available songs · starts timer-only". Empty playlists are listed but cannot be chosen.
- `SetupController.start()` asks `FocusMusicQuery` for a snapshot and passes `playlistId` + ordered `trackIds` into the immutable `SessionConfig` (existing v1 fields). An empty, missing or unplayable playlist, or a failed read, gives a timer-only config (`playlistId = null`, `trackIds = []`). Music never blocks Start.
- Later playlist edits never change a running session's snapshot.
- **Nothing plays.** The tile note says playback, cues and DND arrive later. No audio dependency (`just_audio`, `audio_service`) was added.

## 11. Phase 6 handoff (playback)

- Resolve each track with `SourceResolver.resolve` **immediately before** playing it. Never cache URIs across sessions.
- Map failures to behaviour: `missing`, `revoked` and `corrupt` are already persisted, so skip the track (bounded, T17). `denied` (MediaStore permission off) and `unavailable` are temporary: skip without persisting and explain.
- Decoder failures found while playing should call `TrackRepository.setAvailability({id: corrupt})`. A later scan only clears `corrupt` if size or modified time changed.
- The session snapshot may reference tracks that became unavailable after Start. The player must tolerate this.

## 12. Limitations and open items

1. **Device-unverified:** every Kotlin path, including API ≤ 32 vs ≥ 33 permission behaviour, removable volumes, SAF persistable grants across restart, `MediaMetadataRetriever` on real files, and cancellation latency. Phase 1 experiment 7 (MediaStore) was also NOT TESTED.
2. Suspicious ID reuse marks the old row missing but does not catalogue the new audio under the same key. Fixing this needs an approved `source_version`-style column (proposal only, no schema change made).
3. Non-ASCII case-insensitive search is not supported (SQLite `LIKE`).
4. "Permanently denied" is not remembered across restarts. After a restart the app shows "not granted" until the next Scan attempt.
5. The "Music access is off" notice appears after a scan attempt or a revocation in the same run, not on cold start when the permission was never granted (then the intro explains Scan).
6. No managed copy for providers that refuse durable grants. Those files are reported, not imported.
7. Artwork, albums/artists browsing, sorting options and duplicate detection across sources are out of scope.
8. Offset paging gets slower for very deep offsets. 10k rows measured fine on the host (see the Phase 5 report); not measured on a device.
