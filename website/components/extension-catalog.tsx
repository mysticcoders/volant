'use client';
// oxlint-disable next/no-html-link-for-pages -- Plain anchors preserve production navigation; see QUALITY.md.
import { ArrowUpRight, Search } from 'lucide-react';
import { useMemo, useState } from 'react';
import type { ExtensionCard } from '@/lib/extension-cards';

const filters = [
  { key: 'offline', label: 'Works offline', matches: (card: ExtensionCard) => !card.readsWebsites },
  { key: 'websites', label: 'Reads websites', matches: (card: ExtensionCard) => card.readsWebsites },
  { key: 'clipboard', label: 'Uses the clipboard', matches: (card: ExtensionCard) => card.usesClipboard },
] as const;
type FilterKey = (typeof filters)[number]['key'];

/** An extension's icon from this site, or its first letter when there is none or it fails to load. */
function ExtensionIcon({ card }: { card: ExtensionCard }) {
  const [failed, setFailed] = useState(false);
  if (!card.icon || failed) {
    return <span className="extensions-icon-placeholder" aria-hidden="true">{card.name.slice(0, 1).toUpperCase()}</span>;
  }
  return (
    // oxlint-disable-next-line nextjs/no-img-element -- A same-origin, content-hashed WebP of at most 32 KB; no optimizer route.
    <img src={card.icon} alt="" width={40} height={40} loading="lazy" decoding="async" onError={() => setFailed(true)} />
  );
}

/** The searchable list of catalog cards: every word typed must appear in an extension's name, summary,
 * notes, publisher or hosts, and every chosen filter must match. Nothing is fetched. */
export function ExtensionCatalog({ cards }: { cards: ExtensionCard[] }) {
  const [query, setQuery] = useState('');
  const [active, setActive] = useState<Set<FilterKey>>(new Set());
  const shown = useMemo(() => {
    const words = query.toLowerCase().split(/\s+/).filter(Boolean);
    return cards.filter((card) =>
      words.every((word) => card.search.includes(word)) && filters.every((filter) => !active.has(filter.key) || filter.matches(card)));
  }, [cards, query, active]);
  const toggle = (key: FilterKey) =>
    setActive((current) => {
      const next = new Set(current);
      if (next.has(key)) next.delete(key);
      else next.add(key);
      return next;
    });
  return (
    <section className="extensions-catalog" aria-label="Extensions">
      <div className="extensions-controls">
        <label className="extensions-search">
          <Search size={18} aria-hidden="true" />
          <input
            type="search"
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder="Search extensions, sites or publishers"
            aria-label="Search extensions"
          />
        </label>
        <fieldset className="extensions-filters">
          <legend className="extensions-visually-hidden">Filters</legend>
          {filters.map((filter) => (
            <button key={filter.key} type="button" aria-pressed={active.has(filter.key)} onClick={() => toggle(filter.key)}>
              {filter.label}
            </button>
          ))}
        </fieldset>
      </div>
      <p className="extensions-result" aria-live="polite">
        {shown.length === cards.length ? `${cards.length} extensions` : `${shown.length} of ${cards.length} extensions`}
      </p>
      {shown.length === 0 ? (
        <p className="extensions-empty">No extensions match. Try fewer words or turn off a filter.</p>
      ) : (
        <ul className="extensions-grid">
          {shown.map((card) => (
            <li key={card.id} className="extensions-card">
              <div className="extensions-card-head">
                <ExtensionIcon card={card} />
                <div>
                  <h2>{card.name}</h2>
                  <p className="extensions-meta">
                    {card.version} · {card.publisher} · {card.license}
                  </p>
                </div>
              </div>
              <p>{card.summary}</p>
              {card.notes && <p className="extensions-notes">{card.notes}</p>}
              <dl>
                <dt>Reads</dt>
                <dd>{card.hosts.length + card.servers.length === 0 ? 'No websites; works offline' : [...card.hosts, ...card.servers].join(', ')}</dd>
                <dt>May</dt>
                <dd>
                  {card.permissions === null
                    ? 'See its permissions in Volant before you install'
                    : card.permissions.length === 0
                      ? 'No other permissions'
                      : card.permissions.join('; ')}
                </dd>
                {card.minimumVolant && (
                  <>
                    <dt>Needs</dt>
                    <dd>Volant {card.minimumVolant} or later</dd>
                  </>
                )}
              </dl>
              <div className="extensions-links">
                <a href={card.source}>
                  View source <ArrowUpRight size={14} />
                </a>
                {card.tryIt && (
                  <a href="/try">
                    Try it in your browser <ArrowUpRight size={14} />
                  </a>
                )}
              </div>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
