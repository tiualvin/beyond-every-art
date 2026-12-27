import { toArticleBody } from '../content/body'
import { normalizeMediaUrl } from '../content/media'
import type { Locale } from '../i18n/locales'
import { collectBodyImages } from './body-images'
import { localePostPath, MEDIA_FILE_PATH } from './site'
import type { SitemapBodyImages } from './sitemap'

type PublicBodyRow = {
  title?: unknown
  slug?: unknown
  content?: unknown
  legacyHTML?: unknown
  visibility?: unknown
  noindex?: unknown
}

/**
 * Only advertise stable, same-origin media file URLs in the image sitemap.
 * Other URLs (signed/external/optimizer variants) are not part of this pilot.
 * Reject characters that could break Next's XML serialization; an encoded URL
 * remains encoded. The same normalizer used by the renderer removes a slash.
 */
function mediaPath(candidate: string, siteUrl: string): string | null {
  try {
    const url = new URL(candidate)
    if (
      url.origin !== new URL(siteUrl).origin ||
      !url.pathname.startsWith(MEDIA_FILE_PATH) ||
      url.username ||
      url.password ||
      url.search ||
      url.hash
    ) {
      return null
    }
    const path = normalizeMediaUrl(url.pathname)
    const name = path.slice(MEDIA_FILE_PATH.length)
    if (
      !name ||
      /[&<>/\\]/.test(name) ||
      !/\.(avif|gif|jpe?g|png|svg|webp)$/i.test(name)
    ) {
      return null
    }
    return path
  } catch {
    return null
  }
}

/**
 * The caller reads ONLY published, due rows, in this exact locale without
 * fallback. Reuse the anonymous body renderer's source precedence and the
 * existing JSON-LD image collector. For non-public or unknown visibility,
 * deliberately omit all body images (even images in an anonymous teaser).
 */
export function sitemapBodyImagesForLocale(
  rows: readonly PublicBodyRow[],
  locale: Locale,
  siteUrl: string,
): SitemapBodyImages {
  const entries: Array<[string, string[]]> = []

  for (const row of rows) {
    if (
      typeof row.slug !== 'string' ||
      !row.slug.trim() ||
      typeof row.title !== 'string' ||
      !row.title.trim() ||
      row.noindex ||
      row.visibility !== 'public'
    )
      continue
    const images = [
      ...new Set(
        collectBodyImages(
          toArticleBody({
            title: row.title,
            content: row.content,
            legacyHTML:
              typeof row.legacyHTML === 'string' ? row.legacyHTML : null,
          }),
          siteUrl,
        )
          .map((url) => mediaPath(url, siteUrl))
          .filter((path): path is string => path !== null),
      ),
    ]
    if (images.length) entries.push([localePostPath(row.slug, locale), images])
  }

  return Object.fromEntries(entries)
}
