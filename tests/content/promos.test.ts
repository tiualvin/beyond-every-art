import { describe, expect, it } from 'vitest'

import { bodyDestinations } from '@/lib/content/body-destinations'
import {
  archivePicks,
  articlePicks,
  distinctCards,
  uniquePicks,
} from '@/lib/content/promos'
import type { RailFallback } from '@/lib/content/queries'

const site = 'https://www.beyondeveryart.com'
const picks: RailFallback = {
  kind: 'post',
  posts: ['/a/', '/b/', '/b/', '/c/'].map((href) => ({
    href,
    title: href,
    meta: '',
    excerpt: '',
    image: null,
  })),
}
const hrefs = (pick: RailFallback) =>
  pick?.kind === 'post' ? pick.posts.map((post) => post.href) : []

describe('distinct recommendations', () => {
  it('ignores tracking, fragments and www without masking a different edition or external page', () => {
    const paths = bodyDestinations(
      {
        kind: 'html',
        html: '<a href="https://beyondeveryart.com/a?ref=j#ink">A</a><a href="/es/b/">B</a><a href="https://example.com/c/">C</a><a href="/%ZZ/">broken</a>',
      },
      site,
      '/current/',
    )
    const cards = ['a', 'current', 'b', 'b', 'c'].map((slug) => ({ slug }))
    expect(distinctCards(cards, paths)).toEqual([{ slug: 'b' }, { slug: 'c' }])
    expect(distinctCards([{ slug: 'b', locale: 'es' }], paths)).toEqual([])
    expect(hrefs(uniquePicks(picks, paths))).toEqual(['/b/', '/c/'])
  })

  it('excludes nested rich-text links and respects the page language', () => {
    const paths = bodyDestinations(
      {
        kind: 'lexical',
        content: {
          root: {
            children: [
              {
                type: 'block',
                fields: {
                  answer: {
                    root: {
                      children: [{ type: 'link', fields: { url: '/de/a/' } }],
                    },
                  },
                },
              },
              { type: 'autolink', url: '/de/b/#top' },
            ],
          },
        },
      },
      site,
      '/de/current/',
    )
    expect([...paths]).toEqual(['/de/current/', '/de/a/', '/de/b/'])
    const { end, rail } = articlePicks(picks, new Set(['/a/']), 'en', 'Journal')
    expect(hrefs(end)).toEqual(['/b/'])
    expect(hrefs(rail)).toEqual(['/c/'])
    expect(
      hrefs(
        articlePicks(picks, new Set(['/a/', '/b/', '/c/']), 'de', 'Journal')
          .end,
      ),
    ).toEqual(['/de/'])
  })

  it('spends each pick once, skips listed pieces and the current topic, and respects a disabled fallback', () => {
    const posts = Array.from({ length: 72 }, (_, i) => ({
      slug: i % 2 ? 'a' : 'b',
      tags: [
        { name: 'Palette', slug: 'palette' },
        { name: 'Pigments', slug: 'pigments' },
      ],
    }))
    expect(archivePicks(picks, posts, 'palette').flatMap(hrefs)).toEqual([
      '/c/',
      '/tag/pigments/',
    ])
    expect(archivePicks(null, posts)).toEqual([])
    expect(articlePicks(null, new Set(), 'en', 'Journal')).toEqual({
      end: null,
      rail: null,
    })
    const app = {
      kind: 'app',
      href: '/apps/ink/',
      name: 'Ink',
      tagline: '',
    } as const
    expect(
      archivePicks(app, posts).filter((p) => p?.kind === 'app'),
    ).toHaveLength(1)
  })
})
