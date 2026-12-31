# Volant extensions — ABI 1 and text-command ABI 2

Volant supports small, user-invoked WebAssembly commands in its sandboxed XPC helper. This is a deliberately narrow first version: plain-text input and output, no background activation and no extension UI. Signed, reviewed extensions can be installed from the catalog in Settings. A bundled Hello World example starts disabled.

Settings → Extensions now has **Allow Community Extensions**, off by default, in addition to each extension's enable switch. The master gate applies to installed community folders; origin is determined by the app's resource location, never a manifest's claimed ID. Bundled Hello World has its own switch and is independent of the community gate. Allowing community extensions does not approve any individual module. First use still offers Enable and Run. When the master gate is off, activating a community result opens Extension Settings instead.

Turning the master gate off preserves individual approvals but revokes the pending/active community invocation, discards its result and blocks callbacks and new runs. A helper already executing code may finish or reach its watchdog timeout; cancellation does not promise immediate process termination. Restoring the master gate restores still-valid individual approvals, but never runs commands automatically. Changed code/manifest still requires approval again. The persisted top-level `communityExtensionsAllowed` Boolean is edited narrowly alongside the existing per-ID `extensions` map.

Writing an extension? Start with the Developers section of the website's docs (`website/app/docs/build-extensions` and the pages it links). Its complete manifest examples live in `website/lib/extension-manifests.json`, which `PublishedManifestTests` validates; keep both current when the contract changes.

## Try it

1. Type `ext hello Andrew` in Volant. Extensions that are off, as Hello World is at first, stay out of everyday search.
2. Press Return. Review **No permissions required**, then choose **Enable and Run**. From then on `hello Andrew` works directly.
3. The real WASM module returns `Hello, Andrew!`. Return on the result copies it; merely running Hello World does not change the clipboard.
4. Settings → Extensions can disable it again. No extension code runs during search or Settings browsing.

Installed folders live in `~/Library/Containers/com.mysticcoders.volant/Data/Library/Application Support/Volant/Extensions/`. Use **Open Extensions Folder** and **Refresh** in Settings. Each folder contains `manifest.json` and its module. Duplicate IDs, invalid manifests and unsupported ABI versions are reported and excluded. Settings → Extensions → Catalog installs and updates signed, reviewed extensions into this folder; see [extension catalog](extension-catalog.md).

## Direct command discovery

Search by display name or the final component of an extension ID: `base64`, `base64 some text`, or `Base64 Encode some text`. Full display names are matched before their shorter ID trigger so arguments retain their text and casing. Partial names find commands without running them. Once a complete short trigger is present, following text is input (`base64 Enc` encodes `Enc`); a complete full display name takes precedence. Return invokes the selected result; typing never executes code. Everyday search shows only extensions that are on (October 13, 2026, at the owner's request); `ext <name>` and the Extension Catalog still list extensions that are off, where Enable and Run or Turn On asks first, and master-blocked community commands open Settings. Existing `ext …` searches remain supported for compatibility and explicit extension-only browsing.

Direct matches appear alongside app and quicklink matches; reserved built-in routes retain precedence. Two extensions sharing a trigger remain separate selectable rows. The catalog caches only manifest metadata, not executable modules. Settings changes, Refresh and Reload Configuration invalidate it; execution still rechecks current approval and the exact manifest/module hash.

See [extension catalog](extension-catalog.md) for signed distribution, updates and curation plans.

## Example

Source: `extensions/hello-rust/src/lib.rs`. Build with `bash extensions/hello-rust/build.sh`; it uses rustup, sets a 16 MiB WASM linear-memory maximum, pins the hash, and updates the bundled copy. The wasm32-unknown-unknown target must be installed. The script needs no third-party Rust crates.

```json
{
  "abiVersion": 1,
  "id": "com.mysticcoders.volant.hello",
  "name": "Hello World",
  "version": "1.0.0",
  "module": "hello.wasm",
  "capabilities": [],
  "timeoutSeconds": 2,
  "sha256": "<SHA-256 of hello.wasm>"
}
```

An optional `"icon": "icon.webp"` with `"iconSha256"` gives the extension an icon in launcher rows and Settings. It must be a square WebP of 16–512 pixels and at most 32 KB in the extension's folder, matching its hash; ImageIO in the app decodes it, and anything else falls back to the generic symbol. Both fields are part of the approval fingerprint, so a changed icon needs enabling again; manifests without them keep their existing fingerprint.

ABI 1 exports `memory`, `alloc(byteCount) -> i32`, and `run(ptr, byteCount) -> i32`. Inputs are UTF-8. The returned pointer addresses a little-endian u32 length followed by UTF-8 output. Memory belongs to a single invocation; the instance is discarded afterward. Supported capability imports live in the namespace `volant`: `log(ptr,len)` and `clipboard_write(ptr,len)`. No other import types or namespaces are accepted, including the `vey` namespace used before 0.3.15. Hello World imports neither.

## Enablement and isolation

Approval lives under the configuration's `extensions` map and is bound to the complete manifest, including module hash, version and capabilities. Changed code or permissions requires fresh enablement. Writes patch only the relevant entry, preserve unknown fields, and reject stale toggle state. Every invocation rereads the manifest, verifies the pinned code hash and checks approval. A hash establishes integrity against the reviewed manifest, not publisher authenticity; install only code you trust.

Each run gets its own XPC connection, capability snapshot and exactly-once completion. The app serializes extension invocations. Disabling a running extension revokes its callbacks and completes it with an error. Every callback rechecks approval; permission state is not shared across runs. Failures, interruption and watchdog termination return a recoverable error to the launcher.

The helper has App Sandbox and Apple’s `com.apple.security.cs.allow-jit` entitlement for JavaScriptCore WASM execution, including SIMD on macOS 15. It has no network entitlement or broad filesystem entitlement; the main app receives no new entitlement. JavaScriptCore instantiates WASM with only granted function imports. ABI 1 requires one non-shared wasm32 memory with an explicit maximum of 16 MiB. Modules are limited to 2 MiB, input to 1 MiB, output to 256 KiB, and execution to 0.5–10 seconds. Host callbacks are capped at 64 per invocation. These are linear-memory/data limits, **not a hard cap on total JavaScriptCore process footprint**. A timed-out helper is terminated; the next connection starts a fresh service. A bounded readiness handshake handles the service-restart race; only readiness may retry, never a submitted extension invocation. Startup has a separate 15-second bound to accommodate macOS launchd’s restart throttling; the execution timeout begins only after readiness.

## Evidence and next gaps

`tools/check-extensions.sh` executes the actual WASM greeting, Unicode, size limits, denied imports, malformed modules and the runaway watchdog. It runs in native CI through `Scripts/test.sh`. Model tests cover opt-in approval, stale edits, changed permissions, hash failure, duplicate IDs and bounded-memory validation. Branded native fixtures cover first-use consent and Settings in light/dark layouts. Direct runtime tests are separate from signed XPC delivery evidence, recorded in the PR.

The helper's memory was profiled on October 30, 2026: it plateaus under repeated runs and settles on its own to about 7–12 MiB within seconds (measured in-process, without XPC), so it has no idle shutdown; handing modules to JavaScript as one `Uint8Array` cut a Base64 run from 43 ms to 5.5 ms and its allocations by 90%. See [the extension helper memory profile](memory-profile-2026-10-30-extensions.md).

Next: signed package distribution/update policy; deliberate async/streaming and richer result APIs; process-memory resource accounting; more capabilities with individually reviewed permission semantics. Existing pre-ABI spike manifests must be rebuilt with ABI 1 and explicit memory maxima before enabling. This is not a Raycast extension compatibility layer.

A [restricted WASI command adapter](../tools/raycast-wasm/README.md) now runs the real Base64 Encode TypeScript command through the production XPC helper. ABI 2 uses `_start` and in-memory stdin/stdout, with empty capabilities; it does not expose the real clipboard or general Raycast/Node APIs. Build and install the opt-in [community Base64 sample](../extensions/raycast-base64/README.md) separately. No additional runtime or sample binary is bundled in the app. The legacy ABI 1 contract above remains unchanged.

### Signed XPC recovery verification — September 18, 2026

A Developer ID archive/export provided the sandboxed helper for `tools/check-extensions-xpc.sh`. The headless signed fixture used only fictional config and sample modules: Hello World succeeded, a runaway module terminated, then a new Hello World invocation succeeded through a restarted service. No normal app startup, clipboard monitoring, owner configuration, host windows or hotkeys were involved.

This caught a real difference from the direct engine checks: launchd throttles rapid restarts (its documented default is ten seconds). A single short deadline made the next request fail even though the new service would become available. Prevention: a separate bounded readiness handshake and execution deadline, no replay after submission, and the repeatable signed-XPC smoke script. The script requires signing credentials and is separate from ordinary CI. The direct WASM and approval tests are automated in CI. Signed installed-app consent interaction and a granted clipboard callback are not claimed by this headless test.

## Network extensions

List extensions can declare `hosts` and `"output": "items"` to read public web data and show it as launcher rows. The module still never touches the network: it plans URLs, Volant fetches them through the sandboxed `VolantFetchHost` from hosts the owner allowed, and the module renders the responses. Hosts are approved in a prompt, shared between extensions, listed under Settings → Extensions → Network Access, and pruned when the last extension using them is uninstalled. See [network extensions](network-extensions.md); the first two, Hacker News and Lobsters, are in [mysticcoders/volant-extensions](https://github.com/mysticcoders/volant-extensions).


## JSON input for text extensions

A text extension can set `"input": "json"` to receive the same kind of request a list extension gets instead of the bare typed text: `{"phase":"run","query":…,"now":…,"units":…}` plus `preferences`, its saved `storage` and, when allowed, `clipboard`. It replies `{"text":"…"}`, optionally with `"notice"` (a short confirmation, at most 120 characters) and `"storage"` (saved under the [storage](extension-storage.md) rules). Return copies the text, as for any text extension; a reply with only a notice shows the notice. A reply that is not JSON is an error. Hosts and location stay list-only. `"input"` is part of the approval fingerprint, and list extensions leave it out.

## Clipboard

An extension that receives JSON requests (a list extension, or a text extension with `"input": "json"`) can declare `"permissions": ["clipboard"]`. Its requests then carry the clipboard's text as `clipboard`. The approval prompt says **Read your clipboard’s text when you run it**, and the permission is part of the approval fingerprint, so adding it needs enabling again, and a catalog update that adds it turns the extension off. Volant reads the clipboard once, when a run or row action starts, and sends that same text with each of that run's requests. It never reads the clipboard while you search or browse Settings, or for an extension that is off or blocked. It sends plain text only, at most 64 KB, and nothing when the item is marked concealed, transient or from a password manager (the same `PasteboardFilter` that keeps those out of clipboard history). Volant never stores or logs the text; an extension that declares storage could keep it, so approve only extensions you trust. This is separate from `clipboard.write`, the ABI 1 import that writes to the clipboard. `ExtensionClipboardRunTests` and `ExtensionManifestRulesTests` cover it.

A list extension can instead, or also, declare `"permissions": ["clipboard-write"]`, so its rows can carry a `copy`: up to 64 KB of text, such as an SVG logo, or an https URL on a declared host with a `type` (`svg`, `png`, `jpeg`, `webp`, `ico`, `gif`, `bmp`, `avif`, `text`, or `image` for any raster format Volant decodes, or SVG copied as text) that Volant downloads only when you choose the copy. The approval prompt says **Copy text and images to your clipboard when you choose them**, and like `clipboard` the permission is part of the approval fingerprint. Nothing is copied while you search or while the list loads; the module never sees the downloaded bytes. Volant 0.3.35 drops copies of the newer types, so extensions that support it keep the explicit 0.3.35 types. See Copying in [network extensions](network-extensions.md).

## Row images

A list extension can declare `"permissions": ["row-images"]`, so a row can carry `"image": {"url": "https://<declared host>/…"}`, such as a site's favicon, shown in place of the row's icon. The approval prompt says **Show images from its sites in its rows**, and the permission is part of the approval fingerprint. Only rows on screen load their image (at most 30 per list, 4 at a time), from declared hosts you allowed, at most 256 KB each. The sandboxed fetch helper decodes the download and hands Volant a PNG thumbnail of at most 64 pixels; Volant never decodes the download itself. After 0.3.36, an image that is SVG is checked (no DOCTYPE, scripts, external references, embedded images, filters or masks, with size, element, nesting and canvas limits) and drawn into the same PNG by the extension helper, which has no network access, within one second; Volant never draws it, refused or slow SVG shows the extension's icon, and SVG needs no permission beyond `row-images`. In 0.3.36 SVG still shows the icon. Thumbnails stay in memory until Volant quits, and each fetch, and each SVG drawing's outcome, is recorded in activity, by host only. Volant 0.3.35 refuses manifests with this permission. See Row images in [network extensions](network-extensions.md).

## Activity

Volant records what each extension does where it checks or performs the operation, never from anything the extension reports (`ExtensionActivity`). Each event has the extension ID, version, code hash, an invocation number shared by every step of one run, the time, the operation, its outcome (completed, failed, denied, cancelled or timed out) and, where it has one, a duration. Operations are each module call (named by its phase), each GET and POST (named by host only), clipboard reads and writes (a row's copy names only its host), diagnostic log calls, location shares and storage saves. Denials include runs of disabled, blocked or revoked extensions, URLs or hosts the owner hasn't allowed, storage from a stale or no-longer-approved run and callbacks after a run ended. A helper stopped after its time limit counts as timed out.

Events never hold the query, clipboard text, rows, headers, tokens, URL paths or queries, log text or raw errors. A host name is still private, so activity stays in memory on this Mac: the newest 500 events, with a count of any dropped, cleared when Volant quits. `ExtensionActivityTests` covers ordering, correlation, redaction, cancellation, refusals and the timeout rule; it does not verify signed helper-to-app delivery.

**Settings › Extensions › Activity…** (#68, November 25, 2026) shows that history newest first: what each event was in Volant's own words ("Request to news.example.com", "Clipboard read", "Showing results"), its outcome, the extension (when showing all), the time, the duration and the run number. It filters by extension, including extensions uninstalled since Volant started, and to problems (anything not completed). Choosing an extension shows its access as its Settings row describes it, with Turn Off. A warning appears once older events were dropped. Clear forgets the history after confirming; Export… writes exactly the events on screen as JSON, through a Save panel to a file the owner names, with the dropped count and each event's fields (no others). The owner chose to keep the history in memory only, so nothing persists across launches and there is no retention setting. `ExtensionActivityLogTests` covers the filters and the export; the sheet's light and dark rendering is a native fixture, not live Settings evidence.

## Widgets

A list extension may declare up to two `widgets` for the launcher's widget row: its own list for a `query`, refreshed every `intervalMinutes` (at least 5) while the launcher is open and drawn as a card, in one of the named `color`s. Rows may carry a `tone` (`positive`, `warning`, `critical`, `info`) drawn as a colored dot. A widget with `"template": "stats"` draws its rows as figures instead of a list: each row's first badge is the figure (else its `progress` as a percentage, else its subtitle), its title names the figure, and its `progress` draws a ring. Widgets ask for no new access and are outside the approval fingerprint. See docs/launcher-widgets.md.

A row may carry `"progress"`, a number from 0 to 1, such as how much of the year has passed. The launcher draws it as a short bar before the row's badges, in the row's tone or the theme's accent, and a stats widget as a ring. Values outside 0 to 1 are clamped. Older Volant versions ignore it.

A row may also carry `"boxes"`, the same progress as one box per unit: `{"total": 365, "filled": 348, "rows": 7, "leading": 4}` is a year of days by week, like a contribution graph, and `{"total": 31, "filled": 14, "columns": 7, "leading": 2}` a month as a calendar. Boxes before `filled` are done, the box at `filled` is the current one, drawn at partial strength, and the rest are to come. `columns` fills left to right and then down, `rows` top to bottom and then across, and with neither the boxes form one line; `leading` empty places come first, such as the weekdays before the 1st. Volant draws at most 400 boxes and 60 to a line, and drops boxes it can't draw as declared (`ProgressBoxes.sanitized`). The launcher draws them in place of the bar, at most 26 points tall and 240 wide, and a widget whose template is `"boxes"` draws each row that has them as a grid with its title and first badge under it: one grid a page up to half width, two at two thirds or three quarters, three at full width. `ProgressBoxesTests` and `ExtensionWidgetRunTests` cover it.

## Local time

A module has no clock and gets only `now`, in Unix seconds, so it can't tell when the owner's day, week or year starts. An extension that receives JSON requests can declare `"permissions": ["local-time"]`; every request then carries `"localTime": {"utcOffset": -28800, "firstWeekday": 1}`: the Mac's offset from UTC in seconds at `now`, and the calendar's first day of the week (1 is Sunday, 2 Monday, through 7). Local wall time is `now + utcOffset`. The offset is the one in effect at `now`, so a period that started under another offset (before a daylight saving change) is off by that difference, an hour at most. Volant never sends the time zone's name, which can name a city.

The offset says roughly where the owner is, so it is a declared permission: part of the approval fingerprint, so adding it in an update turns the extension off until the owner enables it again. The approval prompt says **Know your time zone’s offset from UTC**, adding **and share it with the sites it reads** for an extension with hosts or servers. Widget refreshes and row actions get it too. Volant 0.4.17 and earlier refuse manifests with this permission, so an extension that declares it also declares `"minimumVolant"` with the release that adds it. `ExtensionLocalTimeTests` and `ExtensionWidgetRunTests` cover it.

## Preferences

List extensions, and text extensions with `"input": "json"`, can declare `preferences` (toggles, one-line text, dropdowns and numbers) that the owner sets on the extension's **Settings…** page in Settings › Extensions. Volant sends the chosen values, or the defaults, as `preferences` with every list request. They are the owner's own settings, grant no access, and never hold secrets. See [extension preferences](extension-preferences.md).

## Each extension's settings page

**Settings…** on an extension's row in Settings › Extensions opens one page for it (`ExtensionDetailView`): its server addresses, remote and local with home networks (see [extension servers](extension-servers.md)); its tokens, each shown as saved or not set, replaceable and removable one at a time; its preferences; the widgets it offers and whether each is in the launcher; and what it may reach. Clear Data and Uninstall are at the bottom and confirm from the list. Every change uses the same stale-checked writes as the rest of Settings. The row keeps its switch, Update and Uninstall.

## Minimum Volant version

An extension that needs a newer Volant declares `"minimumVolant": "0.4.16"` in its manifest. Volant doesn't offer, install or load it on an older version, and says which version it needs. See [extension catalog](extension-catalog.md#minimum-volant-version).
