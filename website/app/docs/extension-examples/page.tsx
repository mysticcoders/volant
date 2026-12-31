// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'Example extensions — Volant docs',
  description:
    'Open-source Volant extensions to learn from, grouped by what they show.',
  alternates: { canonical: 'https://usevolant.com/docs/extension-examples' },
};

const repository = 'https://github.com/mysticcoders/volant-extensions';

const examples = [
  ['Reading one website', 'Lobsters', 'lobsters', 'Rust'],
  ['A dropdown, preferences and badges', 'Hacker News', 'hackernews', 'Rust'],
  ['Searching as someone types', 'npm', 'npm', 'TypeScript'],
  ['Python on MicroPython', 'Wikipedia', 'wikipedia', 'Python'],
  ['Working offline with the clipboard', 'Hash', 'hash', 'Rust'],
  ['A token, and actions that make changes', 'Todoist', 'todoist', 'Rust'],
  ['Location and a weather card', 'Meteo Weather', 'meteo', 'Rust'],
  ['Several sites at once, tones and a widget', 'Service Status', 'status', 'Rust'],
  ['Images and copying files', 'Svgl', 'svgl', 'Rust'],
  ['Someone’s own server', 'Home Assistant', 'homeassistant', 'Rust'],
  ['Running another language inside yours', 'Lua Scratchpad', 'luapad', 'Blood'],
];

export default function ExtensionExamples() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Example extensions
      </p>
      <h1>Example extensions</h1>
      <p className="docs-lede">
        Every extension in the <a href="/extensions">catalog</a> is open
        source. These are good ones to read first.
      </p>
      <div className="docs-table-scroll">
        <table className="docs-table">
          <thead>
            <tr>
              <th>To learn about</th>
              <th>Read</th>
              <th>Language</th>
            </tr>
          </thead>
          <tbody>
            {examples.map(([topic, name, folder, language]) => (
              <tr key={topic}>
                <td style={{ whiteSpace: 'normal' }}>{topic}</td>
                <td>
                  <a href={`${repository}/tree/main/${folder}`}>{name}</a>
                </td>
                <td>{language}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p>
        The starting points for each language are in{' '}
        <a href={`${repository}/tree/main/templates`}>templates</a>, and the
        Rust kit is in <a href={`${repository}/tree/main/kit`}>kit</a>.
      </p>
      <DocFooterNav {...adjacentDocs('extension-examples')} />
    </>
  );
}
