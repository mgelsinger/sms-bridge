#!/usr/bin/env bash
# Installs the newest dev build of the phone app over the one already on the phone,
# keeping its data, permissions and pairing (adb install -r).
#
# Usage: tools/scripts/install.sh [dev-<sha>]
#   With no argument, the newest "Dev build" release is used.
# Needs: the GitHub CLI (gh), adb on PATH or under $ANDROID_HOME/platform-tools, and
# exactly one device attached (or ANDROID_SERIAL set to choose one).
set -euo pipefail

REPO="mgelsinger/sms-bridge"

if command -v adb >/dev/null 2>&1; then
  ADB="adb"
elif [ -n "${ANDROID_HOME:-}" ] && [ -x "$ANDROID_HOME/platform-tools/adb" ]; then
  ADB="$ANDROID_HOME/platform-tools/adb"
elif [ -n "${ANDROID_HOME:-}" ] && [ -x "$ANDROID_HOME/platform-tools/adb.exe" ]; then
  ADB="$ANDROID_HOME/platform-tools/adb.exe"
else
  echo "adb not found. Put it on PATH or set ANDROID_HOME." >&2
  exit 1
fi

if [ -z "${ANDROID_SERIAL:-}" ]; then
  count=$("$ADB" devices | awk 'NR > 1 && $2 == "device"' | wc -l)
  if [ "$count" -ne 1 ]; then
    echo "Expected exactly one attached device, found $count. Set ANDROID_SERIAL to choose one." >&2
    "$ADB" devices >&2
    exit 1
  fi
fi

tag="${1:-}"
if [ -z "$tag" ]; then
  tag=$(gh release list --repo "$REPO" --limit 30 --json tagName,createdAt \
    --jq '[.[] | select(.tagName | startswith("dev-"))] | sort_by(.createdAt) | last | .tagName')
fi
if [ -z "$tag" ] || [ "$tag" = "null" ]; then
  echo "No dev build found in $REPO releases." >&2
  exit 1
fi

dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
gh release download "$tag" --repo "$REPO" --pattern "*.apk" --dir "$dir"
apk=$(find "$dir" -name "*.apk" | head -n 1)
if [ -z "$apk" ]; then
  echo "Release $tag has no APK." >&2
  exit 1
fi

echo "Installing $tag"
"$ADB" install -r "$apk"
"$ADB" shell dumpsys package io.github.mgelsinger.smsbridge | grep -m 1 versionName || true
