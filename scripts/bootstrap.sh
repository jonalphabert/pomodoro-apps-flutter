#!/usr/bin/env bash
# Build the pinned FocusFlow dev image. Accepting the Android SDK licenses
# (https://developer.android.com/studio/terms) is an explicit developer choice.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "${ACCEPT_ANDROID_SDK_LICENSES:-}" != "yes" ]; then
  echo "Review the Android SDK license terms, then re-run with:"
  echo "  ACCEPT_ANDROID_SDK_LICENSES=yes scripts/bootstrap.sh"
  exit 1
fi
ACCEPT_ANDROID_SDK_LICENSES=yes docker compose build dev
docker compose run --rm dev flutter doctor -v
