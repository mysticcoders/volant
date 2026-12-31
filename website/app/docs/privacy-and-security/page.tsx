// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'Privacy and security — Volant docs',
  description:
    'App Sandbox, no network entitlement, no telemetry, encrypted clipboard history, and only the permissions Volant actually needs.',
  alternates: {
    canonical: 'https://usevolant.com/docs/privacy-and-security',
  },
};

export default function PrivacyAndSecurity() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Privacy and security
      </p>
      <h1>Privacy and security</h1>
      <p className="docs-lede">
        There is no Volant account and no telemetry. Your notes, clipboard
        history, and learned ranking stay on your Mac. You choose what to share
        with AI. Selected settings can optionally sync between your Macs through
        iCloud.
      </p>

      <h2>The main app has no network access</h2>
      <p>
        The main binary ships with <strong>no network entitlement</strong>, so
        it does not make direct network requests. Networked features use
        separate helpers or system services:
      </p>
      <ul>
        <li>
          <strong>Updates</strong> run through Sparkle&rsquo;s own separate
          helper process.
        </li>
        <li>
          <strong>Agent connections</strong> run through a separate local
          helper. See <a href="/docs/agents">Agents</a>.
        </li>
        <li>
          <strong>Connected Apps</strong>, off by default, let AI apps on your
          Mac use Volant through a bridge inside Volant over a local socket that
          only that signed bridge may use; no network listener is involved. What
          a tool returns goes to the AI app and the model it uses. Clipboard,
          file name, currency and weather requests each have their own switch
          and ask you in Volant before anything is read, unless you chose Always
          Allow for that app. See{' '}
          <a href="/docs/agents">Agents</a>.
        </li>
        <li>
          <strong>API and local-model chat</strong> use a separate sandboxed AI
          helper. Your selected server receives submitted prompts, chosen
          attachments, and completed turns. Keys stay in Keychain. Apple
          Intelligence uses the on-device model without this helper. See{' '}
          <a href="/docs/agents">AI connections</a>.
        </li>
        <li>
          <strong>Weather</strong> runs through its own sandboxed helper, which
          asks Apple Weather for a forecast and Apple&rsquo;s geocoder for the
          place. It receives only the place you typed, or your location rounded
          to about 11&nbsp;km, and only after you pause typing{' '}
          <code>weather</code>. Forecasts stay in memory for ten minutes and
          are never saved.
        </li>
        <li>
          <strong>iCloud sync</strong> is off until you turn on Sync settings
          and notes with iCloud in Settings → Data &amp; Configuration. It uses
          Apple’s key-value service for selected global shortcuts, snippets,
          quicklinks, aliases, appearance, and clipboard-retention settings,
          and moves your notes to iCloud Drive › Volant › Notes in your own
          iCloud account, still as Markdown files. Your Mac’s notes folder is
          kept as a dated backup, and turning sync off copies notes back.
          Clipboard history, API keys, AI configuration, app-specific
          shortcuts, and extension approvals are excluded. Volant has no
          server of its own.
        </li>
        <li>
          <strong>Network extensions</strong> never reach the network
          themselves. An extension lists the exact hosts it reads; Volant shows
          them before you allow them, and a separate sandboxed fetch helper
          requests only https pages on hosts you allowed, or on the address of
          your own server that you gave one extension, with no cookies and no
          redirects. Plain http goes only to a local address you gave, such as
          your Home Assistant at home, and only while your Mac is on a home
          Wi-Fi network you named. Allowed hosts are listed, and can be removed, in
          Settings → Extensions → Network Access. The same helper downloads
          the signed extension catalog from one fixed address, only when you
          check the catalog, browse it or choose Check for Updates, or once a
          day if you turn on Check for updates daily. Requests to an extension say
          whether you use US or metric units, and nothing else about you. An
          extension can keep up to 256&nbsp;KB of its own data on this Mac,
          only if it asks first; it is never synced or backed up, and Clear
          Data or uninstalling removes it. If an extension needs a token,
          such as a personal API token, you type it once; Volant keeps it in
          your Keychain on this Mac, and the fetch helper adds it only to
          requests to the one host it is for. The extension never sees it, and
          it is never synced, backed up or logged. An extension can send a
          change, such as adding a task, only when you choose that action.
          The extension activity Volant shows in Settings → Extensions →
          Activity names hosts only, never pages, queries or what you typed,
          stays in memory on this Mac until Volant quits, and is saved to a
          file only if you export it.
          See{' '}
          <a href="/docs/extensions">Extensions</a>.
        </li>
        <li>
          <strong>Exchange rates</strong> come through a small
          rates helper that can reach only three fixed addresses. It downloads
          the European Central Bank&rsquo;s public daily rates the first time
          you type a currency conversion, and never before. Currencies the
          European Central Bank doesn&rsquo;t publish, such as the UAE dirham or
          the Taiwan dollar, use ExchangeRate-API&rsquo;s public daily rates,
          downloaded only the first time you convert one of them. Crypto prices
          come from CoinGecko&rsquo;s public price list the first time you
          convert a coin. An optional CoinGecko key stays in your Keychain and
          is sent only to CoinGecko. Nothing you type is included in any of
          these requests. See <a href="/docs/calculator">The calculator</a>.
        </li>
        <li>
          <strong>The in-browser demo</strong> at{' '}
          <a href="/try">usevolant.com/try</a> runs in your browser, and
          nothing you type there leaves the page. For currency answers, this
          website refreshes the same three public exchange-rate feeds on a
          schedule and keeps a copy; the demo reads that copy, so your queries
          never reach the providers, and the site doesn&rsquo;t record them.
        </li>
        <li>
          <strong>The extension catalog</strong> at{' '}
          <a href="/extensions">usevolant.com/extensions</a> shows a copy this
          website refreshes hourly from the signed catalog and checks with
          Volant&rsquo;s own key, with each extension&rsquo;s icon. Your browser loads them from usevolant.com and
          never contacts GitHub, and searching it happens in your browser.
        </li>
        <li>
          <strong>This website</strong> uses Cloudflare Web Analytics, which
          Cloudflare adds to the pages it serves, to count page views. It uses
          no cookies and doesn&rsquo;t follow you across sites. The Volant app
          has nothing to do with it and sends no telemetry.
        </li>
      </ul>
      <p>
        Opening a link hands it to another app. Running an Apple Shortcut hands
        execution to Shortcuts, whose workflows use their own permissions.
        File search runs in the local agent helper too: the sandboxed app
        can&rsquo;t see your files in Spotlight, so it sends the helper only
        the name you typed, and the helper asks Spotlight on this Mac for at
        most eight matching files in your home folder. Nothing is saved,
        logged or sent over the network.
        If you turn on fsearch file search, the helper instead sends file
        queries to the fsearch daemon you run on this Mac, and tells it which
        result you opened; nothing is sent over the network. See{' '}
        <a href="/docs/launcher">The launcher</a>. When you type{' '}
        <code>rex</code> or turn on its footer status, the helper reads the
        status programs report to Rex on this Mac, only through a{' '}
        <code>rex</code> command signed by Rex&rsquo;s developer. It reads
        pane screens only for the Rex Overview, and only if you turn on pane
        previews: then, while that window is open, it keeps the last 12 lines
        of each pane in memory and never saves, logs, or sends them. See{' '}
        <a href="/docs/agents">Agents</a>.
      </p>
      <p>
        When you type <code>servers</code> or <code>ports</code>, the same
        helper reads which TCP ports your own processes are listening on,
        with each one&rsquo;s program, working folder and start time. It
        reads them fresh each time and keeps nothing. It never reads a
        process&rsquo;s arguments, environment or traffic, reads only
        processes your user owns, never root&rsquo;s or other users&rsquo;, and
        can&rsquo;t stop anything.
        The sandboxed app can&rsquo;t see other processes&rsquo; ports at all,
        which is why the helper does this. See{' '}
        <a href="/docs/system-control">System control</a>.
      </p>
      <p>
        When you type <code>worktrees</code>, the same helper finds your git
        worktrees with <code>git worktree list</code> and measures their size.
        It reads git&rsquo;s records and file sizes, never file contents, and
        keeps the list only in memory. It removes a worktree only after you
        confirm, saving uncommitted work to a folder on your Mac first. Nothing
        about your repositories is logged, synced or sent anywhere.
      </p>

      <h2>Permissions Volant asks for</h2>
      <div className="docs-table-scroll">
        <table className="docs-table">
          <thead>
            <tr>
              <th>Permission</th>
              <th>Why, and when</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td>Contacts</td>
              <td>
                Only to search contacts with <code>@</code> or Search Contacts.
                Asked the first time you type a name there.
              </td>
            </tr>
            <tr>
              <td>Calendar</td>
              <td>Only to show today and tomorrow. Asked on first use.</td>
            </tr>
            <tr>
              <td>Bluetooth</td>
              <td>Only to list connected paired devices.</td>
            </tr>
            <tr>
              <td>Microphone</td>
              <td>
                For on-device dictation with <code>talk</code>, with
                Apple&rsquo;s engine on macOS 26 or later or, if you choose it,
                the Parakeet speech model on macOS 15 or later. Audio stays on
                the Mac; the transcript is copied for you to paste. Parakeet
                runs in a helper with no network access; a separate helper
                downloads the model once from Hugging Face, which sees the
                request as any website would, and fetches only its pinned
                files. Filler words such as &ldquo;um&rdquo; are removed on the
                Mac as you speak, and words from your Vocabulary in Settings →
                Dictation are written your way. The optional Clean up with
                Apple Intelligence pass also runs on the Mac, with Apple&rsquo;s
                on-device model. The Dictate Text shortcut shows a small indicator
                instead of the launcher, so the app you are typing in keeps
                focus. You can also choose to have dictation typed at the cursor
                instead (see Accessibility below).
              </td>
            </tr>
            <tr>
              <td>Location</td>
              <td>
                macOS requires it to read Wi-Fi network <em>names</em>, which
                never requests coordinates. <code>weather</code> on its own asks
                for it the first time, rounds it to about 11&nbsp;km and keeps it
                in memory only. An extension you allow can receive
                your approximate location, rounded to about 11&nbsp;km, and so
                can the sites it reads. You allow each extension separately;
                Volant asks macOS for the location only when that extension
                runs and never saves it. Settings → Extensions → Location lists
                and removes these.
              </td>
            </tr>
            <tr>
              <td>Camera</td>
              <td>
                Only for the <code>camera</code> preview window, asked the
                first time you open it. The camera runs only while that window
                is open; nothing is recorded, saved or sent.
              </td>
            </tr>
            <tr>
              <td>Automation (System Events)</td>
              <td>
                Only for <code>dark mode</code> and <code>menu bar</code>,
                asked the first time you use one. Volant asks System Events to
                switch Light and Dark or menu bar hiding. Restart, Shut Down
                and Log Out ask macOS&rsquo;s own loginwindow to show its
                confirmation, which needs no prompt.
              </td>
            </tr>
            <tr>
              <td>Automation (browsers)</td>
              <td>
                Only during a Focus session that blocks websites, asked once
                per browser the first time it&rsquo;s in front. Volant asks
                only the browser in front for its current tab&rsquo;s address,
                compares it on your Mac, and swaps a blocked tab for a blank
                page. Addresses are never saved, logged or synced; Volant keeps
                a blanked tab&rsquo;s address in memory only to put it back.
                Volant never opens a browser to ask it anything.
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <p>
        Deny any of them and that feature simply returns nothing, with guidance
        and a System Settings action.
      </p>
      <div className="docs-note">
        <p>
          Be aware that Apple&rsquo;s Calendar grant is a full-access grant at
          the OS level. Volant only reads — but that restraint is the
          app&rsquo;s, not the operating system&rsquo;s.
        </p>
      </div>

      <h2>Permissions Volant does not ask for</h2>
      <p>
        <strong>No Input Monitoring grant.</strong> Global hotkeys use
        Carbon&rsquo;s hotkey registration, which needs no permission at all.
      </p>
      <p>
        <strong>No permission for Breaks.</strong> When you turn Breaks on, it
        reads how long your Mac has been idle and which apps, if any, are
        recording from the microphone, so a break never interrupts a call and
        its status can say what it&rsquo;s waiting for. It never opens a
        camera or microphone, and saves none of this. It keeps a list
        of your breaks, when each started, how long it lasted or that you
        skipped it, on your Mac for 90 days. If you turn on Alert my iPhone and
        Apple Watch, the time each break starts and ends goes through your own
        iCloud to Volant for iPhone, and nothing else about your breaks
        does.
      </p>
      <p>
        <strong>
          No Accessibility grant unless you choose Type at the cursor or Search
          Menu Items.
        </strong>{' '}
        Unless you choose one of them, Volant never asks for it: results are copied to
        the clipboard instead of pasted, so no keystroke is synthesized. Window
        management and system-wide text expansion stay absent.
      </p>
      <p>
        Settings → Dictation lets you choose{' '}
        <strong>Type at the cursor</strong> instead of{' '}
        <strong>Copy to clipboard</strong>. Only then does Volant start a
        separate helper inside the app, which asks macOS once for Accessibility
        (System Settings lists it as Volant). The helper can only type text you
        just dictated into the app that was in front when you started; it has
        no command for typing anything else, and apart from Search Menu Items
        below, none for reading what is on screen. It
        never reads the text of the field it types into. It refuses to type
        into password fields or while secure input is on, and copies instead.
        The main app stays sandboxed and never uses Accessibility itself.
        Choosing Copy to clipboard again stops the helper; macOS keeps the grant
        until you turn Volant off in Privacy &amp; Security → Accessibility.
      </p>
      <p>
        <strong>Search Menu Items</strong> is in
        Settings → General, off until you turn it on. Type{' '}
        <code>menus</code> in the launcher to search the menu bar of the app
        you were using, and press Return to choose an item. The same helper
        does the work, with the same single Volant entry in Privacy &amp;
        Security → Accessibility; turning the switch on asks for the permission
        only if Volant doesn&rsquo;t have it yet. The helper reads only menu
        titles, keyboard shortcuts and whether each item is enabled, never
        window contents or the text of fields, and only from the app in front.
        It presses the item you chose only after checking that the same app is
        still in front and the item still has the same name. It never reads
        or presses the Apple menu, which holds Shut Down, Restart and Log Out,
        and refuses Volant itself, the login window and password prompts. Menu
        titles can include document names, so they stay in memory only while
        the launcher is open and are never saved, synced or logged. Turning
        the switch off stops the helper unless Type at the cursor still uses
        it.
      </p>

      <h2>Volant for iPhone and iPad</h2>
      <p>
        Volant for iPhone and iPad has no account and no telemetry either, and
        Volant has no server of its own. It asks for the microphone when you
        first dictate, and for notifications only if you turn on break alerts.
      </p>
      <ul>
        <li>
          <strong>Notes</strong> are Markdown files in iCloud Drive › Volant ›
          Notes in your own iCloud account, or on the device when iCloud is
          off. Snippets and quicklinks come from Volant on your Mac through
          the same iCloud settings sync, and edits go back the same way.
        </li>
        <li>
          <strong>Widgets, Shortcuts and the share sheet</strong> read a list
          of note titles and short previews that the app keeps on the device.
          It is never sent anywhere.
        </li>
        <li>
          <strong>The dictation keyboard</strong> is optional. It is not a
          typing keyboard: you switch to it to dictate or to insert a snippet.
          Speech is transcribed on the device with Apple&rsquo;s speech
          framework. No audio and no transcript leaves the device, and no
          audio is saved. The keyboard makes no network requests.
        </li>
        <li>
          <strong>Allow Full Access</strong> is needed to dictate, because iOS
          gives a keyboard no microphone of its own. With it, the keyboard can
          record in place, or hand a dictation to the Volant app, and read
          your snippets from storage it shares with the app. Volant does not
          use Full Access to send anything: the keyboard looks at the few
          characters before the cursor only to decide whether a space is
          needed, and keeps none of it. Without Full Access the keyboard still
          types the date and time, and space, delete and return.
        </li>
        <li>
          <strong>While a dictation is handed to the app</strong>, the
          transcript passes through a file both share on the device and is
          cleared once it has been typed. If you choose Keep Microphone Open,
          the app holds the microphone for the time you set, with the orange
          indicator on, and ignores what it hears between dictations.
          Settings › Dictation Keyboard shows how the last dictation went,
          from counts and times only, never what was said.
        </li>
        <li>
          <strong>Parakeet</strong>, an optional speech model, is off by
          default. Turning it on downloads the model from Hugging Face, which
          sees the request as any website would. After that it runs on the
          device.
        </li>
        <li>
          <strong>Apple Intelligence Cleanup</strong>, off by default,
          runs Apple&rsquo;s on-device model over a finished transcript.
        </li>
        <li>
          <strong>Break alerts</strong> from your Mac arrive through your own
          iCloud, as described above.
        </li>
      </ul>

      <h2>Your data at rest</h2>
      <ul>
        <li>
          <strong>Clipboard history</strong> is AES-GCM encrypted with a 256-bit
          Keychain key scoped to this device while unlocked, stored in SQLite
          with <code>secure_delete</code>, and excluded from Time Machine.
          Password-manager copies are skipped unconditionally.
        </li>
        <li>
          <strong>Notes</strong> are ordinary <code>.md</code> files you can
          open in any editor.
        </li>
        <li>
          <strong>Configuration</strong> is a portable text file you can read,
          diff, and back up.
        </li>
        <li>
          <strong>Learned ranking</strong> lives in a local SQLite file. Nothing
          about it leaves the machine.
        </li>
      </ul>

      <h2>Code you can check</h2>
      <p>
        Volant is MIT licensed and its source is public. Its native features use
        Apple frameworks. Updates use Sparkle, and optional coding-agent
        connections may require separately installed CLIs and ACP adapters.
      </p>
      <p>
        Release builds are Developer ID signed, hardened, notarized, and
        stapled. The release script refuses to package an archive that carries
        debugger access, carries a network entitlement, or lacks a Developer ID
        signature — so a build that violated the posture above could not ship
        silently.
      </p>

      <DocFooterNav {...adjacentDocs('privacy-and-security')} />
    </>
  );
}
