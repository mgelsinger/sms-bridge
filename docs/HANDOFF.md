# Handoff

Written on 2026-12-05, before the development PC was migrated. Everything
that used to live only on that machine (working notes, the test rig's
know-how, the owner's standing preferences) is written down here, so the
project can be picked up from a fresh clone by any person or coding agent,
whichever model or tool it is. Nothing in this repository depends on a
particular one: [CLAUDE.md](../CLAUDE.md) is plain working rules,
[AGENTS.md](../AGENTS.md) points at it, and the `Co-Authored-By` lines in
commits are attribution only.

Read order: this file, then [STATUS.md](STATUS.md) (the current state),
[PLAN.md](PLAN.md) (the roadmap; it is the original brief, and where it
disagrees with STATUS.md or DECISIONS.md, those win), and
[DECISIONS.md](DECISIONS.md) (why things are the way they are, newest
first).

## 1. What GitHub holds, and what it does not

On GitHub (`mgelsinger/sms-bridge`, public, default branch `main`):

- All source, tests, the protocol spec with its schemas and fixtures, and the
  docs. There was no unpushed commit, stash, or local-only branch when this
  was written.
- Tags `phase-0` to `phase-4`. `tools/scripts/local-ci.sh publish` sets
  `phase-N` on the commit that adds `docs/PHASE-N.md` (CI did until
  2026-12-06).
- A prerelease `dev-<sha>` for every build: the Windows installer
  (`SMS-Bridge-dev-<sha>-setup.exe`) and the phone app
  (`sms-bridge-dev-<sha>.apk`). Until 2026-12-06 GitHub Actions made one for
  every green push to `main`, the two files in two separate runs, so an
  older entry can carry only the installer. Since then they are built and
  uploaded from the developer's machine (section 3, "Without GitHub
  Actions"). Use the newest entry that lists the file you need. All are
  prereleases, so there is no "latest" release and `gh release view` needs
  the tag. These builds are how the apps reach the devices; nothing has to
  be built to reinstall.
- The abandoned Android 17 CI experiment (DECISIONS.md, "Phase 4") is not on
  any branch. Its workflow is still fetchable:
  `git fetch origin refs/pull/10/head`.

GitHub-side settings, which a clone does not carry (checked 2026-12-05):
none are needed. There are no Actions secrets, variables or environments,
no branch protection or rulesets, and no deploy keys. The workflows use only
the built-in token: its default is read-only and the publishing jobs ask for
`contents: write` themselves. Dev builds are signed with the committed
`android/app/dev-debug.keystore` (a public development key, not a release
key), so every CI build installs over every other. The phone app's version
code is the `android` workflow's run number (79 at dev-8660280). Renaming
`.github/workflows/android-build.yml` or moving to a new repository can
start that count again at 1, and the phone then refuses the build as a
downgrade: add an offset to `versionCode` in `android/app/build.gradle.kts`
in the same change.

Never on GitHub, on purpose:

- The PC app's local message store and its pairing. They are the owner's
  private texts and a credential. Section 2 says how they come back.
- Build output, `node_modules`, the Android SDK, the emulator image, and
  the built `tools/calls-probe` program. All of it is reinstalled or rebuilt
  (section 3).
- Any release signing key. None exists: signed releases were deferred
  (STATUS.md, "Signed releases").

What no document can hold: the GitHub sign-in. Logins saved on a PC (`gh`,
Git Credential Manager) go with that PC; on a new one, `gh auth login` and a
browser sign-in bring them back.

## 2. Getting the apps running again

The phone is the source of truth. If only the PC changes, no text is lost.

New or wiped PC:

1. Open the repository's Releases page, take the newest "Dev build" that
   lists a file ending in `-setup.exe`, and run that file. It installs for
   the current user only, without an administrator prompt. SmartScreen warns
   because the installer is unsigned: More info, Run anyway.
2. Phone and PC must be on the same network. On the phone, open SMS Bridge
   and tap **Pair a PC**. On the PC, pick the phone from the list (or type
   the address the phone shows), compare the fingerprint groups with the
   phone's screen, tick "Every group matches what the phone shows", type
   the six-digit code, and click Pair. Then tap **Allow** on the phone. The same
   steps, with what to do when the PC cannot find the phone, are in
   [DESK-CHECKLIST.md](DESK-CHECKLIST.md).
3. The PC fetches the conversations again from the phone. The first sync
   took about 20 seconds for 30 conversations.
4. On the phone, under **Paired PCs**, tap **Revoke** on the old PC's entry.
   Revoke acts at once, without asking. If two entries carry the same name,
   the old one has the older "Paired" date.
5. If the phone had the old PC linked under **Verification codes**, tap
   **Unlink**, pair the phone with the new PC in Windows' Bluetooth settings,
   and link again (STATUS.md has the steps).
6. On the phone, under Developer options, Wireless debugging, Paired
   devices, remove the old PC, and switch Wireless debugging off until an
   agent needs it again.
7. If the old PC or its drive is leaving the owner's hands, erase it
   properly (Windows "Reset this PC", Remove everything, Clean data). It
   holds the local message store and, until step 4, a working pairing.

What does not come back on a new PC, because it was that PC's own: pinned
and muted conversations, drafts, texts scheduled for later, and which
conversations were read on the PC. A text scheduled on the old PC that has
not gone out yet is never sent: send it or write it down before the wipe.

Copying `%LOCALAPPDATA%\io.github.mgelsinger.smsbridge` to the new PC does
not bring these back with builds up to dev-8660280. The pairing token is not
in that folder (it is in Windows Credential Manager), so a copied store
starts as "This PC was removed on the phone. Pair again.", and the only way
to the pairing screen is Unpair in the status menu, which deletes the stored
conversations and with them pins, mutes, read marks and scheduled texts.
Only drafts and the status-menu switches survive. If a copy is made anyway:
quit SMS Bridge from its tray icon first, copy the whole folder to a private
drive, and never put it in this repository. A "Pair again" route that keeps
the store when the same phone is paired again is an open item in STATUS.md.

New or wiped phone:

1. Open the `.apk` from the same release on the phone and install it.
2. Open SMS Bridge and tap **Grant permissions**; allow SMS, contacts and
   notifications. Android treats SMS access as a restricted setting for
   sideloaded apps: if it refuses, open App info, the three-dot menu, "Allow
   restricted settings", go back and grant again. Tap **Allow background use** and accept.
3. Tap **Turn on**, then pair the PC as above. The PC cannot use the old
   pairing with a new phone: it shows "Phone identity changed. Pair again."
   if the new phone took the old one's address, and otherwise keeps showing
   "Phone unreachable, retrying in N s". Either way open the ••• menu beside
   the connection status, choose "Unpair…", confirm, and pair again.
4. In Google Messages, RCS chats stay off (DECISIONS.md, "RCS"), or texts
   sent as RCS never reach the bridge.

Updating the apps later, with data and pairing kept:

- Phone: `tools/scripts/install.sh` with the phone attached to adb (an
  `adb install -r` of the newest dev build that has an APK). The app
  restarts its service by itself. Or open the `.apk` on the phone.
- PC: download the `-setup.exe` (`gh release download dev-<sha> --repo
  mgelsinger/sms-bridge --pattern "*setup.exe"`), quit the app from its tray
  icon, copy the `sms-bridge.db*` files in
  `%LOCALAPPDATA%\io.github.mgelsinger.smsbridge` into a
  `backup-before-<sha>` folder beside them (never open them), run the
  installer with `/S` for a silent install, start the app, and confirm it
  shows Connected.

## 3. Setting up a development machine

Needed:

- Git, and the GitHub CLI (`gh auth login`) for releases and CI results.
- Node.js 22.
- Rust, stable toolchain (1.90 or newer: the Tauri crates pinned in
  `desktop/Cargo.lock` require it), with the MSVC build tools on Windows.
  WebView2 is part of Windows 11.
- For Android work: a JDK (CI uses 17; 21 also worked) with `JAVA_HOME`
  pointing at it, and the Android SDK with `ANDROID_HOME` pointing at it
  (normally `%LOCALAPPDATA%\Android\Sdk`). `adb` and `emulator` are not on
  PATH by default: call them by full path or add `platform-tools` and
  `emulator` to PATH. The emulator needs the "Windows Hypervisor Platform"
  feature switched on.

Versions that worked on the old machine: Node 22.22, Rust 1.96, JDK 21,
gh 2.93, git 2.54.

Android SDK and emulator, from the command-line tools (accept the licences
when asked; the Android Gradle Plugin fetches the build-tools it needs):

```sh
sdkmanager "platform-tools" "emulator" "platforms;android-35" "system-images;android-34;google_apis;x86_64"
avdmanager create avd -n smsbridge34 -k "system-images;android-34;google_apis;x86_64" -d pixel_6
emulator -avd smsbridge34
```

Then:

```sh
git clone https://github.com/mgelsinger/sms-bridge.git
cd sms-bridge
npm ci
npm run protocol:check                         # fixtures against schemas
npm test                                       # schema checks and mock phone
cd desktop && npm ci && npm test               # window tests
npm run typecheck
cargo test -p sms-bridge-core                  # PC core, needs the root npm ci
cd ../android && ./gradlew testDebugUnitTest   # phone JVM tests
```

Every one of the device-free commands above was run green from a fresh
clone on 2026-12-05.

### Without GitHub Actions

On 2026-12-06 the owner ran out of GitHub Actions minutes. The last runs
that completed were green, on d56c1b7. The workflows are still in
`.github/workflows` and describe what must pass, but do not count on them
running. [tools/scripts/local-ci.sh](../tools/scripts/local-ci.sh) does the
same work on the developer's machine, from Git Bash on Windows:

```sh
tools/scripts/local-ci.sh                # check: every test and lint that needs no device
tools/scripts/local-ci.sh emulator       # the phone app's end-to-end tests, on a running emulator
tools/scripts/local-ci.sh build          # the .apk and the -setup.exe into build/dev-<sha>/
tools/scripts/local-ci.sh publish        # upload them as the prerelease dev-<sha>, set phase tags
```

- "Green" now means `local-ci.sh check emulator` passed on the commit with
  nothing listed under "NOT RUN on this machine" (the script exits with
  code 3 when it had to skip something). Run it before pushing, and say in
  the report that it was run locally and what was not run.
- `emulator` needs the emulator started first (`emulator -avd smsbridge34`)
  and refuses to run if anything that is not an emulator is attached to adb.
- `build` needs a clean tree: a dev build is named after its commit. The
  installer is built on Windows only. `publish` needs the commit on
  `origin/main` and the GitHub CLI.
- Version codes: CI used its run number (83 at dev-d56c1b7). Local builds
  use 1000 plus the number of commits, which is higher and grows with every
  commit, so each build installs over the last. If Actions ever builds
  again, give `versionCode` in `android/app/build.gradle.kts` an offset
  above the last local build, or the phone refuses CI's builds as a
  downgrade.
- A push still starts the workflows if Actions is switched on. While there
  are no minutes they only fail; end the commit message with `[skip ci]` to
  keep them from starting.

All four steps were run on 2026-12-06 on the old machine: `check` and
`emulator` (10 of 10) passed, and the build of the commit that added the
script was published with `publish`.

Most work still needs no real devices: the mock phone, the JVM tests and
the emulator cover everything but the owner's phone and carrier.

Local Android builds: use `tools/scripts/local-ci.sh build`, which sets the
version code (1000 plus the commit count). Do not set `GITHUB_RUN_NUMBER`
yourself for anything that goes onto the real phone: a higher number there
makes every later build fail as a downgrade. On the emulator only, to
instrument the installed app with a locally built test APK, set it equal to
the installed version code.

On Windows, clone into a short path (for example `C:\src\sms-bridge`). In a
deep folder the installer build fails with `LNK1104: cannot open file`,
because paths under `desktop\target` pass 260 characters.

## 4. The test rig, and what it taught

Emulator against the installed Windows app, on one PC:

- The phone app listens only on the emulator's Wi-Fi address (10.0.2.16).
  To reach it from the PC: `adb root`, then inside the emulator
  `iptables -t nat -A OUTPUT -p tcp -d 127.0.0.1 --dport 8765 -j DNAT --to-destination 10.0.2.16:8765`,
  then `adb forward tcp:8765 tcp:8765`, and pair the PC app with
  `127.0.0.1:8765`. Discovery (mDNS) does not cross this.
- Never run `svc wifi disable` on the emulator: Wi-Fi is its only interface
  and adb dies with it; only restarting the emulator recovers. To imitate a
  dropped connection, DROP port 8765 with iptables inside the emulator on a
  timer.
- Inject a text: `adb emu sms send +15555550100 "hello"`.
- Drive the emulator's screen with
  [tools/dev/phone-ui.ps1](../tools/dev/phone-ui.ps1) (`uiautomator dump`
  for labels and bounds, `input tap` for taps). Emulator only.
- `connectedDebugAndroidTest` uninstalls the app afterwards, so the
  emulator's pairing is lost.
- Compose does not answer `findAccessibilityNodeInfosByText`; instrumented
  tests walk the node tree.
- In Git Bash, paths that start with `/` in adb arguments get rewritten to
  Windows paths. Prefix the command with `MSYS_NO_PATHCONV=1`.

Driving the installed Windows app without a person:

- Quit SMS Bridge from its tray icon first: only one copy runs, so a second
  start only shows the running one and the port never opens. Start it with
  the environment variable
  `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--remote-debugging-port=9223` set
  for that one process (never with `setx`), and use
  [tools/dev/cdp.mjs](../tools/dev/cdp.mjs) (Node 22 or newer): `state`,
  `wait`, `click`, `type`, `eval`, `file`. Afterwards quit and start the app
  normally so the port is closed.
- On the owner's real PC never print the window's text: it is his messages
  and numbers. The tool refuses `text` unless told otherwise. Use `state`,
  `wait`, `click`, and `eval` expressions that return ids, counts and flags.
  `window.__TAURI_INTERNALS__.invoke('app_state')` returns the connection
  state.
- A `window.confirm` (Unpair) blocks the page. Against the emulator or the
  mock phone, evaluate `window.confirm = () => true` first. On the owner's
  PC, Unpair deletes his stored conversations, pins, mutes and scheduled
  texts: it is his click. So are Send, Call and Answer.
- "Connected" means the app shows Connected, or the phone logged `/threads`
  and `/contacts` with no `WS closed` after them. An open TCP connection is
  not proof.

The real phone, without a USB data cable (adb Wireless debugging):

- The owner switches on Wireless debugging (Settings, System, Developer
  options) and opens "Pair device with pairing code". Run
  [tools/dev/adb-pair.ps1](../tools/dev/adb-pair.ps1) in a terminal he can
  type into: it finds the pairing port (`adb mdns services` lists
  `_adb-tls-pairing`), runs `adb pair`, he types the code, and it connects
  to the `_adb-tls-connect` port. The pairing box closes quickly, so the
  port is looked up right before pairing. Ports change every session. Once
  paired, adb reconnects by itself while Wireless debugging is on.
- Set `ANDROID_SERIAL` to the phone's entry from `adb devices` so every
  command goes to it and nothing else.
- Install a build with `tools/scripts/install.sh`, which keeps data,
  permissions and pairing.
- To see what the app's own user id can read from a provider without
  touching its data: build `assembleDebugAndroidTest`, install only the test
  APK, run `am instrument -e class ...` against the installed app, read
  logcat, uninstall the test APK. This works because both carry the
  committed dev key. `run-as ... content query` is blocked.
- Never run Gradle's connected tests while the real phone is attached to
  adb. Gradle runs them on every attached device, they send texts, and they
  uninstall the app. adb also reconnects to a paired phone by itself. Run
  them with `tools/scripts/local-ci.sh emulator`, which starts adb with
  `ADB_MDNS=0` and refuses to go on unless only emulators are attached.
  Plain `./gradlew connectedCheck` fails anyway: the tests wait for texts
  and calls that `tools/scripts/ci-emulator-test.sh` injects from the host.
- Read the phone app's log with `adb logcat -d -s SmsBridge:I`. Each request
  line ends with its status and "in N ms"; the log never holds message
  content. The same lines are on the app's main screen under Recent events.
- On that phone, while it dozes, every provider query costs 70 to 400 ms.
  Count queries; anything per conversation or per message is a problem.

## 5. Working with the owner

Mickey is the owner and only user. The first four points are his decisions,
quoted with their dates. The rest are how earlier sessions learned to work
with him: the quotes are his, the rules drawn from them are the agent's
reading. All of it is as binding as the rules in CLAUDE.md until he says
otherwise.

His decisions:

- **Everything goes to `main` and is pushed.** 2026-11-20: "this isn't
  going to some high-end company for production or something. I would like
  everything to pretty much always be merged into main and pushed. We can
  work out bugs as we run into them." Push finished work without asking
  first once the local checks pass (`tools/scripts/local-ci.sh`); do not
  stop to ask whether to merge. A side branch is fine for a risky change,
  and is merged as soon as it passes.
  Say what was not verified on his real devices. Destructive git
  (force-pushing `main`, rewriting history) still needs his explicit yes.
- **Every texting feature works both ways.** 2026-11-20: "This should all
  be 100% bidirectional." The goal is the phone's texting on the PC; a
  feature that can be seen but not done sends him back to the phone. Build
  the PC-to-phone direction in the same piece of work, or say up front
  which direction is missing and why, and name one-way gaps in the report.
- **The app never becomes the phone's default SMS app.** 2026-11-20: "I
  don't want to make this the default phones texting app." Do not propose
  it, or features only the default app can do. If one comes up (marking
  read or deleting on the phone, blocking, the restricted MMS rows), say it
  needs the default role and move on, or look for a route that does not
  (DECISIONS.md, "Not the default SMS app").
- **Nothing built into Windows for phone functions without asking.**
  2026-11-20: "the closer we get to cloning the phone on Windows the better
  ... I don't trust anything built into Windows natively." He has since
  accepted Windows' own Bluetooth calling for phase 7 (DECISIONS.md,
  "Calls"). Anything else of that kind (Phone Link and the like) is raised
  with him first. Plain parts of Windows the app already uses (the WebView2
  window, the taskbar dot, the Run key) he has not questioned.

Working rules (the agent's reading):

- **Ask for a manual step once, with the reason, after doing everything
  possible without it.** On 2026-11-11 he offered to help with things only
  a person at the desk can do or see quickly, rather than watch a slow
  workaround. Do not stack several asks in a row (he objected when several
  steps were handed back to him in succession). He asked to be told bluntly
  whether his steering helps: say when something he noticed helped, and say
  when a pause is deliberate so the window does not look stuck. Quick
  things he has done gladly: tapping a permission prompt, typing a pairing
  code, clicking a native dialog, confirming that a pop-up appeared, reading
  the phone's screen, sending a text himself.
- **A flat no is final.** He declined the Wi-Fi-drop-mid-send check on his
  real phone for good (DECISIONS.md, "Phase 3 gate"). Do not ask again or
  rephrase: find other
  evidence (emulator, logs, automated tests), record it in DECISIONS.md,
  and move on.
- **Hands off his number and his line.** He refused a proposal to send a
  text from his number. Never send a text from his number, place or
  answer a call, or disturb the phone's connectivity on your own initiative.
  Permission prompts, pairing approval and the pairing code are his to do.
- **Dev builds may be installed on his devices when useful.** 2026-11-20:
  "you can install the dev version whenever is most useful". Keep data and
  pairing (section 2, "Updating the apps later") and say that it was done.
- **His texts stay private.** When looking at his phone or the PC's store,
  work with ids, counts and flags. Never print a message body or a phone
  number, and never put either in the repository, which is public.
- **Reports are blunt, short and plain.** What changed, what was checked on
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
  bare `\r`. `.gitattributes` now keeps `*.sh` at LF.
- `grep -c $'\r'` reports 0 even when a file has CRLF. Count carriage
  returns on the raw bytes, and check what was committed with
  `git cat-file -p HEAD:path`.
- More than one session has worked in the same folder. Do not switch
  branches in a shared checkout; use `git worktree add` for a side branch.
  Commit with explicit paths, never `git add -A`, so another session's
  unfinished files are not swept in. Pull with rebase before pushing. A
  push from any session sharing the checkout carries every local commit on
  `main`, so only commit there what is green on its own.
- Only push to `main` what passes `tools/scripts/local-ci.sh` (while
  Actions ran, every push ran CI and published a build). The protocol rule
  (spec, schemas and fixtures first, in their own commit) fails the checks
  until the code follows, so push the two together.
- When GitHub Actions is available again, to prove something on CI without
  touching the branch or the index:
  `GIT_INDEX_FILE=.git/tmp-index git read-tree HEAD`, `git add` the files
  with the same variable set, `git write-tree`,
  `git commit-tree <tree> -p HEAD -m ...`, then
  `git push origin <commit>:refs/heads/ci/<name>` and open a draft pull
  request.
- CI also runs, in `desktop`: `cargo fmt --all --check`,
  `cargo clippy --workspace --all-targets -- -D warnings` (the whole
  workspace on the Windows job, the core alone on Linux), and
  `npm run typecheck`. Run them locally before pushing.
- Waiting for CI: `gh run watch <id> --exit-status --interval 30` (wrap it
  in `timeout 590` where a tool limits commands to ten minutes), and
  failures as annotations with
  `gh api repos/mgelsinger/sms-bridge/commits/<sha>/check-runs`.
- In shell heredocs, quotes and backticks inside embedded scripts get
  mangled ("unexpected EOF while looking for matching quote"; a backtick in
  a double-quoted string runs as a command). Put such scripts in a file and
  run the file.
- PowerShell refuses unsigned scripts by default: run the ones in
  `tools/dev` with `powershell -ExecutionPolicy Bypass -File <script>`.

## 7. Where things stood on 2026-12-05

STATUS.md is the source of truth; this is the short version.

- Phases 0 to 4 are done and tagged. Phase 5 (default SMS app) is dropped.
  Phase 6 (calls over the bridge) is built and waiting for its desk
  checklist, [CALLS-DESK.md](CALLS-DESK.md); `docs/PHASE-6.md` and the
  `phase-6` tag follow when Part A passes on his hardware. Phase 7 (voice on
  the PC over Bluetooth) is not started.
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
  closed; these three were red on CI on 2026-12-01, so run
  `tools/scripts/local-ci.sh check emulator` on a branch before merging it.
- The branch `worktree-features-media` on GitHub was rebased onto `main`,
  not merged: each of its commits has an identical patch on `main`. GitHub
  shows it as ahead; delete it with
  `git push origin --delete worktree-features-media`.
