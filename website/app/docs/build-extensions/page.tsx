// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'Build an extension — Volant docs',
  description:
    'What a Volant extension is, what it can do, which languages work, and where to start.',
  alternates: { canonical: 'https://usevolant.com/docs/build-extensions' },
};

export default function BuildExtensions() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Build an extension
      </p>
      <h1>Build an extension</h1>
      <p className="docs-lede">
        An extension adds a command to the launcher. It can answer from what
        you type, list live data from a website, and offer a widget. You write
        it in Rust, TypeScript, Python, Swift or Blood; Volant draws the
        interface and keeps the code in a sandbox.
      </p>
      <p>
        New here? <a href="/docs/first-extension">Build your first extension</a>{' '}
        takes you from an empty folder to live rows in the launcher.
      </p>

      <h2>What you can build</h2>
      <ul>
        <li>
          <strong>Lists.</strong> Rows with links, badges, images and actions,
          such as the Hacker News reader. Most extensions are lists.
        </li>
        <li>
          <strong>Text commands.</strong> Text in, text out, such as encoding
          or reformatting something you copied.
        </li>
        <li>
          <strong>Widgets.</strong> Any list can also be a card above the
          launcher&rsquo;s results.
        </li>
      </ul>
      <p>
        Extensions can&rsquo;t draw their own windows, add menu bar items, read
        files, or run in the background.
      </p>

      <h2>How it works</h2>
      <p>
        An extension is a folder with a <code>manifest.json</code> and a
        WebAssembly module. The module receives a JSON request and returns a
        JSON reply. It has no network, files or clock of its own.
      </p>
      <p>To show live data, it asks Volant to do the reading:</p>
      <ol>
        <li>Volant sends a <code>plan</code> request with the typed text.</li>
        <li>The module replies with the URLs it needs.</li>
        <li>
          Volant fetches them, but only from sites the manifest names and the
          user approved.
        </li>
        <li>
          Volant sends a <code>render</code> request with the responses, and
          the module replies with rows.
        </li>
      </ol>
      <p>
        An extension that needs no website skips straight to{' '}
        <code>render</code>.
      </p>

      <h2>Choose a language</h2>
      <p>
        Each has a starter template with a test and a build script in{' '}
        <a href="https://github.com/mysticcoders/volant-extensions">volant-extensions</a>.
      </p>
      <div className="docs-table-scroll">
        <table className="docs-table">
          <thead>
            <tr>
              <th>Language</th>
              <th>You need</th>
              <th>Good to know</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td>Rust</td>
              <td>rustup</td>
              <td>The most complete kit, and what most extensions use.</td>
            </tr>
            <tr>
              <td>TypeScript</td>
              <td>Node 24</td>
              <td>The largest modules, about 1.3 MB of the 2 MiB limit.</td>
            </tr>
            <tr>
              <td>Python</td>
              <td>Python 3</td>
              <td>Runs on MicroPython, so most packages won&rsquo;t work.</td>
            </tr>
            <tr>
              <td>Swift</td>
              <td>A swift.org toolchain and its WebAssembly SDK</td>
              <td>Embedded Swift, without Foundation.</td>
            </tr>
            <tr>
              <td>Blood</td>
              <td>An Apple silicon Mac or Linux, and Node</td>
              <td>Pre-alpha. The first build downloads about 450 MB.</td>
            </tr>
          </tbody>
        </table>
      </div>

      <h2>Before you depend on it</h2>
      <p>
        Volant is young and this contract can still change. Volant ignores row
        fields it doesn&rsquo;t know, so a list usually keeps working on older
        versions. When yours needs a newer Volant, say so with{' '}
        <a href="/docs/extension-manifest">
          <code>minimumVolant</code>
        </a>
        .
      </p>
      <DocFooterNav {...adjacentDocs('build-extensions')} />
    </>
  );
}
