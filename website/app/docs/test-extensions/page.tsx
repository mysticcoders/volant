// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'Test and debug an extension — Volant docs',
  description:
    'Run a Volant extension from the command line, see what it returned, and understand each error message.',
  alternates: { canonical: 'https://usevolant.com/docs/test-extensions' },
};

const host = `git clone https://github.com/mysticcoders/volant.git ../volant
echo '{"phase":"plan","query":"","now":1798600000}' > plan.json
tools/volant-host.sh stories/stories.wasm 1 < plan.json`;

const render = `curl -s https://lobste.rs/hottest.json |
  jq -Rs '{phase: "render", query: "", now: 1798600000,
    responses: [{url: "https://lobste.rs/hottest.json", status: 200, body: .}]}' |
  tools/volant-host.sh stories/stories.wasm 1`;

const messages = [
  [
    'Extension needs a valid ABI 1 or 2 manifest, SHA-256 and supported permissions.',
    'A manifest field is missing or breaks a rule. Compare it with the manifest reference.',
  ],
  [
    'Extension must declare bounded WebAssembly memory (maximum 16 MiB).',
    'The module has no memory maximum, or is over 2 MiB. The build script sets the maximum.',
  ],
  [
    'Extension module does not match its manifest hash.',
    'The module changed after the manifest was written. Run ./build.sh again.',
  ],
  [
    'Extension changed. Refresh and review it before enabling.',
    'You replaced the folder while Volant had the old one loaded. Click back on Settings → Extensions, then turn it on.',
  ],
  [
    'Extension asked for a URL it is not allowed to reach',
    'The host is not in hosts, was not approved, or the URL is not https.',
  ],
  [
    'Extension returned an invalid fetch plan.',
    'The plan reply is not valid, its state is over 4 KB, or it tried to POST outside an action.',
  ],
  [
    'Extension returned an invalid list.',
    'The reply is not JSON, or has no items, storage, notice or text.',
  ],
  [
    'Extension kept asking for more pages after 3 rounds.',
    'A render keeps returning fetch. Three rounds is the limit.',
  ],
  [
    'Extension stopped or exceeded its time limit.',
    'The module crashed or ran past timeoutSeconds.',
  ],
];

export default function TestExtensions() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Test and debug an extension
      </p>
      <h1>Test and debug an extension</h1>
      <p className="docs-lede">
        Most problems show up faster outside the launcher. Test your code
        first, then the built module, then the extension in Volant.
      </p>

      <h2>Test your code</h2>
      <pre>
        <code>{'./build.sh stories'}</code>
      </pre>
      <p>
        This runs one extension&rsquo;s tests, builds it, and checks the module
        against Volant&rsquo;s rules: its hash, size, memory limit, and what it
        imports. In Rust, two helpers in the kit&rsquo;s <code>testing</code>{' '}
        module do most of the work: <code>items</code> returns the rows for a
        request, and <code>check_manifest</code> fails when the code plans a
        site, or the manifest offers a setting, that the other doesn&rsquo;t
        know about.
      </p>

      <h2>Run the built module</h2>
      <p>
        <code>tools/volant-host.sh</code> runs a module in the same engine
        Volant uses and prints its reply. It needs Xcode, ripgrep, and a copy of
        the Volant source beside volant-extensions.
      </p>
      <pre>
        <code>{host}</code>
      </pre>
      <p>
        The number is the manifest&rsquo;s <code>abiVersion</code>: 1 for Rust
        and Swift, 2 for the others. It doesn&rsquo;t fetch anything. To test
        with real data, save a page and send it as a response:
      </p>
      <pre>
        <code>{render}</code>
      </pre>

      <h2>See what happened in Volant</h2>
      <p>
        Settings → Extensions → <strong>Activity…</strong> lists each run,
        request and denial with its outcome and time. It never shows page
        contents, what you typed, or log text.
      </p>
      <p>
        There is no console. While you&rsquo;re debugging, return a row with the
        value you want to see.
      </p>

      <h2>What the messages mean</h2>
      <div className="docs-table-scroll">
        <table className="docs-table">
          <thead>
            <tr>
              <th>Message</th>
              <th>Usual cause</th>
            </tr>
          </thead>
          <tbody>
            {messages.map(([message, cause]) => (
              <tr key={message}>
                <td style={{ whiteSpace: 'normal' }}>{message}</td>
                <td>{cause}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <h2>If it doesn&rsquo;t appear</h2>
      <ul>
        <li>
          Look in Settings → Extensions for a loading problem that names your
          folder.
        </li>
        <li>
          Extensions that are off stay out of everyday search. Type{' '}
          <code>ext</code> and its name.
        </li>
        <li>
          Two folders with the same <code>id</code> are both turned off.
        </li>
        <li>After every rebuild, copy the folder again and turn it back on.</li>
      </ul>
      <DocFooterNav {...adjacentDocs('test-extensions')} />
    </>
  );
}
