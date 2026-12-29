import { describe, expect, it } from 'vitest'

import type { LocaleIndex } from '../../lib/i18n/alternates'
import { buildSitemapEntries } from '../../lib/seo/sitemap'
import { sitemapBodyImagesForLocale } from '../../lib/seo/sitemap-body-images'

const siteUrl = 'https://www.beyondeveryart.com'
const media = (file: string) => '/api/media/file/' + file
const upload = (url: string) => ({
  type: 'upload',
  relationTo: 'media',
  value: { url },
})
const rich = (...children: unknown[]) => ({ root: { children } })
const row = (
  slug: string,
  content: unknown,
  extra: Record<string, unknown> = {},
) => ({
  slug,
  title: slug,
  visibility: 'public',
  content,
  ...extra,
})

const engraving = 'engraving-vs-etching-how-to-tell-apart'
const engravingEs =
  'grabado-a-buril-contra-aguafuerte-como-distinguirlos-de-verdad'
const engravingDe =
  'kupferstich-vs-radierung-wie-du-sie-wirklich-unterscheidest'
const artPrint = 'how-to-read-an-art-print-complete-guide'
const cover = media('engraving-vs-etching.png')
const comparison = media('engraving-etching-real-print-linework-comparison.png')
const printCover = media('how-to-read-art-print-studio-tools.png')
const lithograph = media(
  'historical-lithograph-texture-detail-alfred-loehr.jpg',
)
const diagram = media(
  'how-to-read-art-print-margin-edition-number-diagram.webp',
)
const localeInfo = (slug: string) => ({
  slug,
  publishedAt: null,
  modifiedAt: null,
})
const locales: LocaleIndex = {
  posts: [
    {
      id: '1',
      noindex: false,
      tagIds: [],
      authorIds: [],
      locales: {
        en: localeInfo(engraving),
        es: localeInfo(engravingEs),
        de: localeInfo(engravingDe),
      },
    },
    {
      id: '2',
      noindex: false,
      tagIds: [],
      authorIds: [],
      locales: { en: localeInfo(artPrint) },
    },
  ],
  tags: [],
  authors: [],
}

describe('locale-specific sitemap body media', () => {
  it('lists only the actual public body images of the four live fixture paths', () => {
    const posts = [
      { slug: engraving, images: [cover] },
      { slug: artPrint, images: [printCover] },
    ]
    const bodyImages = {
      ...sitemapBodyImagesForLocale(
        [
          row(engraving, rich(upload(comparison + '/'), upload(cover))),
          row(
            artPrint,
            rich(upload(lithograph), upload(diagram), upload(lithograph)),
          ),
        ],
        'en',
        siteUrl,
      ),
      ...sitemapBodyImagesForLocale([row(engravingEs, rich())], 'es', siteUrl),
      ...sitemapBodyImagesForLocale([row(engravingDe, rich())], 'de', siteUrl),
    }
    const before = buildSitemapEntries({ siteUrl, posts, locales })
    const after = buildSitemapEntries({ siteUrl, posts, locales, bodyImages })
    // All URLs, alternates and lastmod stay bit-for-bit the same.
    const withoutImages = (entries: typeof before) =>
      entries.map((entry) =>
        Object.fromEntries(
          Object.entries(entry).filter(([key]) => key !== 'images'),
        ),
      )
    expect(withoutImages(after)).toEqual(withoutImages(before))
    const images = (path: string) =>
      after.find((entry) => entry.url === siteUrl + path)?.images
    expect(images('/' + engraving + '/')).toEqual(
      [cover, comparison].map((url) => siteUrl + url),
    )
    expect(images('/es/' + engravingEs + '/')).toEqual([siteUrl + cover])
    expect(images('/de/' + engravingDe + '/')).toEqual([siteUrl + cover])
    expect(images('/' + artPrint + '/')).toEqual(
      [printCover, lithograph, diagram].map((url) => siteUrl + url),
    )
  })

  it('adds a translated edition’s own image, not its English or other locale body', () => {
    const localFigure = media('localized.png')
    const bodyImages = {
      ...sitemapBodyImagesForLocale(
        [row(engraving, rich(upload(comparison)))],
        'en',
        siteUrl,
      ),
      ...sitemapBodyImagesForLocale(
        [row(engravingEs, rich(upload(localFigure)))],
        'es',
        siteUrl,
      ),
    }
    const entries = buildSitemapEntries({
      siteUrl,
      posts: [{ slug: engraving, images: [cover] }],
      locales,
      bodyImages,
    })
    expect(
      entries.find((e) => e.url.endsWith('/es/' + engravingEs + '/'))?.images,
    ).toEqual([siteUrl + cover, siteUrl + localFigure])
    expect(
      entries.find((e) => e.url.endsWith('/de/' + engravingDe + '/'))?.images,
    ).toEqual([siteUrl + cover])
    expect(
      entries.find((e) => e.url === siteUrl + '/' + engraving + '/')?.images,
    ).toEqual([siteUrl + cover, siteUrl + comparison])
  })

  it('keeps noindexed posts and translations absent even if enrichment has data', () => {
    const entries = buildSitemapEntries({
      siteUrl,
      posts: [{ slug: engraving, noindex: true, images: [cover] }],
      locales,
      bodyImages: {
        ['/' + engraving + '/']: [comparison],
        ['/es/' + engravingEs + '/']: [diagram],
      },
    })
    expect(
      entries.some(
        (entry) =>
          entry.url.includes(engraving) || entry.url.includes(engravingEs),
      ),
    ).toBe(false)
  })

  it('does not enrich restricted, noindexed, malformed, or missing-title rows', () => {
    const content = rich(upload(comparison))
    const rows = [
      row('members', content, { visibility: 'members' }),
      row('paid', content, { visibility: 'paid' }),
      row('unknown', content, { visibility: null }),
      row('noindex', content, { noindex: true }),
      row('untitled', content, { title: '' }),
      row('', content),
    ]
    expect(sitemapBodyImagesForLocale(rows, 'en', siteUrl)).toEqual({})
  })

  it('only uses the rendered body, filters URLs and ignores unpopulated ids', () => {
    const rows = [
      row(
        'rich',
        rich(
          upload(comparison + '/'),
          upload(siteUrl + comparison),
          upload('https://other.example' + lithograph),
          upload('/_next/image?url=' + diagram),
          upload(diagram + '?token=signed'),
          upload(media('bad&xml.png')),
          upload(media('not-image.pdf')),
          { type: 'upload', value: 123 },
        ),
        { legacyHTML: '<img src="' + diagram + '">' },
      ),
      row('legacy', null, {
        legacyHTML:
          '<img src="' +
          lithograph +
          '/"><img src="https://other.example/photo.jpg">',
      }),
    ]
    expect(sitemapBodyImagesForLocale(rows, 'en', siteUrl)).toEqual({
      '/rich/': [comparison],
      '/legacy/': [lithograph],
    })
  })
})
