import { describe, expect, it } from 'vitest'
import {
  countWords,
  splitHtmlForAds,
  splitLexicalForAds,
} from '@/lib/ads/inline'
import { articlePlan } from '@/lib/ads/inline-test'

const p = (n: number) => '<p>' + 'art '.repeat(n) + '</p>'
const h2 = '<h2>Pigments</h2>'
const read = (html: string) => splitHtmlForAds(html, 'reading')

describe('default article inventory', () => {
  it('prefers a complete opening section, including an early answer after two paragraphs', () => {
    for (const opening of [p(100) + p(80), p(120) + p(120) + p(110)]) {
      const rest = h2 + p(240) + p(270)
      expect(read(opening + rest)).toEqual([opening, rest])
    }
    const html = p(410) + h2 + p(80) + p(230)
    expect(read(html)).toEqual([p(410) + h2 + p(80), p(230)])
  })
  it('protects the closing words, avoids modules and preserves the exact original markup', () => {
    for (const module of [
      '<figure>Blue</figure>',
      '<table><tr><td>Ink</td></tr></table>',
      '<ul><li>Red</li></ul>',
      '<p></p>',
      '<h3>Light</h3>',
    ]) {
      const opening = p(150) + p(130) + module + p(140)
      const rest = p(250) + p(100) + '  '
      expect(read(opening + rest)).toEqual([opening, rest])
    }
    const html = p(200) + p(380) + p(149)
    expect(read(html)).toEqual([html])
  })
  it('only waits for a heading when later inventory still fits', () => {
    const opening = p(120) + p(120)
    const middle = p(100) + h2 + p(60) + p(650)
    const end = p(170) + p(90)
    expect(read(opening + middle + end)).toEqual([opening, middle, end])
    const html = p(100).repeat(62)
    const chunks = read(html)
    expect(chunks).toHaveLength(7)
    expect(chunks.join('')).toBe(html)
    for (const chunk of chunks.slice(1, -1))
      expect(countWords(chunk)).toBeGreaterThanOrEqual(800)
  })
  it('preserves rich text, protects tables and counts only slots that can render', () => {
    const para = (n: number) => ({
      type: 'paragraph',
      children: [{ text: 'art '.repeat(n) }],
    })
    const nodes = [
      para(125),
      para(130),
      { type: 'block', fields: { blockType: 'comparisonTable' } },
      para(100),
      { type: 'heading', tag: 'h2' },
      para(900),
      para(90),
    ]
    const content = { root: { children: nodes } }
    const chunks = splitLexicalForAds(content, false, 'reading')
    expect(chunks.map((c) => c.root.children)).toEqual([
      nodes.slice(0, 4),
      nodes.slice(4),
    ])
    expect(chunks[0].root.children?.[2]).toBe(nodes[2])
    expect(
      articlePlan({ kind: 'lexical', content }, 'en', 'blue'),
    ).toMatchObject({
      plan: 'reading',
      metrics: { test_arm: 'baseline', inline_count: 1, inline_test: 'none' },
    })
  })
  it('leaves short articles, the sculpture guide and the opt-in experiment alone', () => {
    const short = p(250) + p(200) + p(140)
    expect(read(short)).toEqual(splitHtmlForAds(short))
    const body = { kind: 'html', html: p(123).repeat(12) } as const
    expect(read(body.html)[0]).toEqual(p(123).repeat(2))
    expect(articlePlan(body, 'en', 'ink').metrics.inline_count).toBe(2)
    expect(articlePlan(body, 'en', 'what-is-a-life-size-sculpture').plan).toBe(
      'control',
    )
    expect(articlePlan(body, 'es', 'tinta', 'sections').plan).toBe('control')
    expect(
      articlePlan(body, 'es', 'tinta', 'sections', 'sections.variant').plan,
    ).toBe('sections')
  })
})
