# FocusFlow — Pomodoro & Local Music Player

> Working title | Specification v0.1 | Android-first, iOS-ready | Offline-first

FocusFlow combines a configurable Pomodoro timer, a landscape desk clock, and an offline MP3 player. The goal is to make starting a focused work session frictionless without requiring accounts, streaming or a backend.

## Product goals
- Presets 50/10 and 25/5, custom focus/break durations and repeat count.
- Portrait setup → landscape active session (where the OS permits rotation lock).
- Five-second audible countdown before each phase ends; music must yield to cues.
- Local music library, playlists and an independent music player.
- Five accessible themes, optional Android DND, and groundwork for future paid themes.
- Smooth 60 Hz experience measured on real devices; offline functionality.

## Documentation map
| File | Responsibility |
|---|---|
| `PRD.md` | Product scope, behavior, acceptance criteria and edge cases |
| `Architecture.md` | Layers, state machines, platform adapters, toolchain, performance |
| `Database_local.md` | SQLite/Drift schema and persistence rules |
| `Design_System.md` | Design tokens, themes, layout, accessibility |
| `Security.md` | Permission, privacy, local data and release requirements |
| `Testing.md` | Test strategy, acceptance matrix and release gates |
| `CLAUDE.md` | Persistent implementation instructions for Claude Code |
| `AGENTS.md` | Shared coding-agent roles, handoffs and guardrails |
| `DESIGN_PROMPT.md` | Standalone prompt for a design agent to build an interactive prototype |

The requested `Claude.md` and `Agent.md` use canonical tool-recognized names `CLAUDE.md` and `AGENTS.md` (avoids case-only filename collisions on Windows). `IMPLEMENTATION_PROMPT.md` is the recommended first prompt for the coding agent. `SOURCES.md` lists reference documentation.

## Technical direction
Flutter stable + Dart, Material 3 with custom tokens, Riverpod, go_router, SQLite via Drift, just_audio, audio_service/audio_session as justified, Android Kotlin adapters via platform channels. Verify compatibility and lock versions before implementing. Since Phase 6 the audio stack is pinned at just_audio 0.10.6, audio_service 0.18.19 and audio_session 0.2.4 (all MIT). One engine is exposed to the system media controls; see `docs/MUSIC_PLAYER.md`. No backend, account, cloud sync, analytics or billing SDK in MVP.

## Development workflow (Docker-first)
Everything runs in the pinned dev container (`docker/Dockerfile`, `compose.yaml`): Flutter 3.50.1 / Dart 3.14.0, JDK 21, Android SDK 36, AGP 9.3.1, Gradle 9.5.0. No host Flutter/Java/Android SDK is needed. Details and evidence: `docs/TECHNICAL_FEASIBILITY.md`, `docs/PHASE_02_IMPLEMENTATION_REPORT.md`.

**1. Clone and start Docker.** Clone the repository, start Docker Desktop (Windows/macOS) or the Docker daemon (Linux). On Windows, a checkout inside the WSL filesystem is faster than a `D:` bind mount (both work).

**2. Build the image (once).** Building installs Android SDK packages, which requires accepting the [Android SDK License](https://developer.android.com/studio/terms):
```sh
ACCEPT_ANDROID_SDK_LICENSES=yes docker compose build dev   # or: ACCEPT_ANDROID_SDK_LICENSES=yes scripts/bootstrap.sh
docker compose run --rm dev flutter doctor -v
```
First build downloads about 3–4 GB. Without the variable, the build stops with an explanation.

**3. Everyday commands** (run from the repo root; `--rm` removes the container, caches persist in named volumes):
| Task | Command |
|---|---|
| Shell in the container | `docker compose run --rm dev bash` |
| Install dependencies | `docker compose run --rm dev flutter pub get` |
| Generate Drift code (after editing `schema.drift` / `@DriftDatabase`) | `docker compose run --rm dev dart run build_runner build` |
| Format check | `docker compose run --rm dev dart format --output=none --set-exit-if-changed lib test integration_test` |
| Static analysis | `docker compose run --rm dev flutter analyze` |
| Unit + widget + DB tests | `docker compose run --rm dev flutter test --coverage` |
| Debug APK | `docker compose run --rm dev flutter build apk --debug` → `build/app/outputs/flutter-apk/app-debug.apk` |
| Golden images (only after an intended visual change) | `docker compose run --rm dev flutter test --update-goldens test/goldens` |
| Clean build artifacts | `docker compose run --rm dev flutter clean` |
| Stop leftover containers | `docker compose down` (add `-v` only if you want to delete the pub/Gradle/ADB-key caches) |

Generated code policy: `*.g.dart` files are committed, so a checkout builds without code generation. Regenerate them after any schema change and commit them together with the change.

**4. Connect an Android phone (wireless debugging, Android 11+)** — *unverified: no phone was available during Phase 1/2.* Use a trusted LAN only. The container dials out, so no port is published:
```sh
docker compose run --rm dev bash            # keep this shell open (one adb server)
adb pair PHONE_IP:PAIR_PORT                 # code from Developer options → Wireless debugging → Pair device
adb connect PHONE_IP:DEBUG_PORT             # the port differs from the pairing port
adb devices -l && flutter devices
flutter run -d DEVICE_ID                    # press r = hot reload, R = hot restart, q = quit
flutter test integration_test -d DEVICE_ID  # on-device startup/navigation + Pomodoro session smoke tests
```
ADB keys persist in the `adb-keys` volume. Turn Wireless debugging off when done. If pairing from the container fails, install the APK manually (see TECHNICAL_FEASIBILITY.md §4 fallbacks).

**Emulator:** Docker Desktop on Windows has no `/dev/kvm`, so there is no emulator in Docker on that host. Use a physical phone. A native Windows emulator (needs a host install, owner approval) is for functional UI checks only. iOS builds require macOS/Xcode.

**Troubleshooting**
- `curl: (18) Transferred a partial file` during image build: network drop. Re-run; downloads retry and resume.
- Gradle killed / out of memory: Docker Desktop has about 7.5 GiB here. Gradle is capped at `-Xmx3G` (`android/gradle.properties`); run one build at a time.
- First `flutter build apk` is slow (Gradle distribution + AGP download); later builds use the `gradle-cache` volume.
- `flutter analyze` deprecation for `package:flutter/material.dart`: import `package:material_ui/material_ui.dart` (Flutter ≥ 3.47).
- `adb devices` empty: phone and PC must share the LAN; re-pair after the phone reboots or Wireless debugging is toggled.

The Phase 1 proof-of-concept is a separate package in `poc/feasibility_app` (same commands with `-w /workspace/poc/feasibility_app`). It is reference material, not product code.

## Suggested implementation sequence
1. Bootstrap repo, reproducible dev environment, local quality gates and design token system (CI/CD is an optional release-stage improvement, not required now).
2. Implement pure Dart timer domain, persistence, setup and landscape view.
3. Implement media access, playlists and standalone playback.
4. Integrate audio arbitration and phase transitions; test interruption handling.
5. Implement opt-in DND, screen awake, lifecycle recovery and platform fallbacks.
6. Add accessibility verification, real-device performance profiling and release checks.

Each stage must have tests, a documented result and a runnable build before starting the next. No production code or Docker image is included in this specification pack.
