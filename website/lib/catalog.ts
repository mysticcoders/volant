import catalogCount from '@/lib/catalog-count.json';

const count: unknown = (catalogCount as { extensions: unknown }).extensions;

/** Number of extensions in the signed catalog when the site was built (scripts/catalog-count.mjs), or null if it could not be read. */
export const catalogExtensionCount: number | null = typeof count === 'number' ? count : null;
