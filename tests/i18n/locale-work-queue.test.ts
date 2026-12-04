import type { Payload, TypedUser } from 'payload'
import { describe, expect, it, vi } from 'vitest'

import { postsRead, versionsOf } from '../../access/roles'
import { readLocaleWorkQueue } from '../../lib/i18n/locale-work-queue'

const initial = '2026-11-01T00:00:00.000Z'
const edit = '2026-11-02T00:00:00.000Z'
const now = new Date('2026-11-03T00:00:00.000Z')
const editor = { id: 1, role: 'editor', collection: 'users' } as TypedUser
const author = { id: 2, role: 'author', collection: 'users' } as TypedUser

function article(id = 1) {
  return {
    id,
    owners: [2],
    _status: 'published',
    publishedAt: initial,
    updatedAt: initial,
    modifiedAt: { en: initial, es: initial },
    title: { en: 'English title', es: 'Título' },
    slug: { en: 'english-title', es: 'titulo' },
    legacyHTML: { en: '<p>English body.</p>' },
    metaTitle: { en: 'SEO title' },
    translationStatus: { es: 'published' },
    translationPublishedAt: { es: initial },
    translatedFrom: {
      es: { version: String(id * 10), englishModifiedAt: initial },
    },
  }
}

type Post = Omit<ReturnType<typeof article>, 'translatedFrom'> &
  Record<string, unknown>

function canRead(
  access: Awaited<ReturnType<typeof postsRead>>,
  field: string,
  owners: number[],
) {
  if (typeof access === 'boolean') return access
  const constraint = access[field]
  return (
    !!constraint &&
    !Array.isArray(constraint) &&
    owners.includes(Number(constraint.equals))
  )
}

function version(id: number, post: Post) {
  return { id, parent: post.id, version: post }
}

function setup({
  live = [article()],
  draft = live,
  versions = live.map((post) => version(post.id * 10, post)),
  media = [],
}: {
  live?: Post[]
  draft?: Post[]
  versions?: ReturnType<typeof version>[]
  media?: Array<{ id: number; alt: Record<string, string> }>
} = {}) {
  const docsRead = async (
    { user, locale, overrideAccess }: Record<string, unknown>,
    history: boolean,
  ) => {
    if (overrideAccess !== false) throw new Error('Access was bypassed')
    const args = { req: { user, locale } } as never
    return history ? versionsOf(postsRead)(args) : postsRead(args)
  }
  const find = vi.fn(async (args) => {
    if (args.collection === 'media') {
      return { docs: media.filter(({ id }) => args.where.id.in.includes(id)) }
    }
    const access = await docsRead(args, false)
    const visible = (args.draft ? draft : live).filter(
      (post) =>
        canRead(access, 'owners', post.owners) &&
        (!args.where || args.where.id.in.includes(post.id)),
    )
    if (!args.limit) return { docs: visible }
    return {
      docs: visible.slice((args.page - 1) * args.limit, args.page * args.limit),
      hasNextPage: visible.length > args.page * args.limit,
    }
  })
  const findVersions = vi.fn(async (args) => {
    const access = await docsRead(args, true)
    return {
      docs: versions.filter(
        (entry) =>
          args.where.parent.in.includes(entry.parent) &&
          (!args.where.id || args.where.id.in.includes(entry.id)) &&
          entry.version._status === 'published' &&
          canRead(access, 'version.owners', entry.version.owners),
      ),
    }
  })
  const payload = {
    config: { routes: { admin: '/admin' } },
    find,
    findVersions,
  } as unknown as Payload
  const read = (
    options: Partial<Parameters<typeof readLocaleWorkQueue>[1]> = {},
  ) => readLocaleWorkQueue(payload, { user: editor, now, ...options })
  return { find, findVersions, read }
}

describe('Locale Work Queue', () => {
  it('detects an English SEO-only draft without flagging the live translation', async () => {
    const live = article()
    const { read } = setup({
      live: [live],
      draft: [
        {
          ...live,
          _status: 'draft',
          metaTitle: { en: 'New SEO title' },
          draftedAt: { en: edit },
        },
      ],
    })
    const { rows } = await read()
    expect(rows[0]).toMatchObject({
      postId: 1,
      locale: 'en',
      status: 'published',
      hasNewerDraft: true,
      reviewReasons: ['newer-draft'],
    })
    expect(rows[1]).toMatchObject({
      postId: 1,
      locale: 'es',
      status: 'published',
      hasNewerDraft: false,
      reviewReasons: [],
      changedFields: [],
      sourceRevision: { version: '10', englishModifiedAt: initial },
      currentEnglishRevision: { version: '10', englishModifiedAt: initial },
      adminUrl: '/admin/collections/posts/1?locale=es',
    })
    expect(rows[1].articleUrl).toMatch(/\/es\/titulo\/$/)
  })

  it('reports English body corrections when published, keeping the revision stable across translation publishes', async () => {
    const original = article()
    const live = {
      ...original,
      modifiedAt: { en: edit, es: initial },
      legacyHTML: { en: '<p>Corrected body.</p>' },
    }
    const { read } = setup({
      live: [live],
      versions: [version(12, live), version(11, live), version(10, original)],
    })
    const { rows } = await read({
      locale: 'es',
      status: 'published',
      reason: 'english-content-changed',
    })
    expect(rows).toHaveLength(1)
    expect(rows[0]).toMatchObject({
      changedFields: ['body'],
      reviewReasons: ['english-content-changed'],
      sourceRevision: { version: '10' },
      currentEnglishRevision: { version: '11', englishModifiedAt: edit },
    })
    expect((await read({ reason: 'english-seo-changed' })).rows).toEqual([])
  })

  it('uses the live translation’s source when a newer draft records a different one', async () => {
    const original = article()
    const live = {
      ...original,
      modifiedAt: { en: edit, es: initial },
      metaTitle: { en: 'Published SEO title' },
    }
    const { read } = setup({
      live: [live],
      draft: [
        {
          ...live,
          _status: 'draft',
          draftedAt: { es: edit },
          translatedFrom: { es: { version: '11', englishModifiedAt: edit } },
        },
      ],
      versions: [version(11, live), version(10, original)],
    })
    const { rows } = await read({ locale: 'es' })
    expect(rows[0]).toMatchObject({
      status: 'published',
      hasNewerDraft: true,
      changedFields: ['seoTitle'],
      sourceRevision: { version: '10' },
      reviewReasons: ['newer-draft', 'english-seo-changed'],
    })
  })

  it('reports a shared cover once and checks the assigned cover for each existing locale’s actual alt', async () => {
    const original = { ...article(), featuredImage: 20 }
    const live = {
      ...original,
      featuredImage: 21,
      title: { ...original.title, de: 'Titel' },
      translationStatus: { ...original.translationStatus, de: 'draft' },
    }
    const { read, find } = setup({
      live: [live],
      versions: [version(11, live), version(10, original)],
      media: [
        { id: 20, alt: { en: 'Old cover', es: 'Portada anterior' } },
        { id: 21, alt: { en: 'New cover', de: 'Neuer Umschlag', es: ' ' } },
      ],
    })
    const page1 = await read({ limit: 1 })
    expect(page1.coverChanges).toEqual([
      expect.objectContaining({ postId: 1, previousMediaId: 20, mediaId: 21 }),
    ])
    const page2 = await read({ page: 2, limit: 1 })
    expect(page2.coverChanges).toEqual([])
    expect(page2.rows[0]).toMatchObject({
      locale: 'es',
      reviewReasons: ['cover-alt-missing'],
      changedFields: [],
    })
    const missing = await read({ reason: 'cover-alt-missing' })
    expect(missing.rows.map(({ locale }) => locale)).toEqual(['es'])
    expect(missing.coverChanges).toHaveLength(1)
    const coverOnly = await read({ reason: 'cover-changed' })
    expect(coverOnly.rows).toHaveLength(1)
    expect(find).toHaveBeenCalledWith(
      expect.objectContaining({
        collection: 'media',
        fallbackLocale: false,
        locale: 'all',
        where: { id: { in: [21] } },
      }),
    )
  })

  it('marks absent, unretained and cross-post source versions unknown', async () => {
    const missing = { ...article(1), translatedFrom: {} }
    const pruned = {
      ...article(2),
      translatedFrom: { es: { version: '888', englishModifiedAt: initial } },
    }
    const unrelated = {
      ...article(3),
      translatedFrom: { es: { version: '20', englishModifiedAt: initial } },
    }
    const { read } = setup({ live: [missing, pruned, unrelated] })
    const { rows } = await read({ locale: 'es', reason: 'source-unknown' })
    expect(rows.map(({ postId }) => postId)).toEqual([1, 2, 3])
    expect(rows.every(({ changedFields }) => changedFields === null)).toBe(true)
    expect(rows[1].sourceRevision).toMatchObject({ version: '888' })
  })

  it('requires authentication and respects post ownership and version access independently', async () => {
    const own = article(1)
    const other = { ...article(2), owners: [3] }
    const noLongerAccessible = version(10, { ...own, owners: [3] })
    const { read, find, findVersions } = setup({
      live: [own, other],
      versions: [noLongerAccessible, version(20, other)],
    })
    await expect(read({ user: null })).rejects.toMatchObject({ status: 403 })
    expect(find).not.toHaveBeenCalled()
    const { rows } = await read({ user: author, locale: 'es' })
    expect(rows).toEqual([
      expect.objectContaining({ postId: 1, reviewReasons: ['source-unknown'] }),
    ])
    expect(findVersions).toHaveBeenCalledWith(
      expect.objectContaining({
        user: author,
        locale: 'all',
        overrideAccess: false,
        where: expect.objectContaining({ parent: { in: [1] } }),
      }),
    )
  })

  it('filters before slicing stable row pages and batches lookups across posts and locales', async () => {
    const posts = Array.from({ length: 60 }, (_, index) => ({
      ...article(index + 1),
      featuredImage: 21,
    }))
    const { read, find, findVersions } = setup({
      live: posts,
      media: [{ id: 21, alt: { en: 'Cover' } }],
    })
    const result = await read({
      locale: 'es',
      reason: 'cover-alt-missing',
      page: 6,
      limit: 10,
    })
    expect(result.hasNextPage).toBe(false)
    expect(result.rows.map(({ postId }) => postId)).toEqual([
      51, 52, 53, 54, 55, 56, 57, 58, 59, 60,
    ])
    expect(find).toHaveBeenCalledTimes(6)
    expect(findVersions).toHaveBeenCalledTimes(4)
    expect(findVersions.mock.calls[0][0].where.parent.in).toHaveLength(50)
  })
})
