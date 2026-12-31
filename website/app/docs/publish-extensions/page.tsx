// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'Publish an extension — Volant docs',
  description:
    'How to share a Volant extension yourself or submit it to the signed extension catalog.',
  alternates: { canonical: 'https://usevolant.com/docs/publish-extensions' },
};

const listing = `{
  "summary": "Today's top stories from Lobsters.",
  "publisher": "Your name",
  "license": "MIT",
  "notes": "Optional detail, such as which Volant version it needs."
}`;

export default function PublishExtensions() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Publish an extension
      </p>
      <h1>Publish an extension</h1>
      <p className="docs-lede">
        You can hand someone the folder, or submit it to the{' '}
        <a href="/extensions">extension catalog</a>, where Volant can install
        and update it.
      </p>

      <h2>Share it yourself</h2>
      <p>
        Send the folder with its <code>manifest.json</code>, module and icon.
        The other person copies it into their Extensions folder, as in{' '}
        <a href="/docs/first-extension">Your first extension</a>. They
        won&rsquo;t get updates automatically.
      </p>

      <h2>Submit it to the catalog</h2>
      <ol>
        <li>
          Fork{' '}
          <a href="https://github.com/mysticcoders/volant-extensions">
            volant-extensions
          </a>{' '}
          and build your extension there.
        </li>
        <li>
          Change <code>id</code> from <code>com.example</code> to a name you
          control. Changing it later makes it a different extension.
        </li>
        <li>
          Add an icon you have the right to use: a square WebP of at most
          32&nbsp;KB.
        </li>
        <li>
          Add <code>listing.json</code> beside the manifest. Without it, the
          extension stays out of the catalog.
        </li>
        <li>
          Run <code>./build.sh</code> with your folder&rsquo;s name, then commit
          the source, module and manifest.
        </li>
        <li>Open a pull request that says what it does and how you tested it.</li>
      </ol>
      <pre>
        <code>{listing}</code>
      </pre>

      <h2>What gets reviewed</h2>
      <ul>
        <li>The source, and that the module was built from it.</li>
        <li>Each site and permission, and whether the extension needs it.</li>
        <li>Licenses, including those of code compiled into the module.</li>
        <li>
          Names and logos. Say when it&rsquo;s unofficial, and follow the
          site&rsquo;s terms.
        </li>
      </ul>
      <p>
        Merging publishes it: the catalog is rebuilt and signed, and your
        extension can be installed once people check for updates.
      </p>

      <h2>Update it</h2>
      <p>
        Raise <code>version</code>, rebuild, and open another pull request. The
        extension stays on for people who already use it, unless it asks for
        something new.
      </p>
      <p>
        If a version turns out to be harmful, the catalog can withdraw it.
        Volant turns off installed copies the next time it checks.
      </p>
      <DocFooterNav {...adjacentDocs('publish-extensions')} />
    </>
  );
}
