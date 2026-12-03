import type { PayloadRequest, Where } from 'payload'
import { z } from 'zod'

import { isScheduled, live, publishedStatus } from '../content/schedule'
import { DEFAULT_LOCALE, LOCALE_CODES, type Locale } from '../i18n/locales'
import { absoluteUrl, localePostPath } from '../seo/site'

const statuses = ['live', 'scheduled', 'draft'] as const
type Status = (typeof statuses)[number]

const parameters = {
  status: z.enum([...statuses, 'all']).default('all'),
  limit: z.number().int().min(1).max(100).default(20),
  page: z.number().int().min(1).max(Number.MAX_SAFE_INTEGER).default(1),
  locale: z.enum(LOCALE_CODES).default(DEFAULT_LOCALE),
  sort: z
    .enum(['asc', 'desc'])
    .default('desc')
    .describe('Publication-date order within each status.'),
}

const inputSchema = z.object(parameters)
const select = {
  _status: true,
  excerpt: true,
  featuredImage: true,
  publishedAt: true,
  slug: true,
  title: true,
  translationStatus: true,
  translationPublishedAt: true,
} as const
type ID = number | string
type Post = {
  id: ID
  _status?: string
  excerpt?: string | null
  featuredImage?: ID | null
  publishedAt?: string | null
  slug?: string | null
  title?: string | null
  translationStatus?: string
  translationPublishedAt?: string | null
}

function publication(
  post: Post,
  locale: Locale,
  now: Date,
): {
  status: Status
  publicationDate: string | null
} {
  if (locale === DEFAULT_LOCALE) {
    return {
      status:
        post._status !== 'published'
          ? 'draft'
          : isScheduled(post._status, post.publishedAt, now)
            ? 'scheduled'
            : 'live',
      publicationDate: post.publishedAt ?? null,
    }
  }

  const translatedDate = post.translationPublishedAt ?? null
  if (
    post._status !== 'published' ||
    post.translationStatus !== 'published' ||
    !translatedDate
  ) {
    return { status: 'draft', publicationDate: translatedDate }
  }

  // Both editions must be due before the translation has a public URL.
  const publicationDate = [post.publishedAt, translatedDate]
    .filter((date): date is string => Boolean(date))
    .sort((a, b) => Date.parse(b) - Date.parse(a))[0]
  return {
    status: isScheduled('published', publicationDate, now)
      ? 'scheduled'
      : 'live',
    publicationDate,
  }
}

function compareDates(
  left: string | null,
  right: string | null,
  direction: 'asc' | 'desc',
) {
  if (!left || !right) return Number(Boolean(right)) - Number(Boolean(left))
  const difference = Date.parse(left) - Date.parse(right)
  return direction === 'asc' ? difference : -difference
}

export const getMissingFeaturedImages = {
  name: 'getMissingFeaturedImages',
  description:
    'Read the featured image backlog for articles. Filter by live, scheduled, draft or all, ' +
    'and by edition. Lists live articles first, with publication-date sorting within each status.',
  annotations: {
    readOnlyHint: true,
    openWorldHint: false,
    destructiveHint: false,
  },
  parameters,
  handler: async (args: Record<string, unknown>, req: PayloadRequest) => {
    if (!req.user)
      throw new Error('An authenticated MCP credential is required.')
    const { limit, locale, page, sort, status } = inputSchema.parse(args)
    const now = new Date()
    const where: Where = { featuredImage: { exists: false } }
    if (status === 'live') where.and = [live(now)]
    if (status === 'scheduled') {
      where.and = [publishedStatus]
      if (locale === DEFAULT_LOCALE)
        where.and.push({ publishedAt: { greater_than: now.toISOString() } })
    }

    const read = {
      collection: 'posts' as const,
      depth: 0,
      fallbackLocale: false as const,
      locale,
      overrideAccess: false,
      req,
      select,
      user: req.user,
    }

    // Stream the small projection in ID order. Status/date ordering is applied
    // after the two edition dates and any draft-only text have been resolved.
    const entries = []
    let afterId: ID | undefined
    for (;;) {
      const result = await req.payload.find({
        ...read,
        draft: false,
        limit: 100,
        pagination: false,
        sort: 'id',
        where:
          afterId === undefined
            ? where
            : { and: [where, { id: { greater_than: afterId } }] },
      })
      const posts = result.docs as unknown as Post[]
      if (!posts.length) break

      const drafts = posts.filter(
        (post) => publication(post, locale, now).status === 'draft',
      )
      const working = new Map<ID, Post>()
      if (drafts.length && (status === 'all' || status === 'draft')) {
        const { docs } = await req.payload.find({
          ...read,
          draft: true,
          limit: drafts.length,
          pagination: false,
          where: { id: { in: drafts.map((post) => post.id) } },
        })
        for (const doc of docs as unknown as Post[]) working.set(doc.id, doc)
      }

      for (const post of posts) {
        const edition = publication(post, locale, now)
        if (status !== 'all' && status !== edition.status) continue
        const article = working.get(post.id) ?? post
        if (article.featuredImage != null || !article.title) continue

        entries.push({
          id: article.id,
          title: article.title,
          slug: article.slug ?? null,
          excerpt: article.excerpt ?? null,
          status: edition.status,
          publicationDate:
            edition.status === 'draft'
              ? ((locale === DEFAULT_LOCALE
                  ? article.publishedAt
                  : article.translationPublishedAt) ?? null)
              : edition.publicationDate,
          url: article.slug
            ? absoluteUrl(localePostPath(article.slug, locale))
            : null,
          hasFeaturedImage: false,
        })
      }
      if (posts.length < 100) break
      afterId = posts[posts.length - 1].id
    }

    entries.sort(
      (a, b) =>
        statuses.indexOf(a.status) - statuses.indexOf(b.status) ||
        compareDates(a.publicationDate, b.publicationDate, sort) ||
        String(a.id).localeCompare(String(b.id), 'en', { numeric: true }),
    )
    const offset = (page - 1) * limit
    return {
      content: [
        {
          type: 'text' as const,
          text: JSON.stringify(
            {
              locale,
              page,
              limit,
              totalRemaining: entries.length,
              totalPages: Math.ceil(entries.length / limit),
              articles: entries.slice(offset, offset + limit),
            },
            null,
            2,
          ),
        },
      ],
    }
  },
}
