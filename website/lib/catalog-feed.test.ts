// oxlint-disable typescript/no-floating-promises -- node:test registers each test synchronously.
// Tests for the catalog mirror with a throwaway Ed25519 key, a fake upstream and an in-memory KV, all
// fictional. Run with `npm run test:catalog` (node --test --experimental-strip-types).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import {
  catalogPublicKey, indexKey, maximumFetchesPerRun, readCatalog, readCount, refreshCatalog, sha256Hex, staleAfter, verifySignature,
} from './catalog-feed.ts';

const webp = (fill: number) => {
  const bytes = new Uint8Array(40).fill(fill);
  bytes.set([82, 73, 70, 70], 0);
  bytes.set([87, 69, 66, 80], 8);
  return bytes;
};
const encode = (text: string) => new TextEncoder().encode(text);
const base64 = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes));

/** A throwaway signing key and its raw public key in base64, as Volant stores its own. */
async function throwawayKey() {
  const pair = (await crypto.subtle.generateKey({ name: 'Ed25519' }, true, ['sign', 'verify'])) as CryptoKeyPair;
  const raw = new Uint8Array(await crypto.subtle.exportKey('raw', pair.publicKey));
  return { privateKey: pair.privateKey, publicKey: base64(raw) };
}

/** A fictional two-extension catalog, its manifests and icons, signed with `privateKey`. */
async function fixture(privateKey: CryptoKey, sequence = 5, extra: Record<string, unknown> = {}) {
  const files = new Map<string, Uint8Array>();
  const listings = [];
  for (const [id, hosts, permissions] of [['community.fixture.reader', ['news.example.com'], ['row-images']], ['community.fixture.case', [], ['clipboard']]] as const) {
    const manifest = encode(JSON.stringify({ id, version: '1.0.0', permissions, storage: id.endsWith('reader'), secrets: [] }));
    const icon = webp(id.length);
    files.set(`packages/${id}/1.0.0/manifest.json`, manifest);
    files.set(`packages/${id}/1.0.0/icon.webp`, icon);
    listings.push({
      id, name: id.split('.').at(-1), version: '1.0.0', module: 'module.wasm', summary: `Fictional ${id}`, notes: 'Fictional notes',
      publisher: 'Fixture Publisher', license: 'MIT', abiVersion: 1, capabilities: [], hosts: [...hosts],
      source: `https://github.com/fixture/extensions/tree/${'a'.repeat(40)}/${id}`,
      manifest: { sha256: await sha256Hex(manifest), size: manifest.length }, moduleFile: { sha256: 'b'.repeat(64), size: 10 },
      icon: 'icon.webp', iconFile: { sha256: await sha256Hex(icon), size: icon.length },
    });
  }
  const index = encode(JSON.stringify({ format: 1, sequence, generated: '2026-12-01T00:00:00Z', revision: 'c'.repeat(40), extensions: listings, ...extra }));
  const signature = new Uint8Array(await crypto.subtle.sign({ name: 'Ed25519' }, privateKey, index));
  files.set('catalog.json', index);
  files.set('catalog.json.sig', encode(base64(signature)));
  return files;
}

/** Serves `files` from the fixed catalog URL and records every requested URL. */
function upstream(files: Map<string, Uint8Array>) {
  const requested: string[] = [];
  const fetcher = async (url: string, init: RequestInit) => {
    requested.push(url);
    assert.equal(init.redirect, 'manual', 'redirects are never followed');
    const path = url.replace('https://mysticcoders.github.io/volant-extensions/', '');
    const body = files.get(path);
    return body ? new Response(body as BodyInit, { status: 200 }) : new Response('missing', { status: 404 });
  };
  return { fetcher, requested };
}

/** An in-memory KV with the methods the mirror uses. */
function memoryKV() {
  const data = new Map<string, string | Uint8Array>();
  return {
    data,
    async get(key: string, type?: string) {
      const value = data.get(key);
      if (value === undefined) return null;
      return type === 'json' ? JSON.parse(value as string) : value;
    },
    async put(key: string, value: string | Uint8Array) { data.set(key, value); },
  } as unknown as KVNamespace & { data: Map<string, string | Uint8Array> };
}

test('the public key matches the one Volant verifies the catalog with', () => {
  const swift = readFileSync(new URL('../../Volant/Extensions/ExtensionCatalogClient.swift', import.meta.url), 'utf8');
  assert.match(swift, new RegExp(`static let publicKey = "${catalogPublicKey.replace(/[+/=]/g, '\\$&')}"`));
});

test('a verified catalog is stored with what its manifests declare, and no icons', async () => {
  const { privateKey, publicKey } = await throwawayKey();
  const kv = memoryKV();
  const { fetcher } = upstream(await fixture(privateKey));
  assert.equal(await refreshCatalog(kv, fetcher, publicKey, 1000), true);
  const read = await readCatalog(kv, 1000);
  assert.equal(read?.catalog.extensions.length, 2);
  assert.deepEqual(Object.values(read?.stored.manifests ?? {}).map((facts) => facts.permissions.join()).sort((left, right) => left.localeCompare(right)), ['clipboard', 'row-images']);
  assert.deepEqual([...kv.data.keys()].sort((left, right) => left.localeCompare(right)), ['catalog:index', 'catalog:summary'], 'icons are not mirrored');
  assert.equal(await readCount(kv, 1000), 2);
});

test('a tampered catalog is refused and the stored copy is kept', async () => {
  const { privateKey, publicKey } = await throwawayKey();
  const kv = memoryKV();
  const files = await fixture(privateKey);
  assert.equal(await refreshCatalog(kv, upstream(files).fetcher, publicKey, 1000), true);
  const before = kv.data.get(indexKey);
  const tampered = new Map(files);
  tampered.set('catalog.json', encode(new TextDecoder().decode(files.get('catalog.json')).replace('news.example.com', 'evil.example.com')));
  assert.equal(await refreshCatalog(kv, upstream(tampered).fetcher, publicKey, 2000), false);
  assert.equal(kv.data.get(indexKey), before, 'nothing changes when the signature fails');
  const otherKey = await throwawayKey();
  assert.equal(await refreshCatalog(memoryKV(), upstream(files).fetcher, otherKey.publicKey, 1000), false, 'another key is refused');
});

test('an older sequence is refused, an equal or newer one is kept', async () => {
  const { privateKey, publicKey } = await throwawayKey();
  const kv = memoryKV();
  assert.equal(await refreshCatalog(kv, upstream(await fixture(privateKey, 7)).fetcher, publicKey, 1000), true);
  assert.equal(await refreshCatalog(kv, upstream(await fixture(privateKey, 6)).fetcher, publicKey, 2000), false);
  assert.equal((await readCatalog(kv, 2000))?.stored.sequence, 7);
  assert.equal(await refreshCatalog(kv, upstream(await fixture(privateKey, 8)).fetcher, publicKey, 3000), true);
});

test('files that do not match the signed index are not kept', async () => {
  const { privateKey, publicKey } = await throwawayKey();
  const files = await fixture(privateKey);
  files.set('packages/community.fixture.reader/1.0.0/manifest.json', encode('{"id":"community.fixture.reader","version":"1.0.0","permissions":["location"]}'));
  const kv = memoryKV();
  assert.equal(await refreshCatalog(kv, upstream(files).fetcher, publicKey, 1000), true);
  const stored = (await readCatalog(kv, 1000))!.stored;
  assert.equal(Object.keys(stored.manifests).length, 1, 'the swapped manifest is dropped');
  assert.ok(!Object.values(stored.manifests).some((facts) => facts.permissions.includes('location')));
});

test('known manifests are not fetched again, and revoked listings are not counted', async () => {
  const { privateKey, publicKey } = await throwawayKey();
  const kv = memoryKV();
  const files = await fixture(privateKey);
  await refreshCatalog(kv, upstream(files).fetcher, publicKey, 1000);
  const again = upstream(files);
  await refreshCatalog(kv, again.fetcher, publicKey, 2000);
  assert.deepEqual(again.requested.map((url) => url.split('/').pop()), ['catalog.json', 'catalog.json.sig']);
  const revoked = await fixture(privateKey, 6, { revoked: [{ id: 'community.fixture.case' }] });
  await refreshCatalog(kv, upstream(revoked).fetcher, publicKey, 3000);
  assert.equal(await readCount(kv, 3000), 1, 'revoked listings are not counted');
  assert.ok(maximumFetchesPerRun < 50);
});

test('redirects, bad shapes and stale copies are not used', async () => {
  const { privateKey, publicKey } = await throwawayKey();
  const redirect = async () => new Response(null, { status: 301, headers: { Location: 'https://elsewhere.example.com/' } });
  assert.equal(await refreshCatalog(memoryKV(), redirect, publicKey, 1000), false);
  const kv = memoryKV();
  await refreshCatalog(kv, upstream(await fixture(privateKey)).fetcher, publicKey, 1000);
  assert.equal(await readCount(kv, 1000 + staleAfter + 1), null);
  assert.equal(await readCatalog(kv, 1000 + staleAfter + 1), null);
  const badShape = await fixture(privateKey, 9, { format: 2 });
  assert.equal(await refreshCatalog(kv, upstream(badShape).fetcher, publicKey, 2000), false);
  assert.equal(await verifySignature(encode('x'), 'not base64!', publicKey), false);
});

test('the /try extension list matches the manifests bundled into /try', async () => {
  const { readdirSync } = await import('node:fs');
  const { tryExtensionIDs } = await import('./extension-cards.ts');
  const folder = new URL('../public/try/extensions/', import.meta.url);
  const ids = readdirSync(folder, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => JSON.parse(readFileSync(new URL(`${entry.name}/manifest.json`, folder), 'utf8')).id as string)
    .filter((id) => id.startsWith('community.'));
  assert.deepEqual([...tryExtensionIDs].sort(), ids.sort());
});

test('cards describe permissions in plain words and leave out revoked listings', async () => {
  const { extensionCards } = await import('./extension-cards.ts');
  const { privateKey, publicKey } = await throwawayKey();
  const kv = memoryKV();
  await refreshCatalog(kv, upstream(await fixture(privateKey)).fetcher, publicKey, 1000);
  const { stored, catalog } = (await readCatalog(kv, 1000))!;
  const cards = extensionCards(stored, catalog);
  assert.deepEqual(cards.map((card) => card.name), ['case', 'reader']);
  assert.deepEqual(cards[0].permissions, ['Reads the clipboard when you run it']);
  assert.equal(cards[0].usesClipboard, true);
  assert.equal(cards[0].readsWebsites, false);
  assert.deepEqual(cards[1].permissions, ['Shows images from the sites it reads', 'Keeps its own data on your Mac']);
  assert.ok(cards[1].search.includes('news.example.com'));
});
