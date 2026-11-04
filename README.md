# AGY Switch

A macOS menu-bar app for switching between Google accounts you personally own in
Antigravity (Hub, IDE, and `agy`). It speaks the same token format and Keychain
layout as the sibling CLI `../antigravity-account-switcher/agy-switch.py`, so
profiles are interchangeable.

## Build

```bash
swift build
swift test
```

Requires Swift 6.4+ and macOS 14+. SwiftPM only; there is no Xcode project.

## Package

```bash
./Scripts/package_app.sh
```

Produces `dist/AGY Switch.app` (ad-hoc signed, `LSUIElement`, no Dock icon).

## Run

```bash
./Scripts/run.sh
```

Packages, stops any existing AGY Switch instance, and opens the app. The menu-bar
icon is a left/right arrow. `swift run` also works for development, but launch-at-login
will report an error because the process is not bundled.

## Status (read-only)

```bash
"dist/AGY Switch.app/Contents/MacOS/AGYSwitch" --status
```

Prints one JSON object and exits 0 without showing UI:

```json
{"live":"me@example.com","profiles":["me@example.com","work@example.com"]}
```

`live` is the email from the live token (Keychain first, fallback file second) or
`null`. `profiles` is the sorted list of vaulted emails. No token material is printed.

## Architecture

- `AGYSwitchApp` — `@main` MenuBarExtra scene, accessory activation policy, `--status` fast path.
- `Models` — `TokenBundle` (raw JSON dictionary + typed accessors), `Profile`, and the `SwitchPhase`/`SwitchEvent` reducer.
- `TokenCodec` — `go-keyring-base64:` + compact base64 JSON; also decodes the plain-JSON fallback file.
- `SecretBackend` — async `/usr/bin/security` calls for `get`/`set`/`delete` and `dump-keychain` profile enumeration.
- `AccountStore` — live token in `gemini/antigravity`; profiles in `gemini-profile/<email>`; atomic 0600 file mirror.
- `BackendController` — Hub PIDs from `daemon/hub_*.json`, `agy --hub` via `pgrep`, SIGTERM, respawn polling, app relaunch.
- `AppStore` — `@MainActor @Observable` orchestration: refresh, switch, save, remove, add-account watcher.
- `MenuView` — compliance gate, live account card, tappable account rows, switching progress steps, actions, settings toggles.
- `LaunchAtLogin` — `SMAppService.mainApp` register/unregister with failures surfaced as status.
- Tests use an in-memory `FakeSecretBackend` and temp files; no real Keychain or processes.

## Compliance

- Only for Google accounts you personally own; switching is manual, never automatic.
- The app makes no network calls, never contacts Google, and never reads quota.
- No token import/export, no proxying, no request interception, no token logging.
- Tokens stay in the local Keychain and the local fallback file.
- Residual risk: Google's opaque abuse detection could still flag credential swapping.
  The zero-risk alternative is signing out and back in inside Antigravity.
