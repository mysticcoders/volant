# Settings and app shortcuts

## Scope

Issues #2 and #3: compact status menu (Show Volant, Settings, disabled version/build, updates, quit); native Settings sections for General, App Shortcuts, Data & Configuration. Login state and errors are handled in Settings. Existing backup/import actions are relocated, not reimplemented. Notes remains available through `note`/`notes`; Settings and Reload Configuration are searchable commands.

App results expose Actions with Command-K. Return opens the selected app’s shortcut/alias editor; Escape dismisses the actions. The captured app identity is validated before opening Settings. Query/selection changes close the actions. Command-comma remains Settings and Command-Return remains Reveal in Finder. Raycast’s documented Command-K convention was checked against https://manual.raycast.com/action-panel and https://manual.raycast.com/command-aliases-and-hotkeys.

The recorder requires Command, Control or Option. Aliases are single words/letters typed into the launcher; they never claim ordinary typing globally. App bindings retain bundle identifiers. The editor rejects Volant conflicts, unavailable combinations, reserved aliases, collisions and stale configuration snapshots. Atomic writes preserve unrelated aliases and nested unknown fields. Failed writes retain draft values. Global registration failures are surfaced in App Shortcuts; an OS registration race after saving is reported rather than silently described as working.

## Verification

- `tools/check-launcher.sh`: light/dark native launcher regression checks plus app-binding persistence, nested unknown fields, replacement/removal, reserved and duplicate aliases, modifier validation, existing Volant shortcuts, external availability failure, stale snapshots and searchable Settings/Reload commands.
- `tools/check-raycast.sh`: 30 checks passed after adding new reserved commands to shared routing.
- Focused SwiftLint passed; Release compilation passed before final sizing correction, with final release validation recorded below.
- `tools/preview-settings.sh`: isolated config and application fixtures; live light/dark sheet inspection, native shortcut capture, successful alias/shortcut save reflected in list, Cancel, Command-K from focused launcher search and Return into the editor. It never imports the owner’s backups or changes their login-item preferences.
- `tools/preview-settings.sh --render`: minimum-size section fixtures in both appearances, written to `/tmp/volant-settings-renders`.

## Remaining verification

A physical global-hotkey launch/focus/hide and reassignment test in the signed installed app remains necessary. CUA key injection did not establish Carbon global event delivery; recording a key in an editor is separate evidence. Real login-item registration/approval, backup export/import with personal data and the installed Sparkle upgrade are not exercised by these fixtures. Preserve the owner’s data; use an isolated account for full release smoke tests.

## Next steps

1. Install the test DMG and check app hotkeys physically; complete #7’s two-version updater test.
2. Show orphaned app bindings when their apps are no longer installed.
3. Translation: evaluate Apple TranslationSession on macOS 15+, with on-device shared language packs and runtime pair availability. No translation command is implemented by this settings change. References: https://developer.apple.com/videos/play/wwdc2024/10117/ and https://support.apple.com/en-ie/guide/mac-help/mchldd8b3c15/mac.

## Rendering lesson

Visible fixture windows were resized by external accessibility requests during capture (confirmed by an NSWindow setter stack through NSAccessibilityEntryPointSetValueForAttribute). This initially resembled a SwiftUI sizing bug. Minimum-size renders now use hidden native windows and assert their bounds; live keyboard and sheet checks remain separate. Do not change the owner’s window-management configuration to force a test pass.

## Final build evidence — 2026-09-14

Volant 0.1.2 build 4 was archived/exported with Developer ID, notarized and stapled at `dist-release.ykah5E/updates/Volant-0.1.2.dmg`. Both app and DMG passed Gatekeeper as Notarized Developer ID; signed Sparkle artifacts were generated and verified locally. This is a local test delivery; the public website/feed still offer 0.1.1.

Final launcher light/dark suite and binding checks passed. All six section render fixtures assert 680×500 bounds and were visually inspected with readable controls. The native menu accessibility tree confirms the intended order and disabled version label. Native-menu popup pixels were not captured by the window-only screenshot surface. The preview editor recorded and saved a fictional shortcut/alias; physical global activation remains unverified.

Settings ranking follow-up: generic `settings` queries no longer short-circuit to Volant Settings. Matching application rows precede built-in commands, including partial queries; explicit `volant settings` remains direct. Light/dark launcher checks assert System Settings is selected first for `sett`, `Settings`, and mixed-case/whitespace variants. Release build passed.

Global shortcut editor follow-up: General now includes shared native recorders and explicit Save buttons for Show Volant and Open Notes. Changing a binding re-registers shortcuts through the existing reload path. Config patches preserve nested unknown fields, reject stale values and conflicts with the other global binding or app bindings, and retain failed drafts for retry. The main app now surfaces registration failures for these two shortcuts as well.

Global shortcut validation: native fixture recording and Save succeeded for both controls; assigning the same combination to Notes showed a conflict, retained the draft, and accepted a corrected combination on retry. Light/dark compact renders and the expanded persistence suite passed. These fixture values never changed the owner’s preferences.

## Immediate shortcut saving

The owner replaced the explicit Save flow: all shortcut recorders now commit when a combination is captured, show a checkmark with Saved only after a successful write, and expose a native hover × to remove the binding immediately. Removal shows Removed and persists an empty global key (no fallback to the default) or deletes the app binding. Keyboard focus plus Delete and the accessibility Remove shortcut action provide alternatives to hover. Conflicts and write errors retain the attempted change for Retry, without claiming success. App shortcut writes preserve aliases and do not apply unfinished alias text. Alias text retains a separate Apply Alias action and is applied on Done.

Native preview evidence: recording updates General and app controls immediately; the app sheet shows Saved without Save; global accessibility removal shows Not set and Removed. Persistence checks cover removal of both global bindings, app removal and alias preservation. Physical global-key activation remains a separate installed check.

Hover rendering evidence: native mouse-enter events were driven in hidden fixtures to assert the remove buttons become visible; inspected the resulting light/dark controls. CUA’s accessibility Remove action also verified immediate persistence and Removed feedback. Final recorder honors disabled-state environment; app shortcut autosave does not invalidate protection against concurrent alias edits.

## Settings dialog and preview compatibility

Settings now uses an NSPanel with AXDialog semantics and fullscreen disabled, so AeroSpace can float it without owner configuration changes. The entire padded sidebar label is a hit target. Escape reaches the panel through the responder chain and hides Settings; a recording shortcut consumes the first Escape to cancel recording. Attached sheets keep their own dismissal behavior.

Evidence: Release build, SwiftLint and launcher checks passed. All six compact light/dark section renders were inspected. With AeroSpace running, the native preview remained 680×500 and exposed a dialog accessibility role; clicking the blank trailing area of App Shortcuts switched sections. Escape canceled recording without changing the binding, and a second Escape dismissed the window. These interactions used fictional preferences; installed-app interaction and a refreshed notarized DMG remain separate delivery checks.

The stray V icon came from a leftover Settings preview, not the production wing asset. Preview status items are now hidden except during explicit menu testing, when they use the real wing. Close preview processes after inspection. The preview compiler had defaulted to a macOS 28 target, causing Launch Services to reject it on the owner's system even though direct execution worked. Its build now explicitly targets macOS 15, matching project.yml; the rebuilt preview opened successfully through Launch Services. Target selection is automated in the script; live launch and window-manager checks remain manual.

## Searchable System Settings destinations

The launcher now searches 18 curated pane titles and synonyms (for example `settings login`, `dark mode`, `disk space`, and `software update`). Generic `settings` retains the System Settings application as the first result. Explicit pane queries containing `settings` bypass connectivity discovery, so `wifi settings` does not trigger permission requests or scans. Result identities use the destination identifier and activation reports URL-opening failures without dismissing the launcher.

Pane identifiers were checked against the installed Apple extension bundles. These are pane-level URL links, not Apple's private search index; matching a permission keyword opens Privacy & Security, not an individual permission control. URL acceptance does not prove the OS navigated to the correct pane. The native preview's Login Items result was clicked and the resulting System Settings Login Items screen was confirmed. Other destinations and macOS 15 remain to be exercised individually. Release build, SwiftLint, launcher routing/ranking tests, and light/dark destination-row fixtures passed; renders use the actual LauncherPanel size. The dedicated `tools/preview-settings.sh --destinations` fixture supports manual navigation checks without owner preference writes.

Next concrete work: finish the pane-link matrix on supported macOS versions and refresh the notarized delivery. Caffeinate is not implemented: use public IOKit idle-sleep assertions with duration, optional display assertion, clear active/stop state, release on stop/quit and OS timeout; do not mutate power preferences. Translation remains issue #5: use Apple's TranslationSession on macOS 15+, runtime language-pair checks and system-managed model-download consent, then show source/target text and Copy Translation. Both are separate features from this search change.

## Native grouped forms — September 22, 2026

The owner found Settings padded and uneven. Every pane was a hand-built `VStack` inside a detail
column that already added 24 pt, so nested lists, scroll views and cards stacked their own insets
on top; spacing varied between 4 and 18 pt with no shared rule, captions sat 18 pt from the control
they explained, and each pane repeated its sidebar name as a large title.

Settings now follows the System Settings pattern. The sidebar is a native `.sidebar` list with a
symbol per section. General, Status Bar, AI, Extensions and Data & Configuration are grouped
`Form` sections: labels align on the leading edge and controls on the trailing edge, and
explanatory text is a section footer directly under the controls it describes. The form owns its
own margins and scrolling, so no pane adds padding of its own. App Shortcuts remains a plain list
under a compact search header, with shorter rows and a visible alias field. Recorders are 26 pt
tall instead of 32.

Fixtures no longer click hard-coded coordinates. SwiftUI builds its accessibility tree only for an
assistive client, and form buttons have no `NSButton` to search, so the few buttons a fixture clicks
(Connect ACP, Choose Folder, a local server's Use) carry an empty `ControlAnchor` view with a
`settings.` identifier, which `controlFrame(_:in:)` finds. The Herdr source is the topmost
`NSSwitch`, and sidebar rows are found by their fixed order in the native table. In the headless
guest the Settings fixture window is never key, and a native table ignores a first click in a
non-key window, so the fixture reports the undelivered click and selects the row through the table.
That still exercises the SwiftUI selection binding but is not evidence of a physical sidebar click;
check that in a live preview or the installed app. The launcher fixture and
`tools/preview-settings.sh --render` now render all six sections.

## Appearance — September 22, 2026

Settings → Appearance chooses System, Light or Dark and sets the launcher's size and opacity, which
were previously editable only as `appearance.scale` and `appearance.opacity` in config.json.
System sets `NSApp.appearance` to nil so macOS's automatic switching still applies; Light and Dark
pin every Volant window. Theme tiles use fixed colors so each previews its own appearance whatever
the current one is.

Sliders keep a local draft and write once on release. A write reloads configuration, which
re-registers hotkeys, so writing on every drag step would be wasteful. Size and opacity now apply to
the running launcher: a resize keeps the top edge in place. Writes patch only the appearance block
against the expected snapshot, keep unknown keys inside and outside it, and clamp to 0.8–1.4 scale
and 0.5–1.0 opacity. A partial or unknown block loads with per-field defaults instead of failing.
On macOS 26 and later the native sliders and switches take the system's Liquid Glass styling with
no code of their own; the headless macOS 15 guest cannot show that.

## Sidebar redesign — October 14, 2026

The owner asked for Settings to look like Raycast's. Settings now has a full-height translucent sidebar with the traffic lights inside it, a search field that filters sections by name or keyword (`SettingsSection.keywords`), colored icon tiles, and a Features group. Each section shows its title in a band the height of the toolbar. General was split up: Keyboard Shortcuts, Dictation and File Search are their own sections, and Acknowledgements moved from Data & Configuration to a new About section with the version. Long footers became row subtitles or one or two sentences. The default window is 820×600; the minimum stays 680×500.

Layout lesson: the window has `fullSizeContentView` and an empty unified toolbar, whose top safe area is 66 pt on macOS 27. With the safe area left to SwiftUI, the root's 500 pt minimum height was applied to the remaining 434 pt and the content overflowed by 33 pt at each edge, which put the bottom of every form below the window. The root frame and the split both ignore the top safe area, the detail is inset by the title band itself, and the title is an opaque overlay because a grouped form's scroll view still reaches under it. The launcher fixture caught this when Connect ACP was scrolled to y = −33.

Evidence: all sections were rendered in light and dark in the headless macOS 27 VM (`tools/render-vm.py`) and inspected. The launcher fixture's sidebar clicks, minimum size after navigation, theme tiles (scrolled into view, since the grid is lazy), Connect ACP, the project sheet and Escape all pass. The sidebar clicks learn each row's section first because the Features heading takes a table row. Not verified: the installed app on the owner's desktop, keyboard navigation through the sidebar search field, and window dragging by the title band.

Follow-up the same day, at the owner's request: Settings takes the color theme's palette (window background, cards and the sidebar pane), has no separator lines, leaves more room around cards and rows, and floats the sidebar as an inset rounded pane. A native grouped form draws separators between rows and ignores `listRowSeparator` on macOS (it does honor `listRowBackground`), so `SettingsFormStyle` lays sections out as cards itself. `SettingsToggleStyle` and `SettingsLabeledContentStyle` keep the label-left, control-right layout and show a label's second text as a subtitle; pickers, text fields and sliders are wrapped in `LabeledContent` with hidden labels, because outside a grouped form they would otherwise sit beside their labels. Modifiers on a `Section` do not survive the rebuild, so put them on its rows (the CoinGecko key check does). The VM fixtures pass in light, dark and the palette themes. The community switch later became Turn On and Turn Off buttons (see below), which the installed-acceptance script presses by identifier.

## Community extensions gate — October 15, 2026

At the owner's request, modeled on Obsidian's restricted mode. While community extensions are off, Settings → Extensions explains in four points what Volant does to keep them in check (sandboxed WebAssembly helper, reviewed and signed catalog, per-extension site and location approval, linked source), with one prominent Turn On button (`community-extensions-turn-on`). Community rows, the catalog, Open Folder and Refresh are hidden; built-in extensions stay listed under Built In; Network Access and Location show only when something is still granted, so it can be revoked. When installed community extensions exist, the button's subtitle says they come back as the owner left them, which the master gate already guarantees. While on, a compact "Community extensions are on" card at the top has Turn Off (`community-extensions-turn-off`). Turning off still discards results from active community runs and keeps individual choices.

## Settings design pass — December 17, 2026

An Impeccable critique of Settings (24/40, `.impeccable/critique/` in the owner's checkout) found the information architecture had not kept up with the features. This pass addresses its ten findings:

- **AI fits the narrowest window (F1).** The connection choice was a four-segment control. On macOS 27 it laid out wider than the 680-point window while agent detection showed Checking…, SwiftUI widened and centered the whole page, and the sidebar slid off the left edge (the old preview drew the Connected Apps section on its own for this reason). It is now a Chat with menu whose subtitle says what the chosen connection is. The Settings preview asserts that every AppKit control and the sidebar table lie inside the window for every section, the AI page included in its Checking… state, and in the sidebar search render.
- **Sections follow features (F2, F3, F9).** The sidebar has three groups: General, Appearance, Keyboard Shortcuts, App Shortcuts and Data & Configuration; then Features (Agent Activity, AI, Breaks, Clipboard, Dictation, Extensions, Focus, Search, Widgets); then Your Volant, What's New and About. Focus and Breaks left General for their own sections; Focus also has the Toggle Focus Session shortcut, which Keyboard Shortcuts still lists. Search Menu Items moved to Search, beside the file search settings that were File Search; the launcher's Turn On Search Menu Items row and Welcome's Set Up… open it there. General keeps startup, the Dock, the launcher at launch, Language and Caffeinate.
- **Clipboard has settings (F3).** Keep sets `clipboardRetention` (50 to 1,000 items, plus any other value already in config.json; the store never goes below `Preferences.minimumClipboardRetention`, 10) through `Preferences.updateClipboardRetention`, which keeps every other field and refuses a stale value. It stays in `SettingsSync.keys`. Clear Clipboard History… asks first and calls the running store's existing `clear()`; fixtures pass no store, so they show no button. The section says history is encrypted with a Keychain key and stays out of iCloud and backups (`BackupPlan` excludes it).
- **Short footers (F4, F10).** Footers are a sentence or two, with a Learn More link to the matching page of the online docs where one exists (`VolantDocs`). Privacy promises stay on screen: menu titles and Rex screen text are never saved or logged, widget content stays in memory, nothing typed is sent for crypto prices. Rex's pane-preview promise moved onto the switch as its subtitle. Turning on iCloud sync now asks first, saying that settings already in iCloud replace this Mac's, that a copy of config.json is kept, where notes go and that turning sync off copies them back. The iCloud footer now lists dictation vocabulary, which was synced but not mentioned.
- **Plain names (F5, F6).** Status Bar is Agent Activity (it never configured the macOS menu bar; the config key is still `statusBar`). The AI connections are Coding Agent, Your API Key, Local Models and Apple Intelligence, and the ACP section and button are Coding Agent and Connect Agent. Old words stay in the search keywords.
- **Standard buttons (F7).** Settings' buttons and pop-up menus drew as dark gray slabs with black text on macOS 27. `ThemedRoot(paletteText: false)` set the foreground style to `.primary, .secondary` explicitly, and bordered buttons fill their bezel from it. Settings, Welcome and Rex Overview now leave the style unset. In the VM, a plain SwiftUI button drew light gray and the same button under the old ThemedRoot dark gray; with the change, Settings' buttons and menus draw light gray.
- **Search reaches settings (F8).** The sidebar search also matches the names of settings as their rows show them, in the current language (`SettingsSection.settings`), and lists the matching ones under each section. Return opens the first section. It does not scroll to or highlight the setting itself: the custom form style rebuilds rows, so there is no stable row identity to scroll to without fragile view lookups.

Evidence: Debug build; `swift test --package-path Core` (including the retention patch test); every section rendered in light, dark and the en-XA pseudo-locale in the headless macOS 27 VM with `tools/render-vm.py --pseudo` and checked by eye; the launcher fixture's Settings navigation (Agent Activity and AI rows, minimum size, Connect Agent, Herdr switch) passes. Captures are in `docs/settings-design-pass-2026-12-17/`. Not verified: the installed app, physical keyboard use of the sidebar search, Clear Clipboard History against a real store (the fixture has none), and the iCloud confirmation against a real iCloud account. The website docs still give the released app's paths (Settings → General → Focus, Status Bar, File Search); update them with the release that ships this.

## Settings round two — December 17, 2026

A second critique of Settings (30/40) found seven smaller issues. This pass addresses them:

- **Features grouped by job (S1).** The owner chose groups over one alphabetical Features list: **AI & Agents** (AI, Agent Activity), **Launcher** (Search, Widgets, Extensions), **Writing** (Clipboard, Dictation) and **Well-being** (Focus, Breaks), between the core sections and Your Volant, What's New and About (`SettingsSection.Group`). A group with no section matching the sidebar search is hidden with its heading.
- **Search opens the setting (S2).** `SettingsSection.settings` is now a list of `SettingAnchor`s, and each of those rows is marked with `.settingAnchor(_:)`. Under each matching section the sidebar lists up to three matching settings as buttons; choosing one, choosing the section, or pressing Return opens the section, scrolls the setting to the middle and tints it for 1.6 seconds, fading out unless Reduce Motion is on. The tint is the accent color at 20% behind the row. A header such as Network Access or Vocabulary is its section's anchor. `ScrollViewReader` moved neither the card form nor the sidebar here: the card form splits content into rows and an `id` there becomes the row's identity rather than a scroll target. So the row scrolls itself through its AppKit enclosing scroll view (`ScrollIntoView`), and clearing a search brings the selected sidebar row back into view through the sidebar's table (the table draws only rows on screen, and a cleared search leaves the list at its top). Both wait on a run loop timer, not a main-actor task: the Settings preview waits in a nested run loop inside a main-queue block, where such tasks never run.
- **Website docs (S3).** The online docs describe the downloadable release, so they keep the old paths until the release that ships this. `docs/marketing-claims.md` lists each page and path to change then. Every Learn More link opens a page whose content applies to both layouts.
- **Search is a noun (S4).** The section title is its own string, `settings.section.search`, with a comment saying it names a place, so translations no longer reuse the verb from the launcher footer.
- **What Focus blocks (S5).** Focus shows the last setup's categories, apps by name and website rules as one list, read from config.json and never changed here. Open in Launcher opens the launcher's Focus form with that setup; a changed setup is remembered only when a session starts from it, as before, and Escape leaves it as it was. No website address Volant sees in a browser is shown or stored.
- **Shorter footers (S6).** Search › Files is one sentence with a Learn More link to the launcher docs. Agent Activity's footers were already one sentence each.
- **No cut-off buttons (S7).** Open Accessibility Settings keeps its full width in Search and Dictation: beside a long explanation, and below "Not allowed" when Accessibility is off, so neither crowds the other out. The Settings preview now fails when any push button is narrower than its title at the minimum window size.
