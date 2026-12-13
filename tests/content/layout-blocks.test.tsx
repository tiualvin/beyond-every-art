import { renderToStaticMarkup } from 'react-dom/server'
import { describe, expect, it } from 'vitest'

import { ComparisonTable } from '../../app/(frontend)/components/blocks/comparison-table'
import { FeatureList } from '../../app/(frontend)/components/blocks/feature-list'
import { MediaText } from '../../app/(frontend)/components/blocks/media-text'
import { PullQuote } from '../../app/(frontend)/components/blocks/pull-quote'

const render = (node: React.ReactNode) => renderToStaticMarkup(node)

const text = (value: string) => ({
  type: 'text',
  detail: 0,
  format: 0,
  mode: 'normal',
  style: '',
  text: value,
  version: 1,
})

const richText = (value: string) => ({
  root: {
    type: 'root',
    direction: 'ltr',
    format: '',
    indent: 0,
    version: 1,
    children: [
      {
        type: 'paragraph',
        direction: 'ltr',
        format: '',
        indent: 0,
        version: 1,
        children: [text(value)],
      },
    ],
  },
})

const media = (url: string, alt = 'A swatch') => ({
  url,
  alt,
  width: 800,
  height: 600,
  filename: 'swatch.jpg',
})

describe('PullQuote with a source', () => {
  const base = {
    quote: 'Blue was worth more than gold.',
    attribution: 'Cennini',
  }

  it('sets cite and links the attribution', () => {
    const html = render(
      <PullQuote data={{ ...base, sourceURL: 'https://example.com/c' }} />,
    )

    expect(html).toContain('cite="https://example.com/c"')
    expect(html).toContain('href="https://example.com/c"')
    expect(html).toContain('rel="noopener noreferrer"')
  })

  it('leaves the attribution as plain text without a source', () => {
    const html = render(<PullQuote data={base} />)

    expect(html).not.toContain('cite=')
    expect(html).not.toContain('<a')
    expect(html).toContain('Cennini')
  })

  it('drops a source the href guard will not vouch for', () => {
    // Validators run on write; a document can arrive from a restore or an
    // import that never went through one, and this value lands in an href.
    const html = render(
      <PullQuote data={{ ...base, sourceURL: 'javascript:alert(1)' }} />,
    )

    expect(html).not.toContain('javascript:')
    expect(html).not.toContain('<a')
    expect(html).toContain('Cennini')
  })

  it('keeps a relative source as a link but not as cite', () => {
    // `cite` wants a URL identifying the source document; a path is a valid
    // href and a meaningless cite.
    const html = render(<PullQuote data={{ ...base, sourceURL: '/journal' }} />)

    expect(html).toContain('href="/journal"')
    expect(html).not.toContain('cite=')
  })
})

describe('FeatureList steps variant', () => {
  const items = [{ title: 'Grind the pigment' }, { title: 'Add the binder' }]

  it('is always ordered, even with numbering switched off', () => {
    // A procedure's sequence is its content, so the switch does not apply.
    const html = render(
      <FeatureList
        data={{ variant: 'steps', numbered: false, items }}
        anchors={['grind', 'bind']}
        headingAnchor=""
      />,
    )

    expect(html).toContain('<ol')
    expect(html).toContain('feature-list--steps')
  })

  it('honours numbering off for an ordinary list', () => {
    const html = render(
      <FeatureList
        data={{ numbered: false, items }}
        anchors={['grind', 'bind']}
        headingAnchor=""
      />,
    )

    expect(html).toContain('<ul')
    expect(html).toContain('feature-list--list')
  })

  it('falls back to a list for an unrecognised variant', () => {
    const html = render(
      <FeatureList
        data={{ variant: 'carousel' as never, items }}
        anchors={['grind', 'bind']}
        headingAnchor=""
      />,
    )

    expect(html).toContain('feature-list--list')
  })
})

describe('MediaText', () => {
  const body = richText('Ground lapis, once.')

  it('puts the image before the text in the markup whichever side it shows on', () => {
    // Alternating rows is a visual rhythm; it must not reorder the content for
    // a screen reader or a crawler.
    for (const imageSide of ['left', 'right'] as const) {
      const html = render(
        <MediaText
          data={{ image: media('/u.jpg'), body, imageSide }}
          anchor=""
        />,
      )

      expect(html.indexOf('media-text__figure')).toBeLessThan(
        html.indexOf('media-text__body'),
      )
      expect(html).toContain(`media-text--${imageSide}`)
    }
  })

  it('falls back to the left for an unrecognised side', () => {
    expect(
      render(
        <MediaText
          data={{ image: media('/u.jpg'), body, imageSide: 'top' as never }}
          anchor=""
        />,
      ),
    ).toContain('media-text--left')
  })

  it('keeps the text when the upload has not been populated', () => {
    const html = render(<MediaText data={{ image: null, body }} anchor="" />)

    expect(html).not.toContain('media-text__frame')
    expect(html).toContain('Ground lapis, once.')
  })

  it('labels the section only when there is a heading', () => {
    expect(
      render(
        <MediaText
          data={{ image: media('/u.jpg'), heading: 'Lapis', body }}
          anchor="lapis"
        />,
      ),
    ).toContain('aria-labelledby="lapis"')

    expect(
      render(<MediaText data={{ image: media('/u.jpg'), body }} anchor="" />),
    ).not.toContain('aria-labelledby')
  })

  it('renders nothing with neither an image nor a body', () => {
    expect(render(<MediaText data={{}} anchor="" />)).toBe('')
  })
})

describe('ComparisonTable', () => {
  const data = {
    caption: 'How three pigments behave in oil',
    rowHeader: 'Pigment',
    columns: [{ label: 'Lightfastness' }, { label: 'Opacity' }],
    rows: [
      {
        label: 'Ultramarine',
        cells: [{ value: 'Excellent' }, { value: 'Semi-transparent' }],
      },
    ],
  }

  it('builds a real table with a caption and scoped headers', () => {
    const html = render(<ComparisonTable data={data} />)

    expect(html).toContain('<figcaption class="comparison__caption"')
    expect(html).toContain('How three pigments behave in oil')
    expect(html).toContain('<th scope="col">Pigment</th>')
    expect(html).toContain('<th scope="col">Lightfastness</th>')
    expect(html).toContain('<th scope="row">Ultramarine</th>')
  })

  it('keeps the caption outside the scroll box, where it wraps', () => {
    // A `<caption>` is as wide as its table, so on a phone it scrolled with a
    // wide table and was cut off until the reader scrolled sideways.
    const html = render(<ComparisonTable data={data} />)

    expect(html).not.toContain('<caption')
    expect(html.indexOf('<figcaption')).toBeGreaterThan(-1)
    expect(html.indexOf('<figcaption')).toBeLessThan(
      html.indexOf('comparison__scroll'),
    )
  })

  it('names the table by its caption when given an id to do it with', () => {
    const html = render(<ComparisonTable data={data} id="comparison-aa11" />)

    expect(html).toContain('id="comparison-aa11-caption"')
    expect(html).toContain(
      '<table class="comparison__table" aria-labelledby="comparison-aa11-caption">',
    )
    // Without one there is nothing unique to point at, so it points at nothing.
    expect(render(<ComparisonTable data={data} />)).not.toContain(
      'aria-labelledby',
    )
  })

  it('makes the scroll box reachable and named for a keyboard user', () => {
    const html = render(<ComparisonTable data={data} />)

    expect(html).toContain('role="region"')
    expect(html).toContain('tabindex="0"')
    expect(html).toContain('aria-label="How three pigments behave in oil"')
  })

  it('uses an empty cell rather than an empty header for the corner', () => {
    // An empty `<th>` claims to head something it does not describe.
    const html = render(
      <ComparisonTable data={{ ...data, rowHeader: undefined }} />,
    )

    expect(html).toContain('comparison__corner')
    expect(html).not.toContain('<th scope="col"></th>')
  })

  it('pads a row with too few cells instead of refusing to render', () => {
    const html = render(
      <ComparisonTable
        data={{
          ...data,
          rows: [{ label: 'Vermilion', cells: [{ value: 'Poor' }] }],
        }}
      />,
    )

    expect(html).toContain('Poor')
    // One row header plus one cell per column, however many were stored.
    expect(html.match(/<td/g)).toHaveLength(2)
  })

  it('ignores cells beyond the last column', () => {
    const html = render(
      <ComparisonTable
        data={{
          ...data,
          rows: [
            {
              label: 'Vermilion',
              cells: [
                { value: 'Poor' },
                { value: 'Opaque' },
                { value: 'Stray' },
              ],
            },
          ],
        }}
      />,
    )

    expect(html).not.toContain('Stray')
  })

  it('reads row labels and cells as inline Markdown', () => {
    const html = render(
      <ComparisonTable
        data={{
          ...data,
          rows: [
            {
              label: '*Dactylopius coccus*',
              cells: [
                { value: '**Excellent**, per [the chart](/lightfastness/)' },
                { value: 'See [Britannica](https://www.britannica.com/x)' },
              ],
            },
          ],
        }}
      />,
    )

    expect(html).toContain('<th scope="row"><em>Dactylopius coccus</em></th>')
    expect(html).toContain('<strong>Excellent</strong>')
    // A path on this site: `next/link`, no `rel`. Its trailing slash is
    // `next.config.ts`'s `trailingSlash` to keep, which this test does not
    // load. Elsewhere: never the opener.
    expect(html).toMatch(/<a href="\/lightfastness\/?">the chart<\/a>/)
    expect(html).toContain(
      '<a href="https://www.britannica.com/x" rel="noopener noreferrer">Britannica</a>',
    )
  })

  it('never builds a link it cannot vouch for, or any HTML', () => {
    const html = render(
      <ComparisonTable
        data={{
          ...data,
          rows: [
            {
              label: 'Vermilion',
              cells: [
                { value: '[click](javascript:alert(1))' },
                { value: '<img src=x onerror=alert(1)>' },
              ],
            },
          ],
        }}
      />,
    )

    expect(html).not.toContain('javascript:')
    expect(html).toContain('<td>click</td>')
    expect(html).not.toContain('<img')
    expect(html).toContain('&lt;img src=x onerror=alert(1)&gt;')
  })

  it('keeps column heads and the caption as plain text', () => {
    const html = render(
      <ComparisonTable
        data={{
          ...data,
          caption: 'Pigments *in oil*',
          columns: [{ label: '*Lightfastness*' }, { label: 'Opacity' }],
        }}
      />,
    )

    expect(html).toContain('Pigments *in oil*')
    expect(html).toContain('<th scope="col">*Lightfastness*</th>')
  })

  it('renders nothing without usable columns or rows', () => {
    expect(render(<ComparisonTable data={{ ...data, columns: [] }} />)).toBe('')
    expect(render(<ComparisonTable data={{ ...data, rows: [] }} />)).toBe('')
  })
})

describe('palette tables', () => {
  const palette = {
    caption: 'Screen approximations only.',
    columns: [{ label: 'Approx. hex' }, { label: 'Source' }],
    rows: ['#E4002B', '#ffffff', '#000000', '#00B2A9'].map((value, i) => ({
      label: 'Color ' + i,
      cells: [{ value }, { value: 'Paper and *ink*' }],
    })),
  }

  it('pairs swatches and copy controls with raw values, keeping captions and sources', () => {
    const html = render(<ComparisonTable data={palette} />)
    expect(html.match(/class="palette-name__chip"/g)).toHaveLength(4)
    for (const row of palette.rows) {
      const hex = row.cells[0].value
      expect(html).toContain('background-color:' + hex)
      expect(html).toContain('Copy hex ' + hex)
      expect(html).toContain('<code>' + hex + '</code>')
    }
    expect(html).toContain(palette.caption)
    expect(html).toContain('Paper and <em>ink</em>')
    expect(html).toContain('scope="row"')
  })

  it.each([
    '#abc',
    '#AABBCCDD',
    '**#ffffff**',
    'red',
    '',
    '#fff000;position:fixed',
  ])('leaves a mixed column untouched for %s', (value) => {
    const html = render(
      <ComparisonTable
        data={{
          ...palette,
          rows: [...palette.rows, { label: 'Extra', cells: [{ value }] }],
        }}
      />,
    )
    expect(html).not.toContain('data-palette')
    expect(html).not.toContain('palette-name__chip')
  })

  it('does not decorate arbitrary identifiers', () => {
    expect(
      render(
        <ComparisonTable data={{ ...palette, columns: [{ label: 'ID' }] }} />,
      ),
    ).not.toContain('data-palette')
  })
})
