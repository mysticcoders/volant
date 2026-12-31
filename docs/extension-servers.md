# Extension servers (design)

Status: Volant side built (this branch); Home Assistant extension in progress. Decision: [ADR 0019](adr/0019-extension-owner-servers.md).

Lets a network extension reach a server the owner names, such as their Home Assistant, and read it compactly through declared POST paths. The first user is the Home Assistant extension in volant-extensions.

## Manifest

```json
"servers": [
  {
    "id": "home",
    "title": "Home Assistant address",
    "help": "The https address you open Home Assistant at, such as https://abcd.ui.nabu.casa.",
    "placeholder": "https://abcd.ui.nabu.casa",
    "readPaths": ["/api/template"]
  }
],
"secrets": [
  {
    "id": "token",
    "title": "Long-lived access token",
    "help": "Create one in Home Assistant: your profile, Security, Long-lived access tokens.",
    "server": "home",
    "header": "Authorization",
    "prefix": "Bearer "
  }
]
```

- **`servers`:** at most two, list extensions only (`"output": "items"`). `id` follows preference id rules; `title` one line of at most 60 characters; `help` at most 200; `placeholder` at most 80.
- **`readPaths`:** optional, at most four per server. Each starts with `/`, is printable ASCII of at most 100 characters, and has no query, fragment, `..` segment, `%` or whitespace.
- **Secrets:** a secret names exactly one of `host` (a declared host, as today) or `server` (a declared server id). The header rules are unchanged.
- **`hosts`:** may be empty or absent when `servers` is present.
- **Fingerprint:** servers and each secret's binding are in the approval fingerprint, so a changed declaration asks the owner again. A catalog update keeps an enabled extension on when every server it declares was declared before with no new read paths (`requestsNoMoreThan`).

## The owner's address

- **Entering it:** the enable prompt shows a field for each server without an address, above the token fields, with the server's title, help and placeholder; Allow stays off until the address parses. A token bound to a server says it goes only to "your <server title>".
- **Accepted:** `https://` followed by a host name and an optional `:port`, and an optional trailing `/`. The host is lowercased and converted to Punycode. IP literals, `localhost`, credentials, any path, query or fragment, and other schemes are refused with a reason.
- **Stored as:** the normalized origin (`https://ha.example.com:8123`, or no port for 443) in config.json `extensionServers`, keyed by extension id then server id. Narrow stale-checked patches that keep other fields; per-Mac; not in `SettingsSync.keys`; removed on uninstall, kept on disable and update.
- **Approval:** the address is the owner's approval for that extension only. It never enters `extensionHosts`, so another extension that declares the same name doesn't gain it. Changing the address takes effect on the next run; clearing it stops the extension's runs until it's entered again.
- **Network Access in Settings:** lists each address with "Your <server title>, only for <extension>" and Remove. Removing it makes the next run ask for it again in the prompt, which is how an address is changed.
- **Missing address:** a run of an extension that declares a server without one shows Set Up Extension, as for a missing secret.

## Requests and fetches

- **Requests:** every request to the module (plan, render, opened, action, and widget runs) carries `"servers": {"home": "https://ha.example.com:8123"}` with the configured addresses. Unconfigured servers are absent.
- **Permitted URLs:** `ExtensionNetwork.permittedURL` accepts a URL whose scheme is https, whose host and port equal a configured server of this extension, with no credentials or fragment. Any path and query are allowed.
- **Read POSTs:** in plan, render and widget runs, a fetch entry `{"url", "method": "POST", "json": {…}}` is allowed only when the URL is on a configured server and its path equals one of that server's `readPaths` exactly. Its query must be empty, and the body is JSON of at most 64 KiB. Any other POST in those phases rejects the plan, as today.
- **Actions:** unchanged, and may POST to any path on a configured server.
- **Secrets:** the fetch helper adds a server-bound secret only when the request's host and port equal that server's.
- **Response handling:** unchanged: no redirects, no cookies, 512 KB, `ExtensionActivity` records the method and host, never bodies.

## Local addresses at home

A server declaring `"local": true` (Home Assistant does) can also have a local address, used only on the owner's home Wi-Fi, as Home Assistant's Companion app does.

- **Entering it:** the enable prompt and Settings › Network Access › Edit… show "At home (optional)": a local address and the home Wi-Fi names, comma-separated, with Use Current Network. The remote address becomes optional when a local one is given.
- **Accepted:** `http://` or `https://`, a `.local` name (`homeassistant.local`), a `*.home.arpa` name, or a private IPv4 address (10/8, 172.16/12, 192.168/16), an optional port. Public names and addresses, loopback, link-local, IPv6, paths and credentials are refused (`ExtensionOrigin.parseLocal`).
- **Stored as:** config.json `extensionLocalServers`, `{extension: {server: {"address", "networks"}}}`; per-Mac, never synced, removed on uninstall, patched with stale checks. The networks are names the owner typed or chose; Volant stores no network it merely saw.
- **Choosing:** before each run (and each fetch round and action), Volant reads the current Wi-Fi name (`HomeNetwork.current`, CoreWLAN, never logged). On a listed network the module gets the local address as `servers.home`; anywhere else, or when macOS hides the name, it gets the remote one. With no remote address away from home, the run fails with "This Mac isn't on a home network you chose…". A plan for the other address is refused, since only the chosen address is in reach.
- **Token:** goes to the chosen address only, matched by scheme, host and port.
- **Permissions:** macOS shows Wi-Fi names only to apps with Location access, asked only when the owner presses Use Current Network (`HomeNetworkReader`). The first local fetch shows macOS's Local Network prompt (`NSLocalNetworkUsageDescription`).
- **Fetch helper:** `NSAllowsLocalNetworking` and an insecure-HTTP exception for `home.arpa`; `ExtensionReach.fromHelperAllowList` accepts an http origin only when `parseLocal` does, so the helper refuses public plain http whatever the app sends.

## Row symbols

Home Assistant rows need device symbols. `ExtensionItemSymbol` adds `light`, `switch`, `fan`, `lock`, `unlock`, `cover` and `outlet`, drawn in the accent color without the weather symbols' multicolor and shadow. Older Volant drops unknown symbols and shows the extension's icon.

## Where it lives

- Core: `ExtensionServer`, `ExtensionOrigin`, `ExtensionReach` and `ExtensionServerAddresses` (`Extensions/ExtensionServers.swift`); `ExtensionNetwork.permittedURL(_:reach:)`, `plannedFetch(from:reach:)` and `submissions(from:reach:)`; `ExtensionSecret.server`.
- App: `ExtensionManager.reach`, `missingServers`, `saveServerAddresses` and `authorized` (a server-bound token matches host and port); `ExtensionServerField` in the prompt; Network Access in `ExtensionSettingsView`.
- Fetch helper: the allow list carries server addresses as origins (`ExtensionReach.helperAllowList`), and `FetchHost.request` checks against the rebuilt reach. Row images and copies still use declared hosts only.

## Home Assistant extension (volant-extensions)

- **Manifest:** `community.volant.homeassistant`, keyword `ha` and `home assistant`, `"mode": "list"`, `"storage": true`, one server `home` with read path `/api/template`, a server-bound token, filters All, Lights, Switches, Covers, Locks and Fans, and one widget, Home.
- **Plan:** without a server or token, the module explains what to set. Otherwise it POSTs one fixed template to `/api/template`. The template renders compact JSON for entities in `light`, `switch`, `input_boolean`, `fan`, `cover` and `lock`: entity id, friendly name, state and area name, at most 500 entries, so the response stays small whatever the install's size.
- **Render:** filters by the dropdown and by the typed text, matching name, area and entity id. Rows show the name, area and state, the device's symbol, and a tone (on positive, unavailable warning).
- **Return:**
  - **Lights, switches, input booleans and fans:** toggle through `homeassistant.toggle`.
  - **Covers:** `cover.toggle`.
  - **Locks:** Return only locks an unlocked lock. Unlocking is only in the Actions menu, so a stray Return never unlocks a door.
  - **After any action:** the reply carries a notice, and the list runs again.
- **Actions menu:** Turn On, Turn Off, Lock or Unlock, Show in Widget or Remove from Widget, and Open in Home Assistant (`/history?entity_id=…` on the owner's server).
- **Widget:** "Home" runs the query `widget`, which lists the entities pinned with Show in Widget (kept in extension storage), or explains how to pin some.

## Not covered

- Telling home apart on Ethernet, or by anything but the Wi-Fi name; IPv6 local addresses.

- WebSocket subscriptions and live state; the list is read on each run.
- Scenes, scripts, climate, media players and Assist (later versions).
- Self-signed certificates: the fetch helper uses the system's trust, so a server must have a certificate macOS trusts.

## Verification plan

- Core: `ExtensionServerTests` for manifest rules, address parsing and normalization, permitted URLs, read POST rules per phase, and the fingerprint.
- App: `ExtensionServerRunTests` with a fake fetch helper: addresses reach the module, a missing address stops the run and the widget, server-bound secrets reach only their server, plans can't POST outside read paths while actions can, a changed address moves the token, uninstall removes the address, and a stale address edit is refused.
- Actions fixture: the enable prompt with a server field, and Settings, in light and dark.
- volant-extensions: the Home Assistant crate's tests against recorded fictional template output; `./build.sh --check`.
- Live: a real Home Assistant through the signed fetch helper, which fixtures can't show.

Done on this branch: `ExtensionServerTests` (10), `ExtensionServerRunTests` (3), and the Actions fixture renders `extension-server-prompt` and `extension-server-settings`.
