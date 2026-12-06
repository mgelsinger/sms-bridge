# sms-bridge

Self-hosted Android-to-Windows SMS bridge. The phone is the source of truth;
the PC is a paired LAN client. Before any work read docs/HANDOFF.md (setup,
the test rig, and the owner's standing preferences, which are as binding as
the rules here), then docs/STATUS.md, then docs/PLAN.md. PLAN.md is the
original brief: where it disagrees with STATUS.md or docs/DECISIONS.md,
those win.

## Non-negotiables
- No network calls to anything but the paired phone. No telemetry, no update
  checks, no crash reporting, no Google Play Services or Firebase.
- TLS everywhere, fingerprint pinned on the PC. Never add a "skip verification"
  option, even for development. Use tools/mock-phone with its own test cert.
- Message bodies never appear in logs at the default level.
- Do not make the app the default SMS handler. Phase 5 was dropped by the
  owner on 2026-11-20 (docs/DECISIONS.md, "Not the default SMS app").

## How to work
- Work one phase at a time as defined in docs/PLAN.md. Finish the phase, run its
  acceptance checks, write a short docs/PHASE-N.md summary of what was built and
  what was tested. `tools/scripts/local-ci.sh publish` tags the commit that
  adds that file as `phase-N` (CI did this while Actions ran).
- Keep going into the next phase when CI can prove the gate (unit tests,
  emulator tests, Windows build). Stop and wait for review only when a gate
  needs the real phone or the real PC. GitHub Actions is not available since
  2026-12-06 (out of minutes): `tools/scripts/local-ci.sh` is CI until it
  is, and "green" means it passed locally.
- Before adding a dependency, state what it is for and why the standard library
  or an existing dependency does not cover it. Prefer fewer, well-known crates
  and libraries.
- The protocol in protocol/PROTOCOL.md is the contract. If an implementation
  need requires changing it, change the spec, schemas, and fixtures first, in
  their own commit, then the code.
- Every bug fix gets a regression test. Every protocol message gets a fixture.
- Ask when the plan is ambiguous or when a decision cannot be reversed without
  data loss. Otherwise choose and record the choice in docs/DECISIONS.md.

## Layout
- protocol/   spec, JSON schemas, fixtures (shared by both apps' tests)
- android/    Kotlin, Ktor, Compose. Build: `./gradlew assembleDebug`
- desktop/    Tauri 2 (Rust) + React/TS. Build: `npm run tauri dev`.
              desktop/core is the Rust core and has the tests;
              desktop/src-tauri is the Windows shell around it.
- tools/      mock-phone server, CI helpers (ci/), install script (scripts/),
              developer tools for driving the apps (dev/), calls-probe

## Commands
- Protocol check:   `npm run protocol:check` (validates fixtures against schemas)
- Android tests:    in android/, `./gradlew test` (JVM). Emulator tests:
                    `tools/scripts/local-ci.sh emulator` from the repo root.
                    Plain `./gradlew connectedCheck` fails: the tests wait
                    for texts and calls that ci-emulator-test.sh injects.
                    Emulator only, never with the real phone attached: they
                    send texts and uninstall the app
- Desktop tests:    `cargo test -p sms-bridge-core` in desktop (after `npm ci`
                    at the repo root, for the mock phone) and `npm test` in
                    desktop
- All checks, as CI ran them: `tools/scripts/local-ci.sh` (add `emulator`,
                    `build`, `publish`; see docs/HANDOFF.md, section 3)
- Install to phone: `tools/scripts/install.sh` (newest dev build, adb install -r)
- Inject a text on the emulator: `adb emu sms send +15555550100 "hello"`

## Style
- Kotlin: official style, coroutines over callbacks, no RxJava.
- Rust: clippy clean with `-D warnings`, no `unwrap()` outside tests.
- TypeScript: strict mode, no `any`, plain CSS modules, no UI component library.
- Hyphens, not em dashes, in all prose and comments.
