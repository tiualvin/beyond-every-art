import type { MCPPluginConfig } from '@payloadcms/plugin-mcp'
import type { PayloadRequest } from 'payload'
import { z } from 'zod'
import { isEditor } from '../../access/roles'
import { PRODUCT_BLOCK } from '../../blocks/schema'
import {
  approvedProducts,
  categories,
  productIds,
  productLimit,
  validAsin,
  variants,
} from '../affiliates/catalog'
import { buildPreviewUrl } from '../preview/live-preview'
import { indexBlocks } from './blocks'
import { rendersFromLegacyHTML } from './body-review'
import type { EditorState } from './markdown'
import {
  blockNode,
  bodyChildren,
  findHeading,
  objectId,
  sectionEnd,
  withChildren,
} from './placement'
import { localized, requestLocale } from './translation-tools'

type McpTool = NonNullable<NonNullable<MCPPluginConfig['mcp']>['tools']>[number]
const id = z.number().int().positive()
const draft = {
  internalName: z.string().trim().min(1).max(150),
  title: z.string().trim().min(1).max(180),
  brand: z.string().trim().max(120).optional(),
  description: z.string().trim().min(1).max(400),
  asin: z.string().refine(validAsin),
  category: z.enum(categories),
}
const placement = {
  articleId: id,
  products: z.array(id).min(1).max(3),
  variant: z
    .enum(variants)
    .describe(
      'Use single for one editorial link or shop for one visual shop card. Reading, materials and carousel take up to three products. Only shop and carousel have a Shop now button.',
    ),
  heading: z.string().trim().max(100).optional(),
  commentary: z.string().trim().max(350).optional(),
  afterHeading: z
    .string()
    .trim()
    .min(1)
    .optional()
    .describe('Insert at the end of this section. Otherwise append.'),
  blockId: z
    .string()
    .optional()
    .describe('Replace an existing recommendation in place, keeping its id.'),
}
const usage = {
  productId: id,
  page: id.optional(),
  drafts: z
    .boolean()
    .optional()
    .describe('Search latest drafts instead of published versions.'),
}

function access(req: PayloadRequest) {
  if (!isEditor(req.user))
    throw new Error('Products require an editor or administrator.')
  return {
    req,
    user: req.user,
    overrideAccess: false,
    depth: 0,
    locale: requestLocale(req),
    fallbackLocale: false,
  } as const
}
function reply(value: unknown) {
  return { content: [{ type: 'text' as const, text: JSON.stringify(value) }] }
}

export const productTools: McpTool[] = [
  {
    name: 'draftProduct',
    defaultEnabled: false,
    description:
      'Propose an inactive US product for human approval in Payload. Write original English copy only. No prices, ratings, reviews, availability or merchant copy.',
    parameters: draft,
    handler: async (args, req) => {
      const options = access(req)
      const data = z.object(draft).parse(args)
      const doc = await req.payload.create({
        ...options,
        locale: 'en',
        collection: 'products',
        data: {
          ...data,
          approval: 'draft',
          active: false,
          merchant: 'amazon',
          marketplace: 'US',
        },
      })
      return reply({ id: doc.id, approval: 'draft', active: false })
    },
  },
  localized({
    name: 'setProductRecommendation',
    defaultEnabled: false,
    description:
      'Insert or replace an ordered list of approved US products in a post draft. Never publishes or changes legacy HTML. Use original commentary without commercial claims.',
    parameters: placement,
    handler: async (args, req) => {
      const options = access(req)
      const {
        articleId,
        products,
        variant,
        heading,
        commentary,
        afterHeading,
        blockId,
      } = z.object(placement).parse(args)
      if (
        new Set(products).size !== products.length ||
        products.length > productLimit(variant)
      )
        throw new Error(
          'Choose distinct products and exactly one for single or shop.',
        )
      const doc = await req.payload.findByID({
        ...options,
        collection: 'posts',
        id: articleId,
        draft: true,
      })
      if (rendersFromLegacyHTML({ ...doc }))
        throw new Error('Convert the legacy HTML separately first.')
      if (!doc.title)
        throw new Error('Create the article in this language first.')
      const result = await req.payload.find({
        ...options,
        collection: 'products',
        select: { title: true, description: true, asin: true },
        where: approvedProducts(products),
      })
      if (
        result.docs.length !== products.length ||
        result.docs.some(
          (p) =>
            typeof p.title !== 'string' ||
            !p.title.trim() ||
            typeof p.description !== 'string' ||
            !p.description.trim() ||
            !validAsin(p.asin),
        )
      )
        throw new Error(
          'Every product must be active, approved and translated for this edition.',
        )
      const state = doc.content as EditorState | null
      const children = bodyChildren(state)
      let at = children.length
      if (blockId) {
        const existing = indexBlocks(state).find(
          ({ key, node }) =>
            key === blockId && node.fields.blockType === PRODUCT_BLOCK,
        )
        if (!existing || afterHeading)
          throw new Error(
            'Specify one existing recommendation id without afterHeading.',
          )
        at = existing.index
      } else if (afterHeading) {
        const match = findHeading(children, afterHeading, {
          none: 'recommendation',
          placed: 'it goes',
        })
        at = sectionEnd(children, match.index, match.level)
      }
      const key = blockId || objectId()
      children.splice(
        at,
        blockId ? 1 : 0,
        blockNode({
          blockType: PRODUCT_BLOCK,
          id: key,
          variant,
          heading,
          commentary,
          items: products.map((product) => ({ id: objectId(), product })),
        }),
      )
      const saved = await req.payload.update({
        ...options,
        collection: 'posts',
        id: articleId,
        draft: true,
        data: { _status: 'draft', content: withChildren(state, children) },
      })
      return reply({
        id: saved.id,
        blockId: key,
        status: 'draft',
        preview: buildPreviewUrl({
          collection: 'posts',
          slug: saved.slug,
          locale: options.locale,
        }),
      })
    },
  }),
  localized({
    name: 'findProductArticles',
    defaultEnabled: false,
    description:
      'Find post placements for a product in this edition. Follow nextPage even on empty pages. Each page checks 50 posts.',
    annotations: {
      readOnlyHint: true,
      openWorldHint: false,
      destructiveHint: false,
    },
    parameters: usage,
    handler: async (args, req) => {
      const options = access(req)
      const {
        productId,
        page = 1,
        drafts = false,
      } = z.object(usage).parse(args)
      // Lexical relationships live inside JSON. Bound the scan and return no bodies.
      const result = await req.payload.find({
        ...options,
        collection: 'posts',
        page,
        limit: 50,
        sort: 'id',
        draft: drafts,
        where: drafts ? undefined : { _status: { equals: 'published' } },
        select: { slug: true, title: true, content: true },
      })
      const matches = result.docs.flatMap((doc) => {
        const blocks = indexBlocks(doc.content as EditorState | null)
          .filter(
            ({ node }) =>
              node.fields.blockType === PRODUCT_BLOCK &&
              productIds(node.fields.items).includes(productId),
          )
          .map(({ key }) => key)
        return blocks.length
          ? [{ id: doc.id, slug: doc.slug, title: doc.title, blocks }]
          : []
      })
      return reply({ matches, nextPage: result.nextPage })
    },
  }),
]
