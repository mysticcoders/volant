# ADR 0016: Widgets are template data, kept in memory only

- **Status:** Proposed
- **Date:** 2026-12-11
- **Enforced by:** `WidgetLimits.checked` and `WidgetLayoutTests` for the template contract; review for persistence

## Context

The launcher is getting a widget row above its home results (docs/launcher-widgets.md), modeled on Raycast's Widgets. Two choices in that model are hard to undo once extensions depend on them or owners get used to them.

First, what a widget supplies. Raycast lets extensions render through fixed templates rather than free-form views. The alternative, letting a widget draw its own SwiftUI or HTML, would give extension authors more freedom, but extensions are untrusted WASM (ADR 0006) with no UI of their own, and a free-form view drawn over the launcher could imitate Volant's own controls.

Second, what survives a relaunch. Raycast saves each widget's last rendered card to disk so it appears instantly after a restart. Widget cards hold meeting titles, note titles, server names, places and whatever an extension returns. Volant keeps that kind of data in memory elsewhere (weather, menu titles, servers, worktrees) and never logs, persists or syncs it.

## Decision

Every widget, built-in or extension, supplies data for one of Volant's templates (list, stats, timer, forecast, status, and later chart, gauge and media). Volant draws all cards. Extension template data passes `WidgetLimits.checked`, which trims items and text and refuses missing or duplicate item identities.

Card content stays in memory for the life of the process and is never written to disk, logged, synced or used for ranking. After a relaunch a card shows its loading state until its first content arrives. Widget placements (which widgets, their order and widths) are per-Mac configuration, never in `SettingsSync.keys`.

## Consequences

- Cards look and behave alike, and adding a template is a Volant change, not an extension change. Extension authors get fewer layouts than they might want.
- No new on-disk store of personal data, nothing to clear in Clear Activity History, nothing to leave out of backups.
- The first summon after a relaunch shows loading cards for widgets that fetch (Weather, extensions). Built-in widgets that read in-memory state (Focus, Breaks, Notes, Calendar after the grant) fill almost at once.
- Keeping cards in memory caps them at what the process already holds; nothing refreshes in the background while the launcher is hidden. If that turns out to be too slow in use, a later ADR can allow an encrypted or non-sensitive cache, superseding this one.
