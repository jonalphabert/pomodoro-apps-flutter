# Security & Privacy — FocusFlow

## Threat model and boundaries
Offline-first app processes private local media metadata, playback preferences and session state. Threats: excessive permissions, inaccessible or malicious media/metadata, URI/path traversal, stale grants, unintended audio/DND changes, local logs/backups, dependency supply chain, leaked ADB/signing keys. No server, auth, JWT, TLS service or API keys required for MVP. Do not invent auth or encrypt everything without a threat model. OS sandbox is baseline; SQLite is not encrypted by default. Rooted/compromised devices are outside guarantee.

## Permissions / least privilege
| Capability | Policy |
|---|---|
| Android local music | API 33+ READ_MEDIA_AUDIO when Scan tapped; older supported versions READ_EXTERNAL_STORAGE limited maxSdkVersion=32 when needed. Use MediaStore. |
| Manual import | SAF/document picker, scoped grant only. iOS security-scoped files/bookmarks or explicit local copy. |
| DND | ACCESS_NOTIFICATION_POLICY special access with clear opt-in and Settings handoff; verify grant after return. Never use AccessibilityService for this. |
| Wake screen | Only visible active timer when user enables; release on pause of app/exit/error. |
| Background media | Declare foreground service/media playback types and required permissions only for legitimate playback. Provide required system media notification; do not promise hiding it. |
| Boundary reminder | Request notification permission only for optional reminders as required by OS. Exact alarm permission only with validated necessity/policy; not default. |

Never request MANAGE_EXTERNAL_STORAGE, microphone, contacts, location, SMS or broad notification listener. Do not cancel other apps' notifications. No network permission for production unless a reviewed feature needs it; inspect merged manifests per build type (debug tooling may differ). Permission denial/revocation cannot block timer. Display a clear in-app explanation and retry/manual fallback, never force user to Settings repeatedly.

## DND and audio safety
App-owned automatic rule only. Preserve existing user DND and critical exceptions; avoid global changes even on old Android if ownership uncertain. Store rule ID/cleanup marker before activation, deactivate only owned rule on completion/stop, handle crash gap on next app launch, disclose that force-stop may delay cleanup. User manual disable wins. Never bypass OS mute/DND/call audio focus or raise system volume. Respect headphones removal, audio interruptions, background restrictions and media controls. In break/warning prevent accidental playback. Do not use silent track or unrestricted service to evade OS lifecycle. DND does not guarantee zero notifications or cue audibility. iOS manual Focus only.

## Local storage / input
Use app-private Drift database, parameterized queries, transactions, constraints; validate all external metadata, truncate display strings safely and escape in logs/UI if applicable. Restrict MIME/extension and verify actual decoder result; handle malformed files, huge artwork, null metadata, revoked URI and removable storage. Bound file reads/thumbnail decoding, never execute metadata or external code. Normalize relative managed import paths and verify canonical path stays within app-owned directory; avoid trusting arbitrary content URIs from untrusted input; resolve via OS grants. No automatic source deletion; explicit import shows storage usage. Release scoped resource handles, clear ephemeral cache safely.

No MP3 upload, telemetry or third-party analytics in MVP. Do not print full path, filename, metadata, URI, bookmark, ADB keys or sensitive logs in production. Redact errors and stack details shown to users. Backup policy: exclude active sessions, DND state, ADB/signing keys and nonportable URI/bookmark data; simplest v1 exclude app DB/media imports from cloud backup until restore behavior designed, disclose in privacy notes. Device-local settings/playlist loss on uninstall is expected. If encryption later required, use vetted storage and Keychain/Keystore keys, not hard-coded secrets.

## Dependencies and release
Pin SDK and packages, commit lockfile, verify package license/maintenance/native code and update cadence, review transitive manifest permissions, run dependency/security checks where available, document exceptions. No private APIs or fake entitlements. License all cue/audio/font assets and keep attribution. Store distribution: verify current Play target SDK, foreground-service declarations, Data Safety, privacy policy, iOS privacy manifests if applicable before release. Future theme billing through official store IAP with purchase/restore and validated entitlement design; not implemented in MVP.

## Development environment
Non-root Docker, pinned toolchain, minimal privileges, no host Docker socket, no secrets in image/compose/git. ADB keys in scoped local volume, pairing only trusted LAN; no 0.0.0.0 public ADB, no unauthenticated emulator. Disable wireless debugging after use. Signing key/password in protected secret store, never committed; CI release manual/protected. Review APK merged manifest and debug/release differences.

## Security acceptance
Test denied/revoked permissions, corrupt audio, malformed metadata, path containment, SQL values, DND user override + force-stop recovery, backup/restore behavior, release log redaction, service permissions, manifest diff, no unexpected network calls in offline mode. Report findings with evidence and severity; no claim of security audit or compliance without testing.

## Implementation status (Phase 5)
Local music library (`docs/MUSIC_LIBRARY.md`, report §11):
- **Manifest:** only `READ_MEDIA_AUDIO` and `READ_EXTERNAL_STORAGE` with `maxSdkVersion="32"`. Confirmed with aapt2 on the debug APK. There is no write/manage storage permission and no network code; `INTERNET` appears only from Flutter's debug tooling.
- **When the app prompts:** only after the user taps Scan; never on startup or Focus. SAF import takes a persistable read grant, which is verified through `persistedUriPermissions`; providers without durable grants are reported, not imported.
- **File access:** no file paths are read. `content://` locators are opened read-only through `ContentResolver`. Original media is never written, renamed, deleted or copied.
- **Untrusted input:** platform values are type-checked in Dart. Metadata is stripped of control and bidi characters and capped (text 200 code points, keys 1024, MIME 100).
- **Database:** SQL is parameterised, and `LIKE` uses `ESCAPE`. No BLOBs.
- **Logs:** categories and counts only. Repository errors are wrapped in `AppFailure`, so SQL parameters (titles) cannot reach the logs, and Kotlin does not log. A test asserts that no titles, keys or URIs appear.
- **Backups:** still disabled, so non-portable locators and grants are not backed up.
- **Not tested:** device behaviour of permissions, grants and provider quirks (no phone).

## Implementation status (Phase 6)
Standalone player (`docs/MUSIC_PLAYER.md`, report §10):
- **New permissions** (normal, install-time):
  - `WAKE_LOCK` (audio_service), `FOREGROUND_SERVICE` and `FOREGROUND_SERVICE_MEDIA_PLAYBACK`.
  - `ACCESS_NETWORK_STATE` is merged from Media3 1.4.1. The app has no network source or proxy; removal with `tools:node="remove"` is an option after a device test.
  - No `POST_NOTIFICATIONS` request: media-session notifications are exempt from the runtime requirement for media playback.
  - Confirmed with aapt2 on the debug APK.
- **Exported components:**
  - `com.ryanheise.audioservice.AudioService` is `exported="false"` with `foregroundServiceType="mediaPlayback"`.
  - `MediaButtonReceiver` is `exported="false"`.
  - `androidResumeOnClick: false`, so a media button cannot cold-start playback without the UI.
  - The service runs in the foreground only while playing (`androidStopForegroundOnPause: true`); there is no silent keep-alive track.
- **Lock-screen privacy:** the media session publishes title, artist and duration only; there is no artwork, no URI and no file path. `MediaItem.id` is `track:<uuid>`. Title and artist are visible on the lock screen while music plays, as in any music app; this is accepted for MVP.
- **Sources:** only `content://` locators from `SourceResolver`, re-resolved before each load and opened read-only. The just_audio proxy is disabled. Media is never written, copied or cached.
- **Logs:** coordinator logs use category `player` with failure kinds only. A test asserts that no titles, keys or URIs appear in them. The plugins' own logcat output (ExoPlayer, audio_service) is outside app control and is **not yet audited** on a device.
- **Safety:** volume and audio route are never forced; gain is app-relative. Headset unplug and interruptions pause, and nothing auto-resumes.
- **Not tested:** all of the above on a device (no phone).

## Implementation status (Phase 7)
- **Manifest:** merged permissions are unchanged from Phase 6, checked with `aapt2 dump permissions` on the debug APK. There is no new service, exact alarm or permission.
- **Dependencies:** no new dependency. The cue player is a second instance of the already pinned `just_audio` 0.10.6.
- **Cue asset:** `assets/audio/cue_880hz_120ms.wav` is original synthetic audio generated by `tool/gen_cue_wav.dart`. There is no third-party audio and no attribution is needed.
- **Audio safety:**
  - Cue gain and music gain are app-relative. System volume and route are never forced.
  - Muting is app-local (engine volume 0) and never written to settings.
  - No silent keepalive is used.
  - In breaks, warnings, timer pause and recovery, OS Play is rejected, and next, previous and seek cannot start playback.
- **Persistence:**
  - The focus checkpoint stores a catalogue track id, the entry index and the position; no URI, title or filename.
  - It is written only for the live stored session and never touches DND columns.
- **Logs:** audio and cue logs carry the reason, the second and the latency only, with no titles or URIs. Plugin logcat is still not audited on a device.

## Implementation status (Phase 8)
- **Manifest:** the only new permission is `ACCESS_NOTIFICATION_POLICY` (special access, user-granted in system Settings, never requested at launch).
  - No new service, receiver, exported component, notification permission, exact alarm, battery exemption, listener or accessibility service.
  - Runtime receivers for the DND access and rule-status broadcasts use `RECEIVER_NOT_EXPORTED` on API 33+.
  - Checked with `aapt2 dump permissions` on the debug APK. The release manifest shares `src/main`; the debug-only INTERNET permission is unchanged.
- **DND safety:**
  - Native code acts only on rules proven owned: caller-owned enumeration, plus the `focusflow_session/<id>` condition namespace, plus FocusFlow's configuration activity.
  - Session ids are validated with a regex, and rule ids are re-verified against the session.
  - No global DND or policy calls are made. Other apps' notifications are never cancelled, and volume is never changed.
  - Cleanup intent is persisted before the effect and kept until removal is proven.
- **Settings intent:** only `ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS`, resolved before launch. Arbitrary intents are not accepted from Dart.
- **Logs:** DND errors carry the failure kind and exception class name only, never policy contents.
- **Backup:** `allowBackup="false"` is unchanged, so stale ownership is never restored from a backup. A reinstall or data clear leaves at most an orphan rule, which the next launch removes after proving ownership.
