// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';
import { DocFields } from '@/components/doc-fields';
import manifests from '@/lib/extension-manifests.json';

export const metadata: Metadata = {
  title: 'Manifest reference — Volant docs',
  description:
    'Every field in a Volant extension manifest.json, with its limits and what it does.',
  alternates: { canonical: 'https://usevolant.com/docs/extension-manifest' },
};

export default function ExtensionManifest() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Manifest reference
      </p>
      <h1>Manifest reference</h1>
      <p className="docs-lede">
        <code>manifest.json</code> says what your extension is and everything
        it may use. Volant refuses the whole manifest if any field breaks a
        rule.
      </p>
      <p>
        This one uses most of the fields. Yours can leave out anything not
        marked required.
      </p>
      <pre>
        <code>{JSON.stringify(manifests.features, null, 2)}</code>
      </pre>

      <h2>Identity and module</h2>
      <DocFields
        fields={[
          { name: 'abiVersion', value: '1 or 2, required', children: <>How Volant calls the module: 1 for Rust and Swift, 2 for TypeScript, Python and Blood. See <a href="/docs/extension-requests#module">the module</a>.</> },
          { name: 'id', value: 'Up to 128 characters, required', children: <>A reverse-DNS name you control. Its last part is also a launcher keyword.</> },
          { name: 'name', value: 'Up to 128 characters, required', children: <>Shown everywhere, and also a launcher keyword.</> },
          { name: 'version', value: 'Text, required', children: <>Such as <code>1.2.0</code>.</> },
          { name: 'module', value: 'A .wasm file name, required', children: <>In the same folder, at most 2 MiB.</> },
          { name: 'sha256', value: '64 hex digits, required', children: <>The module&rsquo;s hash. The build script writes it.</> },
          { name: 'capabilities', value: 'A list, required', children: <>Functions an ABI 1 module may import: <code>log</code> and <code>clipboard.write</code>. Usually empty, and always empty for ABI 2.</> },
          { name: 'timeoutSeconds', value: '0.5 to 10, default 2', children: <>The limit for each call to the module. Fetching doesn&rsquo;t count.</> },
          { name: 'icon', value: 'A .webp file name', children: <>Square, 16 to 512 pixels, at most 32 KB. Needs <code>iconSha256</code>, which the build script writes.</> },
          { name: 'minimumVolant', value: 'Such as 0.4.16', children: <>The oldest Volant that can run it. Volant 0.4.17 and later enforce this; earlier versions ignore it.</> },
        ]}
      />

      <h2>Kind of extension</h2>
      <DocFields
        fields={[
          { name: 'output', value: 'text (default) or items', children: <><code>items</code> makes a list. Fields marked &ldquo;lists&rdquo; below need it.</> },
          { name: 'input', value: 'text (default) or json', children: <>For text commands. <code>json</code> sends a full request, needed for preferences, storage or the clipboard.</> },
          { name: 'mode', value: 'list (default) or search', children: <>Lists. <code>search</code> waits until something is typed.</> },
          { name: 'placeholder', value: 'Up to 80 characters', children: <>Lists. The search field&rsquo;s prompt.</> },
          { name: 'filters', value: '2 to 8 choices', children: <>Lists. A dropdown beside the search field. The first is the default. Titles are at most 24 characters.</> },
          { name: 'widgets', value: 'Up to 2', children: <>Lists. See <a href="#widgets">Widgets</a>.</> },
        ]}
      />

      <h2>Access</h2>
      <p>
        People see these before they turn your extension on, and adding one
        later means asking again. <a href="/docs/extension-permissions">Permissions</a>{' '}
        explains each.
      </p>
      <DocFields
        fields={[
          { name: 'hosts', value: 'Up to 8 host names', children: <>Lists. Exact names such as <code>api.example.com</code>, with no wildcards, ports or paths.</> },
          { name: 'servers', value: 'Up to 2', children: <>Lists. Servers whose address the user types.</> },
          { name: 'secrets', value: 'Up to 4', children: <>Lists. Tokens Volant adds to requests for one host or server.</> },
          { name: 'permissions', value: 'A list', children: <><code>location</code>, <code>clipboard</code>, <code>clipboard-write</code>, <code>row-images</code> or <code>local-time</code>.</> },
          { name: 'storage', value: 'true', children: <>Saves up to 256 KB on this Mac.</> },
          { name: 'appLinks', value: 'Up to 4 URL schemes', children: <>Lists. Apps your rows may open, such as <code>todoist</code>.</> },
        ]}
      />

      <h2>Preferences</h2>
      <p>
        Up to 12 settings, shown on your extension&rsquo;s Settings… page. Each
        needs an <code>id</code>, a <code>type</code> and a <code>title</code>{' '}
        of at most 60 characters. <code>description</code> and{' '}
        <code>default</code> are optional.
      </p>
      <DocFields
        heading="Type"
        fields={[
          { name: 'toggle', value: 'true or false', children: <>Off unless you set a default.</> },
          { name: 'text', value: 'One line', children: <><code>maxLength</code> is 200 unless you set it, at most 1,000. <code>placeholder</code> is optional.</> },
          { name: 'dropdown', value: 'The id of a choice', children: <>2 to 20 <code>choices</code>. The first is the default.</> },
          { name: 'number', value: 'Between min and max', children: <><code>min</code> and <code>max</code> are required.</> },
        ]}
      />
      <p>
        Never ask for a password or token here. Use <code>secrets</code>, which
        keeps it in the Keychain.
      </p>

      <h2 id="widgets">Widgets</h2>
      <p>
        A widget is your list, run with a set query and drawn as a card. It
        needs no extra code or approval, and works in Volant 0.4.16 and later.
      </p>
      <DocFields
        fields={[
          { name: 'name', value: 'Lowercase letters, digits, -', children: <>Required, up to 32 characters.</> },
          { name: 'title', value: 'Up to 40 characters', children: <>Required.</> },
          { name: 'query', value: 'Up to 100 characters', children: <>What the list runs with. Empty is your default list.</> },
          { name: 'intervalMinutes', value: 'Default 15', children: <>How often it refreshes while the launcher is open, never more than every 5 minutes.</> },
          { name: 'color', value: 'A color name', children: <>red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink or gray.</> },
          { name: 'template', value: 'list, stats or boxes', children: <>How rows are drawn. Volant 0.4.18 and later; earlier versions draw a list.</> },
        ]}
      />
      <DocFooterNav {...adjacentDocs('extension-manifest')} />
    </>
  );
}
