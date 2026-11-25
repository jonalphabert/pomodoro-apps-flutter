#!/usr/bin/env bash
# Wireless ADB (Android 11+) from the dev container. Trusted LAN only.
# Nothing is published on the host: the container dials OUT to the phone.
# ADB keys persist only in the scoped named volume "adb-keys".
#
#   scripts/device.sh pair    <PHONE_IP>:<PAIR_PORT> <PAIRING_CODE>
#   scripts/device.sh connect <PHONE_IP>:<DEBUG_PORT>
#   scripts/device.sh run     [project_dir]      # flutter run on the connected device
#   scripts/device.sh install [project_dir]      # install the debug APK
#   scripts/device.sh logcat                     # stream FFPOC evidence lines
#
# Pair/connect and run must share one adb server, so "shell" keeps a session:
#   scripts/device.sh shell   -> then: adb pair ..., adb connect ..., flutter run
# Disable Wireless debugging on the phone when finished.
set -euo pipefail
cd "$(dirname "$0")/.."
cmd="${1:-shell}"; shift || true
case "$cmd" in
  shell)   docker compose run --rm dev bash ;;
  pair)    docker compose run --rm dev adb pair "$1" "$2" ;;
  connect) docker compose run --rm dev bash -lc "adb connect '$1' && adb devices -l" ;;
  run)     docker compose run --rm -w "/workspace/${1:-poc/feasibility_app}" dev bash -lc 'adb devices -l; flutter run' ;;
  install) docker compose run --rm -w "/workspace/${1:-poc/feasibility_app}" dev bash -lc 'adb install -r build/app/outputs/flutter-apk/app-debug.apk' ;;
  logcat)  docker compose run --rm dev bash -lc 'adb logcat -v time | grep --line-buffered FFPOC' ;;
  *) echo "unknown command: $cmd"; exit 2 ;;
esac
