import { renderToStaticMarkup } from 'react-dom/server'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { ArticleBody } from '@/app/(frontend)/components/body'
import { PRODUCT_BLOCK } from '@/blocks/schema'
import { Products } from '@/collections/Products'
import { inlineProfile, splitLexicalForAds } from '@/lib/ads/inline'
import { marketplaces, variants } from '@/lib/affiliates/catalog'
import { amazon } from '@/lib/affiliates/merchant'
import { resolveRecommendations } from '@/lib/affiliates/resolve'
import type { ArticleBody as Body, BodyNode } from '@/lib/content/body'
import { bodyToPlainText } from '@/lib/content/plain-text'
import { dictionaryFor } from '@/lib/i18n/dictionaries'
import { LOCALE_CODES } from '@/lib/i18n/locales'
import { collectBlockJsonLd } from '@/lib/seo/block-jsonld'
import { collectBodyImages } from '@/lib/seo/body-images'

const find = vi.hoisted(() => vi.fn())
vi.mock('@/lib/payload', () => ({ getPayloadClient: async () => ({ find }) }))

const book = {
  id: 5,
  asin: '012345678X',
  merchant: 'amazon',
  marketplace: 'US',
  category: 'art-books',
  title: 'A study',
  description: 'Original words',
  brand: 'An artist',
  active: true,
  approval: 'approved',
  notes: 'private',
}
function block(variant = 'reading', id = 'abc') {
  return {
    type: 'block',
    version: 2,
    fields: {
      id,
      blockType: PRODUCT_BLOCK,
      heading: 'An editorial choice',
      variant,
      commentary: 'Local words',
      items: [
        { product: 6 },
        { product: { id: 5, title: 'untrusted', href: 'https://bad.invalid' } },
        { product: 7 },
      ],
    },
  }
}
const post = (...children: BodyNode[]) => ({
  id: '2',
  slug: 'post',
  restricted: false,
  body: {
    kind: 'lexical',
    content: { root: { type: 'root', version: 1, children } },
  } as Body,
})
beforeEach(() => {
  vi.stubEnv('AFFILIATE_ENABLED', 'true')
  vi.stubEnv('AMAZON_ASSOCIATES_TAG', 'test-20')
  find.mockReset().mockResolvedValue({
    docs: [
      book,
      { ...book, id: 6, title: 'First' },
      { ...book, id: 7, active: false },
    ],
  })
})
afterEach(() => {
  vi.unstubAllEnvs()
})

describe('affiliate boundaries', () => {
  it('only accepts direct, valid US links', () => {
    expect(amazon.link(book.asin, 'US', 'bea-journal-20')).toBe(
      'https://www.amazon.com/dp/012345678X/ref=nosim?tag=bea-journal-20',
    )
    for (const tag of [
      undefined,
      '',
      'x',
      'a-21',
      '/bad-20',
      'x&v=a-20',
      'a-20\n',
      '-20',
      'x'.repeat(100) + '-20',
    ])
      expect(amazon.link(book.asin, 'US', tag)).toBeNull()
    for (const asin of [
      1234567890,
      'B00000000',
      'ABCDEFGHIJK',
      'abcd123456',
      '012345678/',
      '0123456789\n',
      null,
    ])
      expect(amazon.link(asin, 'US', 'bea-20')).toBeNull()
    for (const region of marketplaces.slice(1))
      expect(amazon.link(book.asin, region, 'bea-20')).toBeNull()
  })
  it('protects all catalog operations including history', () => {
    for (const op of [
      'read',
      'readVersions',
      'create',
      'update',
      'delete',
    ] as const) {
      const access = Products.access![op]!
      for (const role of ['author', null, 'editor', 'admin'])
        expect(
          access({ req: { user: role ? { id: 1, role } : null } } as never),
        ).toBe(role === 'editor' || role === 'admin')
    }
  })
  it('fails closed on public, author, teaser, and unconfigured reads', async () => {
    vi.stubEnv('AFFILIATE_ENABLED', undefined)
    const source = post(block())
    expect(
      (await resolveRecommendations(source, 'en', false)).recommendations,
    ).toBeUndefined()
    expect(
      (
        await resolveRecommendations(source, 'en', true, {
          id: 2,
          role: 'author',
        })
      ).recommendations,
    ).toBeUndefined()
    expect(
      (await resolveRecommendations(source, 'en', true)).recommendations,
    ).toBeUndefined()
    vi.stubEnv('AFFILIATE_ENABLED', 'true')
    expect(
      (
        await resolveRecommendations(
          { ...source, restricted: true },
          'en',
          false,
        )
      ).recommendations,
    ).toBeUndefined()
    expect(find).not.toHaveBeenCalled()
    vi.stubEnv('AMAZON_ASSOCIATES_TAG', undefined)
    expect(
      (await resolveRecommendations(source, 'en', false)).recommendations,
    ).toBeUndefined()
    vi.stubEnv('AFFILIATE_ENABLED', 'false')
    const result = await resolveRecommendations(source, 'en', true, {
      id: 8,
      role: 'editor',
    })
    expect(result.recommendations?.blocks.get('abc')?.offers[0].href).toBeNull()
    expect(find).toHaveBeenLastCalledWith(
      expect.objectContaining({
        overrideAccess: false,
        user: { id: 8, role: 'editor' },
      }),
    )
  })
  it('resolves once after cache and rechecks live status on every request', async () => {
    const cached = post(block(), block('materials', 'second'))
    const first = await resolveRecommendations(cached, 'es', false)
    expect(find).toHaveBeenCalledTimes(1)
    expect(find).toHaveBeenCalledWith(
      expect.objectContaining({
        locale: 'es',
        fallbackLocale: false,
        limit: 3,
      }),
    )
    for (const b of first.recommendations!.blocks.values()) {
      expect(b.offers.map((o) => o.id)).toEqual([6, 5])
      expect(b.offers[1]).not.toHaveProperty('notes')
    }
    find.mockResolvedValueOnce({ docs: [{ ...book, title: 'Correction' }] })
    const updated = await resolveRecommendations(cached, 'es', false)
    expect(
      [...updated.recommendations!.blocks.values()].map(
        (b) => b.offers[0].title,
      ),
    ).toEqual(['Correction', 'Correction'])
    for (const changes of [
      { active: false },
      { approval: 'draft' },
      { title: null },
      { description: '' },
      { marketplace: 'UK' },
      { asin: 'bad' },
      { merchant: 'other' },
    ]) {
      find.mockResolvedValueOnce({ docs: [{ ...book, ...changes }] })
      expect(
        (await resolveRecommendations(cached, 'es', false)).recommendations,
      ).toBeUndefined()
    }
  })
  it('leaves ordinary and legacy bodies alone and tolerates a failed catalog', async () => {
    const legacy = {
      ...post(),
      body: { kind: 'html', html: '<b>Original</b>' } as Body,
    }
    expect(await resolveRecommendations(legacy, 'en', false)).toBe(legacy)
    const ordinary = post({ type: 'paragraph' })
    expect(await resolveRecommendations(ordinary, 'en', false)).toBe(ordinary)
    expect(find).not.toHaveBeenCalled()
    find.mockRejectedValueOnce(new Error('catalog unavailable'))
    const result = await resolveRecommendations(
      post(block(), { type: 'paragraph' }),
      'en',
      false,
    )
    expect(result.body).toEqual(post({ type: 'paragraph' }).body)
  })
  it.each(variants)(
    'renders %s server-side in every edition, with no editorial metadata',
    async (variant) => {
      for (const locale of LOCALE_CODES) {
        const resolved = await resolveRecommendations(
          post(block(variant)),
          locale,
          false,
        )
        const html = renderToStaticMarkup(
          <ArticleBody
            body={resolved.body}
            locale={locale}
            recommendations={resolved.recommendations}
          />,
        )
        expect(html).toContain('recommendation--' + variant)
        expect(html).toMatch(/<section [^>]*data-nosnippet=/)
        expect(html).toContain('Local words')
        expect(html).toContain(
          'As an Amazon Associate I earn from qualifying purchases.',
        )
        const t = dictionaryFor(locale).blocks.affiliate
        expect(html).toContain(t.disclosure)
        expect(html).toContain('<span lang="en">As an Amazon Associate')
        expect(html.match(/As an Amazon Associate I earn/g)).toHaveLength(1)
        const visual = variant === 'shop' || variant === 'carousel'
        expect(html).toContain(visual ? t.shopNow : t.cta)
        expect(html.includes('button button--primary')).toBe(visual)
        if (variant === 'carousel') {
          expect(html).toContain(t.previous)
          expect(html).toContain(t.next)
          expect(html).toContain(t.position(1, 2))
          expect(html).toContain(t.show('First'))
          // Without a measured overflow, all links must be reachable.
          expect(html).not.toMatch(/aria-roledescription|inert=/)
        } else {
          expect(html).not.toContain('recommendation__controls')
        }
        expect(html).toContain(t.paid)
        expect(html.match(/data-affiliate-link/g)).toHaveLength(
          variant === 'single' || variant === 'shop' ? 1 : 2,
        )
        expect(html).toContain('sponsored nofollow noopener')
        expect(html).toContain('strict-origin-when-cross-origin')
        expect(html).not.toMatch(/noreferrer|bad.invalid|private|untrusted/)
        expect(bodyToPlainText(resolved.body)).toBe('')
        expect(collectBlockJsonLd(resolved.body)).toEqual([])
        expect(
          collectBodyImages(resolved.body, 'https://example.test'),
        ).toEqual([])
      }
    },
  )
  it('keeps one valid slide as an ordinary shop card and omits an empty carousel', async () => {
    for (const docs of [[book], []]) {
      find.mockResolvedValueOnce({ docs })
      const resolved = await resolveRecommendations(
        post(block('carousel')),
        'en',
        false,
      )
      const html = renderToStaticMarkup(
        <ArticleBody
          body={resolved.body}
          recommendations={resolved.recommendations}
        />,
      )
      expect(html).not.toMatch(
        /recommendation__track|recommendation__controls|aria-roledescription/,
      )
      expect(html.includes('Shop now')).toBe(docs.length === 1)
      expect(html.includes('(paid link)')).toBe(docs.length === 1)
      expect(html.includes('qualifying purchases.')).toBe(docs.length === 1)
      expect(html).not.toContain('<img')
    }
  })
  it('keeps a portrait cover whole in a responsive shop image', async () => {
    const image = {
      url: '/api/media/file/cover.jpg/',
      width: 560,
      height: 800,
      alt: 'Book cover',
    }
    find.mockResolvedValueOnce({ docs: [{ ...book, id: 6, image }] })
    const resolved = await resolveRecommendations(
      post(block('shop')),
      'en',
      false,
    )
    const html = renderToStaticMarkup(
      <ArticleBody
        body={resolved.body}
        recommendations={resolved.recommendations}
      />,
    )
    expect(html).toContain('alt="Book cover"')
    expect(html).toContain('data-portrait=""')
    expect(html).toContain(
      'sizes="(max-width: 38rem) calc(100vw - 3rem), 288px"',
    )
  })
  it('reserves image space for BEA media and ignores unknown or merchant sources', async () => {
    const image = {
      url: '/api/media/file/study.jpg/',
      width: 560,
      height: 800,
      alt: 'Blue and orange paper',
    }
    const paragraph = {
      type: 'paragraph',
      children: [
        { type: 'text', text: 'Only these words belong in the excerpt.' },
      ],
    }
    for (const [input, visible] of [
      [image, true],
      [{ ...image, height: null }, false],
      [{ ...image, url: 'https://merchant.example/photo.jpg' }, false],
      [12, false],
    ] as const) {
      find.mockResolvedValueOnce({ docs: [{ ...book, image: input }] })
      const resolved = await resolveRecommendations(
        post(paragraph, block()),
        'en',
        false,
      )
      const html = renderToStaticMarkup(
        <ArticleBody
          body={resolved.body}
          recommendations={resolved.recommendations}
        />,
      )
      expect(html).toContain('A study')
      expect(html).not.toContain('merchant.example')
      expect(html.includes('<img')).toBe(visible)
      if (visible) {
        expect(html).toContain('alt="Blue and orange paper"')
        expect(html).toContain('width="560"')
        expect(html).toContain('height="800"')
        expect(html).toContain('sizes="(max-width: 35rem) 72px, 104px"')
      }
      expect(bodyToPlainText(resolved.body)).toBe(
        'Only these words belong in the excerpt.',
      )
      expect(collectBodyImages(resolved.body, 'https://example.test')).toEqual(
        [],
      )
    }
  })
  it.each(variants)(
    'never splits beside %s or counts its commercial words',
    (variant) => {
      const p = {
        type: 'paragraph',
        children: [{ type: 'text', text: 'word '.repeat(200) }],
      }
      const recommendation = { ...block(variant), text: 'ad '.repeat(900) }
      const blank = { type: 'paragraph', children: [] }
      const root = {
        root: {
          children: [p, p, blank, recommendation, blank, p, p, p, p, p, p],
        },
      }
      expect(inlineProfile({ kind: 'lexical', content: root }).words).toBe(1600)
      for (const mode of [
        'reading',
        'control',
        'cap',
        'short',
        'sections',
      ] as const) {
        const parts = splitLexicalForAds(root, false, mode)
        for (const part of parts) {
          const visible = part.root.children!.filter((node) => node !== blank)
          expect(visible[0]).not.toBe(recommendation)
          expect(visible.at(-1)).not.toBe(recommendation)
        }
      }
    },
  )
})
