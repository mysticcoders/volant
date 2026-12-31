// The signed extension catalog, mirrored onto usevolant.com so the /extensions page and the extension
// counts never send a visitor's browser to github.io. Only the scheduled refresh (Cron Trigger in
// worker/index.ts) contacts the catalog: fixed paths under one fixed URL, no redirects, size caps, and
// the same Ed25519 check Volant runs (the public key in Volant/Extensions/ExtensionCatalogClient.swift),
// over the exact catalog.json bytes. An index is kept only if its signature verifies, its shape is
// valid and its sequence isn't older than the stored one. Each extension's manifest and icon are kept
// only if they match the size and SHA-256 the signed index lists: the manifest for the permissions the
// page describes, the icon to show on /extensions from this site (the only page that shows extension
// logos; docs/marketing-claims.md). Visitor requests read KV and never reach upstream. Nothing here sees a visitor, and only file names
// and reasons are logged.
//
// This module imports nothing, so `node --test --experimental-strip-types` can test it directly.

export const catalogBase = 'https://mysticcoders.github.io/volant-extensions/';
/** Volant's catalog signing key (ExtensionCatalogKey.publicKey); a test checks the two agree. */
export const catalogPublicKey = '712VYombBHulfKla/3qDhiQI/jZcosNTB/IDqPc63Y4=';
export const catalogSourcePage = 'https://github.com/mysticcoders/volant-extensions';

const maximumIndexBytes = 256 * 1024;
const maximumSignatureBytes = 1024;
const maximumManifestBytes = 32_768;
const maximumIconBytes = 32_768;
const maximumListings = 64;
const maximumRevocations = 256;
const maximumHosts = 8;
/** Upstream requests one refresh may make, below Workers' 50-subrequest limit on the free plan; a first
 * fill of manifests and icons finishes over two runs. */
export const maximumFetchesPerRun = 40;
/** How old a stored copy may be before the site falls back to its build-time count, in seconds. The
 * catalog changes rarely and every stored copy is signed, so a week of failed refreshes is tolerated. */
export const staleAfter = 7 * 86400;
const knownCapabilities = new Set(['log', 'clipboard.write']);
const knownPermissions = new Set(['location', 'clipboard', 'clipboard-write', 'row-images']);

export type CatalogFile = { sha256: string; size: number };
export type Listing = {
  id: string;
  name: string;
  version: string;
  summary: string;
  notes?: string;
  publisher: string;
  license: string;
  capabilities: string[];
  hosts: string[];
  source: string;
  manifest: CatalogFile;
  icon?: string;
  iconFile?: CatalogFile;
  /** The oldest Volant that runs it, such as "0.4.16"; must match its manifest (ExtensionCompatibility). */
  minimumVolant?: string;
};
export type Catalog = { format: number; sequence: number; generated: string; revision: string; extensions: Listing[]; revoked?: { id: string; sha256?: string }[] };
/** What the site shows from a listing's manifest, which the signed index pins by SHA-256. */
/** What a manifest declares: known permissions, storage, how many tokens, and the titles of servers whose
 * address the owner gives, such as "Home Assistant address" (absent from copies stored before servers). */
export type ManifestFacts = { permissions: string[]; storage: boolean; secrets: number; servers?: string[] };
/** The verified index as fetched, with what was learned from its manifests and the SHA-256s of the icons
 * stored under `iconKey`. Copies stored before icons were mirrored have no `icons`. */
export type StoredCatalog = { body: string; sequence: number; fetchedAt: number; manifests: Record<string, ManifestFacts>; icons?: string[] };
export type CatalogSummary = { extensions: number; sequence: number; fetchedAt: number };

export const indexKey = 'catalog:index';
export const summaryKey = 'catalog:summary';
export const iconKey = (sha256: string) => `catalog:icon:${sha256}`;

type Fetcher = (url: string, init: RequestInit) => Promise<Response>;
type Store = Pick<KVNamespace, 'get' | 'put' | 'delete' | 'list'>;

const isHash = (value: unknown): value is string => typeof value === 'string' && /^[0-9a-f]{64}$/.test(value);
const isText = (value: unknown, minimum: number, maximum: number): value is string =>
  typeof value === 'string' && value.length >= minimum && value.length <= maximum;
const isFile = (value: unknown, maximum: number): value is CatalogFile => {
  const file = value as CatalogFile | null;
  return !!file && typeof file === 'object' && isHash(file.sha256) && Number.isInteger(file.size) && file.size >= 1 && file.size <= maximum;
};
const isSafeID = (id: unknown): id is string =>
  typeof id === 'string' && id.length <= 128 && id.split('.').length >= 2 && id.split('.').every((label) => /^[a-z0-9-]+$/.test(label));
const isSafeVersion = (version: unknown): version is string =>
  typeof version === 'string' && version.length >= 1 && version.length <= 32 && version !== '.' && version !== '..' &&
  /[A-Za-z0-9]/.test(version) && /^[A-Za-z0-9.+-]+$/.test(version);
const isSafeIconName = (icon: unknown): icon is string => typeof icon === 'string' && /^[A-Za-z0-9_-]{1,64}\.webp$/.test(icon);
/** The same host rule as ExtensionNetwork.isValidHost. */
export const isValidHost = (host: unknown): host is string =>
  typeof host === 'string' && host.length >= 4 && host.length <= 253 && host === host.toLowerCase() &&
  host.split('.').length >= 2 && /^[a-z]+$/.test(host.split('.').at(-1) ?? '') &&
  host.split('.').every((label) => /^[a-z0-9-]{1,63}$/.test(label) && !label.startsWith('-') && !label.endsWith('-'));
const isStringList = (value: unknown, maximum: number, each: (item: unknown) => boolean): value is string[] =>
  Array.isArray(value) && value.length <= maximum && new Set(value).size === value.length && value.every(each);

/** Decodes base64, or returns null. */
function base64(text: string): Uint8Array | null {
  try {
    return Uint8Array.from(atob(text.replace(/\s+/g, '')), (character) => character.charCodeAt(0));
  } catch {
    return null;
  }
}

export async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes as BufferSource));
  return Array.from(digest, (byte) => byte.toString(16).padStart(2, '0')).join('');
}

/** Whether `signatureText` (catalog.json.sig: base64 of a 64-byte Ed25519 signature) signs exactly `index`. */
export async function verifySignature(index: Uint8Array, signatureText: string, publicKey = catalogPublicKey): Promise<boolean> {
  const signature = base64(signatureText);
  const key = base64(publicKey);
  if (!signature || signature.length !== 64 || !key || key.length !== 32) return false;
  try {
    const imported = await crypto.subtle.importKey('raw', key as BufferSource, { name: 'Ed25519' }, false, ['verify']);
    return await crypto.subtle.verify({ name: 'Ed25519' }, imported, signature as BufferSource, index as BufferSource);
  } catch {
    return false;
  }
}

/** Checks one listing the way ExtensionCatalog.Listing.validate does, for the fields the site uses. */
function isListing(value: unknown): value is Listing {
  const listing = value as Listing | null;
  if (!listing || typeof listing !== 'object') return false;
  let source: URL | null = null;
  try {
    source = new URL(listing.source);
  } catch {}
  return isSafeID(listing.id) && isSafeVersion(listing.version) && isText(listing.name, 1, 128) && isText(listing.summary, 1, 300) &&
    isText(listing.publisher, 1, 80) && isText(listing.license, 1, 64) && (listing.notes === undefined || isText(listing.notes, 0, 600)) &&
    isStringList(listing.capabilities, 8, (item) => knownCapabilities.has(item as string)) &&
    isStringList(listing.hosts, maximumHosts, isValidHost) &&
    !!source && source.protocol === 'https:' && !!source.host && listing.source.length <= 512 &&
    isFile(listing.manifest, maximumManifestBytes) &&
    (listing.icon === undefined ? listing.iconFile === undefined : isSafeIconName(listing.icon) && isFile(listing.iconFile, maximumIconBytes)) &&
    (listing.minimumVolant === undefined || isMinimumVolant(listing.minimumVolant));
}

/** Two or three dot-separated numbers of at most four digits, as ExtensionCompatibility.isValidVersion accepts. */
function isMinimumVolant(value: unknown): value is string {
  return typeof value === 'string' && /^\d{1,4}\.\d{1,4}(\.\d{1,4})?$/.test(value);
}

/** Parses and checks an index the way ExtensionCatalog.decode does after the signature, or returns null. */
export function parseCatalog(text: string): Catalog | null {
  let catalog: Catalog;
  try {
    catalog = JSON.parse(text) as Catalog;
  } catch {
    return null;
  }
  if (!catalog || typeof catalog !== 'object' || catalog.format !== 1 || !Number.isInteger(catalog.sequence) || catalog.sequence <= 0) return null;
  if (!/^[0-9a-fA-F]{40}$/.test(catalog.revision ?? '') || !isText(catalog.generated, 0, 64)) return null;
  if (!Array.isArray(catalog.extensions) || catalog.extensions.length > maximumListings || !catalog.extensions.every(isListing)) return null;
  if (new Set(catalog.extensions.map((listing) => listing.id)).size !== catalog.extensions.length) return null;
  const revoked = catalog.revoked ?? [];
  if (!Array.isArray(revoked) || revoked.length > maximumRevocations || !revoked.every((entry) => isSafeID(entry?.id) && (entry.sha256 === undefined || isHash(entry.sha256)))) return null;
  return catalog;
}

/** Listings Volant offers to install: every listing no revocation names by ID (with or without a module hash). */
export function installable(catalog: Catalog): Listing[] {
  const revokedIDs = new Set((catalog.revoked ?? []).map((entry) => entry.id));
  return catalog.extensions.filter((listing) => !revokedIDs.has(listing.id));
}

/** The RIFF....WEBP signature ExtensionManifest.looksLikeWebP checks. */
export const looksLikeWebP = (bytes: Uint8Array) =>
  bytes.length >= 12 && String.fromCharCode(...bytes.slice(0, 4)) === 'RIFF' && String.fromCharCode(...bytes.slice(8, 12)) === 'WEBP';

/** Reads the permissions, storage, token use and servers a manifest declares, keeping only names Volant knows. */
export function manifestFacts(text: string, listing: Listing): ManifestFacts | null {
  try {
    const manifest = JSON.parse(text) as { id?: unknown; version?: unknown; permissions?: unknown; storage?: unknown; secrets?: unknown; servers?: unknown };
    if (manifest.id !== listing.id || manifest.version !== listing.version) return null;
    const permissions = Array.isArray(manifest.permissions) ? manifest.permissions.filter((name): name is string => knownPermissions.has(name as string)) : [];
    const servers = Array.isArray(manifest.servers)
      ? manifest.servers.map((server) => (server as { title?: unknown })?.title).filter((title): title is string => typeof title === 'string' && title.length > 0 && title.length <= 60)
      : [];
    return { permissions: [...new Set(permissions)].sort(), storage: manifest.storage === true, secrets: Array.isArray(manifest.secrets) ? manifest.secrets.length : 0, servers };
  } catch {
    return null;
  }
}

function rejected(file: string, reason: string): null {
  console.warn(`catalog ${file}: not stored (${reason})`);
  return null;
}

/** Fetches one file under the fixed catalog URL without following redirects, capped in size. */
export async function fetchCatalogFile(path: string, maximumBytes: number, fetcher: Fetcher = fetch): Promise<Uint8Array | null> {
  try {
    const response = await fetcher(new URL(path, catalogBase).href, { redirect: 'manual', headers: { 'User-Agent': 'usevolant.com catalog mirror' } });
    if (response.status !== 200) return rejected(path, `HTTP ${response.status}`);
    if (Number(response.headers.get('content-length') ?? '0') > maximumBytes) return rejected(path, 'declared too large');
    const bytes = new Uint8Array(await response.arrayBuffer());
    return bytes.length > maximumBytes ? rejected(path, `${bytes.length} bytes`) : bytes;
  } catch (error) {
    return rejected(path, error instanceof Error ? error.name : 'fetch failed');
  }
}

/** Fetches one package file and keeps it only if its size and SHA-256 match the signed index. */
async function packageFile(listing: Listing, file: string, expected: CatalogFile, fetcher: Fetcher): Promise<Uint8Array | null> {
  const path = `packages/${listing.id}/${listing.version}/${file}`;
  const bytes = await fetchCatalogFile(path, expected.size, fetcher);
  if (!bytes) return null;
  if (bytes.length !== expected.size || (await sha256Hex(bytes)) !== expected.sha256) return rejected(path, 'does not match the signed index');
  return bytes;
}

export async function readStored(kv: Pick<KVNamespace, 'get'>): Promise<StoredCatalog | null> {
  const stored = await kv.get<StoredCatalog>(indexKey, 'json');
  return stored && typeof stored.body === 'string' && Number.isInteger(stored.sequence) && typeof stored.fetchedAt === 'number' &&
    !!stored.manifests && typeof stored.manifests === 'object' ? stored : null;
}

/**
 * Refreshes the mirror: fetches and verifies the index, refuses an older sequence, fetches the manifests
 * and icons it doesn't have yet (within `maximumFetchesPerRun`), stores the index with what it learned,
 * and deletes icons the index no longer lists. Keeps the stored copy when anything about the index fails.
 */
export async function refreshCatalog(kv: Store, fetcher: Fetcher = fetch, publicKey = catalogPublicKey, now = Math.floor(Date.now() / 1000)): Promise<boolean> {
  const index = await fetchCatalogFile('catalog.json', maximumIndexBytes, fetcher);
  const signature = await fetchCatalogFile('catalog.json.sig', maximumSignatureBytes, fetcher);
  if (!index || !signature) return false;
  if (!(await verifySignature(index, new TextDecoder().decode(signature), publicKey))) return !!rejected('catalog.json', 'signature does not verify');
  const body = new TextDecoder().decode(index);
  const catalog = parseCatalog(body);
  if (!catalog) return !!rejected('catalog.json', 'unexpected shape');
  const previous = await readStored(kv);
  if (previous && catalog.sequence < previous.sequence) return !!rejected('catalog.json', `sequence ${catalog.sequence} is older than ${previous.sequence}`);

  let fetches = 2;
  const listings = installable(catalog);
  const manifests: Record<string, ManifestFacts> = {};
  const storedIcons = new Set(previous?.icons ?? []);
  const icons = new Set<string>();
  for (const listing of listings) {
    const known = previous?.manifests[listing.manifest.sha256];
    if (known) manifests[listing.manifest.sha256] = known;
    else if (fetches < maximumFetchesPerRun) {
      fetches += 1;
      const bytes = await packageFile(listing, 'manifest.json', listing.manifest, fetcher);
      const facts = bytes && manifestFacts(new TextDecoder().decode(bytes), listing);
      if (facts) manifests[listing.manifest.sha256] = facts;
    }
    if (!listing.icon || !listing.iconFile) continue;
    const sha = listing.iconFile.sha256;
    if (storedIcons.has(sha)) { icons.add(sha); continue; }
    if (fetches >= maximumFetchesPerRun) continue;
    fetches += 1;
    const bytes = await packageFile(listing, listing.icon, listing.iconFile, fetcher);
    if (bytes && looksLikeWebP(bytes)) {
      await kv.put(iconKey(sha), bytes);
      icons.add(sha);
    } else if (bytes) rejected(listing.icon, 'not WebP');
  }

  const stored: StoredCatalog = { body, sequence: catalog.sequence, fetchedAt: now, manifests, icons: [...icons] };
  await kv.put(indexKey, JSON.stringify(stored));
  await kv.put(summaryKey, JSON.stringify({ extensions: listings.length, sequence: catalog.sequence, fetchedAt: now } satisfies CatalogSummary));
  const listed = await kv.list({ prefix: 'catalog:icon:' });
  for (const { name } of listed.keys) if (!icons.has(name.slice('catalog:icon:'.length))) await kv.delete(name);
  console.log(`catalog: stored sequence ${catalog.sequence}`);
  return true;
}

/** The stored catalog, re-checked, or null when it's missing, malformed or older than `staleAfter`. */
export async function readCatalog(kv: Pick<KVNamespace, 'get'>, now = Math.floor(Date.now() / 1000)): Promise<{ stored: StoredCatalog; catalog: Catalog } | null> {
  const stored = await readStored(kv);
  if (!stored || now - stored.fetchedAt > staleAfter) return null;
  const catalog = parseCatalog(stored.body);
  return catalog ? { stored, catalog } : null;
}

/** The live number of installable extensions, or null when the stored summary is missing or stale. */
export async function readCount(kv: Pick<KVNamespace, 'get'>, now = Math.floor(Date.now() / 1000)): Promise<number | null> {
  const summary = await kv.get<CatalogSummary>(summaryKey, 'json');
  if (!summary || !Number.isInteger(summary.extensions) || summary.extensions <= 0 || typeof summary.fetchedAt !== 'number') return null;
  return now - summary.fetchedAt <= staleAfter ? summary.extensions : null;
}
