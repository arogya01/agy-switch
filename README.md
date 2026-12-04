# AGY Switch

A macOS menu-bar app for switching between accounts you personally own in two
providers, Antigravity (Hub, IDE, and `agy`) and ChatGPT (the desktop app and the
`codex` CLI). Each provider is a collapsible section with its own saved accounts.
Antigravity speaks the same token format and Keychain layout as the sibling CLI
`../antigravity-account-switcher/agy-switch.py`, so its profiles are interchangeable.

| Provider | Live credential | Saved accounts (login Keychain) | Restart |
|---|---|---|---|
| Antigravity | Keychain `gemini` / `antigravity`, plus `~/.gemini/jetski-standalone-oauth-token` | service `gemini-profile`, account `<email>` | SIGTERM the Hub and `agy --hub` backends, wait for respawn |
| ChatGPT | `~/.codex/auth.json` (one login, shared with the `codex` CLI) | service `chatgpt-profile`, account `<email>` | quit `ChatGPT.app` (`com.openai.codex`), then relaunch it |

Labels are stored in UserDefaults per provider. Antigravity keeps the original
`agySwitch.label.<email>` keys; ChatGPT uses `agySwitch.chatgpt.label.<email>`.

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
{"antigravity":{"live":"me@example.com","profiles":["me@example.com","work@example.com"]},"chatgpt":{"live":null,"profiles":[]}}
```

`live` is the email from the provider's live credential, or `null`. For Antigravity
it comes from the Keychain first and the fallback file second. For ChatGPT it comes
from the `id_token` claims in `~/.codex/auth.json`. `profiles` is the sorted list of
saved emails. Keys are sorted. No token material is printed.

## Switching

A switch is the same for every provider: re-save the outgoing live credential
(refresh tokens rotate), load the target, install it as the live credential,
restart the provider's app, then verify the live email matches the target.
Only one switch runs at a time across all providers.

"+ Add account" is provider specific. For Antigravity the app only watches for a new
sign-in. For ChatGPT it first saves the live account to the Keychain, deletes
`~/.codex/auth.json`, and restarts ChatGPT.app so it shows its sign-in screen. No
logout endpoint is ever called, so the saved refresh token stays valid. The app then
watches `auth.json` for a new email.

## Architecture

- `AGYSwitchApp`: `@main` MenuBarExtra scene, accessory activation policy, `--status` fast path.
- `ProviderID`, `AccountProvider`, `ProviderDescriptor`, `ProviderRegistry` (`AccountProvider.swift`): one provider value per `ProviderID`, registered in a table. A descriptor carries the copy, glyph, accent key, dialog messages, rate limit, open-app actions and label key prefix, so views and the store never branch on a provider.
- `AntigravityProvider`, `ChatGPTProvider`: the two providers. Each parses its own credential format (`AntigravityCredentials`, `ChatGPTCredentials`) into a `Credential`. ChatGPT process control sits behind the `AppControl` seam.
- `Credential`: raw JSON dictionary (round-trip safe) plus parsed `email`, `expiry` and `detail` (for example "Plus plan").
- `TokenCodec`: `go-keyring-base64:` + compact base64 JSON; also decodes plain JSON files.
- `ProfileVault`: saved accounts for one provider service in the Keychain. `AtomicFile`: temp file + rename, mode 0600, directory 0700.
- `SecretBackend`: async `/usr/bin/security` calls for `get`/`set`/`delete` and `dump-keychain` account enumeration.
- `BackendController`: Antigravity Hub PIDs from `daemon/hub_*.json`, `agy --hub` via `pgrep`, SIGTERM, respawn polling.
- `SwitchPhase`: the pure `reduce` state machine. A busy phase always names its `ProviderID`.
- `AppStore`: `@MainActor @Observable`; per-provider `ProviderState`, one switch state machine, add-account watcher, section open/closed memory (`SectionMemory`).
- `Theme`: every colour, keyed by colour scheme. Views read it from the environment.
- Views: `MenuView`, `ProviderSection`, `AccountRow`, `SwitchProgress`, `AddAccountPanel`, `SettingsFooter`, `ComplianceGate`, `Controls`.
- `LaunchAtLogin`: `SMAppService.mainApp` register/unregister with failures surfaced as status.
- Tests use an in-memory `FakeSecretBackend`, fake providers, a fake `AppControl` and temp files; no real Keychain, files or processes.

## Compliance

- Only for Antigravity (Google) and ChatGPT accounts you personally own; switching is manual, never automatic.
- The app makes no network calls, never contacts Google or OpenAI, and never reads quota.
- No token import/export, no proxying, no request interception, no token logging.
- Tokens stay in the local Keychain, the Antigravity fallback file and `~/.codex/auth.json`.
- Residual risk: Google's opaque abuse detection could still flag credential swapping.
  The zero-risk alternative is signing out and back in inside the app itself.
