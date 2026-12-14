# ADR 0018: Owner-enabled app settings, written by the agent helper

- **Status:** Proposed (would supersede [ADR 0017](0017-app-setting-toggles.md))
- **Date:** 2026-12-14
- **Enforced by:** planned: `AppSettingPolicy` tests in VolantCore for the helper's refusals; `AppSettingsControllerTests` for the owner's allow list; review for any new helper method

## Context

ADR 0017 let the launcher flip Sandbar Stream's connection by giving the sandboxed main app a `shared-preference.read-write` exception for `com.sandbar.dock`. It works, but every app or setting after the first needs a Volant change, a new entitlement and a release, and Volant's code ends up carrying knowledge of undocumented keys in apps the owner happens to use. The owner wants to choose, per app, which settings Volant may change, and bind each change to a launcher command and a shortcut, without a Volant release for each.

The sandbox exception can't do that: it lists domains when Volant is signed. Options considered:

- **Keep listing domains in the entitlement.** Safe, but a release per app; the problem itself.
- **A general "set preference" method on the agent helper.** The helper is unsandboxed and could write any domain, including macOS's own and Volant's. ADR 0003 forbids a method like that.
- **Extensions that write settings at runtime.** Any installed extension could then change any app's settings, and the owner would be trusting each extension's code with that.
- **A narrow agent-helper method, used only for apps the owner enabled, with rules the helper enforces itself.** The helper gains a real new ability, limited by checks that don't depend on the app getting everything right.

## Decision

The owner enables apps one by one in Settings › App Settings, and defines **app setting commands**: a named change to one key of one enabled app (toggle a boolean, set a value, or cycle through a short list), each a launcher command with an optional global shortcut. Enabled apps and commands are per-Mac configuration, never in `SettingsSync.keys`, and listed for confirmation on backup import.

Writes go through one `VolantAgentHost` method, `setAppPreference(bundleID, key, value, expected)`, and the Settings picker reads through `appPreferences(bundleID)`. The app sends only commands for enabled apps; the helper refuses on its own, whatever the app sends, when:

- the bundle ID isn't an installed application, or is `com.apple.*`, the global domain, any Volant bundle, loginwindow or SecurityAgent;
- the app is sandboxed (its settings live in its container, which needs a separate macOS grant);
- the value isn't a boolean, a number or text of at most 200 UTF-16 units;
- the key doesn't already exist with the same type, or its current value differs from `expected`.

It writes, flushes and reads back, and reports success only when the value read back matches. It never creates, removes or retypes a key and never quits, launches or restarts an app. The picker returns at most 500 keys and only boolean, number and short text values; nothing read or written is logged or persisted beyond the owner's commands.

Extensions may later ship command presets in their manifests (which key, what it means, a name). Adding one creates commands only for apps the owner has enabled; extension code never writes settings.

ADR 0017's built-in `AppSettingToggle`, its `shared-preference.read-write` exception and `streamConnectionHotKey` are removed; an existing Stream shortcut becomes an app setting command on first run.

## Consequences

- Any unsandboxed app's settings can be bound to the launcher and a shortcut without a Volant release.
- The agent helper can change settings in any non-Apple, unsandboxed app. Enabling an app is the owner's explicit, per-Mac choice, and the helper's own refusals bound what a bug or a compromised caller can do; a compromised main app could still change settings of any app that passes those rules, which ADR 0017's entitlement prevented.
- Sandboxed apps are out of reach until a later decision covers their containers and macOS's App Data prompt.
- Many apps read settings only at launch. Volant says so and leaves restarting to the owner.
- Settings can hold secrets; the picker shows only short plain values and Volant keeps none of them.

See [app settings](../app-settings.md) for the design.
