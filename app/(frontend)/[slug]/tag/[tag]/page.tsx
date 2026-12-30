import type { Metadata } from 'next'
import { notFound } from 'next/navigation'
import { cache } from 'react'

import {
  archivePagePath,
  buildPagination,
  parsePageParam,
} from '@/lib/content/pagination'

import { getPostsByTag, getSiteSettings } from '@/lib/content/queries'
import { alternatesForPath } from '@/lib/i18n/alternates'
import { getLocaleIndex } from '@/lib/i18n/locale-index'
import { isPrefixedLocale, type Locale } from '@/lib/i18n/locales'
import { logMissingRoute } from '@/lib/observability/missing-route'
import {
  recordSlugMiss,
  requireLookupableSlug,
} from '@/lib/security/slug-requests'
import { localeTagPath } from '@/lib/seo/site'

import { LocaleArchive, localeArchiveMetadata } from '../../../locale-pages'

// A tag's archive in a translated language: `/{locale}/tag/{slug}/`, with the
// tag's slug in that language. It exists only while the tag has a name there
// and at least one article live in that language; otherwise a 404.
export const dynamic = 'force-dynamic'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

type Params = { slug: string; tag: string }

const resolve = cache(async (locale: string, tag: string, page: number) => {
  if (!isPrefixedLocale(locale)) return null
  await requireLookupableSlug(tag)
  const archive = await getPostsByTag(tag, locale as Locale, page)
  if (!archive && page === 1) await recordSlugMiss()
  return archive
})

async function resolvePage(
  locale: string,
  tag: string,
  rawPage: string | string[] | undefined,
) {
  const page = parsePageParam(rawPage)
  if (!Number.isSafeInteger(page)) notFound()
  const first = await resolve(locale, tag, 1)
  if (!first || page === 1) return { first, archive: first, page }
  if (page > (first.totalPages ?? 1)) notFound()
  const archive = await resolve(locale, tag, page)
  if (!archive || page > (archive.totalPages ?? 1)) notFound()
  return { first, archive, page }
}

export async function generateMetadata({
  params,
  searchParams,
}: {
  params: Promise<Params>
  searchParams: SearchParams
}): Promise<Metadata> {
  const { slug: locale, tag } = await params
  const { first: archive, page } = await resolvePage(
    locale,
    tag,
    (await searchParams).page,
  )
  if (!archive) return { title: 'Not found' }
  const path = localeTagPath(archive.slug, locale as Locale)
  const [settings, index] = await Promise.all([
    getSiteSettings(locale as Locale),
    getLocaleIndex(),
  ])
  return localeArchiveMetadata({
    locale: locale as Locale,
    archive,
    path: archivePagePath(path, page),
    alternates: page === 1 ? alternatesForPath(index, path) : null,
    siteTitle: settings.title,
  })
}

export default async function TranslatedTagPage({
  params,
  searchParams,
}: {
  params: Promise<Params>
  searchParams: SearchParams
}) {
  const { slug: locale, tag } = await params
  const { archive, page } = await resolvePage(
    locale,
    tag,
    (await searchParams).page,
  )
  if (!archive) {
    if (isPrefixedLocale(locale)) {
      await logMissingRoute(localeTagPath(tag, locale as Locale))
    }
    notFound()
  }
  return (
    <LocaleArchive
      locale={locale as Locale}
      archive={archive}
      kind="topic"
      pagination={buildPagination({
        basePath: localeTagPath(archive.slug, locale as Locale),
        page,
        totalPages: archive.totalPages ?? 1,
      })}
    />
  )
}
