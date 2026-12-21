import { describe, expect, it } from 'vitest'

import { splitHtmlForAds, splitLexicalForAds } from '@/lib/ads/inline'
import { articlePlan, configuredTest } from '@/lib/ads/inline-test'
import type { BodyRoot } from '@/lib/content/body'

const p = (n: number) => '<p>' + 'art '.repeat(n) + '</p>'
const section = '<h2>Colour</h2>'
const short = { kind: 'html', html: p(400) + p(199) } as const

describe('one inline experiment per session', () => {
  it('requires an enabled test, matching cookie, and a page where the plans differ', () => {
    expect(configuredTest('short,cap')).toBeUndefined()
    expect(configuredTest('short')).toBe('short')
    for (const cookie of [undefined, 'short', 'cap.variant', 'short.other']) {
      expect(
        articlePlan(short, 'en', 'ink', 'short', cookie).metrics.test_arm,
      ).toBe('baseline')
    }
    expect(
      articlePlan(short, 'en', 'ink', undefined, 'short.variant').plan,
    ).toBe('control')
    expect(
      articlePlan(short, 'en', 'ink', 'short', 'short.control').metrics,
    ).toMatchObject({ test_arm: 'control', inline_count: 1 })
    expect(
      articlePlan(short, 'en', 'ink', 'short', 'short.variant'),
    ).toMatchObject({
      plan: 'short',
      metrics: { test_arm: 'variant', inline_count: 0 },
    })
    expect(
      articlePlan(short, 'en', 'ink', 'cap', 'cap.variant').metrics.test_arm,
    ).toBe('baseline')
    expect(
      articlePlan(
        short,
        'en',
        'what-is-a-life-size-sculpture',
        'short',
        'short.variant',
      ).plan,
    ).toBe('control')
  })

  it('removes only inline units below 600 and keeps the original boundaries at 600', () => {
    expect(splitHtmlForAds(short.html, 'short')).toEqual([short.html])
    expect(splitHtmlForAds(p(400) + p(200), 'short')).toEqual([p(400), p(200)])
    expect(splitHtmlForAds(short.html, 'sections')).toHaveLength(2)
  })

  it('waits for an H2 after a paragraph, spaces from the actual cut, preserves raw markup and protects the close', () => {
    const first = p(410) + '<h3>Details</h3>' + p(70)
    const second = '<!--a--> ' + section + p(740) + section + p(120)
    const last = section + p(810) + section + p(148) + '  '
    expect(splitHtmlForAds(first + second + last, 'sections')).toEqual([
      first,
      second,
      last,
    ])
    expect(splitHtmlForAds(p(410) + section + p(190), 'sections')).toHaveLength(
      2,
    )
    for (const node of [
      '<figure>art</figure>',
      '<table><tr><td>Ink</td></tr></table>',
      '<p></p>',
      '<blockquote>Quote</blockquote>',
    ]) {
      expect(
        splitHtmlForAds(p(401) + node + section + p(200), 'sections'),
      ).toHaveLength(1)
    }
  })

  it('never divides a Lexical module and keeps the same nodes', () => {
    const para = (n: number) => ({
      type: 'paragraph',
      children: [{ text: 'art '.repeat(n) }],
    })
    const heading = { type: 'heading', tag: 'h2' }
    const nodes = [
      para(410),
      { type: 'block', fields: { blockType: 'faq' } },
      heading,
      para(100),
      heading,
      para(170),
    ]
    const body: BodyRoot = { root: { children: nodes } }
    const parts = splitLexicalForAds(body, false, 'sections')
    expect(parts.map((part) => part.root.children)).toEqual([
      nodes.slice(0, 4),
      nodes.slice(4),
    ])
    expect(splitLexicalForAds(body, true, 'sections')).toEqual(
      splitLexicalForAds(body, true),
    )
    const brief = { root: { children: [para(410), para(90)] } }
    expect(splitLexicalForAds(brief, false, 'short')).toEqual([brief])
  })

  it('changes only the tail of long articles in the cap test', () => {
    const html = p(100).repeat(80)
    const control = splitHtmlForAds(html)
    expect(control).toHaveLength(7)
    expect(splitHtmlForAds(html, 'cap')).toEqual([
      ...control.slice(0, 4),
      control.slice(4).join(''),
    ])
  })
})
