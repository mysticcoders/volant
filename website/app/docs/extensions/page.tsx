// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';
import { liveExtensionCount } from '@/lib/catalog-store';
import manifests from '@/lib/extension-manifests.json';

export const metadata: Metadata = {
  title: 'Extensions — Volant docs',
  description:
    'A working spike: WebAssembly extensions running in a separate sandboxed process with manifest-declared capabilities.',
  alternates: { canonical: 'https://usevolant.com/docs/extensions' },
};

const manifest = JSON.stringify(manifests.text, null, 2);

const jsonCommandManifest = `"input": "json",
"permissions": ["clipboard"]`;

const copyRow = `"permissions": ["clipboard-write"]

{"title": "Fictional logo", "url": "https://example.com/brand",
 "copy": {"url": "https://cdn.example.com/logo.svg", "type": "svg",
          "title": "Copy SVG"}}`;

const imageRow = `"permissions": ["row-images", "clipboard-write"]

{"title": "example.com", "url": "https://example.com",
 "image": {"url": "https://icons.duckduckgo.com/ip3/example.com.ico"},
 "copy": {"url": "https://icons.duckduckgo.com/ip3/example.com.ico",
          "type": "image", "title": "Copy Favicon"}}`;

const serversManifest = `"servers": [
  {
    "id": "home",
    "title": "Home Assistant address",
    "placeholder": "https://abcd1234.ui.nabu.casa",
    "readPaths": ["/api/template"],
    "local": true
  }
],
"secrets": [
  {
    "id": "token",
    "title": "Long-lived access token",
    "server": "home",
    "header": "Authorization",
    "prefix": "Bearer "
  }
]`;

const preferencesManifest = `"preferences": [
  {"id": "hideDomains", "type": "text", "title": "Hidden sites",
   "placeholder": "example.com", "maxLength": 200},
  {"id": "limit", "type": "number", "title": "Stories to show",
   "default": 30, "min": 5, "max": 50},
  {"id": "sort", "type": "dropdown", "title": "Sort by",
   "choices": [{"id": "top", "title": "Top"}, {"id": "new", "title": "Newest"}]},
  {"id": "showScores", "type": "toggle", "title": "Show scores", "default": true}
]`;

export default async function Extensions() {
  const catalogExtensionCount = await liveExtensionCount();
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Extensions
      </p>
      <h1>Extensions</h1>
      <div className="docs-note">
        <p>
          <strong>Status: a working spike, not a stable API.</strong> It runs
          end to end, but the ABI, the capability list, and the install flow
          will all change. Build against it only if you are willing to follow
          those changes.
        </p>
      </div>
      <p className="docs-lede">
        An extension is a folder holding a manifest and a WebAssembly module.
        The manifest pins the module&rsquo;s hash and lists the capabilities it
        may use — and that list is the complete set of host functions the module
        can call. Nothing else exists from its point of view.
      </p>

      <h2>The manifest</h2>
      <pre>
        <code>{manifest}</code>
      </pre>
      <p>
        Extensions can be written in any language that compiles to{' '}
        <code>wasm32-unknown-unknown</code>. The sample is Rust; C, Zig, Go via
        TinyGo, Swift via SwiftWasm, and AssemblyScript all produce the same
        kind of module. The module must declare a memory maximum of at most
        16&nbsp;MiB, and <code>sha256</code> is the hash of its bytes, zeros
        here. The{' '}
        <a href="https://github.com/mysticcoders/volant-extensions#start-a-new-extension">
          volant-extensions
        </a>{' '}
        repository has templates whose build script takes care of both.
      </p>

      <h2>Where it runs</h2>
      <p>
        Extension code never runs inside the Volant app. It runs in a separate
        XPC service that holds only the App Sandbox entitlement — no network, no
        files, no interface. Extensions that read the web get pages through a
        different helper, described below. A crash, a runaway loop, or a memory blow-up ends
        there.
      </p>
      <p>
        The service uses JavaScriptCore&rsquo;s built-in WebAssembly engine,
        which Apple maintains and ships with macOS, so Volant adds no
        third-party runtime. JavaScript is glue, not a runtime for extensions:
        the module never sees JavaScript globals, because a WebAssembly instance
        can only call the imports it is handed.
      </p>

      <h3>Four independent gates</h3>
      <ul>
        <li>
          <strong>Integrity.</strong> The app hashes the module and refuses to
          run it if the hash differs from the manifest&rsquo;s pin.
        </li>
        <li>
          <strong>Imports are built from the manifest.</strong> Before
          instantiation the service reads the module&rsquo;s declared imports
          and refuses any the manifest does not grant. A module compiled against{' '}
          <code>clipboard.write</code> fails to load under a manifest granting
          only <code>log</code>.
        </li>
        <li>
          <strong>The app re-checks every callback.</strong> Capabilities
          execute in the app, and the app checks the running manifest again
          before honoring each one.
        </li>
        <li>
          <strong>Watchdog.</strong> If <code>run</code> has not returned within{' '}
          <code>timeoutSeconds</code>, the service process exits and launchd
          restarts it for the next call.
        </li>
      </ul>

      <h2>The ABI</h2>
      <p>
        The module exports <code>memory</code>, <code>alloc(len) -&gt; ptr</code>,
        and <code>run(ptr, len) -&gt; ptr</code>. The host writes UTF-8 input
        into allocated memory, calls <code>run</code>, and reads a record at the
        returned pointer: a little-endian <code>u32</code> length followed by
        UTF-8 bytes. Host imports live in a module namespace named{' '}
        <code>volant</code>, offering <code>log(ptr, len)</code> and{' '}
        <code>clipboard_write(ptr, len)</code>.
      </p>

      <h2>Running one</h2>
      <p>
        In the launcher, <code>ext hello some text</code> runs the extension
        with that text as input and shows the result. From the command line,{' '}
        <code>Volant --run-extension hello &quot;some text&quot;</code> does the
        same and prints the log.
      </p>
      <p>
        Settings → Extensions → <strong>Activity&hellip;</strong>{' '}
        shows what Volant saw each extension do since it started: runs,
        requests by host, clipboard use, location and saved data, each with
        its outcome. Filter by extension or to problems, turn an extension
        off, clear the list, or export what&rsquo;s shown. Volant records this
        itself, never from what an extension says, and keeps it only in
        memory until Volant quits.
      </p>

      <h2>Extensions that read the web</h2>
      <p>
        Choose a list extension, or type its keyword and press Return, to
        enter it: a chip with its name sits at the start of the field, and
        what you type goes to the extension instead of the launcher&rsquo;s
        search. Text after the keyword comes with you, so{' '}
        <code>hn ask</code> enters Hacker News searching for{' '}
        <code>ask</code>. Escape clears the text, and a second Escape, Delete
        in an empty field or clicking the chip goes back. Some extensions add
        a dropdown at the end of the field, such as Hacker News&rsquo;s Top,
        New, Ask HN and Show HN; Command-P picks the next entry.
      </p>
      <p>
        A list extension can show live data, such as the{' '}
        <a href="https://github.com/mysticcoders/volant-extensions">
          Hacker News and Lobsters readers
        </a>
        . Its manifest adds <code>&quot;output&quot;: &quot;items&quot;</code>{' '}
        and the exact <code>hosts</code> it reads, such as{' '}
        <code>[&quot;lobste.rs&quot;]</code>. The extension still has no
        network access. Volant runs it in rounds: first it returns the URLs it
        wants, then it receives the pages and returns rows, or asks for more
        pages, up to three rounds. Each request also says whether you use US
        or metric units. Return opens a
        row&rsquo;s link and Command-Return opens its second link, typically
        the discussion; Command-K lists both, and Copy Link. An extension may also open its own app, such as a
        task in Todoist, if it says so before you approve it; if that app
        is not installed, the web link opens instead. Rows can show one of
        Volant&rsquo;s weather icons, such as sun, rain or snow, and up to
        three short badges at the end, such as a story&rsquo;s points,
        comments and site, which Volant draws itself.
      </p>
      <ul>
        <li>
          <strong>You approve hosts first.</strong> The first run, or turning
          the extension on in Settings, lists the hosts it needs. Allow enables
          it and allows them together.
        </li>
        <li>
          <strong>Only approved https hosts.</strong> A separate sandboxed
          fetch helper requests each URL only if its host is in the manifest
          and allowed by you, or is the address of your own server that you
          gave the extension: https, no redirects, no cookies, and at most
          512&nbsp;KB per page. The only credential is a token you gave the
          extension for that host or server, which Volant adds itself.
        </li>
        <li>
          <strong>Changes need an action.</strong> Listing only reads. An
          extension can send a change, such as completing a task, only from
          an action you choose in Command-K or with Return, and asks first.
        </li>
        <li>
          <strong>Location only if you allow it.</strong> An extension that
          asks for your location gets it rounded to about 11&nbsp;km, only
          after you allow that extension, and can pass it to the sites it
          reads. Settings → Extensions → Location removes it.
        </li>
        <li>
          <strong>Hosts are shared and removable.</strong> Settings →
          Extensions → Network Access lists every allowed host and the
          extensions that use it. Remove takes it away from all of them.
        </li>
        <li>
          <strong>Uninstall cleans up.</strong> Uninstalling a community
          extension moves it to the Trash and removes hosts no other extension
          needs.
        </li>
      </ul>

      <h2>Your own server</h2>
      <p>
        Since 0.4.16, an extension can ask for a server only you know the
        address of, such as your Home Assistant. You type its address when you
        turn the extension on, and change it later on the extension&rsquo;s
        Settings… page.
      </p>
      <ul>
        <li>
          <strong>That extension only.</strong> The address must be https on a
          host name, with an optional port. Only the extension you gave it to
          can reach it, and it stays on this Mac, never synced.
        </li>
        <li>
          <strong>Its token goes there only.</strong> A token the extension
          needs for its server is kept in your Keychain and added only to
          requests for that address. The extension never sees it.
        </li>
        <li>
          <strong>A local address at home.</strong> If the extension allows it,
          you can also give a local address, such as{' '}
          <code>http://homeassistant.local:8123</code> or a{' '}
          <code>192.168.</code> address, and your home Wi-Fi names. Volant uses
          it only while your Mac is on one of those networks, and the https
          address everywhere else. It accepts only addresses on your own
          network. Use Current Network fills in the Wi-Fi name; macOS asks for
          Location access the first time, because it shows Wi-Fi names only to
          apps that have it.
        </li>
        <li>
          <strong>Reads stay reads.</strong> Listing may send a request with a
          body only to the exact paths the manifest names for reading, such as
          Home Assistant&rsquo;s <code>/api/template</code>. Changes still need
          an action you choose.
        </li>
      </ul>
      <p>
        For extension authors, declare the server in{' '}
        <code>manifest.json</code> and bind a token to it; every request then
        carries the addresses as <code>servers</code>:
      </p>
      <pre>
        <code>{serversManifest}</code>
      </pre>

      <h2>Install from the catalog</h2>
      <p>
        The <a href="/extensions">extension catalog</a> lists{' '}
        {catalogExtensionCount === null ? '' : `${catalogExtensionCount} `}
        signed extensions reviewed for Volant, with each one&rsquo;s
        publisher, license, the hosts it reads and a link to the exact source
        it was built from. In the launcher, type <code>catalog</code> (or
        choose Extension Catalog) to search it and read about an extension
        before you install it; in Settings → Extensions, choose Browse
        Extensions. Turn on Allow Community Extensions, then Install, then Turn
        On. Volant contacts the catalog only when you check it, browse it or
        choose Check for Updates, or once a day if you turn on Check for updates
        daily. When an installed extension has an update, the launcher lists it
        at the top until you update it in Settings → Extensions.
      </p>
      <ul>
        <li>
          <strong>Signed and checked.</strong> The catalog is signed, and Volant
          refuses one whose signature fails or that is older than one it has
          already seen. Every downloaded file must match the size and hash the
          signed catalog lists before anything is installed.
        </li>
        <li>
          <strong>Needs a newer Volant?</strong> New in 0.4.17: an extension
          can say which Volant it needs. The catalog then shows &ldquo;Needs
          Volant 0.4.16 or later&rdquo; instead of Install, never offers that
          update, and Return in the launcher&rsquo;s catalog opens Check for
          Updates.
        </li>
        <li>
          <strong>Installing runs nothing.</strong> An installed extension
          starts off. Its first use asks as usual, including for any hosts.
        </li>
        <li>
          <strong>Updates ask again only for new access.</strong> In Settings
          → Extensions, choose Check for Updates, then Update All or update one
          extension. Update replaces the extension in one step and puts the old
          version back if that fails. An extension that was on stays on, unless
          the new version asks for access the old one didn&rsquo;t have, such
          as a new host; then it stays off until you turn it on again.
        </li>
        <li>
          <strong>Withdrawn extensions are turned off.</strong> The signed
          catalog can withdraw an extension. When you next check for updates,
          Volant turns off an installed copy that was withdrawn, shows why, and
          won&rsquo;t run or reinstall that version until a fixed one is
          listed.
        </li>
      </ul>
      <p>
        Extensions that are off stay out of everyday search; type{' '}
        <code>ext</code> and a name to find one. You can still install an
        extension by hand: choose Open Folder, copy its folder in, and return to
        Settings. An extension can include its own icon, which Volant shows in
        the launcher and Settings.
      </p>

      <h2>Extensions that remember</h2>
      <p>
        A list extension can keep a small amount of data on your Mac, such as
        the Hacker News and Lobsters readers&rsquo; pinned and hidden stories
        and the stories you have read. It asks to &ldquo;Remember settings and
        lists on this Mac&rdquo; before you turn it on. Its rows can offer
        actions in Command-K, such as Pin Story or Hide Stories from a site.
      </p>
      <ul>
        <li>
          <strong>Small and local.</strong> At most 256&nbsp;KB per extension,
          kept only on this Mac: never synced through iCloud and never part of
          Volant&rsquo;s backups.
        </li>
        <li>
          <strong>Yours to clear.</strong> Settings → Extensions → Clear Data
          forgets it; uninstalling the extension deletes it; turning it off or
          updating it keeps it.
        </li>
        <li>
          <strong>Still no network or files.</strong> The extension gets its
          own data with each request and nothing else. An action never fetches;
          Volant runs the list again to show the change.
        </li>
      </ul>

      <h2>Preferences</h2>
      <p>
        A list extension, or a text command with JSON input, can offer
        settings, such as sites to hide, how many
        stories to show or a default sort. Choose them on its{' '}
        <strong>Settings…</strong> page in Settings → Extensions, which also
        holds its server addresses, tokens and widgets; Restore Defaults puts
        them back.
      </p>
      <ul>
        <li>
          <strong>Four kinds.</strong> Switches, one-line text, menus and
          numbers within a range, up to 12 per extension.
        </li>
        <li>
          <strong>Settings, not access.</strong> A preference only changes what
          the extension shows. It can&rsquo;t reach a new site, read your
          files or hold a password: sites are still approved separately, and
          tokens stay in your Keychain.
        </li>
        <li>
          <strong>Where they go.</strong> Kept in Volant&rsquo;s config file on
          this Mac and included in Volant&rsquo;s backups, but never synced
          through iCloud. Turning an extension off or updating it keeps them;
          uninstalling removes them.
        </li>
      </ul>
      <p>
        For extension authors, declare them in <code>manifest.json</code>; each
        list request then carries a <code>preferences</code> object with every
        value, using the default until the owner picks one:
      </p>
      <pre>
        <code>{preferencesManifest}</code>
      </pre>

      <h2>Reading the clipboard</h2>
      <p>
        An extension can ask to read your clipboard, for example to decode or
        reformat whatever you just copied. When you enable it, Volant says{' '}
        <strong>Read your clipboard&rsquo;s text when you run it</strong>.
      </p>
      <ul>
        <li>
          <strong>Only when you run it.</strong> Volant reads the clipboard once
          as the extension starts, never while you search or browse Settings,
          and never for an extension that is off.
        </li>
        <li>
          <strong>Plain text only.</strong> Up to 64 KB, and nothing at all
          when the item comes from a password manager or is marked concealed
          or transient, the same rule that keeps those out of clipboard
          history.
        </li>
        <li>
          <strong>Not kept by Volant.</strong> Volant doesn&rsquo;t store or log
          the text. An extension that saves data could keep it, so enable only
          extensions you trust.
        </li>
        <li>
          <strong>Separate from writing.</strong> Reading needs this permission;
          writing to the clipboard is the existing <code>clipboard.write</code>{' '}
          capability.
        </li>
      </ul>

      <h2>Copying text and images</h2>
      <p>
        A list extension can offer rows that copy
        something longer than their title, such as a company&rsquo;s SVG logo
        or a PNG icon. When you enable it, Volant says{' '}
        <strong>Copy text and images to your clipboard when you choose them</strong>.
      </p>
      <ul>
        <li>
          <strong>Only when you choose it.</strong> The copy appears in the
          row&rsquo;s Actions (Command-K), after its links. Return copies when
          the row has no link of its own; otherwise Return still opens the
          link. Volant confirms with a short note such as &ldquo;Copied
          SVG&rdquo;.
        </li>
        <li>
          <strong>Text or a file you allowed.</strong> Up to 64 KB of text, or
          an SVG, PNG, JPEG, WebP, ICO or text file on a site you approved for
          the extension, downloaded only when you choose it, at most 512 KB,
          with no redirects.
        </li>
        <li>
          <strong>Checked before copying.</strong> Volant checks the download
          really is the kind the extension said (images are decoded, SVG is
          checked as text and never displayed) and copies nothing when it
          isn&rsquo;t, explaining why.
        </li>
        <li>
          <strong>Not seen by the extension.</strong> The extension never gets
          the downloaded file, and nothing is copied while you search or while
          its list loads.
        </li>
      </ul>
      <p>
        For extension authors: declare the permission, and give a row a{' '}
        <code>copy</code> with either <code>text</code> or a <code>url</code>{' '}
        and <code>type</code>. Older Volant versions ignore it, so keep a link
        or a useful title on the row.
      </p>
      <pre>
        <code>{copyRow}</code>
      </pre>
      <p>
        <code>&quot;type&quot;: &quot;image&quot;</code>{' '}
        copies whatever image a site returns (PNG, JPEG, GIF, WebP, ICO, BMP,
        TIFF, AVIF or HEIC), useful when a favicon service answers with ICO
        one time and PNG the next, and SVG markup is copied as text. GIF, BMP
        and AVIF are explicit types too. Volant 0.3.35 ignores copies of
        these new types, so an extension that supports it should keep the
        explicit types it already knows.
      </p>

      <h2>Images in rows</h2>
      <p>
        A list extension can show a picture in
        each row, such as a site&rsquo;s favicon or a company&rsquo;s logo, in
        place of its icon. When you enable it, Volant says{' '}
        <strong>Show images from its sites in its rows</strong>.
      </p>
      <ul>
        <li>
          <strong>Only from sites you allowed.</strong> Images come only from
          the sites the extension lists and you approved, over https, at most
          256 KB each, with no redirects.
        </li>
        <li>
          <strong>Only rows you can see.</strong> A row asks for its image when
          it appears on screen, at most 30 per list and 4 at a time. The
          extension&rsquo;s icon shows while it loads and stays if it fails.
        </li>
        <li>
          <strong>Decoded outside Volant.</strong> Volant&rsquo;s sandboxed
          network helper downloads the image and hands Volant a small PNG it
          drew itself.
        </li>
        <li>
          <strong>SVG, checked first.</strong> SVG logos show too. Volant checks each file and refuses anything
          that could reach another file or the network, run a script, embed
          a page or another image, or grow out of bounds, then its extension
          helper, which has no network access, draws it into the same small
          PNG within one second. The app itself never draws the SVG, and a
          refused or slow file shows the extension&rsquo;s icon. It needs no
          extra permission.
        </li>
        <li>
          <strong>Forgotten when Volant quits.</strong> Images stay in memory,
          are never saved to disk, and each download appears in the
          extension&rsquo;s activity by site name only.
        </li>
        <li>
          <strong>Why it asks.</strong> Loading images tells those sites which
          rows you scrolled to, which the extension&rsquo;s own reading
          doesn&rsquo;t, so you decide.
        </li>
      </ul>
      <p>
        For extension authors: declare <code>row-images</code> and give a row
        an <code>image</code> with a <code>url</code> on one of your hosts.
        Older Volant versions ignore the field, but Volant 0.3.35 won&rsquo;t
        load an extension that declares this permission.
      </p>
      <pre>
        <code>{imageRow}</code>
      </pre>

      <h2>Text commands with JSON input</h2>
      <p>
        A text command normally receives just the text you type. With{' '}
        <code>&quot;input&quot;: &quot;json&quot;</code> it receives the same kind
        of request a list extension gets, with its preferences, its saved data
        and, when allowed, the clipboard, and replies with{' '}
        <code>{'{"text": "…"}'}</code>. Return copies the text, as before.
      </p>
      <pre>
        <code>{jsonCommandManifest}</code>
      </pre>

      <h2>Not yet</h2>
      <p>
        Background update checks, async or streaming results, and a stable ABI.
        Each will be added deliberately.
      </p>

      <DocFooterNav {...adjacentDocs('extensions')} />
    </>
  );
}
