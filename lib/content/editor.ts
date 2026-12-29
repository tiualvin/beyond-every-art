// The Lexical editors used for Post and Page bodies.
//
// Kept apart from the `editor` in `payload.config.ts`, which stays the stock
// editor and remains the default for every other rich-text field in the
// project. Only the two body fields get insertable modules: an app description
// or an accordion panel offering the full module picker would let an editor
// nest modules inside modules, which is a shape neither the renderer nor a
// reader has any use for.

import { BlocksFeature, lexicalEditor } from '@payloadcms/richtext-lexical'

import { CONTENT_BLOCKS, PRODUCT_BLOCK } from '../../blocks/schema'

/**
 * The stock feature set plus this project's insertable blocks.
 *
 * Adding blocks here changes no database schema — block values serialize into
 * the rich-text JSON the `content` column already holds.
 */
function bodyEditor(blocks: typeof CONTENT_BLOCKS) {
  return lexicalEditor({
    features: ({ defaultFeatures }) => [
      ...defaultFeatures,
      BlocksFeature({ blocks }),
    ],
  })
}

// Only posts have an article identity and a recommendation resolver.
export const pageEditor = bodyEditor(
  CONTENT_BLOCKS.filter((block) => block.slug !== PRODUCT_BLOCK),
)
export const contentEditor = bodyEditor(CONTENT_BLOCKS)
