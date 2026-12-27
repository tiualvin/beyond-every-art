import { describe, expect, it, vi } from 'vitest'

import { imagesIn } from '../../lib/mcp/body-review'
import { LOCALIZED_TOOLS, mcpTools } from '../../lib/mcp/tools'
import {
  localeState,
  localized,
  untranslatedBlocks,
} from '../../lib/mcp/translation-tools'
import { mcpRequest } from '../support/mcp-request'

const tool = (name: string) => {
  const found = mcpTools.find((candidate) => candidate.name === name)
  expect(found, name).toBeDefined()
  return found!
}

describe('locale on the article tools', () => {
  it('is offered by exactly the twelve tools that work in a language', () => {
    expect([...LOCALIZED_TOOLS].sort()).toEqual(
      [
        'convertLegacyArticle',
        'draftArticle',
        'editLegacyHtml',
        'listArticleVersions',
        'publishArticle',
        'readArticleMarkdown',
        'readArticleVersion',
        'readLegacyHtml',
        'setFAQBlock',
        'setKeyFactsBlock',
        'setTableBlock',
        'updateArticleMarkdown',
      ].sort(),
    )
    for (const name of LOCALIZED_TOOLS) {
      expect(tool(name).parameters, name).toHaveProperty('locale')
    }
    expect(tool('editorialStatus').parameters).toHaveProperty('locale')
    expect(tool('restoreArticleVersion').parameters).not.toHaveProperty(
      'locale',
    )
  })

  it('leaves a call without locale exactly as it was: same args, English', async () => {
    const handler = vi.fn(async () => ({
      content: [{ text: 'ok', type: 'text' as const }],
    }))
    const wrapped = localized({
      description: 'A tool that reads an article.',
      handler,
      name: 'example',
      parameters: {},
    })
    const req = { locale: undefined } as never as { locale?: string }
    await wrapped.handler({ id: '7', slug: 'blue' }, req as never, undefined)
    expect(handler).toHaveBeenCalledWith(
      { id: '7', slug: 'blue' },
      req,
      undefined,
    )
    expect(req.locale).toBe('en')
  })

  it('works in the language asked for, and refuses one that is not configured', async () => {
    const handler = vi.fn(async () => ({
      content: [{ text: 'ok', type: 'text' as const }],
    }))
    const wrapped = localized({
      description: 'A tool that reads an article.',
      handler,
      name: 'example',
      parameters: {},
    })
    const req = {} as { locale?: string }
    await wrapped.handler({ id: '7', locale: 'es' }, req as never, undefined)
    expect(req.locale).toBe('es')
    expect(handler).toHaveBeenCalledWith({ id: '7' }, req, undefined)
    await expect(
      wrapped.handler({ id: '7', locale: 'fr-FR' }, {} as never, undefined),
    ).rejects.toThrow(/Unknown locale/)
  })
})

describe('saveTranslation', () => {
  it('refuses English before reading or writing anything', async () => {
    const payload = new Proxy(
      {},
      {
        get: () => {
          throw new Error('touched the database')
        },
      },
    )
    await expect(
      tool('saveTranslation').handler(
        { id: '1', locale: 'en', title: 'x', markdown: 'y' },
        { payload } as never,
        undefined,
      ),
    ).rejects.toThrow(/never English/)
  })

  it('rolls back the draft when its media update fails', async () => {
    const { req, payload } = await mcpRequest({ id: 7, featuredImage: 12 })
    const db = {
      beginTransaction: vi.fn(async () => 'save-translation'),
      commitTransaction: vi.fn(),
      rollbackTransaction: vi.fn(),
      findOne: vi.fn(async () => null),
    }
    Object.assign(payload, { db })
    const mediaError = new Error('Could not save image alt text.')
    const transactionIds: unknown[] = []
    payload.update
      .mockImplementationOnce(async () => {
        transactionIds.push(req.transactionID)
        return { id: 7 }
      })
      .mockImplementationOnce(async () => {
        transactionIds.push(req.transactionID)
        throw mediaError
      })

    await expect(
      tool('saveTranslation').handler(
        {
          id: '7',
          locale: 'es',
          title: 'El estudio',
          markdown: 'Un borrador.',
          imageAlt: [{ mediaId: 12, alt: 'Pigmentos' }],
        },
        req,
        undefined,
      ),
    ).rejects.toThrow(mediaError)

    expect(transactionIds).toEqual(['save-translation', 'save-translation'])
    expect(db.rollbackTransaction).toHaveBeenCalledWith('save-translation')
    expect(db.commitTransaction).not.toHaveBeenCalled()
  })
})

const faq = (id: string, question: string) => ({
  type: 'block',
  version: 2,
  format: '',
  fields: {
    id,
    blockName: '',
    blockType: 'faq',
    heading: '',
    items: [{ id: `${id}q`, question, answer: null }],
  },
})
const embed = (id: string) => ({
  type: 'block',
  version: 2,
  format: '',
  fields: {
    id,
    blockName: '',
    blockType: 'embed',
    url: 'https://example.com/v',
  },
})
const body = (...children: unknown[]) =>
  ({ root: { type: 'root', children } }) as never

describe('reviewing translation writes', () => {
  it('distinguishes dropped translated modules from unused English modules without starting a transaction', async () => {
    const { req, payload } = await mcpRequest({ id: 7 })
    const english = {
      id: 7,
      content: body(faq('a', 'First?'), faq('b', 'Second?')),
      featuredImage: 12,
    }
    const translated = { id: 7, content: body(faq('c', 'Troisième ?')) }
    payload.findByID
      .mockResolvedValueOnce(english)
      .mockResolvedValueOnce(translated)
    const beginTransaction = vi.fn()
    Object.assign(payload, {
      db: { beginTransaction, findOne: vi.fn(async () => null) },
    })
    const result = (await tool('saveTranslation').handler(
      {
        id: '7',
        locale: 'fr',
        title: 'Essai',
        markdown: '<!-- block:faq:a -->',
        dryRun: true,
      },
      req,
      undefined,
    )) as { content: Array<{ text: string }> }
    expect(JSON.parse(result.content[0].text)).toMatchObject({
      dryRun: true,
      locale: 'fr',
      readers: 'unpublished',
      changedMetadata: ['title'],
      blocks: {
        copiedFromEnglish: [{ key: 'a' }],
        removed: [{ key: 'c' }],
        omittedFromEnglish: [{ key: 'b' }],
      },
      untranslatedBlocks: [{ key: 'a' }],
      imagesMissingAlt: ['12'],
    })
    expect(beginTransaction).not.toHaveBeenCalled()
    expect(payload.update).not.toHaveBeenCalled()
  })

  it('rejects unrelated image edits during review', async () => {
    const { req, payload } = await mcpRequest({ id: 7, featuredImage: 12 })
    await expect(
      tool('saveTranslation').handler(
        {
          id: '7',
          locale: 'fr',
          title: 'Essai',
          markdown: 'Un texte.',
          dryRun: true,
          imageAlt: [{ mediaId: 99, alt: 'Autre image' }],
        },
        req,
        undefined,
      ),
    ).rejects.toThrow(/not an image in this article/)
    expect(payload.update).not.toHaveBeenCalled()
  })
})

describe('what a translation may not go live with', () => {
  it('finds modules still holding the English they were copied with', () => {
    const english = body(
      faq('a', 'Is it toxic?'),
      faq('b', 'Is it permanent?'),
      embed('c'),
    )
    const translated = body(
      faq('a', '¿Es tóxico?'),
      faq('b', 'Is it permanent?'),
      embed('c'),
    )
    expect(untranslatedBlocks(translated, english)).toEqual([
      { key: 'b', blockType: 'faq' },
    ])
  })

  it('catches a translated module whose heading is still the English one', () => {
    const headed = (id: string, heading: string, question: string) => ({
      ...faq(id, question),
      fields: { ...faq(id, question).fields, heading },
    })
    const english = body(headed('a', 'Questions', 'Is it toxic?'))
    const translated = body(headed('a', 'Questions', '¿Es tóxico?'))
    expect(untranslatedBlocks(translated, english)).toEqual([
      { key: 'a', blockType: 'faq', fields: ['heading'] },
    ])
    const done = body(headed('a', 'Preguntas', '¿Es tóxico?'))
    expect(untranslatedBlocks(done, english)).toEqual([])
  })

  it('lists every image an article shows: cover, body and modules', () => {
    const content = {
      root: {
        children: [
          { type: 'upload', relationTo: 'media', value: 5 },
          {
            type: 'block',
            fields: {
              blockType: 'gallery',
              items: [{ image: { id: 6 } }, { image: 7 }],
            },
          },
        ],
      },
    }
    expect(imagesIn(content, 4).sort()).toEqual([4, 5, 6, 7])
  })
})

describe('translationStatus', () => {
  const now = new Date('2026-11-17T12:00:00Z')
  const live = {
    _status: 'published',
    publishedAt: '2026-01-01T00:00:00Z',
    slug: { en: 'blue', es: 'azul' },
    modifiedAt: { en: '2026-05-01T00:00:00Z' },
    translationStatus: { es: 'published' },
    translationPublishedAt: { es: '2026-03-01T00:00:00Z' },
    translatedFrom: { es: { englishModifiedAt: '2026-02-01T00:00:00Z' } },
  }

  it('reports a live translation, its address, and that English moved on', () => {
    expect(localeState(live, live, 'es', now)).toEqual({
      state: 'published',
      slug: 'azul',
      url: expect.stringMatching(/\/es\/azul\/$/),
      publishedAt: '2026-03-01T00:00:00Z',
      englishChangedSince: true,
    })
  })

  it('reports the refreshed draft rather than the stale unpublished row', () => {
    const unpublished = {
      ...live,
      translationStatus: { es: 'draft' },
    }
    const newest = {
      ...unpublished,
      slug: { en: 'blue', es: 'azul-revisado' },
      translatedFrom: { es: { englishModifiedAt: '2026-05-01T00:00:00Z' } },
    }
    expect(
      localeState(unpublished, { ...newest, slug: unpublished.slug }, 'es', now)
        .englishChangedSince,
    ).toBe(false)
    expect(localeState(unpublished, newest, 'es', now)).toEqual({
      state: 'draft',
      slug: 'azul-revisado',
      url: null,
      publishedAt: null,
      englishChangedSince: false,
    })
  })

  it('keeps the published and scheduled editions stale despite a fresh draft', () => {
    const newest = {
      ...live,
      slug: { en: 'blue', es: 'azul-revisado' },
      translatedFrom: { es: { englishModifiedAt: '2026-05-01T00:00:00Z' } },
    }
    expect(localeState(live, newest, 'es', now)).toMatchObject({
      state: 'published',
      slug: 'azul',
      url: expect.stringMatching(/\/es\/azul\/$/),
      englishChangedSince: true,
    })
    const scheduled = {
      ...live,
      translationPublishedAt: { es: '2026-12-01T00:00:00Z' },
    }
    expect(localeState(scheduled, newest, 'es', now)).toMatchObject({
      state: 'scheduled',
      slug: 'azul',
      url: null,
      publishedAt: '2026-12-01T00:00:00Z',
      englishChangedSince: true,
    })
  })

  it('does not borrow provenance from another edition when it is missing', () => {
    const unpublished = { ...live, translationStatus: { es: 'draft' } }
    const draftWithoutSource = { ...unpublished, translatedFrom: {} }
    expect(
      localeState(unpublished, draftWithoutSource, 'es', now),
    ).toMatchObject({
      state: 'draft',
      englishChangedSince: null,
    })
    const liveWithoutSource = { ...live, translatedFrom: {} }
    expect(localeState(liveWithoutSource, live, 'es', now)).toMatchObject({
      state: 'published',
      englishChangedSince: null,
    })
  })

  it('reports independent draft and live translations through the tool', async () => {
    const row = {
      ...live,
      id: 320,
      slug: { en: 'blue', es: 'azul', de: 'blau' },
      title: { en: 'Blue', es: 'Azul', de: 'Blau' },
      translationStatus: { es: 'published', de: 'draft' },
      translatedFrom: {
        es: { englishModifiedAt: '2026-02-01T00:00:00Z' },
        de: { englishModifiedAt: '2026-02-01T00:00:00Z' },
      },
    }
    const newest = {
      ...row,
      slug: { ...row.slug, de: 'blau-neu' },
      translatedFrom: {
        es: { englishModifiedAt: '2026-05-01T00:00:00Z' },
        de: { englishModifiedAt: '2026-05-01T00:00:00Z' },
      },
    }
    const find = vi
      .fn()
      .mockResolvedValueOnce({
        docs: [row],
        page: 1,
        totalPages: 1,
        totalDocs: 1,
      })
      .mockResolvedValueOnce({ docs: [newest] })
    const update = vi.fn()
    const result = await tool('translationStatus').handler(
      {},
      { payload: { find, update }, user: { id: 1 } } as never,
      undefined,
    )
    expect(JSON.parse(result.content[0].text)).toMatchObject({
      articles: [
        {
          id: 320,
          translations: {
            es: { state: 'published', slug: 'azul', englishChangedSince: true },
            de: {
              state: 'draft',
              slug: 'blau-neu',
              englishChangedSince: false,
            },
            fr: { state: 'missing', slug: null, englishChangedSince: null },
          },
        },
      ],
    })
    expect(find).toHaveBeenCalledTimes(2)
    expect(find.mock.calls[1]?.[0]).toMatchObject({
      draft: true,
      locale: 'all',
      where: { id: { in: [320] } },
    })
    expect(update).not.toHaveBeenCalled()
  })

  it('tells a draft from a missing translation', () => {
    const newest = {
      ...live,
      title: { en: 'Blue', de: 'Blau' },
      translationStatus: { de: 'draft' },
    }
    expect(localeState(live, newest, 'de', now).state).toBe('draft')
    expect(localeState(live, newest, 'id', now).state).toBe('missing')
  })
})

describe('saved but not out, per language', () => {
  it('is a draft saved after the last publish, in that language only', async () => {
    const { pendingIn } = await import('../../lib/content/editorial-status')
    const live = {
      modifiedAt: { en: '2026-05-01T00:00:00Z', es: '2026-06-01T00:00:00Z' },
    }
    const spanishDraft = { draftedAt: { es: '2026-07-01T00:00:00Z' } }
    expect(pendingIn(spanishDraft, live, 'es')).toBe(true)
    // A Spanish draft is not English work waiting.
    expect(pendingIn(spanishDraft, live, 'en')).toBe(false)
    // Published since the last draft: nothing pending.
    expect(
      pendingIn({ draftedAt: { en: '2026-04-01T00:00:00Z' } }, live, 'en'),
    ).toBe(false)
  })
})
