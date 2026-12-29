import { afterEach, expect, it, vi } from 'vitest'

const { find, count, getLocaleIndex, cached } = vi.hoisted(() => ({
  find: vi.fn(),
  count: vi.fn(),
  getLocaleIndex: vi.fn(),
  cached: vi.fn((read: (...args: unknown[]) => unknown) => read),
}))
vi.mock('@/lib/payload', () => ({
  getPayloadClient: async () => ({ find, count }),
}))
vi.mock('@/lib/i18n/locale-index', () => ({ getLocaleIndex }))
vi.mock('@/lib/app-pages/notices', () => ({ productEntries: async () => [] }))
vi.mock('next/cache', () => ({ unstable_cache: cached }))

import sitemap from '../../app/sitemap'
import { liveIn } from '../../lib/content/schedule'
import { getSiteUrl } from '../../lib/seo/site'

afterEach(() => {
  vi.clearAllMocks()
  vi.useRealTimers()
})

it('queries exact due published bodies once per active locale and fails cover-only for one unavailable locale', async () => {
  const now = new Date('2026-12-26T00:00:00.000Z')
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.setSystemTime(now)
  const cover = { url: '/api/media/file/cover.png' }
  const localeInfo = (slug: string) => ({
    slug,
    publishedAt: null,
    modifiedAt: null,
  })
  getLocaleIndex.mockResolvedValue({
    posts: [
      {
        id: '1',
        noindex: false,
        tagIds: [],
        authorIds: [],
        locales: {
          en: localeInfo('guide'),
          es: localeInfo('guia'),
          de: localeInfo('leitfaden'),
        },
      },
    ],
    tags: [],
    authors: [],
  })
  find.mockImplementation(
    async (args: {
      collection: string
      locale?: string
      select: { content?: boolean }
    }) => {
      if (args.collection !== 'posts') return { docs: [] }
      if (!args.select.content)
        return { docs: [{ slug: 'guide', featuredImage: cover }] }
      if (args.locale === 'de') throw Error('locale query failed')
      if (args.locale === 'es')
        return {
          docs: [
            {
              slug: 'guia',
              title: 'Guia',
              visibility: 'public',
              content: null,
            },
          ],
        }
      return {
        docs: [
          {
            slug: 'guide',
            title: 'Guide',
            visibility: 'public',
            content: {
              root: {
                children: [
                  {
                    type: 'upload',
                    value: { url: '/api/media/file/figure.png' },
                  },
                ],
              },
            },
          },
        ],
      }
    },
  )

  const entries = await sitemap()
  const site = getSiteUrl()
  const images = (path: string) =>
    entries.find((e) => e.url === site + path)?.images
  expect(images('/guide/')).toEqual([
    site + cover.url,
    site + '/api/media/file/figure.png',
  ])
  expect(images('/es/guia/')).toEqual([site + cover.url])
  expect(images('/de/leitfaden/')).toEqual([site + cover.url])
  const bodyReads = find.mock.calls
    .map(([arg]) => arg)
    .filter((arg) => arg.select.content)
  expect(bodyReads).toHaveLength(3)
  for (const locale of ['en', 'es', 'de']) {
    expect(bodyReads).toContainEqual(
      expect.objectContaining({
        collection: 'posts',
        locale,
        fallbackLocale: false,
        draft: false,
        depth: 1,
        pagination: false,
        limit: 0,
        where: {
          and: [liveIn(locale, now), { visibility: { equals: 'public' } }],
        },
      }),
    )
  }
})
