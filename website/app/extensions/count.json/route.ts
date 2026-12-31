// The live number of installable extensions, for the homepage link, which renders in the browser.
// Read from KV only; null when no fresh count is stored, and the page keeps its build-time number.
import { catalogStore } from '@/lib/catalog-store';
import { readCount } from '@/lib/catalog-feed';

/** Answers GET /extensions/count.json with `{"extensions": N}` or `{"extensions": null}`. */
export async function GET() {
  const kv = catalogStore();
  const extensions = kv ? await readCount(kv) : null;
  return Response.json({ extensions }, { headers: { 'Cache-Control': 'public, max-age=300' } });
}
