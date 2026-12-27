import type { Payload } from 'payload'
import { PRODUCT_BLOCK } from '../blocks/schema'
import { blockNode, withChildren } from '../lib/mcp/placement'

// Synthetic codes, local art studies, original descriptions. No Amazon data.
export async function seedAffiliates(
  payload: Payload,
  author: number,
  image: number,
) {
  const records = [
    {
      title: 'Interaction of Color',
      brand: 'Josef Albers',
      category: 'art-books',
      image,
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
  for (const [i, variant] of (
    ['single', 'reading', 'materials'] as const
  ).entries()) {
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
    const selected =
      variant === 'single'
        ? ids.slice(0, 1)
        : variant === 'reading'
          ? ids.slice(0, 2)
          : ids.slice(2)
    const block = blockNode({
      blockType: PRODUCT_BLOCK,
      id: 'bea00000000000000000000' + i,
      variant,
      heading: variant === 'materials' ? 'Try this technique' : undefined,
      commentary:
        variant === 'reading'
          ? 'Two Bauhaus teachers offer different ways to look at the same patch of colour.'
          : undefined,
      items: selected.map((product, index) => ({
        id: 'bea1000000000000000000' + i + index,
        product,
      })),
    })
    const content = withChildren(null, [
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
    ])
    const data = {
      title: [
        'Seeing colour with Josef Albers',
        'Two ways of looking at colour',
        'A cut-paper study in contrast',
      ][i],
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
