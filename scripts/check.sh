#!/usr/bin/env bash
# Format check, analyze and tests for a Flutter project inside the dev container.
# Usage: scripts/check.sh [project_dir]   (default: poc/feasibility_app)
set -euo pipefail
cd "$(dirname "$0")/.."
PROJECT="${1:-poc/feasibility_app}"
docker compose run --rm -w "/workspace/${PROJECT}" dev bash -lc '
  set -e
  flutter pub get
  dart format --output=none --set-exit-if-changed lib test tool
  flutter analyze
  flutter test
'
