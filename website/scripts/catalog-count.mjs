import { writeFileSync } from 'node:fs';

const catalog = 'https://mysticcoders.github.io/volant-extensions/catalog.json';

// Reads the number of extensions in the published signed catalog once per build, so the site can say
// how many there are without visitors' browsers ever contacting github.io. It only counts the listed
// entries and does not verify the signature, since nothing is installed from it. A failure writes null,
// and the pages then fall back to wording without a number.
async function extensionCount() {
  try {
    const response = await fetch(catalog, {
      headers: { 'User-Agent': 'usevolant.com build' },
      signal: AbortSignal.timeout(10000),
    });
    const body = response.ok ? await response.json() : null;
    const count = Array.isArray(body?.extensions) ? body.extensions.length : null;
    if (Number.isInteger(count) && count > 0) return count;
  } catch {}
  return null;
}

writeFileSync(new URL('../lib/catalog-count.json', import.meta.url), `${JSON.stringify({ extensions: await extensionCount() })}\n`);
