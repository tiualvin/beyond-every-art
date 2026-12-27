import type { MetadataRoute } from 'next'

import { productEntries } from '@/lib/app-pages/notices'
import { gleam } from '@/lib/app-pages/gleam'
import { cachedRead, CONTENT_TAGS } from '@/lib/cache/content'
import { toMediaImage } from '@/lib/content/media'
import { live, liveIn } from '@/lib/content/schedule'
import { getLocaleIndex } from '@/lib/i18n/locale-index'
import { DEFAULT_LOCALE, LOCALE_CODES, type Locale } from '@/lib/i18n/locales'
import { getPayloadClient } from '@/lib/payload'
import { getSiteUrl } from '@/lib/seo/site'
import { sitemapBodyImagesForLocale } from '@/lib/seo/sitemap-body-images'
import {
  buildSitemapEntries,
  listableTags,
  type SitemapDoc,
  type SitemapBodyImages,
} from '@/lib/seo/sitemap'

// Rendered per request so canonical URLs, feeds and JSON-LD come from the
// running container's environment rather than the build's; the database reads
// behind it are cached and purged on publish (lib/cache/content.ts).
export const dynamic = 'force-dynamic'

type PublishedDoc = {
  slug?: string
  updatedAt?: string
  /**
   * Posts only: when the English article last changed. `updatedAt` moves on a
   * publish in any language, so it would date an English URL by its Spanish
   * translation; the migration seeded this from it, so values are unchanged.
   */
  modifiedAt?: string
  publishedAt?: string
  /** Posts and Pages only; the archives have no such field to select. */
  noindex?: boolean
  /** Posts and Pages: the image that opens the document. */
  featuredImage?: unknown
  /** Apps: the same thing under the name that collection gives it. */
  heroImage?: unknown
}

/** Tag rows keep their id, which `toDocs` drops and the count below needs. */
type TagDoc = PublishedDoc & { id: string | number }

/**
 * A document's featured image as a one-entry image list.
 *
 * `toMediaImage` is the normalizer the templates use, so the URL listed is the
 * one the page actually loads — trailing slash dropped, and a relationship left
 * as a bare id (a query run at `depth: 0`) correctly yielding nothing. An app
 * carries its hero under `heroImage`, which is why both are read.
 */
function featuredImageUrls(doc: PublishedDoc): string[] {
  const image = toMediaImage(doc.featuredImage ?? doc.heroImage)
  return image ? [image.url] : []
}

function toDocs(docs: PublishedDoc[]): SitemapDoc[] {
  return docs
    .filter((doc): doc is PublishedDoc & { slug: string } => Boolean(doc.slug))
    .map((doc) => ({
      slug: doc.slug,
      updatedAt: doc.modifiedAt ?? doc.updatedAt ?? null,
      publishedAt: doc.publishedAt ?? null,
      noindex: doc.noindex ?? false,
      images: featuredImageUrls(doc),
    }))
}

/**
 * Every indexable slug, cached and purged with the content it lists.
 *
 * Only the URLs are cached, not the sitemap itself: the origin they hang off
 * comes from the running container's environment, which cutover changes
 * without a rebuild.
 */
const readSlugs = cachedRead(
  'sitemap-slugs',
  async () => {
    const payload = await getPayloadClient()
    const [posts, pages, tags, authors, apps] = await Promise.all([
      payload.find({
        collection: 'posts',
        overrideAccess: true,
        // One level, so the featured image arrives as a media record with a
        // URL rather than an id. Without it `toMediaImage` has nothing to
        // resolve and every post would be listed with no image at all.
        depth: 1,
        pagination: false,
        limit: 0,
        // Restricted posts have real, indexable URLs that serve a teaser, so
        // they are listed like any other published post. A *scheduled* one is
        // not: `live()` withholds it until its date arrives, and offering a
        // crawler a URL that 404s is worse than offering it late.
        where: live(),
        // `noindex` is selected rather than filtered on in the query: the
        // column is null for every document written before the field existed,
        // and a `not_equals: true` filter would have to be trusted to treat
        // null as "not true" identically in every adapter. The exclusion is
        // decided in `buildSitemapEntries`, where it is unit tested.
        select: {
          slug: true,
          updatedAt: true,
          modifiedAt: true,
          publishedAt: true,
          noindex: true,
          featuredImage: true,
        },
      }),
      payload.find({
        collection: 'pages',
        overrideAccess: true,
        depth: 1,
        pagination: false,
        limit: 0,
        where: { _status: { equals: 'published' } },
        select: {
          slug: true,
          updatedAt: true,
          publishedAt: true,
          noindex: true,
          featuredImage: true,
        },
      }),
      payload.find({
        collection: 'tags',
        overrideAccess: true,
        depth: 0,
        pagination: false,
        limit: 0,
        select: { slug: true, updatedAt: true },
      }),
      payload.find({
        collection: 'authors',
        overrideAccess: true,
        depth: 0,
        pagination: false,
        limit: 0,
        select: { slug: true, updatedAt: true },
      }),
      payload.find({
        collection: 'apps',
        overrideAccess: true,
        depth: 1,
        pagination: false,
        limit: 0,
        where: { _status: { equals: 'published' } },
        select: { slug: true, updatedAt: true, heroImage: true },
      }),
    ])

    // Only tags with published posts behind them. Counted per tag rather than
    // read off the posts, which is what `readTagsWithCounts` does for the topic
    // chips — the same question, already answered correctly against this data
    // in production, so this does not rest on assumptions about what a
    // relationship `select` returns. It is one query per tag, on a read that is
    // cached and purged on publish. See `listableTags` for the rule and why it
    // refuses to empty the section.
    const tagDocs = tags.docs as TagDoc[]
    const counted = await Promise.all(
      tagDocs.map(async (tag) => ({
        tag,
        publishedPosts: (
          await payload.count({
            collection: 'posts',
            overrideAccess: true,
            where: {
              and: [{ tags: { in: [tag.id] } }, live()],
            },
          })
        ).totalDocs,
      })),
    )
    const listedTags = listableTags(counted)

    return {
      posts: toDocs(posts.docs as PublishedDoc[]),
      pages: toDocs(pages.docs as PublishedDoc[]),
      tags: toDocs(listedTags),
      authors: toDocs(authors.docs as PublishedDoc[]),
      apps: toDocs(apps.docs as PublishedDoc[]),
    }
  },
  [
    CONTENT_TAGS.posts,
    CONTENT_TAGS.pages,
    CONTENT_TAGS.tags,
    CONTENT_TAGS.authors,
    CONTENT_TAGS.apps,
  ],
)

/**
 * Independently cached optional enrichment, not part of the shared locale
 * index or the URL list. One batch read per active locale, no N+1 fetches.
 * A failed read must never remove the existing URLs or their covers.
 */
const readBodyImages = cachedRead(
  'sitemap-body-images',
  async (locale: Locale, siteUrl: string): Promise<SitemapBodyImages> => {
    const payload = await getPayloadClient()
    const posts = await payload.find({
      collection: 'posts',
      overrideAccess: true,
      draft: false,
      locale,
      fallbackLocale: false,
      depth: 1,
      pagination: false,
      limit: 0,
      where: { and: [liveIn(locale), { visibility: { equals: 'public' } }] },
      select: {
        slug: true,
        title: true,
        content: true,
        legacyHTML: true,
        visibility: true,
        noindex: true,
      },
    })

    return sitemapBodyImagesForLocale(posts.docs, locale, siteUrl)
  },
  [CONTENT_TAGS.posts, CONTENT_TAGS.media],
)

export default async function sitemap(): Promise<MetadataRoute.Sitemap> {
  const siteUrl = getSiteUrl()
  const products = await productEntries(gleam, siteUrl)

  try {
    const [slugs, locales] = await Promise.all([readSlugs(), getLocaleIndex()])
    const activeLocales = LOCALE_CODES.filter(
      (locale) =>
        locale === DEFAULT_LOCALE ||
        locales.posts.some((post) => post.locales[locale]),
    )
    // Enrichment fails closed independently per locale. Preserve the existing
    // cover-only sitemap during an optional body media query failure.
    const bodyImages = Object.assign(
      {},
      ...(await Promise.all(
        activeLocales.map((locale) =>
          readBodyImages(locale, siteUrl).catch(() => ({})),
        ),
      )),
    ) as SitemapBodyImages
    return [
      ...buildSitemapEntries({ siteUrl, ...slugs, locales, bodyImages }),
      ...products,
    ]
  } catch {
    // If the database is unavailable (e.g. during a build), still emit a valid
    // sitemap containing the homepage rather than failing the route.
    return [...buildSitemapEntries({ siteUrl }), ...products]
  }
}
