// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';
import manifests from '@/lib/extension-manifests.json';
import { extensionSource, extensionTests } from '@/lib/first-extension';

export const metadata: Metadata = {
  title: 'Your first extension — Volant docs',
  description:
    'Build a Volant extension in Rust that lists live stories in the launcher, from an empty folder to a working command.',
  alternates: { canonical: 'https://usevolant.com/docs/first-extension' },
};

const setup = `git clone https://github.com/mysticcoders/volant-extensions.git
cd volant-extensions
rustup toolchain install 1.89.0 --profile minimal --target wasm32-unknown-unknown`;

const create = `tools/new-extension.py rust stories --name "Top Stories" --id com.example.stories
./build.sh stories`;

export default function FirstExtension() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Your first extension
      </p>
      <h1>Your first extension</h1>
      <p className="docs-lede">
        You&rsquo;ll start from the template, run it in Volant, then change it
        to list today&rsquo;s stories from Lobsters. This page uses Rust; the
        steps are the same in the other languages.
      </p>

      <h2>1. Get the tools</h2>
      <p>
        You need a Mac with Volant, <a href="https://rustup.rs">rustup</a> and
        Python 3.
      </p>
      <pre>
        <code>{setup}</code>
      </pre>

      <h2>2. Create it</h2>
      <pre>
        <code>{create}</code>
      </pre>
      <p>
        The new <code>stories</code> folder counts the characters and words you
        type. Its code is in <code>src/lib.rs</code>, with tests at the bottom.
        The build runs those tests, compiles the module, and writes its hash
        into <code>manifest.json</code>.
      </p>

      <h2>3. Run it in Volant</h2>
      <ol>
        <li>
          In Settings → Extensions, turn on{' '}
          <strong>Allow Community Extensions</strong>, then choose{' '}
          <strong>Open Folder</strong>.
        </li>
        <li>
          Copy the whole <code>stories</code> folder into it, then click back
          on Volant&rsquo;s Settings window.
        </li>
        <li>
          Turn on <strong>Top Stories</strong>.
        </li>
        <li>
          In the launcher, type <code>top stories</code>, press Return, and
          type something. You should see it counted.
        </li>
      </ol>

      <h2>4. Read a website</h2>
      <p>
        In <code>stories/manifest.json</code>, add the site as{' '}
        <code>hosts</code>, and change <code>mode</code> to{' '}
        <code>list</code> so rows show before anything is typed. Leave{' '}
        <code>sha256</code> alone; the build fills it in.
      </p>
      <pre>
        <code>{JSON.stringify(manifests.list, null, 2)}</code>
      </pre>
      <p>
        Then replace <code>stories/src/lib.rs</code> with this:
      </p>
      <pre>
        <code>{extensionSource}</code>
      </pre>
      <p>
        Volant calls <code>respond</code> twice. The first time it returns the
        page to read. The second time that page is in{' '}
        <code>request.responses</code>, and it returns rows. An{' '}
        <code>Err</code> shows its message as a row, so people see what went
        wrong.
      </p>

      <h2>5. Test it</h2>
      <p>Add these tests below the code:</p>
      <pre>
        <code>{extensionTests}</code>
      </pre>
      <p>
        The second test fails if you fetch a site the manifest doesn&rsquo;t
        name. The first includes a story whose link is <code>null</code>, as
        Lobsters sends for text posts. Real data is often untidier than its
        documentation, so copy real responses into your tests.
      </p>

      <h2>6. Try the new version</h2>
      <pre>
        <code>{'./build.sh stories'}</code>
      </pre>
      <p>
        Replace the folder in Volant&rsquo;s Extensions folder and click back
        on Settings → Extensions. The extension is off again, because approval is
        tied to the exact code. Turn it on, and Volant asks to allow{' '}
        <code>lobste.rs</code>. Then type <code>top stories</code> and press
        Return: today&rsquo;s stories appear, and typing filters them.
      </p>

      <h2>Next</h2>
      <ul>
        <li>
          <a href="/docs/test-extensions">Test and debug</a> without
          reinstalling each time.
        </li>
        <li>
          <a href="/docs/extension-requests">Requests and rows</a> lists
          everything a row can show.
        </li>
        <li>
          <a href="/docs/publish-extensions">Publish it</a> in the catalog.
        </li>
      </ul>
      <DocFooterNav {...adjacentDocs('first-extension')} />
    </>
  );
}
