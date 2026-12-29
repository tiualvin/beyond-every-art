import type { Where } from 'payload'

export const categories = [
  'art-books',
  'artist-biographies',
  'art-supplies',
  'drawing-and-painting-materials',
  'printmaking-supplies',
  'art-history-references',
  'prints-and-reproductions',
  'other',
] as const

// Marketplace is a property of the offer, independent of the reader's language.
export const marketplaces = ['US', 'UK', 'DE', 'FR', 'CA', 'AU', 'ES'] as const
export type Marketplace = (typeof marketplaces)[number]
export const variants = [
  'single',
  'reading',
  'materials',
  'shop',
  'carousel',
] as const
export type Variant = (typeof variants)[number]

/** The editor, draft tools and public resolver must agree on what fits. */
export function productLimit(variant: unknown) {
  return variant === 'single' || variant === 'shop' ? 1 : 3
}

export function validAsin(value: unknown): value is string {
  return typeof value === 'string' && /^[A-Z0-9]{10}$/.test(value)
}

export function productIds(items: unknown): number[] {
  if (!Array.isArray(items)) return []
  return items.flatMap((row) => {
    const product = row?.product
    const id = typeof product === 'object' ? product?.id : product
    return Number.isSafeInteger(id) && id > 0 ? [id] : []
  })
}

/** The catalog subset shared by editorial automation and the public renderer. */
export function approvedProducts(ids: number[]): Where {
  return {
    and: [
      { id: { in: ids } },
      { active: { equals: true } },
      { approval: { equals: 'approved' } },
      { merchant: { equals: 'amazon' } },
      { marketplace: { equals: 'US' } },
    ],
  }
}
