import { renderToStaticMarkup } from 'react-dom/server'
import { describe, expect, it } from 'vitest'

import { ColorStudy } from '@/app/(frontend)/components/color-study'
import type { BodyNode, BodyRoot } from '@/lib/content/body'
import { studyPlacements, studySegments } from '@/lib/content/color-studies'
import { splitLexicalForAds } from '@/lib/ads/inline'
import { studyLabels } from '@/lib/i18n/color-studies'
import { LOCALES } from '@/lib/i18n/locales'

const heading = (anchor: string) => ({
  type: 'heading',
  tag: 'h2',
  $: { anchor },
  children: [{ text: 'Sección' }],
})
const p = () => ({
  type: 'paragraph',
  children: [{ text: 'palabra '.repeat(211) }],
})
const nodes: BodyNode[] = [
  heading('the-traditional-color-wheel-and-its-limitations'),
  p(),
  p(),
  p(),
  p(),
  heading('color-dimensions-hue-value-and-saturation'),
  p(),
  p(),
  heading('simultaneous-contrast-and-context-effects'),
  p(),
  p(),
]
const body = (children: BodyNode[]): BodyRoot => ({
  root: { children, direction: 'ltr' },
})

describe('color theory illustrations', () => {
  it('matches all three retained anchors without reading translated headings', () => {
    const places = studyPlacements(body(nodes))
    expect([...places.keys()]).toEqual([nodes[4], nodes[6], nodes[9]])
    expect(studyPlacements(body(nodes.slice(0, 7))).size).toBe(0)
    expect(studyPlacements(body([p()])).size).toBe(0)
  })

  it('keeps a matching original once and respects a replacement', () => {
    const original = {
      type: 'upload',
      value: { filename: 'identical-gray-contrasting-surrounds.png' },
    }
    const editor = { type: 'upload', value: { filename: 'new.png' } }
    const guide = body([
      ...nodes.slice(0, 7),
      editor,
      ...nodes.slice(7),
      original,
    ])
    const map = studyPlacements(guide)
    const pieces = studySegments(guide, map)
    expect(pieces.filter((part) => part.study)).toEqual([
      { study: 'mixing' },
      { study: 'contrast', original },
    ])
    expect(
      pieces.flatMap((part) =>
        part.study
          ? part.original
            ? [part.original]
            : []
          : part.body.root.children,
      ),
    ).toEqual(guide.root.children)
  })

  it('uses the same paragraphs in the same ad chunks, including a cut inside a section', () => {
    const guide = body(nodes)
    const places = studyPlacements(guide)
    const parts = splitLexicalForAds(guide)
    expect(parts.length).toBeGreaterThan(1)
    for (const part of parts) {
      const segments = studySegments(part, places)
      expect(
        segments.flatMap((segment) =>
          segment.study ? [] : segment.body.root.children,
        ),
      ).toEqual(part.root.children)
    }
    expect(
      parts
        .flatMap((part) => studySegments(part, places))
        .filter((segment) => segment.study),
    ).toHaveLength(3)
  })

  it.each(LOCALES)(
    'renders labels, descriptions and explanations on the server in $code',
    ({ code }) => {
      for (const study of ['mixing', 'dimensions', 'contrast'] as const) {
        const html = renderToStaticMarkup(
          <ColorStudy locale={code} study={study} />,
        )
        const copy = studyLabels[code][study]
        expect(html).toContain('aria-label="' + copy.alt + '"')
        expect(html).toContain(copy.note)
        expect(html).not.toMatch(/<h[1-6]/)
        if ('toggle' in copy) {
          expect(html).toContain('type="checkbox"')
          expect(html).toContain(copy.toggle)
        }
        if (study === 'dimensions')
          expect(html.match(/background-color:/g)).toHaveLength(24)
        if (study === 'contrast')
          expect(html.match(/class="study__gray"/g)).toHaveLength(3)
      }
    },
  )
})
