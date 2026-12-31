# Launcher widgets

Widgets are small cards in one row above the launcher's home results that show what's going on at a glance: the next meeting, the weather, a running Focus session or break, recent notes, listening servers. The owner picks up to four, sizes and orders them, and opens what's on them by clicking or from the keyboard. Extensions can provide widgets too, as data that Volant draws.

The idea comes from Raycast's Widgets (December 2026), whose interaction design is excellent. This design keeps what makes theirs work and changes what conflicts with Volant's privacy and isolation rules. The decisions that are hard to reverse are in [ADR 0016](adr/0016-widgets-are-data-in-memory-only.md).

## What we keep from Raycast

- **Templates, not views.** A widget supplies data for a fixed set of layouts; Volant draws every card. Cards look like one app, and an extension can't draw arbitrary UI over the launcher.
- **A 12-unit row with owner-chosen widths** of 3, 4, 6, 8, 9 or 12 units. A widget never picks its own size. Every list card shows up to four rows a page and a narrow one shortens their text; stats cards show fewer figures when narrow (one at a quarter), so producers order items by importance.
- **Keyboard flow.** From the search field with an empty query, ↑ selects the widget row (←/→ move between cards); the selected card shows ⌘1–⌘9 on its items, and Return opens the card's primary target. ↓ or typing returns to the results.
- **No flicker.** A card keeps its last content while it refreshes and shows a loading state only before its first content in a launcher session.
- **Up to four widgets**, in a Manage Widgets list that adds, removes, reorders and resizes them.
- **No card headers.** As in Raycast's row, a card is its content: the widget's name is its accessibility label and hover help, the gallery prints it above each preview, and the loading skeleton shows it with the widget's icon until content arrives. Dropping the header leaves room for a fourth list row.
- **Small, quick motion** (`WidgetRowView`): cards fade up in turn when the row appears; the selection outline slides from card to card and the row highlight from row to row; moves and resizes settle with a short spring; rows that arrive or leave on a refresh, and page turns, blur into one another; figures and timers roll to their new digits; rings draw in and sparklines trace; the current page's dot stretches. Everything stays under about a third of a second except a ring's first draw, and Reduce Motion turns it all off.

## What we do differently

| Raycast | Volant | Why |
| --- | --- | --- |
| Saves the last card to disk and shows it after a restart | Cards stay in memory only; after a relaunch a card loads on first summon | Cards show meeting titles, note titles, server names and places; Volant never persists that kind of data outside its own store (ADR 0016) |
| Runs widgets in the background on an `interval` while hidden | Built-in widgets read state that's already in memory; fetching widgets (Weather, extensions) refresh only when the launcher is shown, at most once per their interval | Matches Weather and Currency: nothing is fetched before the owner uses it. Background refresh may come later if first-summon latency shows up in use |
| Widgets are React components in a long-running Node process | Built-in widgets are native SwiftUI fed by their controllers; extension widgets are WASM returning template JSON | No JavaScript runtime, no 30-second timeout; timers tick from the Focus and Break controllers themselves |
| Up to 4 pages of overflow per card | The same: up to 4 pages per list or stats card, ⌘⇧↓ and ⌘⇧↑ on the selected card, page dots down its trailing edge (clickable), Next Page in the footer; ⌘-numbers follow the page shown; a page break never separates an indented item from its group unless the group can't fit on one page; every summon starts on the first page | Matches Raycast; added after the owner saw busy Rex sessions cut off |
| Wraps cards to more rows | Exactly one row, never more than 12 units | Keeps the results' height predictable; Manage Widgets offers only widths that fit (`WidgetLayout.allowedWidths`) |

The row shows only while the query is empty. Typing hides it, so search results get the whole launcher, as `typing` in the renders shows.

## Templates

Defined in VolantCore (`Core/Sources/VolantCore/Widgets`), Foundation only:

- **List**: up to 12 items, each with an identity, title, optional subtitle, symbol, short accessory and an indent that sets it under the item before it ("in 12 min", ":3000"). Items that open get ⌘-numbers by visible position; items that don't keep their place without a number (`WidgetCard.numberShortcuts`).
- **Stats**: figures with an optional 0–1 ring, and a stale flag that dims an old reading.
- **Timer**: a countdown (`endsAt`, optional `duration` for a progress bar) or stopwatch (`startedAt`), with `pausedAt`. The view ticks it every second; producers update it only when its state changes.
- **Forecast**: built-in only, because WeatherKit's attribution (the Apple Weather mark and the Data Sources link) travels with it and the card always draws both.
- **Status**: one line of state with no items, such as "Set a place".
- **Color** (`WidgetColor`): every card may carry a named system color (which adapts to light and dark) or an exact sRGB one. It colors the loading skeleton's icon square, a faint wash across the card (a stronger sky gradient for forecasts), timers, rings, sparklines and item symbols; a list item may carry its own, such as a meeting's calendar color. Built-in widgets each have one (`WidgetKind.color`); Breaks is green whichever widget shows it.
- Charts, gauges and media controls follow in later phases.

`WidgetLimits.checked` applies the same limits to every producer: items past 12 are dropped, text is shortened, fractions are clamped and non-finite values ignored. Identity problems (an item that opens without an identity, duplicates, identities over 128 UTF-16 units) are refused rather than repaired, since a guessed identity could make a number shortcut open the wrong thing.

## Phases

### Phase 1: the row and four built-in widgets (built)

- `widgets` in config.json (`WidgetPreferences`): an ordered list of `{ "id", "width" }` placements and the Weather widget's `weatherPlace`. Decoding drops unknown widths, duplicates and anything that would overflow the row. `Preferences.updateWidgets` patches against an expected snapshot and keeps unknown keys in the block and unknown fields inside each placement that stays. Per-Mac and never in `SettingsSync.keys`: Calendar and Location grants are per-Mac, and a widget that needs a permission on another Mac would sit there broken.
- `WidgetController` (`Volant/Widgets`) builds the cards with `WidgetCards`, only while the launcher is shown: it follows the Focus session, the break schedule and settings, and the notes store, rechecks every 15 seconds (Active Time breaks stop counting while the owner is idle), and stops when the launcher hides. Cards stay in memory for the next summon.
- **Next Meeting** (`CalendarAgenda`): reads events only when access is already granted. Adding the widget in Settings asks for access then; otherwise the card says how to allow it (Return asks, or opens Privacy & Security when it was declined). It lists today's timed meetings still to come, including one under way, with "Now" or "in 12 min" within the hour; with none left it names tomorrow's first. Items open the meeting's join link, else the calendar app. Event titles are never logged.
- **Weather**: the place set in Settings › Widgets, or the Mac's location. With no place and no answer yet to Volant's location request, the card asks first and only Return starts the request. Forecasts come from the widget's own `WeatherStore`, through `VolantWeatherHost` like the `weather` command, kept ten minutes in memory; the card always shows the Apple Weather mark and Data Sources link. Return types the matching `weather` query.
- **Focus and Breaks**: the running Focus session (countdown, stopwatch for an untimed session, held while paused), else the running break, else the countdown to the next break, else "Nothing Running". Return types `focus` or `breaks`, whose rows hold the controls.
- **Recent Notes**: the notes edited most recently, opened by identity.
- **Keys:** ↑ from the first result (or with no results) selects the first card and clears the results' highlight; ← and → move between cards; ↓ highlights the selected card's first row and ↓/↑ move through its rows, turning pages at the edges, with ↑ from the first row returning to the whole card and ↓ past the last row (or on a card without rows) leaving for the results; Return opens the highlighted row, or the card when none is; ⌘1–⌘9 open its numbered items; Escape or typing leave the row.
- **Settings › Widgets** adds, removes, reorders and resizes widgets (only widths that fit are offered) and sets the Weather place. The **Manage Widgets** command (`widgets`) opens it.

**Onboarding (built after phase 1):**

- **Get Started with Widgets** leads the home results, selected, while no widget has been added and the owner hasn't dismissed it (`widgets.introDismissed`, per-Mac). Return or a click opens the gallery; ↓ moves to the first result; ⌘⌫ (the Mac's delete shortcut) or the footer's Dismiss hides it on this Mac for good. Adding a widget also retires it.
- **Add Widgets** replaces the results: the row as it stands at the top, each card with a remove button (or a dashed placeholder when empty), and below it a three-column grid of live previews of the widgets not yet in the row, built by the same `WidgetCards` builders. Previews never ask for access: Next Meeting reads a calendar only if access was already granted, and Weather fetches only for a set place or a location already allowed. A click or Return adds the highlighted widget (adding Next Meeting asks for calendar access then), arrows move through the grid, and Done, ⌘↩, Escape or typing go back. Manage in Settings opens Settings › Widgets. The `widgets` command now opens the gallery.
- The first-run Welcome window lists a `widgets` tip.

Moved to phase 2: AI Chat and Herdr activity as widgets, migrating their Status Bar pins, and ⌘K actions on a widget.

### Phase 2: more built-in widgets

Built so far: **Servers** (the owner's listening dev servers and apps, never macOS services, through `ServersModel` and the agent helper; items open `http://localhost:<port>`) and **Worktrees** (linked worktrees, their measured disk use and stale ones, through `WorktreesModel`; Return types `worktrees`). Both read the agent helper only while the launcher is shown and the widget is in the row or previewed in the gallery, within each model's own throttle (2 s for servers, 10 s for worktrees, whose sizes are measured once per process).

Also built: **AI Chat** (running conversations, the ones waiting for a permission first and marked "Needs you"; an item opens that conversation, found again by identity, and Return opens AI Chat) and **Herdr** (agent panes, waiting ones first, colored orange, working green; an item focuses its pane through `AgentsModel.focus`, which the agent helper revalidates). The Herdr widget connects to Herdr while the launcher is shown, as the footer status does, and the launcher's hide disconnects it; the unit-test host never connects. Their Status Bar options stay as they are.

**Rex** (mint): Rex sessions through `RexModel`, each as one row with its pane count, colored by its most urgent pane, and under it, indented, each terminal that waits for the owner or failed, with the terminal's own title and program, never screen text. Sessions with something pending come first. A session row focuses its most urgent pane and a terminal row that terminal through `RexModel.focus`, whose script revalidates the session and block first. The widget starts reading only while the launcher is shown (or its gallery preview is open), as the footer status does, and the launcher's hide stops the watcher; the unit-test host never connects.

**Fixes after review (0.4.13):** the Weather card keeps its last forecast or message while its store asks again; the calendar is read off the main thread; recurring meetings get one row and shortcut per occurrence; focus returns to the search field after a widget action; ⌘K does nothing while Get Started is selected; an edit refused because another window changed the settings is applied again to the latest settings once; `Preferences.updateWidgets` starts from `{}` only when config.json doesn't exist; AI Chat items open only a live conversation.

**Widget Actions (⌘K)** on a selected widget, inside the panel like the results' Actions and searchable: Open Widget (Return), Copy Join Link for meetings with a link and Copy URL for servers, Move Left and Right, Make Smaller and Larger (only widths that fit the row), Configure Widgets… (Settings › Widgets) and Remove Widget. Every entry is rebuilt from the card and the row when chosen, and one the menu no longer offers is refused. The footer shows Actions ⌘K while a widget is selected, and Escape closes the menu before leaving the widget. Get Started with Widgets has no Actions.

Still to come: possibly Now Playing, which needs the owner's decision. Now Playing has no public API on macOS for the system-wide player (MediaRemote is private), so it would ask Music and Spotify through Apple Events, which needs entitlement exceptions and the owner's Automation grant, or it doesn't ship. Rex panes waiting for input may belong in Agent Desk rather than here.

### Phase 3: extension widgets (built)

A list extension's widget is its own list for a query, drawn as a list card, rather than the new `widget` request phase this plan first described. That needs no new protocol or WASM import, keeps every check a launcher run has, and lets any list extension offer a widget with one manifest entry; richer templates (stats, charts) can come later as optional row fields.

- **Manifest:** `"widgets": [{ "name", "title", "query", "intervalMinutes", "color" }]`, at most two, list extensions only (`ExtensionWidget`). Presentation only: the same module, hosts and approvals, so it is outside the approval fingerprint, like `mode` and `filters`, and adding a widget in an update never turns an extension off.
- **Rows:** an optional `tone` (`positive`, `warning`, `critical`, `info`; `ExtensionItemTone`) says what a row means; Volant draws it as a green, orange, red or blue dot. Cards show each row's title, subtitle and first badge, and open its link.
- **Boxes template:** a widget with `"template": "boxes"` draws each row that has [`boxes`](extensions.md) as a grid (`ProgressBoxesView`, one `Canvas` pass), as large as its share of the card allows, with the row's title and figure under it. Rows without boxes are left out. Figures carry boxes in `WidgetStat.boxes`, so a stats card whose figures have boxes pages by `WidgetWidth.visibleBoxFigures` (one up to half width, two at two thirds or three quarters, three at full width).
- **Stats template:** a widget with `"template": "stats"` draws its rows as figures (`WidgetCards.statFigures`): a row's first badge, else its `progress` as a whole percentage, else its subtitle, titled by the row's title, with a ring for its `progress` (0–1); a quarter-width card shows one figure per page. Rows with no figure are left out, figures don't open rows, and Return enters the extension. Presentation only, like the rest of the widget. Built for a Year Progress extension, which also needs the [`local-time` permission](extensions.md#local-time) to know when the owner's day and year begin.
- **Refresh:** `ExtensionManager.runWidget` runs the list through the same plan, fetch and render steps and checks (enabled, not blocked or revoked, hosts approved, secrets given) without taking the launcher's run slot, with no clipboard or location. It never starts while another module runs; an owner's launcher run that starts during a widget refresh waits for it instead of failing. The controller refreshes one widget at a time, only while the launcher is shown, when it has no rows yet or they are older than the widget's interval (at least 5 minutes, 15 by default). Rows stay in memory only; a failed refresh keeps the last rows, a cancelled one tries again later.
- **States:** an extension that's off, blocked or missing approvals shows Set Up Extension (Return opens Settings › Extensions); a removed one shows Extension Not Installed; a failure with no rows says Couldn't Refresh. Return on the card enters the extension's list with the widget's query.
- **Adding:** the gallery lists ready extension widgets with what they come from and how often they refresh, without running them; Settings › Widgets lists them in Add Widget.
- **First extension widget:** Service Status (volant-extensions 0.1.2) declares a green Service Status widget refreshing every 5 minutes and gives each service, incident and component a tone.

## Compact launcher

Raycast's root search has a compact mode: only the search bar until you type, with the widget row under it. Volant's is **Compact** in Settings › Appearance (`appearance.compact`, off by default, synced with the rest of `appearance`).

- **When it collapses** (`LauncherModel.isCollapsed`): the setting is on, nothing is typed, and no scope, AI Chat, gallery, form, Actions menu, Volant menu or extension prompt is open. Any of those brings back the full launcher, since each needs the room.
- **What shows**: the search field and what sits under it: the widget row, Get Started with Widgets, and the AI Chat strip when it's on. The home results and footer are hidden.
- **Keys**: ↓ (or ↑) from the field moves into the widget row; ↑ from a whole card on its first page goes back to the field; inside a card ↓ and ↑ move through its rows as usual. Return with nothing selected does nothing, so a hidden result never opens.
- **Size**: the panel follows the collapsed content's measured height (`panelHeight`) with its top edge kept in place, so the search field stays put when the first character grows it to full height. Remembered positions are stored for the full-height launcher, so switching the setting or collapsing never moves where it opens.

`LauncherCompactTests` cover when it collapses, the keys and the setting's decoding; the launcher fixture (`tools/check-launcher.sh`) checks the real panel's height, top edge, keys and Return and renders `volant-core-compact-*`.

## Evidence so far

- `swift test --package-path Core --filter WidgetLayoutTests` covers row fitting, resize choices, new-widget widths, number shortcuts, limits and timer arithmetic.
- `python3 tools/render-vm.py --widgets` renders the shipping SwiftUI views inside the real launcher with fictional cards, in light and dark, on macOS 27 in the headless render VM. The scenarios are `home`, `selected`, `developer`, `states`, `empty` and `typing`. The fixture has no Apple Weather mark data, so the Weather card shows only the Data Sources link; the live card draws both.
- Phase 1: `swift test --package-path Core --filter Widget` (layout, limits, timers, settings decoding and the narrow patch) and `WidgetControllerTests` (each card's states, the controller reading the calendar only when allowed and nothing while hidden, Weather waiting for the owner before locating, and the launcher's widget keys) with fake calendar, location, forecasts and fictional notes.
- Not verified by these: real EventKit and Location prompts, live WeatherKit forecasts in the widget, and the row in the signed installed app. Those need the installed app.
