#!/usr/bin/env bash
# Everything CI did on a push to main, run on your own machine. Use it when GitHub
# Actions is not available (the owner ran out of Actions minutes on 2026-12-06), or
# before pushing.
#
# Usage: tools/scripts/local-ci.sh [check] [emulator] [build] [publish]
#   check     (the default) the tests and lints of all three workflows that need no
#             device: fixtures against schemas, mock phone, PC core tests, rustfmt,
#             clippy, window typecheck and tests, phone JVM tests.
#   emulator  the phone app's end-to-end tests on a running Android emulator. Refuses
#             to start unless every attached device is an emulator: these tests send
#             texts and uninstall the app.
#   build     the phone app (.apk) and, on Windows, the PC installer (-setup.exe),
#             named like CI's, into build/dev-<sha>/.
#   publish   uploads that build as the prerelease dev-<sha> on GitHub, and sets any
#             missing phase-N tag. Needs a clean tree and HEAD on origin/main.
# Several steps can be given; they run in the order above. Run from Git Bash on
# Windows, or any bash on Linux and macOS.
#
# Needs: Node 22, Rust (stable), and for the phone app a JDK (JAVA_HOME) and the
# Android SDK (ANDROID_HOME, or the default %LOCALAPPDATA%\Android\Sdk). `publish`
# needs the GitHub CLI. docs/HANDOFF.md, section 3, says how to install them.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
REPO="mgelsinger/sms-bridge"

want_check=0 want_emulator=0 want_build=0 want_publish=0
[ $# -eq 0 ] && want_check=1
for arg in "$@"; do
  case "$arg" in
    check) want_check=1 ;;
    emulator) want_emulator=1 ;;
    build) want_build=1 ;;
    publish) want_publish=1 ;;
    *)
      echo "unknown step: $arg (expected check, emulator, build, publish)" >&2
      exit 2
      ;;
  esac
done

say() { printf '\n== %s\n' "$*"; }
skipped=()

windows=0
case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*) windows=1 ;; esac

# The Android SDK: ANDROID_HOME, or where Android Studio and the command-line tools put it.
if [ -z "${ANDROID_HOME:-}" ] && [ -n "${LOCALAPPDATA:-}" ] && [ -d "$LOCALAPPDATA/Android/Sdk" ]; then
  export ANDROID_HOME="$LOCALAPPDATA/Android/Sdk"
fi
if [ -n "${ANDROID_HOME:-}" ]; then
  # In Git Bash a Windows path (C:\...) cannot go into PATH as it is.
  sdk_dir="$ANDROID_HOME"
  if command -v cygpath >/dev/null 2>&1; then sdk_dir=$(cygpath -u "$ANDROID_HOME"); fi
  export PATH="$sdk_dir/platform-tools:$PATH"
fi
have_android=1
if [ -z "${ANDROID_HOME:-}" ] || [ -z "${JAVA_HOME:-}" ]; then have_android=0; fi

sha=$(git rev-parse --short=7 HEAD)
tag="dev-$sha"
out="$ROOT/build/$tag"

# Dev builds must keep counting upwards or Android refuses them as a downgrade. CI used
# its run number (83 at dev-d56c1b7). Local builds use 1000 plus the number of commits,
# which is always higher and grows with every commit. If CI ever builds again, give
# versionCode in android/app/build.gradle.kts an offset above the last local build.
version_code() { echo $((1000 + $(git rev-list --count HEAD))); }

if [ "$want_check" = 1 ]; then
  say "protocol: fixtures against schemas, mock phone"
  [ -d node_modules ] || npm ci
  npm test

  say "desktop: rustfmt, core tests, clippy"
  (
    cd desktop
    cargo fmt --all --check
    cargo test -p sms-bridge-core
    if [ "$windows" = 1 ]; then
      cargo clippy --workspace --all-targets -- -D warnings
    else
      # The Windows shell needs Windows (or the Linux webkit libraries) to compile.
      cargo clippy -p sms-bridge-core --all-targets -- -D warnings
    fi
  )
  if [ "$windows" = 0 ]; then skipped+=("clippy for desktop/src-tauri (the Windows shell; run on Windows)"); fi

  say "desktop: window typecheck and tests"
  (
    cd desktop
    [ -d node_modules ] || npm ci
    npm run typecheck
    npm test
  )

  if [ "$have_android" = 1 ]; then
    say "android: JVM tests"
    (cd android && ./gradlew --no-daemon test)
  else
    skipped+=("android JVM tests (set JAVA_HOME and ANDROID_HOME)")
  fi
fi

if [ "$want_emulator" = 1 ]; then
  say "android: end-to-end tests on the emulator"
  if [ "$have_android" = 0 ]; then
    echo "The emulator tests need JAVA_HOME and ANDROID_HOME." >&2
    exit 1
  fi
  # Keep adb from finding the real phone over Wi-Fi while these tests run.
  export ADB_MDNS=0
  adb kill-server >/dev/null 2>&1 || true
  adb start-server >/dev/null 2>&1
  sleep 3
  # Every entry adb lists, whatever its state: a phone still "offline" or "authorizing"
  # now could be ready by the time the tests start.
  devices=$(adb devices | tr -d '\r' | awk 'NR > 1 && NF >= 2 { print $1 }')
  if [ -z "$devices" ]; then
    echo "No emulator is running. Start one first: emulator -avd smsbridge34" >&2
    exit 1
  fi
  for d in $devices; do
    case "$d" in
      emulator-*) ;;
      *)
        echo "A device that is not an emulator is attached. These tests send texts and uninstall the app, so they never run with a real phone attached. Disconnect it first." >&2
        exit 1
        ;;
    esac
  done
  ready=$(adb devices | tr -d '\r' | awk 'NR > 1 && $2 == "device" { print $1 }')
  if [ "$(echo "$ready" | grep -c .)" -ne 1 ]; then
    echo "Expected exactly one emulator that is ready, found: ${ready:-none}" >&2
    exit 1
  fi
  # Pin everything to that emulator, so nothing that attaches later is used.
  export ANDROID_SERIAL="$ready"
  (cd android && ./gradlew --no-daemon assembleDebug assembleDebugAndroidTest)
  bash tools/scripts/ci-emulator-test.sh
fi

if [ "$want_build" = 1 ]; then
  if [ -n "$(git status --porcelain)" ]; then
    echo "The working tree has uncommitted changes. A dev build is named after its commit, so commit first." >&2
    exit 1
  fi
  rm -rf "$out"
  mkdir -p "$out"
  if [ "$have_android" = 1 ]; then
    code="${GITHUB_RUN_NUMBER:-$(version_code)}"
    say "android: phone app, version code $code"
    (cd android && GITHUB_RUN_NUMBER="$code" ./gradlew --no-daemon assembleDebug)
    cp android/app/build/outputs/apk/debug/app-debug.apk "$out/sms-bridge-$tag.apk"
  else
    skipped+=("phone app build (set JAVA_HOME and ANDROID_HOME)")
  fi
  if [ "$windows" = 1 ]; then
    say "desktop: Windows installer"
    [ -d node_modules ] || npm ci
    (
      cd desktop
      [ -d node_modules ] || npm ci
      npx tauri build --bundles nsis
    )
    installer=$(find desktop/target/release/bundle/nsis -name "*.exe" -newer "$out" | head -n 1)
    if [ -z "$installer" ]; then
      echo "The installer was not produced." >&2
      exit 1
    fi
    cp "$installer" "$out/SMS-Bridge-$tag-setup.exe"
  else
    skipped+=("Windows installer (build it on Windows)")
  fi
  say "built"
  ls -l "$out"
fi

if [ "$want_publish" = 1 ]; then
  say "publish $tag"
  if [ -n "$(git status --porcelain)" ]; then
    echo "The working tree has uncommitted changes; nothing was published." >&2
    exit 1
  fi
  git fetch --quiet origin
  if ! git merge-base --is-ancestor HEAD origin/main; then
    echo "HEAD is not on origin/main yet. Push first, then publish." >&2
    exit 1
  fi
  files=()
  for f in "$out"/*.apk "$out"/*.exe; do
    [ -e "$f" ] && files+=("$f")
  done
  if [ "${#files[@]}" -eq 0 ]; then
    echo "Nothing built for $tag in $out. Run the build step first." >&2
    exit 1
  fi
  if gh release view "$tag" --repo "$REPO" >/dev/null 2>&1; then
    gh release upload "$tag" --repo "$REPO" --clobber "${files[@]}"
  else
    gh release create "$tag" --repo "$REPO" --target "$(git rev-parse HEAD)" --prerelease --latest=false \
      --title "Dev build $tag" \
      --notes "Development build of $(git rev-parse HEAD), built and tested on the developer's machine (GitHub Actions was not available). Not for general use.
Install the APK on your phone; install the Windows .exe on your PC." \
      "${files[@]}"
  fi
  # What CI's "Tag finished phases" job did: tag the commit that added each docs/PHASE-N.md.
  for f in docs/PHASE-*.md; do
    [ -e "$f" ] || continue
    n=$(basename "$f" .md | sed 's/PHASE-//')
    ptag="phase-$n"
    if git rev-parse -q --verify "refs/tags/$ptag" >/dev/null; then continue; fi
    psha=$(git log --diff-filter=A --format=%H -1 -- "$f")
    git tag -a "$ptag" "$psha" -m "Phase $n, see $f"
    git push origin "$ptag"
    echo "tagged $ptag at ${psha:0:7}"
  done
  gh release view "$tag" --repo "$REPO" --json assets --jq '.assets[].name'
fi

if [ "${#skipped[@]}" -gt 0 ]; then
  say "NOT RUN on this machine"
  for s in "${skipped[@]}"; do echo "  - $s"; done
  say "done, with steps skipped: ${*:-check}"
  # Not a pass: whoever reads only the exit code must not take this for green.
  exit 3
fi
say "done: ${*:-check}"
