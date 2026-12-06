# FocusFlow — Phase 5: Local Music Library

## 1. Role, objective and scope

Act as a Senior Flutter Engineer, Android Platform Engineer, SQLite/Drift Engineer, Mobile UX Engineer and QA Engineer. Implement a reliable offline local MP3 catalog and playlist manager for FocusFlow, maintained by a solo developer. Preserve the functioning Pomodoro engine and design system. Favor pragmatic feature-first architecture, correctness, privacy, simplicity, and measurable performance over speculative abstractions.

Phase 5 delivers Android indexed MP3 discovery, manual selected-file import, metadata persistence, search, ordered playlists, library UI and optional focus playlist selection. Phase 6 owns standalone playback, media controls, seek, shuffle, repeat, queue execution, mini/full player and background media service. Phase 7 owns audio priority, real beep playback and timer/music orchestration. Phase 8 owns DND and further native focus integrations. Do not implement these future phases here. No CI/CD, GitHub Actions, backend, login, cloud sync, telemetry, streaming or monetization.

## 2. Context and prerequisites

Before editing, read CLAUDE.md, AGENTS.md, README.md, PRD.md, Architecture.md, Database_local.md, Design_System.md, DESIGN_PROMPT.md, Security.md, Testing.md, DEVELOPMENT_ROADMAP.md, IMPLEMENTATION_PROMPT.md, PHASE_04_IMPLEMENTATION_PROMPT.md, docs/TECHNICAL_FEASIBILITY.md, docs/PHASE_02_IMPLEMENTATION_REPORT.md, docs/PHASE_03_IMPLEMENTATION_REPORT.md, docs/DESIGN_SYSTEM_IMPLEMENTATION.md, docs/PHASE_04_IMPLEMENTATION_REPORT.md and docs/POMODORO_ENGINE.md where present. Locate the approved visual prototype if available. Always consult Database_local.md even for UI tasks.

Inspect actual Git status, project files, existing adapters, Drift schema/migrations, navigation, Riverpod lifecycles, settings repository, timer config snapshot, locked dependencies and tests. Do not assume previous phases passed. Record missing docs, evidence and prerequisite statuses as PASSED, FAILED, PARTIAL, BLOCKED or NOT TESTED. Review actual MediaStore, URI and decoder PoC from Phase 1; do not copy unreviewed spike code into production. If a prerequisite is missing, proceed with independent work only and report the blocked checks. Resolve discrepancies with approved docs explicitly; do not silently invent fields or requirements. Phase numbering follows DEVELOPMENT_ROADMAP.md; the later approved no-CI decision supersedes old CI references.

Before implementation, record a concise plan: current state, affected files, requirements P-04/P-05, AC04 and related AC05/AC07, risks, schema delta (if any), dependencies, batch order and tests. Request explicit approval for destructive changes, host installs, significant architecture or product deviations. Preserve unrelated changes. Do not automatically commit/push.

## 3. Feature architecture and contracts

Reuse lib/features/music/{domain,application,data,presentation} and the existing settings/Pomodoro boundaries. Adapt to actual structure rather than creating empty folders. Keep pure Dart domain models and repository contracts separate from Drift, Kotlin and widgets. Use Riverpod DI and narrow subscriptions; avoid a second state system. Keep a single library scan owner at application scope, not one scanner per screen. Dispose resources on the owning lifecycle, not on incidental screen rebuild. No direct cross-feature internal imports.

Suggested responsibilities (names illustrative): Track, Playlist, PlaylistEntry, MediaSourceIdentity, TrackAvailability; MediaLibraryPort.scan/resolve/import as defined in Architecture.md; TrackRepository and PlaylistRepository for persistence; LibraryScanCoordinator for cancellation/reconciliation; library query controller and playlist controller for presentation. Existing equivalents should be reused. Avoid one interface per trivial operation. A future playback consumer should obtain ordered stable track IDs and resolve a current authorized source at playback time, not use a cached absolute filesystem path. Provide typed denied, revoked, unsupported, missing, corrupt, busy and unexpected failures where meaningful. Document contract and test doubles. No production playback engine instance.

## 4. Android discovery and permission policy

Use official Android documentation and verify the project's actual minSdk/targetSdk, Kotlin/Gradle versions and dependency compatibility. Prefer the verified existing adapter; otherwise implement a narrow Kotlin platform adapter using ContentResolver and MediaStore.Audio.Media. Consider a maintained package only if it preserves volume identity, content URI, grant handling, cancellation, error semantics and performance requirements; document license, maintenance and alternatives. Do not add just_audio/audio_service solely for catalog development. Retain locked dependencies.

- API 33+: request READ_MEDIA_AUDIO for shared audio access when user taps Scan, not on startup.
- API <=32 where supported: READ_EXTERNAL_STORAGE with maxSdkVersion=32, only when needed. Check actual runtime rules and app-owned media exceptions.
- No MANAGE_EXTERNAL_STORAGE, WRITE_EXTERNAL_STORAGE, legacy scoped-storage bypass, microphone, image/video permission or notification permission for this feature. No permission request on Focus or startup. No unnecessary production Internet permission.
- Explain access before the OS prompt. Handle not requested, granted, denied, permanently denied (as distinguishable by verified OS/plugin behavior), revoked and unsupported. Do not loop permission dialogs or force settings. Provide retry, user-initiated open settings and manual import. Recheck on resume and before querying/resolving, catch mid-operation revocation. Keep timer functional without any media access.
- On API 29+, enumerate accessible external volume names and query each concrete volume, not only the primary or synthetic merged volume; guard newer APIs and implement the legacy supported-API strategy. Never equate an unmounted SD card with a successful empty scan. Do not assume provider queries expose all files.
- Query a narrow projection: media ID, display name, title, artist, album, duration, MIME, size, modified time and necessary source identity fields. Construct content URI from the actual collection/volume and ID. Normalize units (MediaStore modification timestamps may be seconds; schema requires ms). Close cursors/resources even on cancellation or failure. Use background native dispatcher/executor, cancellation signal where supported and bounded transport batches; no huge method-channel response or file IO on UI thread.
- MVP is MP3. Filter using supported MIME and case-insensitive filename suffix with documented handling of missing/generic metadata. Treat MIME/extension as candidates, not proof of decodability. Do not rely solely on IS_MUSIC because valid MP3 may be categorized differently; explain the scan scope in UI. Exclude unsupported/non-accessible entries gracefully. Do not crawl arbitrary directories, private apps or unindexed storage. Do not auto-copy all discovered music.
- No broad file read per row, no per-track artwork extraction in the discovery loop, no automatic cloud download. Use optional lightweight artwork placeholders; lazy bounded cache only if needed and approved. Do not claim available means decoder-tested.

## 5. Manual import and source resolution

Implement explicit read-only ACTION_OPEN_DOCUMENT selection (multi-select where supported) via Storage Access Framework, using audio filters and validating returned candidates for MP3. Handle cancellation, repeated import, mixed invalid results, absent metadata and partial failures. Treat external URIs/metadata as untrusted. Take only the read grant returned by the provider using takePersistableUriPermission when supported; handle grant failure without crashing. Verify grant/access after restart and on resolution. Do not assume a saved content URI equals a persisted grant. A temporary grant alone is not a durable import: offer an explicit managed copy with storage disclosure if implemented/approved, or report that durable access is unavailable; do not silently copy or retain a broken available record. Release grants when truly no longer referenced, without breaking playlists or sessions.

Use existing source_kind values mediastore, saf, ios_bookmark, managed_import as specified. For Android MVP use MediaStore and SAF; iOS unsupported discovery returns explicit capability state, future selected-file adapter only if actually verified and within approved scope. No host macOS/iOS tooling installation. Cloud-only provider documents that cannot be opened offline must be reported as unavailable; do not fetch them automatically. Provider failures are not proof of corrupt MP3. If managed import is approved, validate relative path containment and free space, use bounded streaming and atomic finalization; cleanup only app-owned temporary files on failure. Never modify or delete original media.

Provide resolve operation returning authorized current URI/descriptor or typed failure. Verify URI compatibility using Phase 1 evidence or a narrowly isolated diagnostic fixture if necessary. Full decoder validation and bounded playback skipping are Phase 6; do not promise all indexed files are playable. Handle known corrupt metadata and invalid sources now, distinguish unknown duration from zero. No custom decoder, full-file hashing or transcoding as default.

## 6. Metadata, identity and local persistence

Database_local.md is authoritative. Inspect actual schema and generated Drift migrations before changes. Phase 2 may already contain these tables; reuse them. No redundant music database. Keep UUID app IDs, integer milliseconds for timestamps/durations and stable normalized source identity. Existing schema:

| Table | Responsibility |
|---|---|
| tracks | id; source_kind/source_key; locator; title/artist/album; duration_ms; mime_type; size_bytes; modified_at_ms; availability; last_seen_at_ms |
| playlists | id; name; unique name_key; created_at_ms; updated_at_ms |
| playlist_tracks | playlist_id; track_id; position; added_at_ms |
| settings | nullable focus_playlist_id referencing playlists ON DELETE SET NULL |

Preserve UNIQUE(source_kind,source_key), title NOCASE/id index, availability index, playlist_tracks track index, playlist name uniqueness, composite membership PK, unique playlist/position and foreign key behavior. Do not store MP3 binaries or artwork blobs. Do not add schema merely for static options, scan progress or speculative player history. Any required schema change must update Database_local.md, generated schema snapshots and migration tests together; no destructive reset.

MediaStore source_key = canonical volume + media ID, locator = content URI. SAF identity = normalized provider/document identity, not filename. An app Track.id remains unchanged across rescans of a verified same identity. Batch upsert updates metadata/last_seen/availability while preserving ID and playlist relationships; avoid INSERT OR REPLACE that deletes/reinserts FK-linked rows. Two different sources can legitimately contain same-named files; do not dedupe by filename, title or size alone. Repeated import of same identity is idempotent. Cross-source dedupe is optional only with verified identity, not default. On suspicious ID reuse (e.g. MediaStore version changed and metadata incompatible), do not silently repoint playlists to different audio; flag for review/relink, reconcile using conservative verified evidence. An updated title alone does not prove replacement. Use MediaStore version/generation only where supported and with documented semantics; version is opaque. If durable version/relink metadata requires a new field, request/reconcile schema change rather than invent one.

Sanitize external display strings, bound lengths and metadata reads, title fallback to display filename (safe fallback if absent), artist UI fallback Unknown artist, duration nullable, no fabricated metadata. Do not expose local paths, URI, filename, source_key or raw metadata in logs. Preserve user-visible records for unavailable tracks; do not prune silently. Track availability states: available, missing, denied, corrupt. Distinguish transient scan errors and unmounted sources in scan/UI status from confirmed missing; use conservative unavailable presentation if access cannot be verified, without inventing persistent states. Revalidate a resolved source at time of access. No automatic relink by name. Explicit reselect/relink recovery for unavailable entries if supported: verify source, keep playlist membership/order atomically; handle conflicts with an already-cataloged source without silent merges; otherwise document a safe manual add/remove fallback.

## 7. Scan lifecycle and reconciliation

User-triggered initial Scan and Refresh; no permission prompts or bulk rescans during application bootstrap, build, every route open or every lifecycle callback. Load cached catalog quickly. Scan state: idle, scanning, completed, partial, cancelled, denied, failed (application state, not new DB columns). Support progress counts, unknown total/indeterminate indicator, processed/added/updated/unavailable counts where meaningful; no misleading percent. Single in-flight scan; double tap coalesces or rejects cleanly. Use scan run token, cancel signal, bounded queues/batches and stale callback rejection. Serialize overlapping mutations as necessary; do not allow an old cancelled scan to overwrite newer results. Ensure cancel/failure does not leave scanner permanently busy.

Process native query and metadata off the UI thread; batch parameterized upserts using Drift worker/background isolate support. Start with bounded batches around 200–500 records, tune from actual measurements. No transaction across the full lifetime of native scan, no one transaction or provider query per row. Keep UI responsive and publish aggregate progress at a reasonable cadence rather than per item. Use a run-scoped set or DB staging mechanism for seen identities, bounded for expected library sizes. If staging persists, document migration/cleanup; prefer simple in-memory identity set for 10k fixture until evidence requires more.

Correctness algorithm per source/volume:
1. Snapshot the intended scan scope and authorization; assign run ID.
2. Query and process rows in bounded batches. Track seen identities only for trustworthy rows; distinguish malformed metadata from inaccessible/unknown identity. Preserve current IDs and playlist references.
3. If cancellation, permission loss, cursor failure, unmount, incomplete enumeration or ambiguous scope change occurs, mark run/scope partial or failed. Retain committed upserts and existing unseen records; never finalize missing for this incomplete scope.
4. Only after successful complete authoritative enumeration, verify scope and authorization still valid. Perform scoped missing reconciliation atomically against the seen identities using parameterized batching/staging, not a giant NOT IN list exceeding SQLite parameter limits. Limit to the matching source_kind/volume and records belonging to the scan's approved scope; never affect SAF entries during MediaStore scan or unrelated volumes. Guard against concurrent imports/relinks/new entries and late callbacks. If concurrent provider changes make completeness uncertain, defer marking missing until a verified rescan. A successful zero-row scan may mark previously indexed rows missing for that scope only when access/completeness is established.
5. Preserve missing records and playlist references. Restore availability on verified reappearance. Publish result, release resources, clear run state.

Do not compare last_seen_at_ms alone as a scan-completeness guarantee; clock changes, partial runs and concurrent import can make it unsafe. Test actual cancellation after one committed batch, finalization transaction failure, process death midscan and permission change immediately before finalization. Reopen safely; prior partial upserts are acceptable, false mass deletion is not. Do not introduce background services or scheduled scans in Phase 5.

## 8. Search, sorting and scalability

Library queries must use parameter binding; never interpolate raw user search text into SQL. Define documented literal substring or prefix semantics for title and artist (album optional); escape LIKE %, _ and escape character for literal search. Default title sort case-insensitive with stable id tie-breaker, as specified. SQLite NOCASE is ASCII-oriented; explicitly document multilingual behavior and verify Unicode playlist normalization independently. Do not claim a regular B-tree accelerates arbitrary leading-wildcard substring search. Inspect EXPLAIN QUERY PLAN for representative queries and benchmark first; only propose FTS or additional index/migration if 10k target actually requires it. Avoid N+1 queries for playlists, counts and duration. Use one aggregate/join or batched query as appropriate; count distinct correctly; handle unknown durations and unavailable tracks visibly.

Use lazily built rows, stable keys and bounded paged queries when useful (e.g. 50–100 records/page); deterministic order and reset/invalidate pages on query or catalog change. Offset pagination acceptable for MVP if measured adequate and refreshed consistently; keyset only when needed. Debounce search around 200ms, discard stale results using revision/query token. Avoid loading artwork or probing files for every rendered row. UI must stay interactive while scanning. No per-frame queries or broad provider subscriptions.

## 9. Playlist management and selection

Implement create, rename, delete with confirmation, add multiple tracks, remove track membership, reorder and view detail. Trim names, require 1–80 characters, enforce documented Unicode-normalized case-folded name_key consistently in Dart (define length metric and normalization behavior, reuse vetted support if needed). DB UNIQUE is the final concurrent safety guard; map constraint errors to actionable messages. Do not rely on SQLite NOCASE alone for Unicode uniqueness. Preserve existing data when updating normalization; reconcile conflicts before any migration. Empty playlists allowed; track appears at most once per playlist; same track may belong to multiple playlists.

Use transactions for batch adds, reorders, removals, delete and updated_at_ms. Deduplicate existing members. Final position sequence is contiguous 0..n-1. For reorder, verify complete current membership and requested order, reject stale/invalid order (or reconcile explicitly), move affected rows to temporary unique nonnegative positions above current maximum using safe bounds, then assign final positions within one transaction. Avoid transient UNIQUE collisions or negative CHECK violations. For removal compact remaining positions safely. Rollback entire change on failure; do not publish success prematurely. Repeated/parallel commands must not corrupt ordering or duplicate entries. Preserve focus settings behavior: ON DELETE SET NULL only for selected playlist; active session immutable config is not rewritten. Playlist deletion cascades membership only; tracks remain; no source file delete/update permission. Confirm with copy that explains only playlist removed. Removing a song from a playlist never deletes it from library/storage. No global track deletion UI required.

Connect optional playlist selector in Pomodoro Setup via public repository/query contract and existing settings.focus_playlist_id; preserve timer-only None default. Show selected playlist, empty or unavailable state and allow timer start without music even when permission denied. Integrate with existing Phase 4 immutable config snapshot contract; snapshot ordered stable track IDs at successful session start as documented, do not resolve all media or initialize player. Verify actual Phase 4 snapshot schema before modifying; if an approved change is needed, update schema version/docs/tests and preserve recovery compatibility. Do not mutate running/paused session config when playlist changes. Respect active focus navigation guard; do not introduce playlist browsing while active. No fake playback or non-functional play action. Phase 6/7 will consume these contracts.

## 10. Presentation and accessibility

Reuse Phase 3 themes/components and existing routing. Portrait-preferred Music Library with Songs/Playlists tabs, Scan/Refresh and Import actions, search field, lazy list of title/artist/duration, optional lightweight artwork placeholder, per-track add-to-playlist action. Provide clear first-use explanation, permission denied/revoked, empty catalog, no search results, scanning/progress/cancel, partial result, error/retry, unavailable track status. Keep cached content visible with appropriate status during refresh or denial; never imply unavailable files are playable. No autoplay on scan/import/select. Hide or explicitly disable unimplemented player controls with understandable explanation; no fake playback progress or mini-player state.

Playlists list with name/count/known duration; detail view with ordered track rows, add picker, rename, remove, reorder, delete confirmation and empty state. Preserve relevant navigation/search/scroll state. Drag reorder must have accessible move up/down alternative. Long text, 48dp touch targets, semantics, text scaling up to ~200%, reduced motion, contrast and all five themes. Avoid color-only status. Use native Flutter, no WebView, no duplicate per-theme screens. Setup selector optional and nonblocking. English MVP UI consistent with approved prototype. Do not redesign unrelated screens. Update design docs only for approved deviations.

## 11. Performance and security gates

Use existing Docker-first workflow, no new host runtime or privileged containers. Prefer physical Android for native tests and profile mode. Test 0, 1, 1000, 10000 catalog rows; benchmark repeated scan/import, large library scrolling, search and playlist operations. Synthetic row fixtures test repository/rendering, not actual 10k native file discovery; report distinction. Use original/appropriately licensed synthetic audio fixtures for real media tests, never personal music or copyrighted sample libraries committed to repo. Record device/OS/refresh rate, build mode/hash, fixture size, trace and 3 repeated runs where available. Proposed targets from Testing.md: UI and raster p95 <=16.7ms each on 60Hz reference, <1% over-budget frames in defined interactions; search p95 <=250ms after debounce on 10k records; scan asynchronous/cancellable without ANR or unbounded memory. Separate native scan time, DB time, search latency and UI frame timings. Phase 9 owns full audio-playing scroll and release profiling. Do not claim 60fps from debug/emulator or untested targets. Tune only after measurement; no universal performance guarantee.

Apply Security.md: minimal manifest permissions, no broad storage, private DB, URI grant validation, no arbitrary path access, bounded metadata/artwork, parameterized queries, no file modification, no upload/network analytics. Inspect merged manifests, logs and backup policy for nonportable locators/grants; exclude as approved. Never log filenames, URI, source_key or raw artist/title/album, even in failure diagnostics; use redacted counters/error categories. Validate malformed external metadata, oversized input, permission denial, cancellation and native resource closure. No secrets, ADB keys or user data in Git. Document dependency licenses and actual security checks.

## 12. Local testing and acceptance matrix

Use actual commands from Phase 2; local Docker format/analyze/test, code generation only when required, debug APK build at meaningful checkpoints, physical device integration separately. No CI. Run existing Pomodoro and theme regression tests. Deterministic fake MediaLibraryPort, fake clock where needed, in-memory Drift, controlled async completions and small fixtures. Never modify personal media or production DB for tests.

| Case | Required evidence / expected outcome |
|---|---|
| T14 permission | API <=32 and 33+ where available; grant/deny/revoke/settings retry; SAF works independently; timer unaffected |
| T15 scan scale | 0/1/1000/10000 rows; responsive/cancellable; report synthetic vs actual native |
| T15 repeat | Stable UUID and no duplicates across repeated scans/imports |
| T15 partial | Midscan exception, cancellation, process death, permission loss; unseen rows preserved |
| T15 volumes | Primary success + secondary fail/unmount; reconcile only primary; SAF untouched |
| T15 identity | Same filename different sources retained; same source metadata update preserves membership; suspicious ID reuse not silently relinked |
| T15 restore | Missing file reappears with verified identity; availability restored |
| T16 names | Empty/long/Unicode/case-folded duplicate names and concurrent insert conflict |
| T16 membership | Batch add duplicates idempotent, multi-playlist membership, empty playlist |
| T16 ordering | Reorder first/last, delete middle, concurrent/stale order, unique collision avoidance, rollback |
| T16 deletion | Delete playlist only, selected ID null, original audio unchanged, other playlists preserved |
| T17 resolution | Missing/revoked/invalid URI, corrupt candidate, no durable grant; safe typed failures; full playback skip remains Phase 6 |
| T28 migration | Fresh install/upgrade fixtures, schema constraints and preservation, failed commit rollback |
| Search | Empty query, wildcard literal, Unicode, rapid typing/stale result, 10k target and query plans |
| UI | Loading/denied/empty/partial/error, cancel, accessible reorder, all themes, small/large text |
| Timer integration | None/empty/unavailable playlist does not block timer; config snapshot immutable; no autoplay |
| Privacy | Manifest, log redaction, no original source mutation; verify fixtures unchanged |

Test widget and native behaviors separately; real SAF grants across process restart and real MediaStore permissions require device/emulator evidence. Report missing API levels, hardware and decoder checks as NOT TESTED/BLOCKED, not passed. Do not mark full AC04 or T17 playback complete before Phase 6. Capture actual command, exit status, output summary and evidence; don't hide lint/test failures. Preserve app behavior from phases 2–4.

## 13. Execution batches and definition of done

Batch 1: prerequisite audit, contract and permission strategy, review Phase 1 evidence. Batch 2: domain/repository implementation, schema verification, tests for identity/transactions. Batch 3: Android MediaStore/SAF adapters and permission UI, device smoke test. Batch 4: cancellable scan coordinator and scope-safe reconciliation, concurrency/partial tests. Batch 5: searchable library, playlist CRUD/detail/reorder, setup selection, accessibility. Batch 6: local regression, build, device tests, profiling, security and documentation. Verify relevant checks after each batch; avoid unrelated refactors.

Definition of done:
- [ ] MediaStore scans authorized indexed MP3s on supported Android and manual import has durable-access handling.
- [ ] Permission denial/revocation is nonblocking for timer and explains fallback.
- [ ] Repeated scans preserve stable IDs and playlists, partial/cancelled/failed scan never falsely marks unseen records missing.
- [ ] Missing/denied/corrupt states handled; removable storage and suspicious ID reuse handled conservatively.
- [ ] Tracks/playlist schema and constraints match approved docs; no original media mutation or audio BLOBs.
- [ ] Search, sorting, playlist create/rename/delete/add/remove/reorder function and persist across restart.
- [ ] Playlist operations transactional, contiguous positions and name/membership uniqueness enforced.
- [ ] Optional focus playlist selection works without altering active session; timer-only flow works.
- [ ] All five themes, relevant UI states and accessibility verified where available.
- [ ] Local unit/repository/widget tests, analysis and debug APK build succeed; actual device/performance status recorded.
- [ ] No unnecessary permission, telemetry, production playback engine or CI introduced.
- [ ] Reports include blockers, failures, performance evidence and reviewed decisions.

Do not declare phase complete if mandatory criteria are failed/unverified; distinguish partial delivery from complete. Phase 5 is not full playback acceptance. Preserve explicit future-phase checks.

## 14. Deliverables and final instruction

Implement the scoped feature and create docs/MUSIC_LIBRARY.md (public contracts, native permissions, MP3 candidate rules, URI identity, metadata, reconciliation algorithm, playlist invariants, search semantics, integration with setup, future playback handoff, limitations) and docs/PHASE_05_IMPLEMENTATION_REPORT.md (prerequisite review, files changed, versions/dependency justification, decisions, schema/migrations, test results by ID, local commands/exit results, device/API matrix, benchmark evidence, security/accessibility checks, blockers, technical debt, checklist and recommended next phase). Update README/Architecture/Database_local/Testing/Design_System/Security only where verified approved changes require it. Keep CLAUDE.md and AGENTS.md canonical; use relevant agent roles or report unavailable agents and perform reviews directly. Preserve historical reports.

Official reference starting points (verify current behavior against target SDK and package versions):
- https://developer.android.com/training/data-storage/shared/media
- https://developer.android.com/training/data-storage/shared/documents-files
- https://developer.android.com/reference/android/provider/MediaStore
- https://developer.android.com/reference/android/provider/MediaStore.Audio.AudioColumns
- https://developer.android.com/reference/android/content/Intent#ACTION_OPEN_DOCUMENT

Never fabricate tests, performance or implementation status. Do not install unrelated SDKs, automatically commit/push, overwrite unrelated code or silently modify approved requirements. Do not introduce playback, DND, real cue audio or CI/CD. Prioritize reliable data and original file safety before convenience features. Complete Phase 5 only, run available local verification and produce the reports. Stop before Phase 6 — Standalone Music Player until the results are reviewed.
