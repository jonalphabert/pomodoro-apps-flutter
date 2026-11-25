#!/usr/bin/env bash
# Debug APK build inside the dev container.
# Usage: scripts/build.sh [project_dir]   (default: poc/feasibility_app)
# Output: <project_dir>/build/app/outputs/flutter-apk/app-debug.apk
set -euo pipefail
cd "$(dirname "$0")/.."
PROJECT="${1:-poc/feasibility_app}"
docker compose run --rm -w "/workspace/${PROJECT}" dev bash -lc '
  set -e
  flutter pub get
  flutter build apk --debug
  ls -l build/app/outputs/flutter-apk/
'
