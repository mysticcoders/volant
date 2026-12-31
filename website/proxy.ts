import { NextRequest, NextResponse } from 'next/server';

export function proxy(request: NextRequest) {
  // The renderer reads the request CSP and applies this nonce to its own scripts/styles.
  // Never reuse or accept a nonce supplied by a visitor, and never cache nonce-bearing HTML.
  const nonce = btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(24))));
  const development = process.env.NODE_ENV === 'development';
  // Only the /try demo may compile WebAssembly, and only in its same-origin module worker. This is
  // the one scoped exception to the script policy; no other page gets 'wasm-unsafe-eval'.
  const tryDemo = request.nextUrl.pathname === '/try' || request.nextUrl.pathname.startsWith('/try/');
  const csp = [
    "default-src 'self'",
    `script-src 'self' 'nonce-${nonce}' 'strict-dynamic'${tryDemo ? " 'wasm-unsafe-eval'" : ''}${development ? " 'unsafe-eval'" : ''}`,
    ...(tryDemo ? ["worker-src 'self'"] : []),
    // Existing component libraries inject styles and use style attributes during hydration.
    // This exception applies only to CSS; scripts still require the per-request nonce.
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:",
    "font-src 'self'",
    `connect-src 'self'${development ? ' ws: wss:' : ''}`,
    "object-src 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    "frame-ancestors 'none'",
  ].join('; ');
  const headers = new Headers(request.headers);
  headers.set('Content-Security-Policy', csp);
  const response = NextResponse.next({ request: { headers } });
  response.headers.set('Content-Security-Policy', csp);
  response.headers.set('Cache-Control', 'private, no-store');
  return response;
}

export const config = {
  // /try/calculator/ and /extensions/icons/ serve content-hashed files with a year-long cache, and
  // /extensions/catalog.json and count.json are short-cached JSON; none of them is HTML.
  matcher: ['/((?!_next/static/|images/|icons/|fonts/|updates/|try/calculator/|extensions/icons/|extensions/catalog\\.json|extensions/count\\.json|favicon\\.svg).*)'],
};
