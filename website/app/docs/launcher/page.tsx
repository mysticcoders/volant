// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'The launcher — Volant docs',
  description:
    'Search apps, files, and contacts, calculate, convert units, check today’s agenda, see widgets above your results, and use prefixes to force a single source.',
  alternates: { canonical: 'https://usevolant.com/docs/launcher' },
};

export default function Launcher() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / The launcher
      </p>
      <h1>The launcher</h1>
      <p className="docs-lede">
        One field that searches your Mac and answers small questions. It opens
        ready to type, and dismisses when it loses focus — except while a system
        permission prompt is up.
      </p>

      <h2>Launching apps</h2>
      <p>
        Type to fuzzy-search your applications and press Return to launch. If
        the app is already running, its per-app hotkey brings it forward and
        pressing again hides it.
      </p>

      <h3>Ranking that learns</h3>
      <p>
        Every choice is recorded locally, along with the exact query that led to
        it. A use adds a point to a score with a seven-day half-life, so what
        you pick daily outranks an old binge. Among matched apps that score acts
        as a bonus, and what you favor for the <em>exact</em> query you typed is
        pinned first — which is why <code>sa</code> learns Safari after a single
        pick.
      </p>
      <p>
        In versions later than 0.4.17, a favorite also survives a slip: once you
        have picked something three or four times for a query, one different pick
        no longer replaces it, but two in a row do. A command, system action or
        settings page you use often can lead your apps too, when its name
        matches what you typed. Restart, Shut Down and Log Out never move up
        this way.
      </p>
      <p>
        On an empty query you get your most-chosen apps, filled out with
        Spotlight&rsquo;s last-used dates. None of this leaves the machine.
      </p>

      <h2>What a search returns</h2>
      <p>
        Results merge in a fixed order: math and unit results first, then apps,
        then up to three contacts and five files once the query is long enough
        to be worth it.
      </p>

      <h3>Prefixes force one source</h3>
      <div className="docs-table-scroll">
        <table className="docs-table">
          <thead>
            <tr>
              <th>Prefix</th>
              <th>Searches</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td><code>/</code></td>
              <td>Files only.</td>
            </tr>
            <tr>
              <td><code>@</code></td>
              <td>Contacts only. Contacts results merge into ordinary searches once access has been granted here at least once.</td>
            </tr>
            <tr>
              <td><code>cal</code> or <code>today</code></td>
              <td>Today and tomorrow&rsquo;s agenda.</td>
            </tr>
            <tr>
              <td><code>clip</code></td>
              <td>Clipboard history.</td>
            </tr>
            <tr>
              <td><code>queue</code></td>
              <td>Copied items waiting to be pasted in order. See <a href="/docs/clipboard-and-snippets#paste-queue">Paste Queue</a>.</td>
            </tr>
            <tr>
              <td><code>note</code></td>
              <td>Recent notes. <code>note term</code> searches note contents and offers to create one.</td>
            </tr>
            <tr>
              <td><code>snip</code></td>
              <td>Snippets. You can also just type a snippet&rsquo;s keyword.</td>
            </tr>
            <tr>
              <td><code>:</code></td>
              <td>Emoji, searching 1,765 names from the bundled Unicode database.</td>
            </tr>
            <tr>
              <td><code>ext</code></td>
              <td>Runs a WebAssembly extension. See <a href="/docs/extensions">Extensions</a>.</td>
            </tr>
          </tbody>
        </table>
      </div>

      <h3>Or search one source by name</h3>
      <p>
        Type <code>contacts</code> (or <code>people</code>),{' '}
        <code>files</code> or <code>clipboard</code> and the matching
        command, Search Contacts, Search Files or Search Clipboard, comes
        first. Press Return or Tab to search only that source: the search
        field shows its name, and Escape or Delete in an empty field goes
        back. You can also type it in one go, such as{' '}
        <code>contacts jane</code>, <code>files report</code> or{' '}
        <code>clipboard invoice</code>. These search the same way as{' '}
        <code>@</code>, <code>/</code> and <code>clip</code>, and Contacts
        still asks for access only once you type a name.
      </p>

      <h3>Files from fsearch, if you run it</h3>
      <p>
        File results come from Spotlight. If you already run the{' '}
        <a href="https://github.com/noahdunnagan/fsearch">fsearch</a> daemon,
        turn on <em>Use fsearch for file search</em> in Settings &rsaquo;
        File Search to take them from it instead: whole-disk
        results that tolerate typos, and fsearch&rsquo;s own filters after{' '}
        <code>/</code>, such as <code>/ext:swift launcher</code>. Volant does
        not include, install or start fsearch, and it goes back to Spotlight
        whenever fsearch is not running. Queries go only to that daemon on your
        Mac.
      </p>

      <h2>Calculating and converting</h2>
      <p>
        Arithmetic, percentages, unit and time zone conversions, dates,
        colors and currency answer as you type, as a card at the top of the
        results: <code>18% tip on 65</code>, <code>5 km in mi</code>,{' '}
        <code>3pm Lisbon in Tokyo</code>, <code>days until christmas</code>.
        Return copies the answer. See <a href="/docs/calculator">The
        calculator</a> for everything it understands.
      </p>

      <h2>Widgets</h2>
      <p>
        While the search field is empty, up to four widgets sit in one row
        above your results. Choose from Next Meeting, Weather, Focus and Breaks,
        Recent Notes, Servers, Worktrees, AI Chat, Herdr and Rex, each in its own
        color. The Rex widget shows each Rex session with the terminals waiting
        for you underneath, by their own titles. Press <kbd>↑</kbd> to select
        one, <kbd>←</kbd> and <kbd>→</kbd> to move between them, Return to open
        it, and <kbd>⌘1</kbd>–<kbd>⌘9</kbd> to open its items, such as joining
        a meeting or opening a server in your browser. Press <kbd>↓</kbd> to
        move through a widget&rsquo;s items and Return to open
        one, and when a widget has more items than fit, page through them with{' '}
        <kbd>⌘⇧↓</kbd> and <kbd>⌘⇧↑</kbd> or the dots in its corner. <kbd>⌘K</kbd> on a
        selected widget moves, resizes or removes it, or copies a
        meeting&rsquo;s join link or a server&rsquo;s address.
      </p>
      <p>
        Get Started with Widgets leads the results until you add one or
        dismiss it with <kbd>⌃X</kbd>. It opens Add Widgets, a gallery of
        previews you add with a click or Return; type <code>widgets</code> to
        open it again, or arrange the row in Settings &rsaquo; Widgets.
      </p>
      <p>
        Extensions can offer widgets too. Install or update
        Service Status from the Extension Catalog to see Claude, OpenAI, GitHub
        and Cloudflare at a glance, each with a green, orange or red dot, then
        add it from Add Widgets. An extension widget runs the extension under
        the same approvals as the launcher, refreshes every few minutes while
        the launcher is open, and keeps its rows in memory.
      </p>
      <p>
        Widgets read only while the launcher is open and keep what they show
        in memory, never on disk. Next Meeting asks for calendar access when
        you add it, and Weather asks for your location only when you press
        Return on its card.
      </p>

      <h2>Weather</h2>
      <p>
        <code>weather</code> shows a forecast card for where you are, and{' '}
        <code>weather tokyo</code> or <code>weather in tokyo</code> for
        anywhere else, once you pause typing. The card has the current
        temperature and conditions, today&rsquo;s high and low, the next hours
        and the week; Tab switches between them and Return opens the Weather
        app. Forecasts come from Apple Weather. Volant asks for your location
        the first time you use <code>weather</code> on its own, rounds it to
        about 11&nbsp;km and never saves it.
      </p>

      <h2>Today&rsquo;s agenda</h2>
      <p>
        <code>cal</code> shows Today and Tomorrow. Select a meeting and press
        Return to join from its meeting link, or open it in Calendar.
      </p>

      <h2>Aliases and quicklinks</h2>
      <p>
        An <strong>alias</strong> maps a word to an app name and ranks that app
        first — <code>gh</code> for GitHub Desktop, say.
      </p>
      <p>
        A <strong>quicklink</strong> is a named URL with an optional{' '}
        <code>{'{query}'}</code> slot, so <code>google volant launcher</code>{' '}
        opens the search. Quicklinks accept http, https, mailto, and validated{' '}
        <code>shortcuts://run-shortcut</code> URLs — see{' '}
        <a href="/docs/shortcuts">Apple Shortcuts</a>. Both live in{' '}
        <a href="/docs/configuration">config.json</a>.
      </p>
      <p>
        To add a quicklink without editing the file, type{' '}
        <code>new quicklink</code> (or <code>create quicklink</code>) and press
        Return. Give it a name and a URL, then press Return to save or Escape to
        go back. The name cannot repeat a quicklink, snippet keyword, alias, or
        built-in command, and the URL must use one of the schemes above. The
        quicklink is appended to <code>quicklinks</code> in config.json and
        works at once.
      </p>
      <p>
        To change or remove a quicklink, select it and press
        Command-K. <strong>Edit Quicklink&hellip;</strong> opens the same form
        filled in, and <strong>Delete Quicklink&hellip;</strong> asks first;
        Return never deletes. Only that quicklink changes in config.json.
      </p>

      <h2>Searching the menus of the app you were using</h2>
      <p>
        Turn on <strong>Search Menu Items</strong>{' '}
        in Settings → General, then type <code>menus</code> (or{' '}
        <code>menu items</code>) followed by a few letters to search the menu
        bar of the app that was in front when you opened Volant. Each row shows
        the item, the menus that lead to it, such as File › Export, and its
        keyboard shortcut. Items the app has disabled are dimmed and listed
        last. Press Return to choose one: Volant hides, brings the app back to
        the front and presses the item. If the app changed or the item is gone,
        nothing is pressed and Volant tells you why. <code>menu bar</code> still
        turns menu bar hiding on or off.
      </p>
      <p>
        Search Menu Items uses Volant&rsquo;s Accessibility permission, the
        same one as Type at the cursor, and never touches the Apple menu. Menu
        names stay in memory only while the launcher is open. See{' '}
        <a href="/docs/privacy-and-security">Privacy and security</a>.
      </p>

      <h2>The footer tells you the action</h2>
      <p>
        The footer names the Return action for whichever row is selected.
        Command-Return runs the secondary action instead — revealing a file in
        Finder, or copying a contact&rsquo;s phone number.
      </p>
      <p>
        Click the Volant mark at the bottom left to see which version you are
        running and to send feedback, open this manual, read the changelog,
        check for updates, or open Settings.
      </p>

      <h2>Moving the window</h2>
      <p>
        Drag the wing in the search header to move Volant. The position is saved
        and recovered into a visible display when your screen arrangement
        changes.
      </p>
      <p>
        Snap guides align the launcher to the usable screen center and edges,
        with a 20-point inset and a 12-point capture distance, each axis
        resolving independently against the display holding the pointer. Hold
        Option during a drag to bypass both snapping and the guides.
      </p>

      <h2>Appearance</h2>
      <p>
        <code>appearance.scale</code> accepts 0.8 to 1.4 and{' '}
        <code>appearance.opacity</code> accepts 0.5 to 1.0 in your
        configuration.
      </p>

      <DocFooterNav {...adjacentDocs('launcher')} />
    </>
  );
}
