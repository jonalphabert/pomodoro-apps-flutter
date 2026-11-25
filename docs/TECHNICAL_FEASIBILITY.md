# FocusFlow — Phase 1 Technical Feasibility

Date: 2026-11-25 · Author: Claude Code (agent) for the solo developer · Status: **for review**

Scope: validate the toolchain and platform risks before production work, using isolated proof-of-concept (POC) code in `poc/feasibility_app/`. Nothing here is production code. Every result below is either backed by a command that was actually run (output quoted) or explicitly marked **NOT TESTED / BLOCKED**.

## 1. Summary

| # | Experiment | Result | Evidence / reason |
|---|---|---|---|
| 1 | Repository + host inspection | PASSED | §2.1 |
| 2 | Compatible Flutter/Dart/SDK/JDK/Gradle versions | PASSED | §2.2, `flutter doctor -v`, template build files |
| 3 | Isolated Docker dev environment | PASSED | image `focusflow-dev:flutter-3.50.1` built; non-root, no privileged, no socket |
| 4 | Minimal Flutter POC app | PASSED | `flutter analyze` 0 issues, `flutter test` 11/11 |
| 5a | Debug APK compilation in Docker | PASSED | `BUILD_EXIT=0`, 164 MB `app-debug.apk` |
| 5b | Physical Android device connectivity | **BLOCKED** | no phone connected (`adb devices` empty, no USB Android device on host) |
| 5c | Wireless ADB from container | NOT TESTED | network path proven (container → LAN TCP OK); pairing needs a phone |
| 6 | Emulator feasibility | FAILED in Docker → fallback defined | `/dev/kvm` does not exist in the Docker Desktop VM |
| 7 | MediaStore scan + local MP3 playback | NOT TESTED (implemented, compiles) | needs device + test MP3s |
| 8 | Audio interruption + cue priority | PARTIAL | cue timing logic unit-tested; real audio overlap/latency needs device |
| 9 | Deadline timer across lifecycle | PARTIAL | engine passes deterministic tests (T03–T05, T07, T09, T10, T12); device sleep/background not run |
| 10 | DND permission, app-owned rule, cleanup | NOT TESTED (implemented, compiles) | needs device (special access is granted in system Settings) |
| 11 | Portrait/landscape orientation | NOT TESTED (implemented, compiles) | OS orientation behaviour needs device; 200% text widget test passes for POC home |

**Feasibility verdict:** the Docker-first toolchain is viable for format/analyze/test/APK builds on this Windows host. No blocker prevents Phase 2 (foundation). Device-dependent experiments 5b/5c/7/8/9/10/11 are ready to run, and **must be executed on a physical Android phone before Phase 5 (music), Phase 7 (audio integration) and Phase 8 (DND)**.

## 2. Environment and versions

### 2.1 Host (inspected)
- Windows 11 Home 10.0.26300; repository at `d:\pomodoro-app` — **not a git repository** (no `git status` possible; recommend `git init` before Phase 2 commits).
- Docker Desktop 4.99.0, Engine 29.9.3, WSL2 kernel 6.18.58.1, 22 CPUs, **7.5 GiB memory** for the Docker VM.
- No host Flutter, Dart, Java or ADB (kept that way: nothing was installed on the host).
- `DEVELOPMENT_ROADMAP.md` referenced by the task **does not exist**; `TRACKER.md` holds the phase list (Phase 1 = Technical Feasibility).

### 2.2 Toolchain (verified inside the container)
| Component | Version | Source of truth |
|---|---|---|
| Flutter | 3.50.1 stable (rev ae9b586f34, 2026-11-18) | `releases_linux.json` (sha256 verified in Dockerfile), `flutter doctor -v` |
| Dart | 3.14.0 | `flutter doctor -v` |
| JDK | Eclipse Temurin 21.0.13.1+2 (base image pinned by digest) | `java -version` |
| Android cmdline-tools | build 16111833 (reports "23.0.0"; sdkmanager 1.1.16919734 "Android CLI") | sha1 verified |
| Platform-tools / adb | 37.0.3 (adb 1.0.41) | `adb version` |
| Android Gradle Plugin | 9.3.1 | Flutter 3.50.1 template `settings.gradle.kts` |
| Kotlin Gradle plugin | 2.4.20 | template |
| Gradle | 9.5.0 | template wrapper |
| compileSdk / targetSdk | 36 / 36 | `FlutterExtension.kt` |
| minSdk | Flutter default 24; **POC set to 26** (Architecture.md §1) | `app/build.gradle.kts` |
| NDK | 28.2.13676358 (auto-installed by AGP) | build log |
| Build-tools / platforms | 36.0.0 / android-36 + android-35 (35 requested by plugins) | build log, `sdkmanager --list_installed` |
| CMake | 3.22.1 (auto-installed) | build log |
| Java bytecode target | 17 (template), running on JDK 21 | template |
| POC packages | just_audio 0.10.6, audio_session 0.2.4 (MIT), material_ui 1.11.1 (BSD-3, flutter.dev) | pub.dev API, `pubspec.lock` |

### 2.3 Findings that change assumptions in the specs
1. **`package:flutter/material.dart` is deprecated** since Flutter 3.47 ("Use package:material_ui/material_ui.dart instead"). The 3.50 template depends on `material_ui`. All UI code must import `package:material_ui/material_ui.dart`; otherwise `flutter analyze` reports deprecations and fails.
2. **`sdkmanager` is deprecated** in favour of the new "Android CLI" (`android sdk …`) bundled in cmdline-tools 16111833; it prints a metrics-collection notice. `sdkmanager` still works; a `--no-metrics` flag exists. Follow-up: evaluate opting out of Android CLI metrics in the image.
3. **Template Gradle heap `-Xmx8G` exceeds the 7.5 GiB Docker VM.** Lowered to `-Xmx3G`; the build peaked at about 4.3 GiB container memory and succeeded.
4. AGP auto-installs missing SDK packages (NDK about 1 GB, CMake, platforms) at build time. In an ephemeral container these are lost, so they are now pinned in the image (`ANDROID_PACKAGES`).
5. `build_runner` 2.17 removed `--delete-conflicting-outputs` (ignored with a warning). README/Testing command must drop it.
6. Riverpod 3 moved `Override` to `package:flutter_riverpod/misc.dart` and enables automatic provider retry by default (relevant to Phase 2 error handling).

## 3. Docker environment (experiment 3)

Files: `docker/Dockerfile`, `docker/.dockerignore`, `compose.yaml`, `scripts/{bootstrap,check,build,device}.sh`.

- Base `eclipse-temurin:21-jdk-noble@sha256:dc333cda…`; Flutter archive sha256-verified; cmdline-tools sha1-verified (Google publishes SHA-1 only).
- Non-root user `dev` (uid 1000). `cap_drop: ALL`, `no-new-privileges`, **no privileged mode, no Docker socket, no published ports**.
- Named volumes: `pub-cache`, `gradle-cache`, `adb-keys` (ADB RSA keys stay out of image and repo).
- Android SDK licenses are accepted only when the developer passes `ACCEPT_ANDROID_SDK_LICENSES=yes` (the owner approved this in this session).
- Build-context is `docker/` only, so source and media are never sent to the daemon.

Issues found and fixed during the phase (honest log):
- First build: `curl: (18) Transferred a partial file` after 605 s on the 1.4 GB Flutter archive. Added `--retry 8 --retry-all-errors -C -`; the second build downloaded it in 955 s.
- The SDK step ended with `&& flutter doctor -v || true`, which **masked failures**. Split into its own layer that fails unless the Android toolchain is green.

Commands actually run:
```sh
ACCEPT_ANDROID_SDK_LICENSES=yes docker compose build --progress=plain dev   # EXIT=0
docker compose run --rm -T -w /workspace/poc/feasibility_app dev flutter pub get   # 63 deps
docker compose run --rm -T -w /workspace/poc/feasibility_app dev dart run tool/gen_cue_wav.dart
docker compose run --rm -T -w /workspace/poc/feasibility_app dev flutter analyze   # No issues found
docker compose run --rm -T -w /workspace/poc/feasibility_app dev flutter test      # +11: All tests passed!
docker compose run --rm -T -w /workspace/poc/feasibility_app dev flutter build apk --debug
#   Running Gradle task 'assembleDebug'... 1771.7s
#   ✓ Built build/app/outputs/flutter-apk/app-debug.apk   (163,961,110 bytes)
#   sha256 1f769ba923ea7650feb72f0d3b994baf09fe0b834dc6f3c93d4d8f2b16b85c11
```
The 1,774 s first build is dominated by one-time downloads (Gradle 9.5 distribution, AGP, NDK, CMake) on a slow link. Incremental build time was not measured in Phase 1.

Windows note: the repo is bind-mounted from `D:` (Docker Desktop file sharing). It works; if I/O becomes a bottleneck, move the checkout into the WSL filesystem (Architecture.md §7).

## 4. Device connectivity and emulator (experiments 5, 6)

Observed:
```
adb devices -l        → "List of devices attached" (empty)
Host PnP devices      → no Android/ADB/MTP device present
Container → 192.168.18.1:80 (host Wi-Fi gateway) → TCP reachable
docker run --device /dev/kvm …  → "error gathering device information … /dev/kvm: no such file or directory"
```

- **Physical device: BLOCKED.** No phone available in this session.
- **Wireless ADB: feasible by design, not verified.** Containers on Docker Desktop reach the LAN via NAT, so `adb pair`/`adb connect` can dial out to the phone without publishing any port. Procedure in `scripts/device.sh` (pair → connect → `flutter run`; keys persist in the `adb-keys` volume; disable Wireless debugging afterwards).
- **Emulator in Docker: not feasible on this host** (no `/dev/kvm` in the Docker Desktop VM; software emulation is unusable for audio/timing).

Fallback strategy (in priority order):
1. Docker tooling + physical Android 11+ phone via wireless ADB (primary path; required anyway for audio, DND, permissions and performance).
2. If container pairing fails: install the debug APK on the phone manually (`adb install` via a temporary host platform-tools, or file transfer). Installing host tools needs owner approval.
3. Native Windows Android Emulator (Android Studio, WHPX) for functional UI checks only. Host install needs owner approval; never use it for performance, audio or DND claims.
4. Remote Linux host with KVM for an emulator container (optional, CI-like; not needed now).

## 5. Platform experiments (code implemented, device runs pending)

All POC code lives in `poc/feasibility_app`. Kotlin adapters: `android/app/src/main/kotlin/dev/focusflow/focusflow_poc/MainActivity.kt` (channels `focusflow.poc/clock|media|dnd`). Every screen has an evidence log (copy button; logcat lines prefixed `FFPOC`). Logs carry counts, ids and timings only, never titles, filenames or URIs (Security.md).

### 5.1 MediaStore scan + MP3 playback (exp. 7) — NOT TESTED
Implementation: runtime permission `READ_MEDIA_AUDIO` (API 33+) / `READ_EXTERNAL_STORAGE maxSdkVersion=32`, requested only on button tap. `MediaStore.Audio.Media` query on a background executor per external volume (`getExternalVolumeNames`, API 29+), filter `IS_MUSIC != 0 AND MIME_TYPE = 'audio/mpeg'`, sort `TITLE COLLATE NOCASE, _ID`, content URIs by volume and id, `sourceKey = volume:id` (matches Database_local §4). Playback: `just_audio` `AudioSource.uri(content://…)`; load errors are caught and logged by type.
Device protocol: grant/deny/"don't ask again" paths; scan with 0 / few / many MP3s; check `uniqueKeys == count`; play, seek; delete a file then play (no crash).

### 5.2 Cue priority and interruptions (exp. 8) — PARTIAL
Implementation: one music player plus one preloaded cue player (`assets/audio/cue_880hz_120ms.wav`, an original 880 Hz/120 ms sine generated by `tool/gen_cue_wav.dart`, no third-party audio). "Cue priority test" runs a 6 s focus plus 6 s break through the deadline engine: `await music.pause()` before the first cue (logs pause latency), one cue per token, an `OVERLAP` log line if music is still playing, music stays paused through the break. `audio_session` configured as music; interruption → pause, no auto-resume; `becomingNoisy` (headset unplug) → pause.
Verified: cue token logic (exactly one cue per 5…1 s, no historical cue after jumps) via unit tests.
Not verified: real pause latency, audible overlap, cue latency (target < 250 ms), calls, other-app focus, headset. Open question to measure: whether the cue player's own audio-focus request disturbs the paused music session, and which `AudioAttributes` usage the cue should use under DND.

### 5.3 Deadline timer and lifecycle (exp. 9) — PARTIAL
Engine `lib/engine/deadline_timer.dart` (pure Dart): monotonic deadline, `remaining = ceil((deadline-now)/1s)` clamped ≥ 0, phase reconciliation chained from the original deadline, cue marker reset per phase and recorded before emit, exact pause remainder, idempotent start.

Tests run (`flutter test`, all passed):
```
plan includes final break; 2 x 25/5 totals 60 min
T03 start is idempotent
T04 F1 B1 F2 B2 then completed, never negative
T07 exactly one cue for each of 5..1 per phase, cue at 24:55   (also 29:55, 54:55, 59:55)
T10 scheduler jump 6s -> 2s emits only the 2s cue
T10 late callback across several phases: bounded, no historical cue
T05 pause at 12.3s remaining, 10 min later resume: exact remainder
T09 pause at 3s, resume: 3s not replayed, next cue is 2s
T12 timer depends only on injected monotonic instants
```
Clock design under test: `MonoClock` anchors on Android `SystemClock.elapsedRealtime()` (includes deep sleep) and interpolates with a Dart `Stopwatch`, re-anchoring on every `resumed` and logging `gapMs` (Stopwatch vs elapsedRealtime). **Hypothesis to confirm on device:** Dart `Stopwatch` does not advance during device suspend, so it must not be the sole time source. Device protocol: start 20 s/10 s ×2, lock the screen 2 min, reopen; check that phase and remaining match a reference stopwatch and read `gapMs`.

### 5.4 DND (exp. 10) — NOT TESTED
Implementation: `ACCESS_NOTIFICATION_POLICY`; access screen via `ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS`; re-check on resume. API ≥ 29: one app-owned `AutomaticZenRule` ("FocusFlow session", `INTERRUPTION_FILTER_PRIORITY`, `ZenPolicy` allowing alarms and media, other categories inherit the user's settings). API ≥ 35 uses `AutomaticZenRule.Builder` + `TYPE_OTHER` and `Condition(..., SOURCE_USER_ACTION)`. The rule id and `cleanupPending` are persisted **before** activation; deactivation only sets **owned** rules to `STATE_FALSE` (never `setInterruptionFilter(ALL)`); reconcile enumerates `getAutomaticZenRules()` (caller-owned only) and also cleans orphans from the add→persist crash gap. API < 29 → `manual_fallback`.
Device protocol (T22/T23): denied → timer unaffected; grant → activate → system DND on; user turns DND off manually → app does not re-enable; force-stop while active → relaunch → Reconcile clears it; pre-existing user DND stays untouched.

### 5.5 Orientation (exp. 11) — NOT TESTED
Implementation: app portrait-preferred; "desk clock" route requests `landscapeLeft + landscapeRight` and restores `portraitUp` in `dispose`; logs whether the OS granted landscape plus size, `shortestSide` and `viewPadding`. Layout follows prototype v0.2: land (w > h, w < 1000) / split (w ≥ 1000) / scrollable portrait fallback; countdown with tabular figures, sized 64–160, not text-scaled.
Expected platform limit to verify: on Android 16+ (API 36 target) orientation requests are ignored on large screens (sw ≥ 600 dp), so the portrait fallback is mandatory there.

## 6. Technical limitations
- Real audio behaviour, timing accuracy, DND semantics, permissions and orientation can only be proven on hardware. No 60 fps or latency claim is made.
- Background execution: the POC has no foreground media service (`audio_service` not added), so background cue/boundary behaviour is not assessed yet (PRD §5 treats it as best-effort).
- iOS: not assessable on this host (no macOS/Xcode). Report iOS as unverified.
- Docker Desktop VM memory (7.5 GiB) constrains parallel Gradle work; run one build at a time.
- Debug APK is 164 MB (all ABIs, debug); size is not indicative of release.

## 7. Blockers
| Blocker | Impact | Unblock |
|---|---|---|
| No physical Android phone in the session | exp. 5b/5c/7/8/9-device/10/11 unverified | Developer connects an Android 11+ phone via wireless debugging and runs the protocols in §5 (`scripts/device.sh`) |
| Repo is not a git repository | cannot protect or diff changes; lockfile and generated-code policy unenforceable | `git init` (owner action) |
| Production applicationId not decided | POC uses `dev.focusflow.focusflow_poc` | Owner decision before release work |

## 8. Architecture decisions confirmed or proposed
1. **Docker for build/test, physical device for execution** (ADR-04 in Architecture.md): confirmed viable.
2. **Monotonic clock adapter is mandatory**: `ClockPort` backed by native `elapsedRealtime`, re-anchored on resume. Do not rely on Dart `Stopwatch` across sleep (pending device confirmation).
3. **One deadline engine, pure Dart**, as prototyped. Its contract is proven by tests and can be re-implemented cleanly in `features/pomodoro/domain` (do not copy the POC verbatim).
4. **Narrow Kotlin adapters over MethodChannels** for MediaStore, DND and clock (no suitable maintained plugin is needed for these). Keep channel surfaces small and typed.
5. **Material import via `package:material_ui`** for all UI code on Flutter ≥ 3.47.
6. **Pin all AGP-required SDK packages in the image** (platforms 35/36, build-tools 36.0.0, NDK 28.2.13676358, CMake 3.22.1).
7. **minSdk 26** works with the current toolchain (build succeeded).

## 9. Recommended next steps
1. Owner: review this report; `git init`; connect a phone and run §5 protocols, appending results (date, device model, Android version) to a new "Device results" section. Do not overwrite §1–§8.
2. Phase 2 — Project Foundation (Docker-first, no CI per the owner's Phase 2 brief).
3. Before Phase 5/7/8: device results for exp. 7, 8 and 10 must be PASSED or have a documented fallback.
4. Update `README.md`/`Testing.md` commands (`build_runner` flag removal, `material_ui` import).
