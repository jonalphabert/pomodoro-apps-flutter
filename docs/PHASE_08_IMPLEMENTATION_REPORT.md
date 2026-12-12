# FocusFlow — Phase 8 Implementation Report (Native Focus Mode & Lifecycle Hardening)

Date: 2026-12-07. Status: **implemented for review; NOT complete**. Local
gates pass, but the phase's mandatory physical-device verification is
**BLOCKED**: no phone or emulator is connected (`adb devices -l` in the dev
container lists nothing). Per the Phase 8 prompt §12, the phase must not be
marked complete while mandatory verification is unavailable. DND safety
cannot be claimed until §11 is run. No device, battery or performance result
exists.

## 1. Executive summary

Phase 8 adds one `FocusModeCoordinator` that owns the native focus effects:

- **Optional Android DND:** one FocusFlow-owned, session-scoped
  `AutomaticZenRule`. Ownership is proven three ways: caller-owned
  enumeration, the condition-id namespace, and the configuration activity.
  The protocol is crash-safe: cleanup intent is persisted before any native
  call, and the obligation is cleared only after verified removal. A user
  override or access revocation is never reasserted. Unresolved cleanup
  blocks the next Start and shows an actionable warning.
- **Screen-on only:** `FLAG_KEEP_SCREEN_ON` while the active session is
  visible and the app is resumed.
- **Lifecycle reconciliation:** cold start resolves stale owned rules first
  and never activates anything.

There is no schema change, no new dependency, and one new special-access
permission (`ACCESS_NOTIFICATION_POLICY`). The timer and the Phase 7 audio
arbitration are untouched.

## 2. Prerequisite findings

| Item | Classification | Evidence |
|---|---|---|
| Phase 1 DND experiment (exp. 10) | NOT TESTED | `docs/TECHNICAL_FEASIBILITY.md` §5.4; PoC code reviewed and reused as a reference. |
| Phase 1 orientation experiment (exp. 11) | NOT TESTED | Same report, §5.5. |
| Phase 4 timer / recovery | PASSED locally; device NOT TESTED | Phase 4 report; suites re-run. |
| Phase 5–7 library / player / audio | PASSED locally; device NOT TESTED | Phase 5–7 reports; suites re-run. |
| Target / compile / min SDK | Verified: 36 / 36 / 26 | `aapt2 dump badging`; Flutter 3.50.1 `FlutterExtension.kt`. |
| Official DND API facts | Verified from reference pages (§1 of `NATIVE_FOCUS_MODE.md`) | Fetched 2026-12-07. Not device evidence. |
| Schema support | Existing columns are sufficient | `session_effects.dnd_rule_id`, `dnd_cleanup_pending`; `settings.dnd_enabled`, `keep_awake`; config `dndIntent`, `keepAwakeIntent`. |
| Existing keep-awake implementation | None (preference only) | grep: no wakelock dependency. |
| Physical device | **BLOCKED** | Empty adb list. |

Conflicts found and resolved by documented, reversible decisions (§5):

- Architecture listed `wakelock_plus`; a minimal Activity flag adapter was
  used instead.
- No column exists for a per-session user override, so recovered sessions do
  not re-acquire DND.
- Phase 4 already blocks Start while an obligation exists; this is reused
  instead of a new cleanup table.

## 3. Scope and assumptions

| Area | Status |
|---|---|
| DND capability, permission UX, owned rule, durable cleanup, override and revocation, cold reconcile | Implemented |
| Screen awake | Implemented |
| Lifecycle routing | Implemented |
| Orientation | Reviewed; no change (§8 of `NATIVE_FOCUS_MODE.md`) |
| Media service | Audited; no change |
| Boundary reminders | Deferred; no permission or scheduler |
| API 26–28 | Manual fallback; no ConditionProviderService |
| iOS | Guidance only |

## 4. Files

**New**

| File | Purpose |
|---|---|
| `lib/core/platform/dnd_port.dart` | Port, types, `PlatformDndPort`, `UnsupportedDndPort` |
| `lib/core/platform/keep_awake_port.dart` | Screen-on port + channel adapter |
| `lib/app/focus/focus_mode_coordinator.dart` | `FocusModeCoordinator`, `FocusModeState`, `DndStatus` |
| `lib/app/focus/focus_mode_widgets.dart` | Settings "Focus mode" section, cleanup warning, session badges, status slot |
| `android/app/src/main/kotlin/dev/focusflow/focusflow/DndChannel.kt` | DND adapter |
| `test/helpers/fake_focus.dart` | Test doubles |
| `test/app/focus/focus_mode_coordinator_test.dart` | Coordinator tests |
| `test/app/focus/focus_mode_widgets_test.dart` | Widget tests |
| `docs/NATIVE_FOCUS_MODE.md`, this report | Documentation |

**Modified**

| File | Change |
|---|---|
| `AndroidManifest.xml` | `ACCESS_NOTIFICATION_POLICY` |
| `MainActivity.kt` | DND attach, screen channel with Activity-scoped handler |
| `lib/app/providers.dart` | DND port, keep-awake port and effects repository providers |
| `lib/app/app.dart` | Startup order; lifecycle forwarding |
| `lib/app/router/app_router.dart` | Settings and session slots |
| `session_repository.dart` | `DndObligation`, `DndEffectsRepository` |
| `drift_session_repository.dart` | DND column methods |
| `session_coordinator.dart` | `retryCleanupClear()` |
| `settings_screen.dart` | `focusModeSection` slot |
| `drift_session_repository_test.dart` | Phase 8 group |
| Docs | Architecture, Database_local, Testing, Security, PRD, Design_System, TRACKER |

## 5. Decisions and deviations (all reversible)

1. **Session-scoped rule.** A rule is created per session and removed at
   the end, which keeps identity simple and avoids residual user snoozes.
   Alternative: one persistent rule toggled per session.
2. **`SOURCE_CONTEXT` activation.** The docs state that `SOURCE_USER_ACTION`
   updates are not ignored under a user override, so they are avoided.
3. **API 26–28 manual only.** ConditionProviderService adds a bound service
   for little MVP value.
4. **Requested vs active.** Below API 35 the state cannot be read, so the
   UI never claims "active".
5. **No DND after cold recovery.** No column exists for an override flag,
   and adding one would be a schema change needing review.
6. **Start blocked while cleanup is pending.** This keeps the existing
   singleton rule. An independent cleanup-record table would allow
   timer-only sessions meanwhile; it is proposed for review, not
   implemented.
7. **Screen flag adapter instead of `wakelock_plus`.** No dependency; the
   flag is tied to the window.
8. **Inactive lifecycle releases the flag**, as the prompt requires to be
   conservative. The flag is re-applied on resume.
9. **No timeout on the capability read.** It is a cheap query, and startup
   must not leave pending timers. Mutating DND calls keep a 5 s budget.
10. **Native events subscribed lazily**, only after the capability reports
    `automaticRule`.
11. **Reminders deferred.**

## 6. Dependencies, versions, licences

No new package. `pubspec.lock` is unchanged. Kotlin uses only Android SDK
APIs (compileSdk 36) with API guards.

## 7. Schema and manifest diff

- **Schema:** none (v1). Writes to existing `session_effects` DND columns
  are documented in `Database_local.md` "Implementation status (Phase 8)".
- **Manifest (`aapt2 dump permissions`, debug APK):** compared with Phase 7,
  only `android.permission.ACCESS_NOTIFICATION_POLICY` is added. No
  components were added; runtime receivers are not exported.

## 8. SDK / OS matrix

| API | Path | Local evidence | Device |
|---|---|---|---|
| 26–28 | manualOnly | Dart tests (fake capability) | NOT TESTED |
| 29–34 | Constructor rule, requested status | Dart tests (fake, sdk 31) | NOT TESTED |
| 35–36 | Builder rule, observable status, snooze broadcasts | Dart tests (fake, sdk 35); Kotlin compiles against API 36 | NOT TESTED |
| 37 | Not targeted | — | NOT TESTED |
| iOS | Unsupported guidance | Widget test | NOT TESTED (no macOS) |

## 9. Acceptance traceability (local)

| ID | Evidence | Device |
|---|---|---|
| AC06 / T22 | focus_mode_coordinator_test groups "T22 DND opt-in and owned rule" and "T22 user override and revocation"; widget tests | BLOCKED |
| AC06 / T23 | Group "T23 crash windows and stale effects"; repository group "Phase 8 DND obligation" | BLOCKED |
| AC07 / T13, T30 | Group "T13 / T30 cold recovery"; Phase 4/7 recovery suites | BLOCKED |
| AC05 / T26 | Group "T26 keep-awake" | BLOCKED |
| AC05 / T20 | focus_mode_widgets_test, five themes at 200 % text with the tap-target guideline | BLOCKED (TalkBack) |
| AC05 / T21 | Phase 4 orientation tests, unchanged | BLOCKED |
| AC03 / T07–T11, T29; AC07 / T19, T24, T25, T28 | Phase 7 suites re-run unchanged | BLOCKED |

Device acceptance matrix (Phase 8 prompt §10): **every row is NOT TESTED /
BLOCKED** (no device).

## 10. Local commands and actual results

### 10.1 Actual results

All commands were run in the Docker dev container
(`docker compose run --rm -T dev bash -lc '…'`). Toolchain: Flutter 3.50.1,
Dart 3.14.0.

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test tool` | 157 files, 0 changed, exit 0 |
| `flutter analyze` | No issues found |
| `flutter test --coverage` | **757 passed**, 0 failed (Phase 7 had 719; +38) |
| `flutter test` (second run) | 757 passed |
| `flutter build apk --debug` | ✓ Built `app-debug.apk`. Kotlin compiled without warnings in the filtered output. |
| `aapt2 dump permissions` | Phase 7 set + `ACCESS_NOTIFICATION_POLICY` |
| `adb devices -l` | Empty list |

Line coverage from `coverage/lcov.info` (host test run):

| File | Coverage |
|---|---|
| `focus_mode_coordinator.dart` | 84.6 % |
| `focus_mode_widgets.dart` | 94.7 % |
| `drift_session_repository.dart` | 99.5 % |
| `session_coordinator.dart` | 92.4 % |
| `dnd_port.dart` | 26.2 % (the platform adapter half is untestable on the host) |
| Project (excluding `.g.dart`) | 88.0 % |

Issues found and fixed during verification:

- A pending-timer failure in widget tests caused by the capability timeout.
- `MissingPluginException` from the DND event channel in app-level widget
  tests. Fixed by subscribing lazily.
- Test ids depended on a static counter. Fixed with id-agnostic gates.

Not run: `flutter test integration_test`, `flutter run --profile` (no
device), release/profile APK builds, and Android lint.

## 11. Device, profile and battery results

None. Required next, on one physical phone running Android 15 or 16 plus
one running Android 10–14 if available:

1. DND off / no access → Start: no rule (`adb shell dumpsys notification` →
   automatic rules).
2. Grant and return → capability refreshed, no session effect.
3. DND on: focus → break → pause → one owned rule, active (API 35+). A
   preexisting user mode is unchanged after Stop.
4. Snooze, disable and delete the rule during a session: no reactivation;
   status truthful.
5. Revoke access mid-session: timer continues; warning; regrant → cleanup.
6. Force-stop while active → relaunch: the rule is removed before recovery;
   no DND on Resume. Reboot: the same at next launch.
7. Screen timeout with the flag on and off; background; Stop. Check
   `dumpsys power` / window flags.
8. 10 start/stop cycles and 10 rotations: no leaked rules, flags or
   services.
9. A 60-minute session battery and frame protocol
   (`NATIVE_FOCUS_MODE.md` §12).

## 12. Security review

See `Security.md` "Implementation status (Phase 8)":

- least privilege: one special-access permission;
- native ownership proof;
- validated inputs;
- no global DND calls;
- non-exported receivers;
- sanitised errors;
- backup disabled.

Open item: the `RECEIVER_NOT_EXPORTED` delivery of system DND broadcasts
must be confirmed on a device. If it is not delivered, status relies on the
resume and state queries.

## 13. Known limitations, blockers, debt

- **Blocker:** every device check (§11). DND safety is unverified on real
  OS builds and OEM variants.
- How OEMs merge unset `ZenPolicy` categories is unverified.
- API 29–34 status cannot be observed ("requested").
- There are no Kotlin unit tests (no JVM test setup). Rule identity parsing
  is covered only by review and by the Dart fake model.
- There is no persisted override, so recovered sessions do not re-acquire
  DND.
- Start stays blocked while a cleanup obligation is unresolved. The
  independent-record migration is proposed, not done.
- Boundary reminders are deferred.
- Release and profile builds were not produced; the main manifest is shared.
- `PHASE_08_IMPLEMENTATION_PROMPT.md` is the user's untracked file and was
  not touched.

## 14. Definition of done (Phase 8 prompt §12)

| Item | Status |
|---|---|
| Prerequisites reviewed, conflicts documented, no regression | ✔ (locally) |
| DND opt-in and grant/deny/revoke; no global mutation or notification deletion | ✔ locally; device ✘ |
| Owned identity and durable cleanup incl. crash windows and preexisting user DND | ✔ locally (fakes); device ✘ |
| Override respected; truthful unknown states | ✔ locally; device ✘ |
| Pending cleanup never silently discarded | ✔ locally |
| Keep-awake held only on the visible active timer; no CPU keepalive | ✔ locally; device ✘ |
| Orientation restore and rotation survival | Reviewed; device ✘ |
| Warm/cold recovery without autonomous effects | ✔ locally; device ✘ |
| Media service and permissions compliant; reminders deferred | Audited; device ✘ |
| Five themes and accessibility | ✔ widget level; TalkBack ✘ |
| Local tests, analyze, debug build | ✔ (§10.1) |
| Physical tests and profiling recorded | ✘ BLOCKED |
| Security and battery review | Security ✔; battery ✘ |

## 15. Phase 9 handoff

Do not start Phase 9 until the developer reviews this report and runs §11.
If safe DND cannot be verified on the target devices, a **scope review** is
requested before release. Options include keeping DND disabled behind its
default-off switch, or removing the UI. Neither change was made.
