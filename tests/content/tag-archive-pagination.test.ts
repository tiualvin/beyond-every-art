import { beforeEach, describe, expect, it, vi } from 'vitest'

const { getPostsByTag, recordSlugMiss } = vi.hoisted(() => ({
  getPostsByTag: vi.fn(),
  recordSlugMiss: vi.fn(),
}))

vi.mock('@/lib/content/queries', () => ({
  getPostsByTag,
  getSiteSettings: async () => ({ title: 'Test Journal' }),
  getTagsWithCounts: async () => [],
}))
vi.mock('@/lib/i18n/locale-index', () => ({ getLocaleIndex: async () => ({}) }))
vi.mock('@/lib/i18n/alternates', async (original) => ({
  ...(await original<typeof import('@/lib/i18n/alternates')>()),
  alternatesForPath: () => null,
}))
vi.mock('@/lib/security/slug-requests', () => ({
  requireLookupableSlug: async () => undefined,
  recordSlugMiss,
}))
vi.mock('@/lib/observability/missing-route', () => ({
  logMissingRoute: vi.fn(),
}))
vi.mock('@/app/(frontend)/post-view', () => ({
  hreflangFor: () => undefined,
  openGraphLocale: () => ({}),
}))

import { generateMetadata as english } from '@/app/(frontend)/tag/[slug]/page'
import { generateMetadata as translated } from '@/app/(frontend)/[slug]/tag/[tag]/page'

const en = (page?: string) =>
  english({
    params: Promise.resolve({ slug: 'art' }),
    searchParams: Promise.resolve({ page }),
  })
const es = (page?: string) =>
  translated({
    params: Promise.resolve({ slug: 'es', tag: 'arte' }),
    searchParams: Promise.resolve({ page }),
  })

beforeEach(() => {
  vi.clearAllMocks()
  getPostsByTag.mockImplementation(async (slug: string) => ({
    name: slug,
    slug,
    description: 'Test archive',
    metaTitle: null,
    metaDescription: null,
    image: null,
    posts: [],
    totalPages: 2,
  }))
})

describe('tag pagination route metadata', () => {
  it('keeps the bare English canonical for both page-one forms', async () => {
    const a = await en()
    expect(a.alternates?.canonical).toMatch(/\/tag\/art\/$/)
    expect((await en('1')).alternates?.canonical).toBe(a.alternates?.canonical)
    expect(getPostsByTag.mock.calls.every(([, , page]) => page === 1)).toBe(
      true,
    )
  })

  it('self-canonicalizes Spanish page 2 and scopes both reads to Spanish', async () => {
    const metadata = await es('2')
    expect(metadata.alternates?.canonical).toMatch(/\/es\/tag\/arte\/\?page=2$/)
    expect(metadata.openGraph?.url).toBe(metadata.alternates?.canonical)
    expect(getPostsByTag.mock.calls).toEqual([
      ['arte', 'es', 1],
      ['arte', 'es', 2],
    ])
  })

  it('rejects a past-end request without querying the offset or recording a slug miss', async () => {
    await expect(en('3')).rejects.toThrow(/NEXT_HTTP_ERROR_FALLBACK;404/)
    expect(getPostsByTag.mock.calls.map(([, , page]) => page)).toEqual([1])
    expect(recordSlugMiss).not.toHaveBeenCalled()
  })

  it('rejects an unsafe integer before any archive lookup', async () => {
    await expect(es('9007199254740992')).rejects.toThrow(
      /NEXT_HTTP_ERROR_FALLBACK;404/,
    )
    expect(getPostsByTag).not.toHaveBeenCalled()
  })
})

describe('localized tag archive navigation', () => {
  it('renders a translated link to the bare first page and no next link at the end', async () => {
    const { renderToStaticMarkup } = await import('react-dom/server')
    const { default: page } =
      await import('@/app/(frontend)/[slug]/tag/[tag]/page')
    const html = renderToStaticMarkup(
      await page({
        params: Promise.resolve({ slug: 'es', tag: 'arte' }),
        searchParams: Promise.resolve({ page: '2' }),
      }),
    )
    expect(html).toMatch(
      /href="\/es\/tag\/arte\/?"[^>]*rel="prev"|rel="prev"[^>]*href="\/es\/tag\/arte\/?"/,
    )
    expect(html).toContain('Más recientes')
    expect(html).toContain('Página 2 de 2')
    expect(html).not.toContain('rel="next"')
  })
})
