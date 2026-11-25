# Technical references

Public documentation consulted for platform feasibility (24 November 2026). Recheck requirements and package compatibility when implementing; no dependency versions or hardware behavior have been verified by executing an app.

- Flutter orientation: https://api.flutter.dev/flutter/services/SystemChrome/setPreferredOrientations.html
- Flutter large screen restrictions: https://docs.flutter.dev/release/breaking-changes/android-large-screens-restrictions-ignored
- Android 16 adaptive behavior: https://developer.android.com/about/versions/16/behavior-changes-16
- Android shared media access: https://developer.android.com/training/data-storage/shared/media
- Android permissions: https://developer.android.com/reference/android/Manifest.permission
- Android 15 DND behavior: https://developer.android.com/about/versions/15/behavior-changes-15
- Android NotificationManager: https://developer.android.com/reference/android/app/NotificationManager
- Android foreground service types: https://developer.android.com/develop/background-work/services/fgs/service-types
- Android alarm restrictions: https://developer.android.com/develop/background-work/services/alarms
- Apple scoped directory access: https://developer.apple.com/documentation/uikit/providing-access-to-directories
- Apple focus status: https://developer.apple.com/documentation/usernotifications/handling-communication-notifications-and-focus-status-updates
- Google Android emulator container scripts: https://github.com/google/android-emulator-container-scripts
- Android emulator acceleration: https://developer.android.com/studio/run/emulator-acceleration
- Flutter performance: https://docs.flutter.dev/tools/devtools/performance
- just_audio: https://pub.dev/packages/just_audio
- audio_service: https://pub.dev/packages/audio_service

Additional implementation references to verify before adopting (not version-checked): https://drift.simonbinder.eu/ ; https://riverpod.dev/ ; https://pub.dev/packages/audio_session ; https://pub.dev/packages/go_router ; https://pub.dev/packages/wakelock_plus ; https://docs.flutter.dev/deployment/ios ; https://docs.flutter.dev/testing/overview
