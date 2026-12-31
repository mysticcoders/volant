// The KV namespace that holds the mirrored catalog (lib/catalog-feed.ts). It is the same namespace as
// the /try exchange rates, under its own `catalog:` keys, so the site needs no new Cloudflare binding.
import { env } from 'cloudflare:workers';
import { catalogExtensionCount } from './catalog';
import { readCount } from './catalog-feed';

/** The KV binding, or undefined outside the worker (a plain `next build`), where pages fall back to the build-time count. */
export function catalogStore(): KVNamespace | undefined {
  return (env as unknown as { TRY_RATES?: KVNamespace }).TRY_RATES;
}

/** The live number of installable extensions from KV, or the build-time count when none is stored or it's stale. */
export async function liveExtensionCount(): Promise<number | null> {
  const kv = catalogStore();
  return (kv ? await readCount(kv) : null) ?? catalogExtensionCount;
}
