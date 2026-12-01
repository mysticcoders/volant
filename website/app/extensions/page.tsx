// oxlint-disable next/no-html-link-for-pages -- Plain anchors preserve production navigation; see QUALITY.md.
import type { Metadata } from 'next';
import { ArrowRight } from 'lucide-react';
import { downloadURL } from '@/components/site-chrome';
import { SiteShell } from '@/components/site-shell';
import { ExtensionCatalog } from '@/components/extension-catalog';
import { catalogExtensionCount } from '@/lib/catalog';
import { catalogSourcePage, readCatalog } from '@/lib/catalog-feed';
import { catalogStore } from '@/lib/catalog-store';
import { extensionCards } from '@/lib/extension-cards';
import './extensions.css';

export const metadata: Metadata = {
  title: 'Extension catalog',
  description: 'Search the signed, reviewed extensions you can install in Volant, with the sites each one reads and what it may do.',
  alternates: { canonical: 'https://usevolant.com/extensions' },
};

/** The extension catalog, rendered from the copy this site last verified (lib/catalog-feed.ts); the
 * browser only searches and filters it, and loads icons from this site. */
export default async function ExtensionsPage() {
  const kv = catalogStore();
  const read = kv ? await readCatalog(kv) : null;
  const cards = read ? extensionCards(read.stored, read.catalog) : null;
  const count = cards?.length ?? catalogExtensionCount;
  return (
    <SiteShell mainClassName="wrap extensions-page">
      <p className="home-kicker">SIGNED AND REVIEWED</p>
      <h1>Extension catalog</h1>
      <p className="extensions-lede">
        {count === null ? 'Signed, reviewed extensions' : `${count} signed, reviewed extensions`} you can install in Volant. Each one
        lists the sites it reads and what it may do, and links to the exact source it was built from.
      </p>
      <div className="extensions-install">
        <p>
          <strong>To install one,</strong> type <code>catalog</code> in Volant, or open Settings → Extensions → Browse Extensions. Volant checks the
          catalog&rsquo;s signature itself, and installed extensions start off until you turn them on.
        </p>
        <a className="button small" href={downloadURL} download>
          Download for Mac <ArrowRight size={16} />
        </a>
      </div>
      {cards ? (
        <ExtensionCatalog cards={cards} />
      ) : (
        <p className="extensions-unavailable">
          The catalog can&rsquo;t be shown right now. You can browse it on <a href={catalogSourcePage}>GitHub</a>, or in Volant.
        </p>
      )}
      <p className="extensions-footer">
        The catalog and its source live in <a href={catalogSourcePage}>mysticcoders/volant-extensions</a>. This page shows the copy usevolant.com
        last verified{read ? `, sequence ${read.stored.sequence}` : ''}. <a href="/docs/extensions">How extensions work</a>.
      </p>
      <p className="extensions-footer extensions-trademarks">
        Extension icons are logos of the sites and products they work with. Logos are trademarks of their owners, and extensions
        aren&rsquo;t affiliated with or endorsed by them unless stated.
      </p>
    </SiteShell>
  );
}
