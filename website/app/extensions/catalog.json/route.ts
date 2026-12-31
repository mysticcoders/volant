// The signed catalog index as this site last verified it, from KV only; a visitor request never
// reaches github.io. The body is the exact signed catalog.json, so anyone can check it against
// catalog.json.sig with Volant's public key.
import { catalogStore } from '@/lib/catalog-store';
import { readCatalog } from '@/lib/catalog-feed';

/** Answers GET /extensions/catalog.json, or 503 while no fresh verified copy is stored. */
export async function GET() {
  const kv = catalogStore();
  const read = kv ? await readCatalog(kv) : null;
  if (!read) return new Response('Catalog unavailable', { status: 503, headers: { 'Cache-Control': 'no-store' } });
  return new Response(read.stored.body, {
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'public, max-age=300',
      'X-Volant-Catalog-Sequence': String(read.stored.sequence),
      'X-Volant-Fetched-At': String(read.stored.fetchedAt),
    },
  });
}
