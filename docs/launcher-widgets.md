# Launcher widgets

Widgets are small cards in one row above the launcher's home results that show what's going on at a glance: the next meeting, the weather, a running Focus session or break, recent notes, listening servers. The owner picks up to four, sizes and orders them, and opens what's on them by clicking or from the keyboard. Extensions can provide widgets too, as data that Volant draws.

The idea comes from Raycast's Widgets (December 2026), whose interaction design is excellent. This design keeps what makes theirs work and changes what conflicts with Volant's privacy and isolation rules. The decisions that are hard to reverse are in [ADR 0016](adr/0016-widgets-are-data-in-memory-only.md).

## What we keep from Raycast

- **Templates, not views.** A widget supplies data for a fixed set of layouts; Volant draws every card. Cards look like one app, and an extension can't draw arbitrary UI over the launcher.
- **A 12-unit row with owner-chosen widths** of 3, 4, 6, 8, 9 or 12 units. A widget never picks its own size. Narrow cards show fewer items, so producers order items by importance.
- **Keyboard flow.** From the search field with an empty query, ↑ selects the widget row (←/→ move between cards); the selected card shows ⌘1–⌘9 on its items, and Return opens the card's primary target. ↓ or typing returns to the results.
- **No flicker.** A card keeps its last content while it refreshes and shows a loading state only before its first content in a launcher session.
- **Up to four widgets**, in a Manage Widgets list that adds, removes, reorders and resizes them.

## What we do differently

| Raycast | Volant | Why |
| --- | --- | --- |
| Saves the last card to disk and shows it after a restart | Cards stay in memory only; after a relaunch a card loads on first summon | Cards show meeting titles, note titles, server names and places; Volant never persists that kind of data outside its own store (ADR 0016) |
| Runs widgets in the background on an `interval` while hidden | Built-in widgets read state that's already in memory; fetching widgets (Weather, extensions) refresh only when the launcher is shown, at most once per their interval | Matches Weather and Currency: nothing is fetched before the owner uses it. Background refresh may come later if first-summon latency shows up in use |
| Widgets are React components in a long-running Node process | Built-in widgets are native SwiftUI fed by their controllers; extension widgets are WASM returning template JSON | No JavaScript runtime, no 30-second timeout; timers tick from the Focus and Break controllers themselves |
| Up to 4 pages of overflow per card | One page in phase 1 | The launcher is 480 points tall; paging can come when a widget needs it |
| Wraps cards to more rows | Exactly one row, never more than 12 units | Keeps the results' height predictable; Manage Widgets offers only widths that fit (`WidgetLayout.allowedWidths`) |

The row shows only while the query is empty. Typing hides it, so search results get the whole launcher, as `typing` in the renders shows.

## Templates

Defined in VolantCore (`Core/Sources/VolantCore/Widgets`), Foundation only:

- **List**: up to 12 items, each with an identity, title, optional subtitle, symbol and short accessory ("in 12 min", ":3000"). Items that open get ⌘-numbers by visible position; items that don't keep their place without a number (`WidgetCard.numberShortcuts`).
- **Stats**: figures with an optional 0–1 ring, and a stale flag that dims an old reading.
- **Timer**: a countdown (`endsAt`, optional `duration` for a progress bar) or stopwatch (`startedAt`), with `pausedAt`. The view ticks it every second; producers update it only when its state changes.
- **Forecast**: built-in only, because WeatherKit's attribution (the Apple Weather mark and the Data Sources link) travels with it and the card always draws both.
- **Status**: one line of state with no items, such as "Set a place".
- Charts, gauges and media controls follow in later phases.

`WidgetLimits.checked` applies the same limits to every producer: items past 12 are dropped, text is shortened, fractions are clamped and non-finite values ignored. Identity problems (an item that opens without an identity, duplicates, identities over 128 UTF-16 units) are refused rather than repaired, since a guessed identity could make a number shortcut open the wrong thing.

## Phases

### Phase 1: the row and four built-in widgets

- A widget registry replaces the Status Bar sources list, which `docs/launcher-window-and-status.md` said should become a registry before a third source. Each entry has an ID, name, symbol, preferred width, a settings view, and a producer that owns its refresh, permission prompt, unavailable state and cancellation. AI Chat activity and Herdr move in as widgets; their existing pins migrate.
- `widgets` in config.json: an ordered list of `{ "id", "width" }` placements plus per-widget options, patched narrowly with unknown fields kept. Per-Mac and never in `SettingsSync.keys`: Calendar and Location grants are per-Mac, and a widget that needs a permission on another Mac would sit there broken.
- **Next Meeting** (`CalendarAgenda`): calendar access is requested when the owner adds the widget, never at startup. ⌘-numbers open an event's join link when it has one, else the calendar app. Event titles are never logged.
- **Weather**: the place the owner sets, or their location only after they add the widget and grant it. Forecasts come through `VolantWeatherHost` exactly as the `weather` command does; the card always shows the Apple Weather mark and Data Sources link.
- **Focus and Breaks**: the running session or the next break as a timer; Return opens its controls, and its actions pause, skip or end it through the controllers' own paths.
- **Recent Notes**: the last notes edited, opened by identity.
- Manage Widgets in Settings, and a `widgets` launcher command, to add, remove, reorder and resize.
- Selecting a widget clears the results' highlight, so only one thing looks selected; Return and ⌘K act on the widget.

### Phase 2: more built-in widgets

Servers, stale Worktrees, AI Chat activity, and possibly Now Playing. Now Playing has no public API on macOS for the system-wide player (MediaRemote is private), so it would ask Music and Spotify through Apple Events, which needs entitlement exceptions and the owner's Automation grant, or it doesn't ship. Rex panes waiting for input may belong in Agent Desk rather than here.

### Phase 3: extension widgets

- A list extension declares `"widgets": [{ "name", "title", "interval" }]` in its manifest, part of the approval fingerprint. Adding one never enables the extension; a disabled or blocked extension's card shows a set-up state.
- A new `widget` request phase returns one template as JSON. Volant decodes it against the template types, runs `WidgetLimits.checked`, and drops replies for a placement that has since changed. No new WASM imports.
- Network access works as it does for list extensions: the module plans URLs, Volant checks approved hosts, `VolantFetchHost` fetches. Refresh happens only while the launcher is shown, no more often than the manifest's `interval` (minimum 5 minutes), with backoff after failures.
- Row actions are limited to what list rows already allow: open an http(s) or declared app link, copy, or run the extension's own command. No forms, no navigation inside the card.
- A Hello World widget ships with the bundled Hello World extension.

## Evidence so far

- `swift test --package-path Core --filter WidgetLayoutTests` covers row fitting, resize choices, new-widget widths, number shortcuts, limits and timer arithmetic.
- `python3 tools/render-vm.py --widgets` renders the shipping SwiftUI views inside the real launcher with fictional cards, in light and dark, on macOS 27 in the headless render VM. The scenarios are `home`, `selected`, `developer`, `states`, `empty` and `typing`. The fixture has no Apple Weather mark data, so the Weather card shows only the Data Sources link; the live card draws both.
- Nothing in production fills the row yet: `LauncherModel.widgetCards` is empty until phase 1's registry, so this change draws nothing for the owner.
