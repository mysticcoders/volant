# ADR 0017: Other apps' settings change only through a fixed list and the sandbox's preference exception

- **Status:** Proposed
- **Date:** 2026-12-12
- **Enforced by:** the `shared-preference.read-write` list in both entitlements files (`tools/check-dev-entitlements.py` keeps them equal); `AppSettingToggle` as the only list of keys; `AppSettingToggleTests` and `LauncherAppSettingTests`

## Context

The owner wants a launcher command and a global shortcut that turn Sandbar Stream's connection to this Mac on and off. Stream has no AppleScript dictionary, no Shortcuts actions and no URL route for it (its `sandbar://` scheme only completes sign-in). It does keep its settings in ordinary macOS preferences (`com.sandbar.dock`), and when tested on 2026-12-12, a running Stream applied an outside change to `connectionEnabled` within a second: it logged "connection off" and "heartbeat stopped (manual)", the same path as its own switch, and reconnected when the value was set back.

The main app is sandboxed (ADR 0002), so it cannot write another app's preferences without help. The options considered:

- **A general "set preference" method on the agent helper.** Unsandboxed, so it could write any domain. ADR 0003 forbids exactly this kind of method: any bug or compromised caller could change any app's settings.
- **Extensions declaring the settings they change.** Flexible, but the sandbox exception lists domains when Volant is signed, so an extension could never add an app, and a hostile extension could flip settings in any listed domain.
- **Simulating the app's own shortcut or clicking its menu.** Works without a new entitlement, but needs Accessibility and event posting (ADR 0004), breaks when the owner changes the shortcut, and can't report the result.
- **The sandbox's `temporary-exception.shared-preference.read-write`, listing only the apps Volant supports.** macOS itself confines the main app to those domains. It is a temporary exception, acceptable outside the Mac App Store, and Volant already ships three.

## Decision

Volant changes another app's settings only through `AppSettingToggle` in VolantCore: a fixed list in which each case names one app's preferences domain and one boolean key. The main app writes through `CFPreferences`, allowed by a `shared-preference.read-write` exception that lists exactly the domains in `AppSettingToggle`, in both entitlements files. No helper gets this ability.

Volant flips only a value the app has already saved as a boolean, reading it, writing the opposite and reading it back before reporting success. It never creates, removes or retypes a key, and lists no row while the saved value is missing or not a boolean. It never quits, launches or restarts the app to apply a change. Each toggle's global shortcut is per-Mac and never in `SettingsSync.keys`.

Adding an app or a key is a code change and an entitlement change, reviewed like any other new capability.

## Consequences

- The owner gets a launcher row and a shortcut that change Stream's connection at once, and Volant can report when the change did not take.
- A bug in Volant can at worst flip the listed keys in the listed domains; macOS refuses writes anywhere else.
- Volant depends on undocumented keys another company can rename or retype at any update. A renamed key makes the row disappear rather than write a stale key; a key that keeps its name but changes meaning would be flipped wrongly until Volant drops it.
- If Stream adopts the App Sandbox its preferences move into its container, the read finds nothing and the row disappears; supporting it again needs a new decision.
- Each supported app is a temporary exception Apple could tighten. Volant ships outside the Mac App Store, where these are allowed today.

See [app setting toggles](../app-setting-toggles.md) for the supported settings and how they were verified. [ADR 0018](0018-app-settings-through-the-agent-helper.md) proposes replacing this with apps the owner enables.
