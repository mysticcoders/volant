// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'File Shelf — Volant docs',
  description:
    'A small floating window that holds files between apps. Drop them on it, then drag them out where you need them. The originals never move.',
  alternates: { canonical: 'https://usevolant.com/docs/file-shelf' },
};

export default function FileShelf() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / File Shelf
      </p>
      <h1>File Shelf</h1>
      <p className="docs-lede">
        A place to put files down while you go and find where they belong. Drop
        them on the shelf, switch apps, and drag them out. The originals stay
        where they are.
      </p>
      <div className="docs-note">
        <p>File Shelf needs a version of Volant later than 0.4.17.</p>
      </div>

      <h2>Use the shelf</h2>
      <ol>
        <li>
          Type <code>shelf</code> in the launcher and press Return. A small
          window opens and floats above your other apps.
        </li>
        <li>Drag files or folders onto it.</li>
        <li>
          Go to the app that needs them and drag them out of the shelf. To take
          several at once, select them first.
        </li>
      </ol>
      <p>
        Files stay on the shelf until you remove them, even after you quit
        Volant or restart your Mac. It holds up to 100.
      </p>

      <h3>Open it in the middle of a drag</h3>
      <p>
        Set <strong>Show File Shelf</strong> in Settings &rsaquo; Keyboard
        Shortcuts. Press that shortcut while you are dragging a file and the
        shelf opens beside the pointer, ready for you to drop onto. At any other
        time the same shortcut shows or hides it.
      </p>

      <h2>Keys and menu</h2>
      <div className="docs-table-scroll">
        <table className="docs-table">
          <thead>
            <tr>
              <th>Key</th>
              <th>What it does</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td>Space</td>
              <td>Previews the selected files with Quick Look.</td>
            </tr>
            <tr>
              <td>Return</td>
              <td>Opens them. Double-clicking does too.</td>
            </tr>
            <tr>
              <td>Delete</td>
              <td>Takes them off the shelf. The files themselves are not deleted.</td>
            </tr>
            <tr>
              <td>Escape</td>
              <td>Closes the shelf and keeps everything on it.</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p>
        Right-click a file for the same actions and{' '}
        <strong>Reveal in Finder</strong>. <strong>Clear Shelf</strong> takes
        everything off at once.
      </p>

      <h2>Your files stay put</h2>
      <p>
        The shelf remembers where a file is; it does not make a copy. Dragging
        one out only ever lets the other app copy it or make an alias, so even a
        drag into another Finder folder leaves the original in place.
      </p>
      <p>
        If you move or rename a file, the shelf follows it. If you delete it, or
        disconnect the disk it is on, it shows as <strong>Missing</strong> until
        the file comes back or you remove it.
      </p>

      <h2>What it can&rsquo;t hold yet</h2>
      <ul>
        <li>
          Some attachments and images dragged straight from Mail or a browser.
          Those apps create the file only once it is dropped somewhere, so save
          it first and drag the saved file.
        </li>
        <li>
          Files from the launcher&rsquo;s search results. Reveal the file in
          Finder with Command-Return, then drag it from there.
        </li>
      </ul>

      <h2>Privacy</h2>
      <p>
        Volant can reach a file only because you dropped it on the shelf. The
        list of files is kept on this Mac, and is not synced with iCloud or
        included in backups you export from Volant. See{' '}
        <a href="/docs/privacy-and-security">Privacy and security</a>.
      </p>

      <DocFooterNav {...adjacentDocs('file-shelf')} />
    </>
  );
}
