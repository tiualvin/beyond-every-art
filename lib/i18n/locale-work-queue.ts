import { Forbidden, type Payload, type TypedUser } from 'payload'

import { pendingIn } from '../content/editorial-status'
import { isScheduled } from '../content/schedule'
import { absoluteUrl, localePostPath } from '../seo/site'
import { diffEnglishFields, type LocaleWorkField } from './locale-work-diff'
import { DEFAULT_LOCALE, LOCALE_CODES, type Locale } from './locales'
import { inLocale } from './publishing'

export const LOCALE_WORK_STATUSES = [
  'published',
  'scheduled',
  'draft',
  'missing',
] as const

export const LOCALE_WORK_REASONS = [
  'newer-draft',
  'missing-translation',
  'source-unknown',
  'english-content-changed',
  'english-seo-changed',
  'shared-media-changed',
  'cover-changed',
  'cover-alt-missing',
  'cover-unavailable',
] as const

type Status = (typeof LOCALE_WORK_STATUSES)[number]
type Reason = (typeof LOCALE_WORK_REASONS)[number]

export const LOCALE_WORK_REASON_LABELS: Record<Reason, string> = {
  'newer-draft': 'Newer unpublished draft',
  'missing-translation': 'Translation missing',
  'source-unknown': 'Source unknown',
  'english-content-changed': 'Published English content changed',
  'english-seo-changed': 'Published English SEO changed',
  'shared-media-changed': 'Shared media references changed',
  'cover-changed': 'Shared cover changed',
  'cover-alt-missing': 'Cover alt text missing in this locale',
  'cover-unavailable': 'Assigned cover unavailable',
}

type ID = string | number
type Fields = Record<string, unknown>

type Post = Fields & {
  id: ID
  draftedAt?: Fields | null
  modifiedAt?: Fields | null
}

type Version = {
  id: ID
  parent: ID
  version: Fields
}

type Revision = {
  version: string | null
  englishModifiedAt: string | null
}

export type LocaleWorkRow = {
  postId: ID
  locale: Locale
  title: string
  status: Status
  hasNewerDraft: boolean
  sourceRevision: Revision | null
  currentEnglishRevision: Revision | null
  changedFields: LocaleWorkField[] | null
  reviewReasons: Reason[]
  articleUrl: string | null
  adminUrl: string
}

type CoverChange = {
  postId: ID
  title: string
  adminUrl: string
  previousMediaId: ID | null
  mediaId: ID | null
}

type QueueOptions = {
  user?: TypedUser | null
  locale?: Locale
  status?: Status
  reason?: Reason
  page?: number
  limit?: number
  now?: Date
}

const BATCH_SIZE = 50
const DIFF_SELECT = {
  title: true,
  content: true,
  legacyHTML: true,
  excerpt: true,
  metaTitle: true,
  metaDescription: true,
} as const

const EDITION_SELECT = {
  title: true,
  slug: true,
  _status: true,
  featuredImage: true,
  publishedAt: true,
  translationStatus: true,
  translationPublishedAt: true,
  translatedFrom: true,
  updatedAt: true,
  modifiedAt: true,
  draftedAt: true,
} as const

function nonEmptyText(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value : null
}

function iso(value: unknown): string | null {
  const time =
    value instanceof Date
      ? value.getTime()
      : Date.parse(nonEmptyText(value) ?? '')
  return Number.isFinite(time) ? new Date(time).toISOString() : null
}

function mediaId(post: Fields | undefined): ID | null {
  const value = post?.featuredImage
  return typeof value === 'number' || typeof value === 'string' ? value : null
}

function englishModifiedAt(post: Fields): string | null {
  return iso(inLocale(post.modifiedAt, DEFAULT_LOCALE))
}

function recordedSource(post: Fields, locale: Locale): Revision | null {
  const source = inLocale(post.translatedFrom, locale) as Fields | undefined
  const version = nonEmptyText(source?.version)
  const modified = iso(source?.englishModifiedAt)
  return version || modified ? { version, englishModifiedAt: modified } : null
}

function localeStatus(
  live: Post,
  newest: Fields,
  locale: Locale,
  now: Date,
): Status {
  const englishPublished = live._status === 'published'
  const englishScheduled = isScheduled(live._status, iso(live.publishedAt), now)
  if (locale === DEFAULT_LOCALE) {
    return englishPublished
      ? englishScheduled
        ? 'scheduled'
        : 'published'
      : 'draft'
  }

  if (
    englishPublished &&
    inLocale(live.translationStatus, locale) === 'published'
  ) {
    const publishedAt = iso(inLocale(live.translationPublishedAt, locale))
    return englishScheduled ||
      !publishedAt ||
      isScheduled('published', publishedAt, now)
      ? 'scheduled'
      : 'published'
  }
  const hasEdition = [live, newest].some(
    (doc) =>
      nonEmptyText(inLocale(doc.title, locale)) ||
      ['draft', 'published'].includes(
        String(inLocale(doc.translationStatus, locale)),
      ),
  )
  return hasEdition ? 'draft' : 'missing'
}

function sourceChanges(
  live: Post,
  current: Revision | null,
  source: Revision | null,
  sourcesById: Map<string, Version>,
): LocaleWorkField[] | null {
  if (!current || !source?.version) return null
  const entry = sourcesById.get(source.version)
  if (!entry || String(entry.parent) !== String(live.id)) return null
  const sourceDate = englishModifiedAt(entry.version)
  // A legacy reference can name an existing snapshot with no English stamp.
  // If both stamps exist they must agree or the reference is ambiguous.
  if (
    sourceDate &&
    source.englishModifiedAt &&
    sourceDate !== source.englishModifiedAt
  )
    return null
  return diffEnglishFields(entry.version, live)
}

/**
 * The most recent retained published assignment different from today's. A
 * run of versions for the same assignment is one cover, even when multiple
 * languages were published. An in-place cover update can preserve all dates.
 */
function coverChange(
  live: Post,
  history: Version[],
  adminUrl: string,
): CoverChange | null {
  if (live._status !== 'published') return null
  const current = mediaId(live)
  const previous = history.find(
    ({ version }) => String(mediaId(version)) !== String(current),
  )
  if (!previous) return null
  return {
    postId: live.id,
    title:
      nonEmptyText(inLocale(live.title, DEFAULT_LOCALE)) ?? String(live.id),
    adminUrl: `${adminUrl}?locale=${DEFAULT_LOCALE}`,
    previousMediaId: mediaId(previous.version),
    mediaId: current,
  }
}

async function readBatch(
  payload: Payload,
  livePosts: Post[],
  access: {
    overrideAccess: false
    user: TypedUser
    depth: 0
    fallbackLocale: false
    locale: 'all'
  },
) {
  const ids = livePosts.map(({ id }) => id)
  const [draftResult, historyResult] = await Promise.all([
    payload.find({
      ...access,
      collection: 'posts',
      draft: true,
      pagination: false,
      select: EDITION_SELECT,
      where: { id: { in: ids } },
    }),
    payload.findVersions({
      ...access,
      collection: 'posts',
      pagination: false,
      limit: 0,
      select: {
        parent: true,
        version: { featuredImage: true, modifiedAt: true },
      },
      sort: ['-createdAt', '-id'],
      where: {
        parent: { in: ids },
        'version._status': { equals: 'published' },
      },
    }),
  ])

  const newestById = new Map(
    (draftResult.docs as unknown as Post[]).map((post) => [
      String(post.id),
      post,
    ]),
  )
  const historyByPost = new Map<string, Version[]>()
  const sourceIds: ID[] = []
  const referencesByPost = new Map(
    livePosts.map((post) => [
      String(post.id),
      new Set(
        [post, newestById.get(String(post.id)) ?? post].flatMap((edition) =>
          LOCALE_CODES.map(
            (locale) => recordedSource(edition, locale)?.version,
          ),
        ),
      ),
    ]),
  )

  // Find by the retained IDs in each post's authorized published history.
  // A broken or cross-post source reference cannot select another document.
  for (const entry of historyResult.docs as unknown as Version[]) {
    const key = String(entry.parent)
    const history = historyByPost.get(key)
    if (history) history.push(entry)
    else historyByPost.set(key, [entry])
    if (referencesByPost.get(key)?.has(String(entry.id)))
      sourceIds.push(entry.id)
  }

  const mediaIds = [
    ...new Set(
      livePosts
        .map((post) =>
          mediaId(
            post._status === 'published'
              ? post
              : (newestById.get(String(post.id)) ?? post),
          ),
        )
        .filter((id): id is ID => id !== null),
    ),
  ]
  const [sourceResult, mediaResult] = await Promise.all([
    sourceIds.length
      ? payload.findVersions({
          ...access,
          collection: 'posts',
          pagination: false,
          limit: 0,
          select: {
            parent: true,
            version: { ...DIFF_SELECT, modifiedAt: true },
          },
          where: {
            id: { in: sourceIds },
            parent: { in: ids },
            'version._status': { equals: 'published' },
          },
        })
      : null,
    mediaIds.length
      ? payload.find({
          ...access,
          collection: 'media',
          pagination: false,
          select: { alt: true },
          where: { id: { in: mediaIds } },
        })
      : null,
  ])

  return {
    newestById,
    historyByPost,
    sourcesById: new Map(
      ((sourceResult?.docs ?? []) as unknown as Version[]).map((entry) => [
        String(entry.id),
        entry,
      ]),
    ),
    mediaById: new Map(
      (mediaResult?.docs ?? []).map((doc) => [String(doc.id), doc]),
    ),
  }
}

/**
 * Shared Payload/MCP read model. Each batch applies normal post, version and
 * media access in their Local API operations. Filter before slicing rows so
 * review filters can find work beyond the first page of articles.
 */
export async function readLocaleWorkQueue(
  payload: Payload,
  {
    user,
    locale,
    status,
    reason,
    page = 1,
    limit = 25,
    now = new Date(),
  }: QueueOptions,
): Promise<{
  rows: LocaleWorkRow[]
  coverChanges: CoverChange[]
  page: number
  limit: number
  hasNextPage: boolean
}> {
  if (!user) throw new Forbidden()
  const access = {
    overrideAccess: false,
    user,
    depth: 0,
    fallbackLocale: false,
    locale: 'all',
  } as const
  const locales = locale ? [locale] : LOCALE_CODES
  const rows: LocaleWorkRow[] = []
  const coverChanges: CoverChange[] = []
  let skip = (page - 1) * limit

  for (let articlePage = 1; ; articlePage++) {
    const result = await payload.find({
      ...access,
      collection: 'posts',
      draft: false,
      limit: BATCH_SIZE,
      page: articlePage,
      select: { ...EDITION_SELECT, ...DIFF_SELECT },
      sort: ['-publishedAt', 'id'],
    })
    if (!result.docs.length) break
    const posts = result.docs as unknown as Post[]
    const batch = await readBatch(payload, posts, access)

    for (const live of posts) {
      const key = String(live.id)
      const newest = batch.newestById.get(key) ?? live
      const history = batch.historyByPost.get(key) ?? []
      const modified = englishModifiedAt(live)
      // Translation publishes can make new storage versions without changing
      // English. Use the earliest retained snapshot with this English stamp.
      let publishedVersion: Version | undefined
      if (modified) {
        for (const entry of history) {
          if (englishModifiedAt(entry.version) === modified)
            publishedVersion = entry
        }
      }
      const current =
        live._status === 'published'
          ? {
              version: publishedVersion ? String(publishedVersion.id) : null,
              englishModifiedAt: modified,
            }
          : null
      const adminUrl = `${payload.config.routes.admin}/collections/posts/${encodeURIComponent(key)}`
      const cover = coverChange(live, history, adminUrl)
      const assigned = mediaId(current ? live : newest)
      const media =
        assigned === null ? undefined : batch.mediaById.get(String(assigned))
      let firstEligible = true
      let firstMatch = true

      for (const code of locales) {
        const editionStatus = localeStatus(live, newest, code, now)
        if (status && editionStatus !== status) continue

        const published =
          editionStatus === 'published' || editionStatus === 'scheduled'
        const edition = published ? live : newest
        const reviewReasons: Reason[] = []
        const hasNewerDraft = pendingIn(newest, live, code)
        const translated =
          code !== DEFAULT_LOCALE && editionStatus !== 'missing'
        const source = translated ? recordedSource(edition, code) : null
        const changed = translated
          ? sourceChanges(live, current, source, batch.sourcesById)
          : null

        if (hasNewerDraft) reviewReasons.push('newer-draft')
        if (code !== DEFAULT_LOCALE && editionStatus === 'missing' && current)
          reviewReasons.push('missing-translation')
        if (translated && !changed) reviewReasons.push('source-unknown')
        if (
          changed?.some(
            (field) =>
              field !== 'seoTitle' &&
              field !== 'metaDescription' &&
              field !== 'sharedMedia',
          )
        )
          reviewReasons.push('english-content-changed')
        if (
          changed?.some(
            (field) => field === 'seoTitle' || field === 'metaDescription',
          )
        )
          reviewReasons.push('english-seo-changed')
        if (changed?.includes('sharedMedia'))
          reviewReasons.push('shared-media-changed')
        if (cover && firstEligible) reviewReasons.push('cover-changed')
        if (assigned !== null && editionStatus !== 'missing') {
          if (!media) reviewReasons.push('cover-unavailable')
          else if (!nonEmptyText(inLocale(media.alt, code)))
            reviewReasons.push('cover-alt-missing')
        }

        firstEligible = false
        if (reason && !reviewReasons.includes(reason)) continue
        if (skip > 0) {
          skip--
          firstMatch = false
          continue
        }
        if (rows.length === limit)
          return { rows, coverChanges, page, limit, hasNextPage: true }
        if (cover && firstMatch) coverChanges.push(cover)
        firstMatch = false

        const slug = nonEmptyText(inLocale(live.slug, code))
        rows.push({
          postId: live.id,
          locale: code,
          title:
            nonEmptyText(inLocale(edition.title, code)) ??
            nonEmptyText(inLocale(live.title, DEFAULT_LOCALE)) ??
            nonEmptyText(inLocale(newest.title, DEFAULT_LOCALE)) ??
            key,
          status: editionStatus,
          hasNewerDraft,
          sourceRevision: source,
          currentEnglishRevision: current,
          changedFields: changed,
          reviewReasons,
          articleUrl:
            editionStatus === 'published' && slug
              ? absoluteUrl(localePostPath(slug, code))
              : null,
          adminUrl: `${adminUrl}?locale=${code}`,
        })
      }
    }
    if (!result.hasNextPage) break
  }

  return { rows, coverChanges, page, limit, hasNextPage: false }
}
