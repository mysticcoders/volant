// Extension icons for /extensions, served from KV so the page keeps img-src 'self'. The scheduled
// refresh stored each one only after it matched the size and SHA-256 in the signed index, and the
// file name is that SHA-256, so a response never changes and can be cached for a year.
import { catalogStore } from '@/lib/catalog-store';
import { iconKey } from '@/lib/catalog-feed';

/** Answers GET /extensions/icons/<sha256>.webp, or 404. */
export async function GET(_request: Request, context: { params: Promise<{ file: string }> }) {
  const { file } = await context.params;
  const match = /^([0-9a-f]{64})\.webp$/.exec(file);
  const kv = catalogStore();
  const bytes = match && kv ? await kv.get(iconKey(match[1]), 'arrayBuffer') : null;
  if (!bytes) return new Response('Not found', { status: 404 });
  return new Response(bytes, {
    headers: {
      'Content-Type': 'image/webp',
      'Cache-Control': 'public, max-age=31536000, immutable',
      'X-Content-Type-Options': 'nosniff',
    },
  });
}
