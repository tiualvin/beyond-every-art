import { PRODUCT_BLOCK } from '../../blocks/schema'
import type { ArticleBody, BodyNode } from '../content/body'
import { toMediaImage, type MediaImage } from '../content/media'
import type { Locale } from '../i18n/locales'
import { getPayloadClient } from '../payload'
import type { PreviewUser } from '../preview/session'
import {
  approvedProducts,
  categories,
  productIds,
  productLimit,
  variants,
  type Variant,
  validAsin,
} from './catalog'
import { amazon, validUsTag } from './merchant'

export type Offer = {
  id: number
  title: string
  brand?: string
  description: string
  category: string
  merchant: 'amazon'
  marketplace: 'US'
  image: (MediaImage & { width: number; height: number }) | null
  href: string | null
}
export type Recommendation = {
  id: string
  heading?: string
  commentary?: string
  variant: Variant
  offers: Offer[]
}
export type Recommendations = {
  articleId: string
  slug: string
  locale: Locale
  blocks: Map<string, Recommendation>
}

function copy(value: unknown) {
  return typeof value === 'string' ? value.trim() : undefined
}

function placement({ fields }: BodyNode) {
  const id = copy(fields?.id)
  const variant = fields?.variant as Variant
  if (!id || !/^[a-zA-Z0-9_-]{1,64}$/.test(id) || !variants.includes(variant))
    return []
  const ids = [...new Set(productIds(fields?.items))].slice(
    0,
    productLimit(variant),
  )
  return [
    {
      id,
      variant,
      ids,
      heading: copy(fields?.heading),
      commentary: copy(fields?.commentary),
    },
  ]
}

// Resolve only top-level IDs, after the shared article cache and paywall cut.
// Never trust populated relationships or an href embedded in article JSON.
export async function resolveRecommendations<
  T extends {
    id: string
    slug: string
    body: ArticleBody
    restricted: boolean
  },
>(
  post: T,
  locale: Locale,
  preview: boolean,
  user?: PreviewUser | null,
): Promise<T & { recommendations?: Recommendations }> {
  if (post.body.kind !== 'lexical') return post
  const { content } = post.body
  const nodes = content.root.children ?? []
  const isProduct = (node: BodyNode) =>
    node.type === 'block' && node.fields?.blockType === PRODUCT_BLOCK
  const modules = nodes.filter(isProduct)
  if (!modules.length) return post
  const placements = modules.flatMap(placement)
  const ids = [...new Set(placements.flatMap((p) => p.ids))]
  const offers = new Map<number, Offer>()
  const enabled = preview
    ? user?.role === 'editor' || user?.role === 'admin'
    : process.env.AFFILIATE_ENABLED === 'true' &&
      validUsTag(process.env.AMAZON_ASSOCIATES_TAG)
  if (enabled && !post.restricted && ids.length) {
    try {
      const payload = await getPayloadClient()
      const { docs } = await payload.find({
        collection: 'products',
        depth: 1,
        locale,
        fallbackLocale: false,
        limit: ids.length,
        overrideAccess: !preview,
        user: preview ? (user ?? undefined) : undefined,
        select: {
          title: true,
          brand: true,
          description: true,
          image: true,
          asin: true,
          category: true,
          merchant: true,
          marketplace: true,
          approval: true,
          active: true,
        },
        where: approvedProducts(ids),
      })
      for (const doc of docs) {
        const title = copy(doc.title)
        const description = copy(doc.description)
        if (
          !title ||
          !description ||
          doc.active !== true ||
          doc.approval !== 'approved' ||
          doc.merchant !== 'amazon' ||
          doc.marketplace !== 'US' ||
          !validAsin(doc.asin) ||
          typeof doc.id !== 'number' ||
          typeof doc.category !== 'string' ||
          !categories.some((value) => value === doc.category)
        )
          continue
        const href = preview
          ? null
          : amazon.link(
              doc.asin,
              doc.marketplace,
              process.env.AMAZON_ASSOCIATES_TAG,
            )
        if (!preview && !href) continue
        const image = toMediaImage(doc.image)
        offers.set(doc.id, {
          id: doc.id,
          title,
          description,
          brand: copy(doc.brand),
          category: doc.category,
          merchant: doc.merchant,
          marketplace: doc.marketplace,
          image:
            image?.url.startsWith('/api/media/file/') &&
            image.width &&
            image.height
              ? { ...image, width: image.width, height: image.height }
              : null,
          href,
        })
      }
    } catch {
      // A missing catalog must not take the article down with it.
      console.warn('Affiliate catalog unavailable. Omitting recommendations.')
    }
  }
  const blocks = new Map<string, Recommendation>()
  for (const { ids, ...block } of placements) {
    const items = ids.flatMap((id) => offers.get(id) ?? [])
    if (items.length) blocks.set(block.id, { ...block, offers: items })
  }
  // Invisible modules must not change reading flow or ad placement.
  const children = nodes.filter(
    (node) => !isProduct(node) || blocks.has(String(node.fields?.id)),
  )
  return {
    ...post,
    body: {
      kind: 'lexical',
      content: { ...content, root: { ...content.root, children } },
    },
    ...(blocks.size
      ? {
          recommendations: {
            articleId: post.id,
            slug: post.slug,
            locale,
            blocks,
          },
        }
      : {}),
  }
}
