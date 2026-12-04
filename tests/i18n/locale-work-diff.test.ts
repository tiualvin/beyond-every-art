import { describe, expect, it } from 'vitest'

import { diffEnglishFields } from '../../lib/i18n/locale-work-diff'

const english = (row: Record<string, unknown>) =>
  Object.fromEntries(
    Object.entries(row).map(([key, value]) => [key, { en: value }]),
  )
const text = (text: string) => ({ type: 'text', version: 1, text })
const body = (...children: unknown[]) => ({
  root: { type: 'root', version: 1, children },
})
const paragraph = (...children: unknown[]) => ({
  type: 'paragraph',
  version: 1,
  children,
})
const structuredBlock = (heading: string) => ({
  type: 'block',
  version: 2,
  fields: { blockType: 'keyFacts', heading },
})
const link = (url: string, id = '1') => ({
  type: 'link',
  version: 3,
  id,
  fields: { linkType: 'custom', url },
  children: [text('the source')],
})

describe('diffEnglishFields', () => {
  it('reports editorial and search fields separately', () => {
    const previous = english({
      title: 'Lapis',
      excerpt: 'Uses of the pigment',
      content: body(paragraph(text('Lapis is a mineral.'))),
      metaTitle: 'Lapis in painting',
      metaDescription: 'The history of lapis.',
    })
    expect(
      diffEnglishFields(previous, {
        ...previous,
        ...english({
          metaTitle: 'Lapis in art history',
          metaDescription: 'The history of lapis as a pigment.',
        }),
      }),
    ).toEqual(['seoTitle', 'metaDescription'])
    expect(
      diffEnglishFields(previous, {
        ...previous,
        ...english({
          title: 'Lapis lazuli',
          excerpt: 'The uses of the pigment',
          content: body(paragraph(text('Lapis lazuli is a rock.'))),
        }),
      }),
    ).toEqual(['title', 'body', 'excerpt'])
  })

  it('classifies modules, link targets and body media independently of prose', () => {
    const upload = (value: unknown) => ({
      type: 'upload',
      relationTo: 'media',
      value,
    })
    const before = english({
      content: body(
        paragraph(text('Read '), link('/lapis/')),
        structuredBlock('Materials'),
        upload({ id: 3 }),
      ),
    })
    const after = english({
      content: body(
        paragraph(text('Read '), link('/pigments/', '2')),
        structuredBlock('Pigments'),
        upload(4),
      ),
    })
    expect(diffEnglishFields(before, after)).toEqual([
      'structuredBlocks',
      'links',
      'sharedMedia',
    ])
    expect(
      diffEnglishFields(before, {
        ...english({
          content: body(
            paragraph(text('Read '), link('/lapis/', '2')),
            structuredBlock('Materials'),
            upload(3),
          ),
        }),
        featuredImage: 42,
      }),
    ).toEqual([])
  })

  it('tracks links and images inside preserved Ghost HTML', () => {
    const html = (url: string, image: string) =>
      `<p>Lapis is <a href="${url}">a rock</a>.</p><figure><img src="${image}"></figure>`
    const before = english({ legacyHTML: html('/lapis/', '/old.jpg') })
    expect(
      diffEnglishFields(
        before,
        english({ legacyHTML: html('/pigments/', '/new.jpg') }),
      ),
    ).toEqual(['links', 'sharedMedia'])
    expect(
      diffEnglishFields(
        before,
        english({ legacyHTML: '<p>Lapis is a blue rock.</p>' }),
      ),
    ).toEqual(['body', 'links', 'sharedMedia'])
  })

  it('reports changes in what a link wraps or where an image appears', () => {
    expect(
      diffEnglishFields(
        english({ legacyHTML: '<p><a href="/source/">one</a>two</p>' }),
        english({ legacyHTML: '<p>one<a href="/source/">two</a></p>' }),
      ),
    ).toEqual(['links'])
    const upload = { type: 'upload', relationTo: 'media', value: 3 }
    const first = paragraph(text('One'))
    const second = paragraph(text('Two'))
    expect(
      diffEnglishFields(
        english({ content: body(first, upload, second) }),
        english({ content: body(first, second, upload) }),
      ),
    ).toEqual(['sharedMedia'])
  })

  it('ignores shared cover edits, translation edits and unused legacy HTML', () => {
    const content = body(paragraph(text('Lapis is a rock.')))
    expect(
      diffEnglishFields(
        {
          ...english({ content, legacyHTML: '<p>Original</p>' }),
          featuredImage: 1,
        },
        {
          content: {
            en: content,
            es: body(paragraph(text('El lapislázuli es una roca.'))),
          },
          legacyHTML: { en: '<p>Archived</p>' },
          featuredImage: 2,
        },
      ),
    ).toEqual([])
  })
})
