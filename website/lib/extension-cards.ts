// What the /extensions page shows for each listing in the mirrored catalog (lib/catalog-feed.ts): plain
// words for what an extension may do, the filters, its icon on this site, and a /try link when the
// extension also runs in the browser demo. Nothing here fetches; it only reads the stored catalog.
import { installable, type Catalog, type StoredCatalog } from './catalog-feed.ts';

/** Catalog IDs of the extensions bundled into /try (public/try/extensions/<folder>/manifest.json); a
 * test checks this list against those manifests. */
export const tryExtensionIDs = new Set([
  'community.volant.case',
  'community.volant.characters',
  'community.volant.encode',
  'community.volant.fancytext',
  'community.volant.hn',
  'community.volant.lobsters',
  'community.volant.wiki',
  'community.volant.wordcount',
]);

export type ExtensionCard = {
  id: string;
  name: string;
  summary: string;
  notes: string | null;
  version: string;
  publisher: string;
  license: string;
  hosts: string[];
  /** Servers whose address you give it, such as "Your Home Assistant address". */
  servers: string[];
  /** The oldest Volant that runs it, or null when any version does. */
  minimumVolant: string | null;
  /** Plain-language permissions, or null when the manifest hasn't been read yet. */
  permissions: string[] | null;
  /** The icon's same-origin URL, or null when it isn't stored (the card shows a letter). */
  icon: string | null;
  source: string;
  tryIt: boolean;
  readsWebsites: boolean;
  usesClipboard: boolean;
  /** Lowercased name, summary, notes, publisher and hosts, for the page's search. */
  search: string;
};

/** Turns the stored catalog into cards, sorted by name, leaving out revoked listings. */
export function extensionCards(stored: StoredCatalog, catalog: Catalog): ExtensionCard[] {
  const icons = new Set(stored.icons ?? []);
  return installable(catalog)
    .map((listing) => {
      const facts = stored.manifests[listing.manifest.sha256];
      const copies = listing.capabilities.includes('clipboard.write') || !!facts?.permissions.includes('clipboard-write');
      const reads = !!facts?.permissions.includes('clipboard');
      const servers = (facts?.servers ?? []).map((title) => `Your ${title}`);
      const permissions = facts
        ? [
            ...(reads ? ['Reads the clipboard when you run it'] : []),
            ...(copies ? ['Copies to the clipboard when you choose'] : []),
            ...(facts.permissions.includes('row-images') ? ['Shows images from the sites it reads'] : []),
            ...(facts.permissions.includes('location') ? ['Uses your approximate location, if you allow it'] : []),
            ...(facts.storage ? ['Keeps its own data on your Mac'] : []),
            ...(facts.secrets > 0 ? ['Uses an API token you add, kept in your Keychain'] : []),
          ]
        : null;
      return {
        id: listing.id,
        name: listing.name,
        summary: listing.summary,
        notes: listing.notes?.trim() || null,
        version: listing.version,
        publisher: listing.publisher,
        license: listing.license,
        hosts: listing.hosts,
        servers,
        minimumVolant: listing.minimumVolant ?? null,
        permissions,
        icon: listing.iconFile && icons.has(listing.iconFile.sha256) ? `/extensions/icons/${listing.iconFile.sha256}.webp` : null,
        source: listing.source,
        tryIt: tryExtensionIDs.has(listing.id),
        readsWebsites: listing.hosts.length > 0 || servers.length > 0,
        usesClipboard: reads || copies,
        search: [listing.name, listing.summary, listing.notes ?? '', listing.publisher, ...listing.hosts].join(' ').toLowerCase(),
      };
    })
    .sort((left, right) => left.name.localeCompare(right.name));
}
