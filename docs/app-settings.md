# App settings (design)

Status: proposed, not built. Decision: [ADR 0018](adr/0018-app-settings-through-the-agent-helper.md), superseding [ADR 0017](adr/0017-app-setting-toggles.md) once accepted.

Lets the owner change settings that other apps keep in their own macOS preferences, from the launcher or a shortcut, for apps the owner enables one by one. The first use is Sandbar Stream's connection to this Mac, shipped under ADR 0017 as a built-in toggle; this replaces it.

## Owner experience

**Settings › App Settings**

1. **Enable an app.** Choose an installed app. Sandboxed apps and Apple's are listed as unavailable, with the reason. Enabling one is a deliberate choice; disabling it keeps its commands but stops them running.
2. **Add a command.** Volant lists the app's saved settings that are booleans, numbers or short text, with current values. Choose a key, then what the command does:
   - **Toggle**: flip a boolean.
   - **Set**: write one value.
   - **Cycle**: step through two to eight values of the key's type.
3. **Name it and, optionally, give it a shortcut.** The shortcut uses the same recorder and duplicate checks as other global shortcuts.

A note under each app says that many apps read settings only at launch; Volant never restarts them.

**Launcher.** Each command is a row (searchable by its name and the app's name) showing the app's icon and the current value. Return runs it and keeps the launcher open with the new value; failures explain themselves ("Stream no longer has this setting"). A shortcut runs it without showing Volant and beeps on failure.

## Configuration

Per-Mac in `config.json`, never in `SettingsSync.keys`, patched by narrow stale-checked updates that keep unknown fields, and listed for confirmation on backup import:

```json
"appSettings": {
  "enabledApps": ["com.sandbar.dock"],
  "commands": [
    {
      "id": "6f0c…",
      "name": "Stream connection",
      "bundleIdentifier": "com.sandbar.dock",
      "key": "connectionEnabled",
      "action": { "toggle": true },
      "hotKey": "control+option+s"
    }
  ]
}
```

`action` is one of `{ "toggle": true }`, `{ "set": <value> }` or `{ "cycle": [<value>, …] }`. Values are JSON booleans, numbers or strings.

## The agent helper

Two methods on `VolantAgentHost`, behind its existing code-signing check:

- `appPreferences(bundleID) -> [AppPreferenceEntry]`: for the Settings picker only. At most 500 keys; keys of at most 200 UTF-16 units; values only when boolean, number or text of at most 200 units, otherwise omitted with their type named. Read on use, never cached, logged or persisted.
- `setAppPreference(bundleID, key, value, expected) -> AppPreferenceResult`: refuses unless:
  - the bundle ID resolves to an installed application, not `com.apple.*`, the global domain, a Volant bundle, loginwindow or SecurityAgent;
  - the app's signature carries no `com.apple.security.app-sandbox` entitlement;
  - the value is a boolean, number or text of at most 200 units;
  - the key exists with the same type, and its current value equals `expected`.

  It then writes through `CFPreferencesSetAppValue`, flushes with `CFPreferencesAppSynchronize`, reads back and returns the new value, or a `HostMessage` code for the refusal.

The policy (`AppSettingPolicy`) and value types live in VolantCore so the rules are tested without the helper. The app checks the enabled-apps list and the command; the helper's refusals hold whatever the app sends.

## Running a command

1. The app reads the current value (through `appPreferences` filtered to one key, or a single-key read added to the same method).
2. It computes the next value: the opposite boolean, the set value, or the next value in the cycle (the first one when the current value isn't in the list).
3. It calls `setAppPreference` with the current value as `expected`, so a change made in between is refused rather than overwritten.

## Extensions (later)

A manifest may declare `appSettings` presets: bundle ID, key, action and name. Installing or enabling the extension offers them as commands; each is created only for an app the owner has enabled and is then the owner's command like any other. Presets are in the approval fingerprint. Extension code gets no write capability, at runtime or otherwise. A Stream extension in the catalog would carry what Volant's core carries today.

## Migration from ADR 0017

On first run with this feature, if `streamConnectionHotKey` is set or Stream has saved `connectionEnabled`, Volant enables `com.sandbar.dock` and creates a "Stream connection" toggle command carrying that shortcut, then removes `streamConnectionHotKey`. `AppSettingToggle`, its launcher rows and the `shared-preference.read-write` exception go in the same change.

## Not covered

- Sandboxed apps' containers and macOS's App Data prompt.
- Settings stored anywhere but the app's preferences domain (files, databases, the Keychain, servers; Stream's chat and dictation mode is on its server).
- Arrays, dictionaries and data values.
- Telling whether a running app applied a change; only the write is confirmed.

## Verification plan

- VolantCore: `AppSettingPolicy` refusals, value bounds, the next-value rules and config decoding.
- App: `AppSettingsControllerTests` and launcher tests against a fake helper client; no test touches a real app's settings or launches the helper from the test host.
- Helper: a disposable-domain check in a temporary app bundle, never the owner's apps.
- Signed installed app: the helper writing Stream's setting and Stream applying it.
