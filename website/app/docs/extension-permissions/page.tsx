// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';
import { DocFields } from '@/components/doc-fields';
import manifests from '@/lib/extension-manifests.json';

export const metadata: Metadata = {
  title: 'Extension permissions — Volant docs',
  description:
    'What a Volant extension can ask for, what people see before they approve it, and how to use websites, tokens, the clipboard and more.',
  alternates: { canonical: 'https://usevolant.com/docs/extension-permissions' },
};

const rows = `{"title": "Example logo",
 "image": {"url": "https://images.example.com/logo.png"},
 "copy": {"url": "https://images.example.com/logo.svg", "type": "svg", "title": "Copy SVG"}}`;

export default function ExtensionPermissions() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Extension permissions
      </p>
      <h1>Extension permissions</h1>
      <p className="docs-lede">
        An extension starts with nothing but the text someone types. Anything
        else goes in the manifest, and people see it before they turn the
        extension on.
      </p>
      <p>
        Approval covers your exact code and requests. People who install from
        the catalog aren&rsquo;t asked again when you update, unless the update
        wants something new. Ask only for what you use.
      </p>

      <h2>Websites</h2>
      <p>
        List exact host names in <code>hosts</code>. Volant fetches the pages,
        over https only, without redirects or cookies. A single URL on another
        host fails the whole run, so check addresses you build from typed text.
      </p>

      <h2>Tokens</h2>
      <p>
        Declare a <code>secret</code> for one of your hosts. Volant asks for it
        once, keeps it in the Keychain, and adds it as an{' '}
        <code>Authorization</code> or <code>X-API-Key</code> header. Your code
        never sees it, so you can&rsquo;t put it in a URL or a page body. There
        is no OAuth sign-in.
      </p>

      <h2>Someone&rsquo;s own server</h2>
      <p>
        For something like Home Assistant, where only the user knows the
        address, declare a <code>server</code>. Works in Volant 0.4.16 and
        later.
      </p>
      <pre>
        <code>{JSON.stringify(manifests.server, null, 2)}</code>
      </pre>
      <ul>
        <li>
          Requests carry the address as <code>servers.home</code>. Build your
          URLs from it.
        </li>
        <li>
          A list may POST only to the exact <code>readPaths</code>. Actions can
          POST anywhere on the server.
        </li>
        <li>
          <code>&quot;local&quot;: true</code> also lets people give an address
          on their home network, used only on Wi-Fi networks they choose.
        </li>
      </ul>

      <h2>Permissions</h2>
      <DocFields
        heading="Permission"
        valueHeading="Works in"
        fields={[
          { name: 'clipboard', value: 'Lists, JSON text commands', children: <>Plain text up to 64 KB, read once when your extension runs. Missing when it came from a password manager.</> },
          { name: 'clipboard-write', value: 'Lists', children: <>Lets a row <code>copy</code> text, or a file from one of your hosts, when someone chooses it.</> },
          { name: 'row-images', value: 'Lists', children: <>Shows a picture from one of your hosts on each row, up to 256 KB each. Volant shows 30 per list.</> },
          { name: 'location', value: 'Lists', children: <>Latitude and longitude, rounded to about 11 km. Missing if macOS or the user says no.</> },
          { name: 'local-time', value: 'Lists, JSON text commands', children: <>The offset from UTC in seconds, and the first day of the week. Volant 0.4.18 and later; earlier versions refuse a manifest that asks for it, so declare <code>minimumVolant</code>.</> },
        ]}
      />
      <pre>
        <code>{rows}</code>
      </pre>
      <p>
        A copied file&rsquo;s <code>type</code> can be svg, png, jpeg, webp,
        ico, gif, bmp, avif, text, or <code>image</code> when you don&rsquo;t
        know. Volant checks that the file matches.
      </p>

      <h2>Text commands that read the clipboard</h2>
      <p>
        A text command gets only the typed text unless it asks for JSON:
      </p>
      <pre>
        <code>{JSON.stringify(manifests.command, null, 2)}</code>
      </pre>
      <p>
        It then receives a <code>run</code> request and replies with{' '}
        <code>{'{"text": "…"}'}</code>.
      </p>

      <h2>Saved data</h2>
      <p>
        <code>&quot;storage&quot;: true</code> gives you one JSON object of up
        to 256 KB. It stays on this Mac, survives updates, and is deleted when
        the extension is uninstalled. Never save clipboard text in it.
      </p>

      <h2>Opening apps</h2>
      <p>
        With <code>&quot;appLinks&quot;: [&quot;todoist&quot;]</code>, a row can
        open that app. Give the row a web link too, for people without it.
        File, script and system links are never allowed.
      </p>
      <DocFooterNav {...adjacentDocs('extension-permissions')} />
    </>
  );
}
