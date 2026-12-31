// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';
import { DocFields } from '@/components/doc-fields';

export const metadata: Metadata = {
  title: 'Requests and rows — Volant docs',
  description:
    'The JSON a Volant extension receives and returns: requests, replies, rows, actions, storage and limits.',
  alternates: { canonical: 'https://usevolant.com/docs/extension-requests' },
};

const request = `{
  "phase": "render",
  "query": "rust",
  "now": 1798600000,
  "units": "us",
  "filter": "top",
  "preferences": {"limit": 30, "showScores": true},
  "storage": {"pinned": ["abc"]},
  "responses": [
    {"url": "https://api.example.com/top", "status": 200, "body": "…"}
  ]
}`;

const row = `{
  "title": "A fictional story",
  "subtitle": "example.org",
  "url": "https://example.org/story",
  "secondaryURL": "https://example.com/comments/1",
  "secondaryTitle": "Open Comments",
  "badges": [{"symbol": "points", "text": "89"}],
  "actions": [{"id": "pin", "title": "Pin Story"}]
}`;

const submit = `{
  "fetch": [{
    "url": "https://api.example.com/tasks/1/close",
    "method": "POST",
    "json": {"done": true}
  }],
  "state": "closed"
}`;

export default function ExtensionRequests() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Requests and rows
      </p>
      <h1>Requests and rows</h1>
      <p className="docs-lede">
        Volant runs your module once per request and forgets it afterward, so
        everything you need is in the request. The Rust kit has types for
        nearly all of it.
      </p>

      <h2>Phases</h2>
      <DocFields
        heading="Phase"
        valueHeading="Used by"
        fields={[
          { name: 'plan', value: 'Lists that read the web', children: <>Return <code>fetch</code> with URLs, or <code>items</code> when there&rsquo;s nothing to read.</> },
          { name: 'render', value: 'Lists', children: <>Return <code>items</code>. Pages you asked for are in <code>responses</code>.</> },
          { name: 'action', value: 'Lists', children: <>Someone chose one of a row&rsquo;s actions.</> },
          { name: 'opened', value: 'Lists', children: <>Someone opened a row that set <code>onOpen</code>.</> },
          { name: 'run', value: 'Text commands with JSON input', children: <>Return <code>text</code>.</> },
        ]}
      />

      <h2>The request</h2>
      <pre>
        <code>{request}</code>
      </pre>
      <DocFields
        valueHeading="Sent"
        fields={[
          { name: 'query', value: 'Always', children: <>The typed text, without the keyword.</> },
          { name: 'now', value: 'Always', children: <>Seconds since 1970. Modules have no clock.</> },
          { name: 'units', value: 'Always', children: <><code>us</code> or <code>metric</code>.</> },
          { name: 'responses', value: 'After a fetch', children: <>In the order you asked. A failed fetch has status 0 and an empty body.</> },
          { name: 'state', value: 'After a fetch', children: <>The text you returned with <code>fetch</code>.</> },
          { name: 'filter', value: 'With filters', children: <>The id of the dropdown choice.</> },
          { name: 'preferences', value: 'With preferences', children: <>Every setting by id, using defaults until changed.</> },
          { name: 'storage', value: 'With storage', children: <>What you last saved, or an empty object.</> },
          { name: 'action, item', value: 'In action and opened', children: <>The action&rsquo;s id and the row it was chosen on.</> },
          { name: 'clipboard', value: 'With that permission', children: <>The copied text. See <a href="/docs/extension-permissions">Permissions</a>. This and the next three can be missing even when you ask.</> },
          { name: 'location', value: 'With that permission', children: <><code>latitude</code> and <code>longitude</code>.</> },
          { name: 'localTime', value: 'With local-time', children: <><code>utcOffset</code> in seconds and <code>firstWeekday</code>, where 1 is Sunday.</> },
          { name: 'servers', value: 'With servers', children: <>Each address by server id.</> },
        ]}
      />

      <h2>The reply</h2>
      <DocFields
        fields={[
          { name: 'items', value: 'Up to 100 rows', children: <>The list to show.</> },
          { name: 'fetch', value: 'Up to 4 URLs', children: <>Pages to read, https only. Volant calls <code>render</code> next.</> },
          { name: 'state', value: 'Up to 4 KB of text', children: <>Handed back in the next request.</> },
          { name: 'storage', value: 'An object, up to 256 KB', children: <>Replaces what you saved. Leave it out to keep it.</> },
          { name: 'notice', value: 'Up to 120 characters', children: <>A short confirmation.</> },
          { name: 'text', value: 'Text', children: <>A text command&rsquo;s result.</> },
        ]}
      />
      <p>
        If one page tells you which to read next, return another{' '}
        <code>fetch</code> from <code>render</code>. You get three rounds.
      </p>

      <h2>Rows</h2>
      <pre>
        <code>{row}</code>
      </pre>
      <p>
        Only <code>title</code> is required. Volant drops a value it
        can&rsquo;t use and keeps the row.
      </p>
      <DocFields
        fields={[
          { name: 'title, subtitle', value: 'Up to 300 characters', children: <>A row with an empty title is dropped.</> },
          { name: 'url', value: 'http, https or an app link', children: <>Return opens it.</> },
          { name: 'secondaryURL', value: 'The same', children: <>Command-Return opens it. <code>secondaryTitle</code> names it, such as Open Comments.</> },
          { name: 'badges', value: 'Up to 3', children: <>Short facts at the end, up to 32 characters. <code>symbol</code> can be points, comments, site, author or time.</> },
          { name: 'symbol', value: 'An icon name', children: <>sun, moon, cloud-sun, cloud-moon, cloud, fog, drizzle, rain, heavy-rain, sleet, snow, thunderstorm, wind, hot or cold. From 0.4.16, also light, switch, fan, lock, unlock, cover and outlet.</> },
          { name: 'tone', value: 'positive, warning, critical, info', children: <>What the row means, drawn as a colored dot. Volant 0.4.16 and later.</> },
          { name: 'actions', value: 'Up to 6', children: <>An <code>id</code> and <code>title</code> each, listed under Command-K.</> },
          { name: 'primaryAction', value: 'An action id', children: <>Return runs this instead of opening the link.</> },
          { name: 'onOpen', value: 'true', children: <>Tells you when the row is opened, such as to mark it read.</> },
          { name: 'copy', value: 'Text or a file', children: <>Needs <code>clipboard-write</code>.</> },
          { name: 'image', value: 'A url', children: <>Needs <code>row-images</code>.</> },
          { name: 'forecast', value: 'A place, hours and days', children: <>A weather card, in Celsius; Volant converts it.</> },
          { name: 'progress', value: '0 to 1', children: <>A small bar. Volant 0.4.18 and later. Not in the Rust kit yet.</> },
          { name: 'boxes', value: 'total, filled, columns or rows', children: <>One box per unit, up to 400. Volant 0.4.18 and later. Not in the Rust kit yet.</> },
        ]}
      />

      <h2>Actions that change something</h2>
      <p>
        Listing only reads. Only an <code>action</code>, which someone has to
        choose, can send a change to a website:
      </p>
      <pre>
        <code>{submit}</code>
      </pre>
      <p>
        Volant sends it, then calls <code>render</code> with the response, the
        action and your state. Return a <code>notice</code> with no rows and
        Volant refreshes the list. To save something instead, return{' '}
        <code>storage</code>, and the list refreshes too.
      </p>

      <h2 id="module">The module</h2>
      <p>
        The templates handle all of this. You need it only for a language
        without one.
      </p>
      <ul>
        <li>
          <strong>ABI 1</strong> exports <code>memory</code>,{' '}
          <code>alloc(length)</code> and <code>run(pointer, length)</code>.
          Volant writes UTF-8 into the memory <code>alloc</code> returns, then
          calls <code>run</code>. It returns a pointer to a little-endian
          32-bit length followed by the reply. It may import only{' '}
          <code>volant.log</code> and <code>volant.clipboard_write</code>, and
          only when listed in <code>capabilities</code>.
        </li>
        <li>
          <strong>ABI 2</strong> is a WASI command: it exports{' '}
          <code>memory</code> and <code>_start</code>, reads the request from
          standard input and writes the reply to standard output. It gets no
          files, arguments, environment or real clock, and random numbers
          aren&rsquo;t available.
        </li>
      </ul>

      <h2>Limits</h2>
      <DocFields
        heading="Limit"
        valueHeading="At most"
        fields={[
          { name: 'Module', value: '2 MiB', children: <>With one memory whose declared maximum is at most 16 MiB.</> },
          { name: 'Request', value: '1 MiB', children: <>Including every response and your saved data.</> },
          { name: 'Reply', value: '256 KiB', children: <>For each call.</> },
          { name: 'Response', value: '512 KB', children: <>Per page. No redirects or cookies.</> },
          { name: 'Change', value: '64 KiB', children: <>Of JSON, up to 4 per action.</> },
          { name: 'Time', value: '2 seconds', children: <>Per call, unless you set <code>timeoutSeconds</code>.</> },
        ]}
      />
      <DocFooterNav {...adjacentDocs('extension-requests')} />
    </>
  );
}
