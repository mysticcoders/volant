// The website worker: vinext's request handler, the /try calculator module served straight from R2,
// and the Cron Trigger that refreshes the /try demo's exchange rates and the mirrored extension catalog
// into KV. Visitor requests never fetch rates or the catalog themselves.
import handler from 'vinext/server/fetch-handler';
import { serveCalculator } from '../lib/try-calculator';
import { refreshFeeds, schedules } from '../lib/try-rates';
import { refreshCatalog } from '../lib/catalog-feed';

/** The catalog mirror's schedule (lib/catalog-feed.ts): hourly, at 17 minutes past, apart from the rates. */
const catalogSchedule = '17 * * * *';

type Env = { TRY_RATES?: KVNamespace; TRY_CALCULATOR?: R2Bucket };

const calculatorPath = '/try/calculator/';

const worker = {
  /** Serves the calculator module ahead of vinext (see lib/try-calculator.ts); everything else through vinext. */
  fetch(request: Request, env: Env, context: ExecutionContext) {
    const { pathname } = new URL(request.url);
    if (pathname.startsWith(calculatorPath)) return serveCalculator(request, env.TRY_CALCULATOR, pathname.slice(calculatorPath.length));
    return handler.fetch(request, env, context);
  },

  /** Refreshes the feeds or the catalog the firing schedule covers; does nothing without the KV binding. */
  scheduled(controller: ScheduledController, env: Env, context: ExecutionContext) {
    if (!env.TRY_RATES) return;
    if (controller.cron === catalogSchedule) {
      context.waitUntil(refreshCatalog(env.TRY_RATES));
      return;
    }
    const names = schedules[controller.cron] ?? [];
    if (names.length > 0) context.waitUntil(refreshFeeds(env.TRY_RATES, names));
  },
};

export default worker;
