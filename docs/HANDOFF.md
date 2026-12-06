# Handoff

Written on 2026-12-05, before the development PC was migrated. Everything
that used to live only on that machine (working notes, the test rig's
know-how, the owner's standing preferences) is written down here, so the
project can be picked up from a fresh clone by any person or coding agent,
whichever model or tool it is. Nothing in this repository depends on a
particular one: [CLAUDE.md](../CLAUDE.md) is plain working rules,
[AGENTS.md](../AGENTS.md) points at it, and the `Co-Authored-By` lines in
commits are attribution only.

Read order for a new session: this file once, then
[STATUS.md](STATUS.md) (the current state), [PLAN.md](PLAN.md) (the roadmap),
and [DECISIONS.md](DECISIONS.md) (why things are the way they are, newest
first).

## 1. What GitHub holds, and what it does not

On GitHub (`mgelsinger/sms-bridge`, public, default branch `main`):

- All source, tests, the protocol spec with its schemas and fixtures, and the
  docs. There was no unpushed commit, stash, or local-only branch when this
  was written.
- Tags `phase-0` to `phase-4`, set by CI on the commit that adds
  `docs/PHASE-N.md`.
- A prerelease `dev-<sha>` for every green push to `main`, each with the
  phone app (`.apk`) and the Windows installer (`-setup.exe`). These are how
  the apps reach the devices; nothing has to be built locally to reinstall.

Never on GitHub, on purpose:

- The PC app's local message store and its pairing. They are the owner's
  private texts and a credential. Section 2 says how they come back.
- Build output, `node_modules`, the Android SDK, the emulator image. All of
  it is reinstalled or rebuilt (section 3).
- Any signing key. None exists: dev builds use a public development key and
  signed releases were deferred (STATUS.md, "Signed releases").

## 2. Getting the apps running again

The phone is the source of truth. If only the PC changes, no text is lost.

New or wiped PC:

1. Download the newest "Dev build" from the repository's Releases page and
   run the `-setup.exe`. It installs per user, without an administrator
   prompt. SmartScreen warns because the installer is unsigned: More info,
   Run anyway.
2. On the phone, open SMS Bridge and tap **Pair a PC**. On the PC, pick the
   phone (or type its address), compare the fingerprint, and enter the
   six-digit code. Approve on the phone.
3. The PC fetches the conversations again from the phone. The first sync
   took about 20 seconds for 30 conversations.
4. On the phone, under **Paired PCs**, tap **Revoke** on the old PC's entry.
5. If the phone had the old PC linked under **Verification codes**, tap
   **Unlink** and link the new PC (STATUS.md has the steps).

What does not come back on a new PC, because it was this PC's own: pinned
and muted conversations, drafts, texts scheduled for later, and which
conversations were read on the PC. To keep them, copy the folder
`%LOCALAPPDATA%\io.github.mgelsinger.smsbridge` to the same place on the new
PC before first start. The pairing itself is not in that folder (the token
is in Windows Credential Manager), so pairing is done again either way.

New or wiped phone:

1. Open the `.apk` from the same release on the phone and install it.
2. Grant the permissions it asks for. Android treats SMS access as a
   restricted setting for sideloaded apps: if the prompt is refused, open App
   info, the three-dot menu, "Allow restricted settings", and grant again.
   Allow it to ignore battery optimization when asked.
3. Tap **Turn on**, then pair the PC as above.
4. In Google Messages, RCS chats stay off (DECISIONS.md, "RCS"), or texts
   sent as RCS never reach the bridge.

## 3. Setting up a development machine

Needed:

- Git, and the GitHub CLI (`gh auth login`) for releases and CI results.
- Node.js 22.
- Rust, stable toolchain (1.82 or newer), with the MSVC build tools on
  Windows. WebView2 is part of Windows 11.
- For Android work: a JDK (CI uses 17; 21 also worked) with `JAVA_HOME`
  set, and the Android SDK with `ANDROID_HOME` set. The SDK needs the
  command-line tools, platform-tools, the emulator, platform and build-tools
  35, and for the emulator the image
  `system-images;android-34;google_apis;x86_64`. The emulator used here was
  an AVD named `smsbridge34` on that image.

Then:

```sh
git clone https://github.com/mgelsinger/sms-bridge.git
cd sms-bridge
npm ci
npm run protocol:check                         # fixtures against schemas
npm test                                       # schema checks and mock phone
cd desktop && npm ci && npm test               # window tests
cargo test -p sms-bridge-core                  # PC core, needs the root npm ci
cd ../android && ./gradlew testDebugUnitTest   # phone JVM tests
```

Most work needs no devices at all: CI builds both apps, runs the JVM tests,
the emulator tests and the Windows build, and publishes the dev build.

Local Android builds: set `GITHUB_RUN_NUMBER` to a number at least as high
as the installed build's version code (9000 worked), or installing over a CI
build fails as a downgrade.

## 4. The test rig, and what it taught

Emulator against the installed Windows app, on one PC:

- The phone app listens only on the emulator's Wi-Fi address (10.0.2.16).
  To reach it from the PC: `adb root`, then inside the emulator
  `iptables -t nat -A OUTPUT -p tcp -d 127.0.0.1 --dport 8765 -j DNAT --to-destination 10.0.2.16:8765`,
  then `adb forward tcp:8765 tcp:8765`, and pair the PC app with
  `127.0.0.1:8765`. Discovery (mDNS) does not cross this.
- Never run `svc wifi disable` on the emulator: Wi-Fi is its only interface
  and adb dies with it. To imitate a dropped connection, DROP port 8765 with
  iptables inside the emulator on a timer.
- Inject a text: `adb emu sms send +15555550100 "hello"`.
- `connectedDebugAndroidTest` uninstalls the app afterwards, so the
  emulator's pairing is lost.
- Compose does not answer `findAccessibilityNodeInfosByText`; instrumented
  tests walk the node tree.

Driving the installed Windows app without a person:

- Start it with the environment variable
  `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--remote-debugging-port=9223` and
  use [tools/dev/cdp.mjs](../tools/dev/cdp.mjs), which reads the window's
  text, clicks by label, and evaluates JavaScript in it.
  `window.__TAURI_INTERNALS__.invoke('app_state')` returns the connection
  state.
- A `window.confirm` (Unpair) blocks the page. Evaluate
  `window.confirm = () => true` first, or ask the person to click.
- "Connected" means the app shows Connected, or the phone logged `/threads`
  and `/contacts` with no `WS closed` after them. An open TCP connection is
  not proof.

The real phone, without a USB data cable (adb Wireless debugging):

- The owner turns on Wireless debugging and opens "Pair device with pairing
  code". The pairing box closes quickly, so find its port right before
  pairing: `adb mdns services` lists `_adb-tls-pairing`, then
  `adb pair <address>:<port>` and he types the code. Then `adb connect` to
  the `_adb-tls-connect` port. Ports change every session. Once paired, adb
  reconnects by itself while Wireless debugging is on.
- Install a build with `tools/scripts/install.sh` (an `adb install -r` of
  the newest dev build), which keeps data, permissions and pairing. The app
  restarts its service by itself after an update.
- To see what the app's own user id can read from a provider without
  touching its data: build `assembleDebugAndroidTest`, install only the test
  APK, run `am instrument -e class ...` against the installed app, read
  logcat, uninstall the test APK.
- Never run Gradle's connected tests while the real phone is attached to
  adb. Gradle runs them on every attached device, they send texts, and they
  uninstall the app. Check `adb devices` first.
- On that phone, while it dozes, every provider query costs 70 to 400 ms.
  Count queries; anything per conversation or per message is a problem.

## 5. Working with the owner

Mickey is the owner and only user. These are his standing preferences, in
his words where quoted, with the date. They are as binding as the rules in
CLAUDE.md.

- **Everything goes to `main` and is pushed.** 2026-11-20: "I would like
  everything to pretty much always be merged into main and pushed. We can
  work out bugs as we run into them." Finished work with green CI is pushed
  without asking. A branch or draft pull request is fine to prove a risky
  change on CI, and is merged as soon as it passes. Say what was not
  verified on his real devices. Destructive git (force-pushing `main`,
  rewriting history) still needs his explicit yes.
- **Every texting feature works both ways.** 2026-11-20: "This should all
  be 100% bidirectional." Build the PC-to-phone direction in the same piece
  of work, or say up front which direction is missing and why.
- **The app never becomes the phone's default SMS app.** 2026-11-20: "I
  don't want to make this the default phones texting app." Do not propose
  it, or features only the default app can do.
- **Nothing built into Windows for phone functions without asking.**
  2026-11-20: "I don't trust anything built into Windows natively." He has
  since accepted Windows' own Bluetooth calling for phase 7 (DECISIONS.md,
  "Calls"). Anything else of that kind (Phone Link and the like) is raised
  with him first.
- **Ask for a manual step once; a flat no is final.** He is glad to do
  quick things only a person can do (tap a permission prompt, type a pairing
  code, say what the screen shows) and wants to be asked rather than watch a
  slow workaround. Do everything that can be done without him first, and do
  not stack several asks in a row. When he refuses, do not ask again or
  rephrase: find other evidence, record it in DECISIONS.md, and move on. He
  refused the Wi-Fi-drop-mid-send check on his real phone for good.
- **Hands off his number and his line.** Never send a text from his number,
  place or answer a call, or disturb the phone's connectivity on your own
  initiative. Permission prompts, pairing approval and the pairing code are
  his to do.
- **His texts stay private.** When looking at his phone or the PC's store,
  work with ids, counts and flags. Never print a message body or a phone
  number, and never put either in the repository, which is public.
- **Be blunt and plain.** He asked to be told directly whether his steering
  helps. Reports are in plain language: what changed, what was checked on
  real devices, what was not.
- **Decisions already made** are in DECISIONS.md and are not reopened:
  signed releases wait until he wants to share the app, the Windows
  installer stays unsigned, dev and release builds share one app id, RCS is
  off on his phone.

## 6. Shell and git notes for Windows

- `core.autocrlf` was true on the old machine: the checkout is CRLF and
  commits are normalised to LF, unless a file contains a lone carriage
  return. Then git treats it as binary and commits the CRLFs, which broke
  `tools/scripts/ci-emulator-test.sh` on CI once. Never let a script write a
  bare `\r`.
- More than one session has worked in the same folder. Do not switch
  branches in a shared checkout; use `git worktree add` for a side branch.
  Commit with explicit paths, never `git add -A`, so another session's
  unfinished files are not swept in. Pull with rebase before pushing.
- Only push to `main` what is green on its own: every push to `main` runs
  CI and publishes a build. The protocol rule (spec, schemas and fixtures
  first, in their own commit) turns CI red until the code follows, so push
  the two together.
- CI also runs `cargo fmt --check` and `cargo clippy -- -D warnings` for
  both Rust crates (`desktop/core`, `desktop/src-tauri`). Run them locally.
- Waiting for CI: `gh run watch <id> --exit-status --interval 30`, and
  failures as annotations with
  `gh api repos/mgelsinger/sms-bridge/commits/<sha>/check-runs`.
- In shell heredocs, quotes and backticks inside embedded scripts get
  mangled. Put such scripts in a file and run the file.

## 7. Where things stood on 2026-12-05

STATUS.md is the source of truth; this is the short version.

- Phases 0 to 4 are done and tagged. Phase 5 (default SMS app) is dropped.
  Phase 6 (calls over the bridge) is built and waiting for its desk
  checklist, [CALLS-DESK.md](CALLS-DESK.md). Phase 7 (voice on the PC over
  Bluetooth) is not started.
- Built after phase 4, on `main`, tested by CI, not yet tried in real use:
  sending pictures and group replies (MMS), video and audio playback, saving
  attachments, contact photos, reactions both ways, starting group texts,
  forward, copy, links, drafts, send later, pin, mute, mark unread, search
  hits opening at the message, and the companion link for verification
  codes.
- Waiting for the owner at his desk, in the order that teaches the most:
  send a picture from the PC; reply in a group; react to a text from an
  iPhone user and from an Android user and ask what they saw; link the PC
  under Verification codes and request a real login code; the calls
  checklist.
- Three Dependabot pull requests were open (#13 cargo, #14 npm, #15 gradle).
  Earlier grouped ones were toolchain migrations with red CI and were
  closed; check CI before merging any.
- The branch `worktree-features-media` on GitHub is fully contained in
  `main` and can be deleted.
