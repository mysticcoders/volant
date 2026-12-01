import assert from 'node:assert/strict';
import { existsSync, readdirSync } from 'node:fs';
import { mkdir } from 'node:fs/promises';
import { chromium } from 'playwright';

// Production mode is read-only and fixed to the public origin; every other run stays on loopback.
const production = process.env.VOLANT_WEBSITE_TARGET === 'production';
const base = new URL(production ? 'https://usevolant.com' : process.env.VOLANT_WEBSITE_TEST_URL ?? 'http://127.0.0.1:8787');
if (!production) assert.equal(base.hostname, '127.0.0.1', 'Only the isolated loopback fixture may be tested');
const artifacts = process.env.VOLANT_WEBSITE_ARTIFACTS ?? '/tmp/volant-website-security';
// Cloudflare Web Analytics' script and its reporting endpoint; allowed only against production.
const webAnalyticsOrigins = new Set(['https://static.cloudflareinsights.com', 'https://cloudflareinsights.com']);
await mkdir(artifacts, { recursive: true });
// Every docs page, found the way scripts/sitemap.mjs finds them, so each is checked for phone-width overflow.
const docsFolder = new URL('../app/docs/', import.meta.url);
const docsRoutes = readdirSync(docsFolder, { withFileTypes: true })
  .filter((entry) => entry.isDirectory() && existsSync(new URL(`${entry.name}/page.tsx`, docsFolder)))
  .map((entry) => `/docs/${entry.name}`)
  .sort();
const browser = await chromium.launch({ headless: true });
const staticAssets = new Set();
try {
  for (const viewport of [{ width: 1440, height: 1000 }, { width: 390, height: 844 }]) {
    for (const colorScheme of ['light', 'dark']) {
      const context = await browser.newContext({ viewport, colorScheme });
      const page = await context.newPage();
      page.on('response', response => {
        if (new URL(response.url()).pathname.startsWith('/_next/static/')) staticAssets.add(response.url());
      });
      const errors = [];
      page.on('pageerror', error => errors.push(error.message));
      // Every request a page makes must stay on the site's own origin (the live extension count and
      // the catalog's icons included); nothing may reach github.io or any other host from a visitor's browser. The one
      // exception is Cloudflare Web Analytics, which Cloudflare's edge adds to production pages
      // (the privacy page says so); it never appears on a local build.
      const offOrigin = [];
      page.on('request', request => {
        const url = new URL(request.url());
        if (['data:', 'blob:'].includes(url.protocol) || url.origin === base.origin) return;
        if (production && webAnalyticsOrigins.has(url.origin)) return;
        offOrigin.push(request.url());
      });
      await page.addInitScript(() => {
        window.securityViolations = [];
        document.addEventListener('securitypolicyviolation', event => window.securityViolations.push({
          directive: event.effectiveDirective, blocked: event.blockedURI,
        }));
      });
      await page.route('**/try/calculator/**', route => route.abort());
      let lastNonce;
      for (const route of ['/', '/try', '/extensions', '/docs', ...docsRoutes, '/fictional-missing-page']) {
        console.log(viewport.width, colorScheme, route);
        const response = await page.goto(new URL(route, base).href, { waitUntil: 'networkidle' });
        assert.equal(response.status(), route.includes('fictional-missing') ? 404 : 200, route);
        const headers = response.headers();
        for (const [name, value] of Object.entries({
          'x-content-type-options': 'nosniff', 'x-frame-options': 'DENY',
          'cross-origin-opener-policy': 'same-origin', 'cross-origin-resource-policy': 'same-origin',
          'strict-transport-security': 'max-age=31536000',
        })) assert.equal(headers[name], value, `${route}: ${name}`);
        assert.match(headers['permissions-policy'], /geolocation=\(\)/);
        assert.match(headers['cache-control'], /no-store/);
        const csp = headers['content-security-policy'];
        assert.ok(csp);
        assert.ok(!csp.split(';').find(value => value.trim().startsWith('script-src ')).includes('unsafe-inline'));
        assert.ok(!csp.includes("'unsafe-eval'"));
        const directive = (name) => csp.split(';').map(value => value.trim()).find(value => value.startsWith(`${name} `));
        assert.equal(directive('img-src'), "img-src 'self' data: blob:", `${route}: img-src`);
        assert.match(directive('connect-src'), /^connect-src 'self'( ws: wss:)?$/, `${route}: connect-src`);
        // Only the /try demo may compile WebAssembly; every other page keeps the plain script policy.
        assert.equal(csp.includes("'wasm-unsafe-eval'"), route === '/try', `${route}: wasm-unsafe-eval scope`);
        const nonce = csp.match(/'nonce-([^']+)'/)?.[1];
        assert.ok(nonce && nonce !== lastNonce, 'A fresh nonce is required');
        lastNonce = nonce;
        assert.equal(await page.locator('h1').count(), 1, route);
        assert.ok((await page.locator('body').innerText()).length > 30, route);
        assert.deepEqual(await page.evaluate(() => window.securityViolations), [], route);
        assert.deepEqual(await page.locator('script').evaluateAll(scripts => scripts
          .filter(script => !script.type || script.type === 'module')
          .map(script => script.nonce)), await page.locator('script').evaluateAll((scripts, expected) => scripts
          .filter(script => !script.type || script.type === 'module').map(() => expected), nonce), route);
        assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1), 'Horizontal overflow');
        assert.deepEqual(offOrigin.splice(0), [], `${route}: requests off ${base.origin}`);
        if (!route.includes('fictional-missing')) {
          await page.evaluate(() => scrollTo(0, 0));
          await page.screenshot({
          path: `${artifacts}/${viewport.width}-${colorScheme}-${route === '/' ? 'home' : route.slice(1).replaceAll('/', '-')}.png`, fullPage: false,
        });
        }
      }
      // The catalog page searches and filters in the browser without fetching anything.
      await page.goto(new URL('/extensions', base).href, { waitUntil: 'networkidle' });
      if (await page.locator('.extensions-card').count() > 0) {
        const all = await page.locator('.extensions-card').count();
        await page.getByRole('searchbox', { name: 'Search extensions' }).fill('fictional-no-match-xyz');
        await page.getByText('No extensions match').waitFor();
        await page.getByRole('searchbox', { name: 'Search extensions' }).fill('');
        await page.getByRole('button', { name: 'Works offline' }).click();
        const offline = await page.locator('.extensions-card').count();
        assert.ok(offline > 0 && offline < all, 'Works offline narrows the list');
        await page.getByRole('button', { name: 'Works offline' }).click();
        assert.equal(await page.locator('.extensions-card').count(), all);
        // Icons are lazy: bring the first one into view and wait for it. It can only come from this
        // site, since any other origin would be in offOrigin, and every icon URL is same-origin.
        const icons = page.locator('.extensions-card img');
        if (await icons.count() > 0) {
          assert.ok((await icons.evaluateAll(images => images.map(image => new URL(image.src).origin)))
            .every(origin => origin === base.origin), 'Extension icons are served by this site');
          await icons.first().scrollIntoViewIfNeeded();
          await icons.first().evaluate(image => image.complete && image.naturalWidth > 0 ? true
            : new Promise((resolve, reject) => { image.onload = () => resolve(true); image.onerror = () => reject(new Error('icon failed')); }));
        }
      }
      assert.deepEqual(offOrigin.splice(0), [], '/extensions search: requests off-origin');
      // The homepage hero hands typing over to /try: the typed text arrives in the field, focused.
      await page.goto(new URL('/', base).href, { waitUntil: 'networkidle' });
      await page.getByRole('textbox', { name: 'Try Volant in your browser now' }).pressSequentially('2');
      await page.waitForURL('**/try?q=2');
      await page.waitForLoadState('networkidle');
      assert.equal(await page.locator('.try-bar input').inputValue(), '2', 'Hero hand-off keeps the first keystroke');
      assert.ok(await page.locator('.try-bar input').evaluate((field) => field === document.activeElement), 'Hand-off keeps focus');
      assert.deepEqual(await page.evaluate(() => window.securityViolations), [], 'Hand-off CSP violations');
      // The /try worker scripts are static files with their own strict policy.
      const workerScript = await context.request.get(new URL('/try/worker.js', base).href);
      if (!production || workerScript.headers()['content-security-policy']) {
        assert.match(workerScript.headers()['content-security-policy'] ?? '', /default-src 'none'.*script-src 'self' 'wasm-unsafe-eval'/, '/try/worker.js policy');
      }
      await page.goto(new URL('/docs', base).href, { waitUntil: 'networkidle' });
      await page.getByRole('navigation', { name: 'Documentation' }).getByRole('link', { name: 'Agents', exact: true }).click();
      await page.waitForURL('**/docs/agents');
      await page.waitForLoadState('networkidle');
      assert.deepEqual(errors, [], 'Browser runtime errors');
      assert.deepEqual(await page.evaluate(() => window.securityViolations), [], 'Navigation CSP violations');
      // Simulate markup injection in a document, rather than a script created by an
      // already-trusted runtime (which strict-dynamic intentionally trusts).
      const fixture = await context.request.get(new URL('/', base).href);
      const fixtureHeaders = fixture.headers();
      delete fixtureHeaders['content-length'];
      delete fixtureHeaders['content-encoding'];
      const injectedBody = (await fixture.text()).replace('<head>', '<head><script>window.untrustedScriptExecuted = true</script>');
      await page.route('**/fictional-csp-injection', route => route.fulfill({
        status: 200,
        headers: fixtureHeaders,
        body: injectedBody,
      }));
      await page.goto(new URL('/fictional-csp-injection', base).href, { waitUntil: 'networkidle' });
      assert.equal(await page.evaluate(() => window.untrustedScriptExecuted), undefined, 'Injected markup script must be blocked');
      await page.waitForFunction(() => window.securityViolations.some(value => value.directive === 'script-src-elem'));
      await context.close();
    }
  }
  // A visitor cannot choose the renderer's CSP nonce through request headers.
  const response = await fetch(new URL('/', base), { headers: { 'Content-Security-Policy': "script-src 'nonce-fictional'" } });
  assert.ok(!response.headers.get('Content-Security-Policy').includes('nonce-fictional'));
  assert.ok(staticAssets.size > 0, 'Compiled assets must have loaded');
  for (const path of ['/favicon.svg', '/images/volant-icon.png', '/extensions/count.json', ...staticAssets]) {
    const asset = await fetch(new URL(path, base));
    assert.equal(asset.status, 200);
    assert.equal(asset.headers.get('X-Content-Type-Options'), 'nosniff', path);
    assert.equal(asset.headers.get('Cross-Origin-Resource-Policy'), 'same-origin', path);
    assert.equal(asset.headers.get('Strict-Transport-Security'), 'max-age=31536000', path);
    if (new URL(path, base).pathname.startsWith('/_next/static/')) assert.match(asset.headers.get('Cache-Control'), /immutable/);
  }
  if (production) {
    for (const path of ['/', '/docs/agents?ref=smoke', '/updates/appcast.xml']) {
      const plain = await fetch(new URL(path, 'http://usevolant.com'), { redirect: 'manual' });
      assert.ok([301, 308].includes(plain.status), `http://usevolant.com${path} must redirect permanently, got ${plain.status}`);
      assert.equal(plain.headers.get('Location'), new URL(path, base).href, `http://usevolant.com${path} must keep its path`);
    }
  }
  console.log(`Website security smoke passed against ${base.origin}: desktop/mobile, light/dark, hydration, navigation, headers and fresh nonces${production ? ', HTTPS redirects' : ''}.`);
} finally {
  await browser.close();
}
