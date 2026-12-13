import { DEFAULT_LOCALE, type Locale } from '@/lib/i18n/locales'
import {
  JOURNAL_PATH,
  localeHomePath,
  localePostPath,
  tagPath,
} from '@/lib/seo/site'

import type { PostCard, RailFallback } from './queries'

type Card = Pick<PostCard, 'slug' | 'locale'>

export const cardPath = (card: Card) =>
  localePostPath(card.slug, card.locale ?? DEFAULT_LOCALE)

export function distinctCards<T extends Card>(
  cards: T[],
  exclude: ReadonlySet<string>,
) {
  const seen = new Set(exclude)
  return cards.filter((card) => {
    const href = cardPath(card)
    if (seen.has(href)) return false
    seen.add(href)
    return true
  })
}

export function uniquePicks(
  fallback: RailFallback,
  exclude: ReadonlySet<string>,
): RailFallback {
  if (!fallback) return null
  if (fallback.kind === 'app')
    return exclude.has(fallback.href) ? null : fallback
  const seen = new Set(exclude)
  const posts = fallback.posts.filter(({ href }) => {
    if (seen.has(href)) return false
    seen.add(href)
    return true
  })
  return posts.length ? { kind: 'post', posts } : null
}

export function navigationPick(title: string, href: string): RailFallback {
  return {
    kind: 'post',
    posts: [{ title, href, meta: '', excerpt: '', image: null }],
  }
}

// Keep the first pick available on phones, where the rail is hidden.
export function articlePicks(
  fallback: RailFallback,
  exclude: ReadonlySet<string>,
  locale: Locale,
  journal: string,
  topic?: { name: string; href: string },
) {
  if (!fallback) return { end: null, rail: null }
  const available = uniquePicks(fallback, exclude)
  const hub = navigationPick(
    journal,
    locale === DEFAULT_LOCALE ? JOURNAL_PATH : localeHomePath(locale),
  )
  const rail =
    available?.kind === 'post' && available.posts.length > 1
      ? { kind: 'post' as const, posts: available.posts.slice(1) }
      : topic
        ? navigationPick(topic.name, topic.href)
        : hub
  const end =
    available?.kind === 'post'
      ? { kind: 'post' as const, posts: available.posts.slice(0, 1) }
      : (available ?? hub)
  return { end, rail }
}

// English journal and topic lists share this pool. A link is spent once
// across the whole list, including month boundaries and filtered results.
export function archivePicks(
  fallback: RailFallback,
  posts: Pick<PostCard, 'slug' | 'locale' | 'tags'>[],
  currentTag?: string,
) {
  const available = uniquePicks(fallback, new Set(posts.map(cardPath)))
  if (!fallback) return []
  const picks: RailFallback[] =
    available?.kind === 'post'
      ? available.posts.map((post) => ({ kind: 'post', posts: [post] }))
      : available
        ? [available]
        : []
  const topics = new Map<string, string>()
  for (const post of posts) {
    for (const tag of post.tags) {
      if (tag.slug && tag.name && tag.slug !== currentTag)
        topics.set(tag.slug, tag.name)
    }
  }
  for (const [slug, name] of topics)
    picks.push(navigationPick(name, tagPath(slug)))
  return picks
}
