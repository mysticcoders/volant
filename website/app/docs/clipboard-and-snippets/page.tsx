// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'Clipboard and snippets — Volant docs',
  description:
    'Locally encrypted clipboard history for text and images, a queue for pasting several items in order, and reusable snippets with placeholders.',
  alternates: {
    canonical: 'https://usevolant.com/docs/clipboard-and-snippets',
  },
};

export default function ClipboardAndSnippets() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Clipboard and snippets
      </p>
      <h1>Clipboard and snippets</h1>
      <p className="docs-lede">
        Keep the good copies, and reuse the text you keep retyping. Both stay on
        your Mac.
      </p>

      <h2>Clipboard history</h2>
      <p>
        Type <code>clip</code> to browse what you have copied. Return puts the
        selected item back on the pasteboard. Volant never pastes for you — see{' '}
        <a href="/docs/privacy-and-security">Privacy and security</a> for why
        that matters.
      </p>
      <p>
        History holds 500 items by default; change it with{' '}
        <code>clipboardRetention</code> in your{' '}
        <a href="/docs/configuration">configuration</a>.
      </p>

      <h3>Images</h3>
      <p>
        PNG and TIFF copies are stored encrypted exactly like text, shown as
        thumbnails under <code>clip</code>, and put back on the pasteboard with
        Return. TIFF copies are stored as PNG. Images are capped at 8 MB each.
        A copy that carries both an image and text, as many design apps make,
        records both.
      </p>

      <h3>How it is protected</h3>
      <ul>
        <li>
          Encrypted at rest with AES-GCM under a 256-bit key held in the
          Keychain, scoped <code>WhenUnlockedThisDeviceOnly</code>.
        </li>
        <li>
          Stored in SQLite with <code>secure_delete</code> on, and excluded from
          Time Machine.
        </li>
        <li>
          Password-manager copies are skipped unconditionally, honoring the{' '}
          <code>ConcealedType</code>, <code>TransientType</code>, and{' '}
          <code>is-sensitive</code> pasteboard markers.
        </li>
      </ul>
      <div className="docs-note">
        <p>
          Because the key belongs to this Mac&rsquo;s Keychain, clipboard
          history is deliberately excluded from backup and import — it would not
          decrypt anywhere else.
        </p>
      </div>

      <h2 id="paste-queue">Paste Queue</h2>
      <p>
        Collect several things you have copied, then paste them in order or all
        together, instead of going back and forth for each one.
      </p>
      <div className="docs-note">
        <p>Paste Queue needs a version of Volant later than 0.4.17.</p>
      </div>

      <h3>Fill the queue</h3>
      <p>
        Type <code>clip</code>, select an item, and press Command-Return. It
        joins the end of the queue and the launcher stays open, so you can add
        the next one. The queue holds up to 20 items.
      </p>

      <h3>Paste everything at once</h3>
      <p>
        Type <code>queue</code> and choose one of these, then press Command-V
        where you want the text. Both empty the queue.
      </p>
      <ul>
        <li>
          <strong>Copy All as Lines</strong> puts each item on its own line.
        </li>
        <li>
          <strong>Copy All as List</strong> makes a Markdown bullet list.
        </li>
      </ul>
      <p>
        They appear once two or more items are queued. Images can&rsquo;t be
        joined with text, so copy those one at a time.
      </p>

      <h3>Paste one after another</h3>
      <p>
        Set <strong>Copy Next from Paste Queue</strong> in Settings &rsaquo;
        Keyboard Shortcuts. In any app, press it to put the next item on the
        clipboard, then press Command-V. A small message tells you how many are
        left. Pressing Return on an item in <code>queue</code> copies that one
        and takes it off.
      </p>

      <h3>Change the order</h3>
      <p>
        In <code>queue</code>, press Command-K on an item to move it up or down.
        Command-Return removes it; it stays in your clipboard history.
      </p>
      <div className="docs-note">
        <p>
          The queue is kept in memory only. It empties when you quit Volant or
          clear your clipboard history. As with everything else here, Volant
          copies and you paste.
        </p>
      </div>

      <h2>Snippets</h2>
      <p>
        Each snippet has a name, an optional keyword, and a body. Type{' '}
        <code>snip</code> to list them, or type a keyword directly. Return
        copies the body with its placeholders expanded.
      </p>

      <h3>Create a snippet in the launcher</h3>
      <p>
        Type <code>new snippet</code> (or <code>create snippet</code>) and press
        Return, or choose Create Snippet at the end of the <code>snip</code>{' '}
        list. Fill in a name, an optional one-word keyword, and the text; Return
        in the name or keyword field saves, Command-Return saves from the text,
        and Escape goes back to the search without saving. Volant refuses a name
        or keyword that is already used by another snippet, quicklink, or alias,
        or that is a built-in command such as <code>clip</code>. The new snippet
        is added to <code>snippets</code> in{' '}
        <a href="/docs/configuration">config.json</a> without touching anything
        else there, and it is ready to use straight away.
      </p>
      <p>
        Select a snippet and press Command-K for{' '}
        <strong>Edit Snippet&hellip;</strong>, which opens the form filled in,
        or <strong>Delete Snippet&hellip;</strong>, which asks first. Return
        never deletes, and only that snippet changes in config.json.
      </p>

      <h3>Placeholders</h3>
      <div className="docs-table-scroll">
        <table className="docs-table">
          <thead>
            <tr>
              <th>Placeholder</th>
              <th>Expands to</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td><code>{'{date}'}</code></td>
              <td>The current date.</td>
            </tr>
            <tr>
              <td><code>{'{isodate}'}</code></td>
              <td>The current date in ISO form.</td>
            </tr>
            <tr>
              <td><code>{'{time}'}</code></td>
              <td>The current time.</td>
            </tr>
            <tr>
              <td><code>{'{datetime}'}</code></td>
              <td>Both together.</td>
            </tr>
            <tr>
              <td><code>{'{clipboard}'}</code></td>
              <td>The current clipboard contents.</td>
            </tr>
            <tr>
              <td><code>{'{uuid}'}</code></td>
              <td>A freshly generated UUID.</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p>
        Snippets are copied, never typed into the app in front of you. Expanding
        text as you type in any application would require an Accessibility grant
        and a keyboard event tap, which Volant does not ask for.
      </p>

      <DocFooterNav {...adjacentDocs('clipboard-and-snippets')} />
    </>
  );
}
