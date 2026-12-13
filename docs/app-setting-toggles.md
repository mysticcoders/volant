# App setting toggles

An **app setting toggle** switches a setting that another app keeps in its own macOS preferences, from the launcher or a global shortcut. The decision and its limits are in [ADR 0017](adr/0017-app-setting-toggles.md); this page lists what is supported and how it was checked.

## Supported settings

| Toggle | App | Domain and key | Shortcut key |
| --- | --- | --- | --- |
| Toggle Stream Connection | Sandbar Stream | `com.sandbar.dock` `connectionEnabled` | `streamConnectionHotKey` |

Type `stream`, `sandbar` or `toggle stream` in the launcher. The row shows Stream's icon and current state; Return flips it and keeps the launcher open with the new state. The shortcut is in Settings › Keyboard Shortcuts, shown while Stream is installed or a shortcut is set. The shortcut doesn't show Volant: Stream's own indicator shows the change, and a failed change beeps.

## Rules

- Only the domains in the entitlements' `com.apple.security.temporary-exception.shared-preference.read-write` list, which must match `AppSettingToggle`'s domains.
- Only boolean keys the app has already saved. A missing key, or one saved as a number or text, lists no row and is never written.
- Read, write the opposite, flush (`CFPreferencesAppSynchronize`), read back; report success only when the read-back matches.
- Never quit, launch or restart the app. If an app doesn't apply outside changes while running, it isn't a candidate.
- Shortcuts are per-Mac and stay out of `SettingsSync.keys`.

## Adding a setting

1. Confirm the app keeps the setting in its own preferences domain (`defaults read <bundle id>`), outside an App Sandbox container.
2. Confirm a running copy applies an outside change: change it with `defaults write` while the app is running and check the app's own log or interface. Restore the value afterward.
3. Add a case to `AppSettingToggle`, the domain to both entitlements files, and tests. Record the check here with its date.

## Stream (checked 2026-12-12, Stream 1.5, build 75.1)

Stream (`com.sandbar.dock`) has no AppleScript dictionary, no App Intents, and its `sandbar://` scheme only completes sign-in. Its saved settings:

| Key | Meaning, from Stream's code and log |
| --- | --- |
| `connectionEnabled` | Whether ring dictation types on this Mac. Off stops the heartbeat and holds back final text. Supported. |
| `contextFormattingDisabled` | Stops reading the text around the cursor to format dictation. |
| `indicatorVisibility`, `indicatorPosition`, `indicatorExpansion` | The on-screen indicator. Only `always` and `right` were seen; other values are unknown. |
| `inactivityTimeout`, `automaticUpdatesEnabled` | Idle timeout and automatic updates. |

Chat and dictation mode is not a Mac setting: Stream reads it from its server (`stream-type-mode`), and the ring switches it with a swipe. `dictationReportsEnabled` and `latencyEventsEnabled` come from Stream's server configuration.

With Stream running, `defaults write com.sandbar.dock connectionEnabled -bool false` made it log "connection off, keeping the transcript listener for 30 seconds", "heartbeat stopped (manual)" and "Desktop disconnect requested" within a second; writing `true` logged "connection_attempted" and "Desktop connection established" about 0.2 seconds later.

## Verification

- `swift test --package-path Core --filter AppSettingToggle` covers the list, search and boolean parsing.
- `LauncherAppSettingTests` covers rows, Return, refused and ignored writes, and the shortcut binding, against fake preferences; no test reads or writes Stream's real settings.
- Sandbox check (2026-12-12): a probe signed ad hoc with only the release file's `app-sandbox` and `shared-preference.read-write` entitlements read Stream's `connectionEnabled`, wrote the same value back and flushed successfully, and read nothing from Finder's preferences, which exist; signed with the sandbox alone it couldn't read Stream's either. A probe isn't the signed release app.
- Not covered: the signed installed app flipping the setting and Stream picking up a change written by Volant rather than `defaults`.
