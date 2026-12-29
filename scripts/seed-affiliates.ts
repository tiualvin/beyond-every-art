import type { Payload } from 'payload'
import { PRODUCT_BLOCK } from '../blocks/schema'
import { variants, type Variant } from '../lib/affiliates/catalog'
import { blockNode, withChildren } from '../lib/mcp/placement'

// Synthetic codes, local art studies, original descriptions. No Amazon data.
export async function seedAffiliates(
  payload: Payload,
  author: number,
  images: Record<'colourStudy' | 'paintbox' | 'brushes' | 'palette', number>,
) {
  const records = [
    {
      title: 'Interaction of Color',
      brand: 'Josef Albers',
      category: 'art-books',
      image: images.colourStudy,
      description:
        'Albers asks us to make one colour look like two. Start with the cut-paper exercises and watch the edges of each square.',
    },
    {
      title: 'The Art of Color',
      brand: 'Johannes Itten',
      category: 'art-history-references',
      description:
        'Read the chapter on simultaneous contrast alongside Albers. Itten gives a name to the shift you see at the edge of the paper.',
    },
    {
      title: 'Matte colour paper',
      category: 'drawing-and-painting-materials',
      description:
        'Choose a few close shades of grey and a warm and cool ground. A matte surface keeps reflections out of the comparison.',
    },
    {
      title: 'Removable drafting tape',
      category: 'art-supplies',
      description:
        'A small hinge of tape lets you move the same square between grounds without creasing it.',
    },
    {
      title: 'Pocket watercolour set',
      category: 'drawing-and-painting-materials',
      image: images.paintbox,
      description:
        'A small box keeps the choice of pigments simple. Start with two pans and mix the rest of the sky on the lid.',
    },
    {
      title: 'Round watercolour brushes',
      category: 'art-supplies',
      image: images.brushes,
      description:
        'Lay the belly of the brush against the paper for a broad wash, then lift onto the point to draw a fine line.',
    },
    {
      title: 'Porcelain mixing palette',
      category: 'art-supplies',
      image: images.palette,
      description:
        'The white wells make it easy to judge a pale wash. Keep one well for each hue and use the centre to mix them.',
    },
  ] as const
  const ids: number[] = []
  for (const [i, record] of records.entries()) {
    const internalName = 'BEA fixture — ' + record.title
    const [existing] = (
      await payload.find({
        collection: 'products',
        where: { internalName: { equals: internalName } },
        limit: 1,
        depth: 0,
      })
    ).docs
    const data = {
      ...record,
      internalName,
      merchant: 'amazon',
      marketplace: 'US',
      asin: 'BEADEMO00' + i,
      approval: 'approved',
      active: true,
      notes: 'Synthetic fixture, never publish.',
    } as const
    const doc = existing
      ? await payload.update({ collection: 'products', id: existing.id, data })
      : await payload.create({ collection: 'products', data })
    ids.push(Number(doc.id))
  }
  const paragraph = (text: string) => ({
    type: 'paragraph',
    version: 1,
    format: '',
    indent: 0,
    direction: 'ltr',
    children: [
      {
        type: 'text',
        version: 1,
        text,
        format: 0,
        style: '',
        mode: 'normal',
        detail: 0,
      },
    ],
  })
  const examples: Record<
    Variant,
    { title: string; selected: number[]; heading?: string }
  > = {
    single: { title: 'Seeing colour with Josef Albers', selected: [ids[0]] },
    reading: {
      title: 'Two ways of looking at colour',
      selected: [ids[0], ids[1]],
    },
    materials: {
      title: 'A cut-paper study in contrast',
      selected: [ids[2], ids[3]],
      heading: 'Try this technique',
    },
    shop: {
      title: 'Mixing a transparent wash',
      selected: [ids[6]],
      heading: 'From the studio',
    },
    carousel: {
      title: 'A small watercolour kit for painting outdoors',
      selected: [ids[4], ids[5], ids[6]],
      heading: 'The watercolour kit',
    },
  }
  for (const [i, variant] of variants.entries()) {
    const slug = 'bea-colour-study-' + variant
    const [existing] = (
      await payload.find({
        collection: 'posts',
        where: { slug: { equals: slug } },
        draft: true,
        limit: 1,
        depth: 0,
      })
    ).docs
    const { title, selected, heading } = examples[variant]
    const block = blockNode({
      blockType: PRODUCT_BLOCK,
      id: 'bea00000000000000000000' + i,
      variant,
      heading,
      commentary:
        variant === 'reading'
          ? 'Two Bauhaus teachers offer different ways to look at the same patch of colour.'
          : undefined,
      items: selected.map((product, index) => ({
        id: 'bea1000000000000000000' + i + index,
        product,
      })),
    })
    const content = withChildren(
      null,
      variant === 'shop' || variant === 'carousel'
        ? [
            paragraph(
              'Look at the strip of sky just above the horizon. Even on a clear day, the blue fades to a much paler grey as it meets the land.',
            ),
            paragraph(
              'Mix a pool of ultramarine and a second, smaller pool of burnt sienna. Let the colours touch, then draw a little of the mixture into clean water.',
            ),
            block,
            paragraph(
              'Begin at the top of the sheet. Carry a bead of colour down the paper, adding a little more water to the brush with every stroke.',
            ),
            paragraph(
              'Wait for the paper to dry before judging the transition. The palest wash will be almost indistinguishable from the paper itself.',
            ),
          ]
        : [
            paragraph(
              'Cut two squares from the same sheet of grey paper. Place one on a field of burnt orange and the other on a field of blue. Give your eyes a moment to settle.',
            ),
            paragraph(
              'The grey on orange begins to look cooler. Its neighbour on blue takes on a faint warmth. Nothing has changed in the paper itself.',
            ),
            block,
            paragraph(
              'Now trade the squares without moving the grounds. The apparent colour stays with the ground, even as the paper changes places.',
            ),
            paragraph(
              'Try the exercise again by a window. Notice how the difference between the two greys narrows as the light fades.',
            ),
          ],
    )
    const data = {
      title,
      slug,
      authors: [author],
      visibility: 'public' as const,
      content,
      _status: 'draft' as const,
    }
    if (existing)
      await payload.update({
        collection: 'posts',
        id: existing.id,
        data,
        draft: true,
      })
    else await payload.create({ collection: 'posts', draft: true, data })
  }
}
