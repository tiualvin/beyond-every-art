import Image from 'next/image'
import { amazonUSDisclosure } from '@/lib/affiliates/merchant'
import type {
  Offer,
  Recommendation,
  Recommendations,
} from '@/lib/affiliates/resolve'
import { attributionHref } from '@/lib/content/attribution'
import type { Dictionary } from '@/lib/i18n/dictionaries'
import { ProductCarousel } from './product-carousel'
import { ProductRow } from './product-row'

type Labels = Dictionary['blocks']['affiliate']

function ProductContent({
  offer,
  t,
  visual,
  imageSizes,
  preview,
}: {
  offer: Offer
  t: Labels
  visual: boolean
  imageSizes: string
  preview: boolean
}) {
  const { image } = offer
  const credit = attributionHref(image?.creditURL)
  const cta = visual ? t.shopNow : t.cta
  const actionClass = visual ? 'button button--primary' : undefined
  const label = (
    <>
      {cta}{' '}
      <svg
        aria-hidden="true"
        width="12"
        height="12"
        viewBox="0 0 12 12"
        fill="none"
        stroke="currentColor"
        strokeWidth="1.3"
      >
        <path d="M2 10 10 2M2.5 2H10v7.5" />
      </svg>
    </>
  )
  return (
    <>
      {image && (
        <div className="recommendation__image">
          <Image
            src={image.url}
            alt={image.alt}
            data-portrait={
              visual && image.height > image.width ? '' : undefined
            }
            width={image.width}
            height={image.height}
            sizes={imageSizes}
          />
          {image.credit && (
            <small>
              {credit ? <a href={credit}>{image.credit}</a> : image.credit}
            </small>
          )}
        </div>
      )}
      <div className="recommendation__copy">
        <strong className="recommendation__title">{offer.title}</strong>
        {offer.brand && (
          <div className="recommendation__author">{offer.brand}</div>
        )}
        <p>{offer.description}</p>
        <div className="recommendation__action">
          {offer.href && !preview ? (
            <a
              className={actionClass}
              data-affiliate-link=""
              href={offer.href}
              target="_blank"
              rel="sponsored nofollow noopener"
              referrerPolicy="strict-origin-when-cross-origin"
              aria-label={`${cta} — ${offer.title} ${visual ? 'Amazon ' : ''}${t.paid}`}
            >
              {label}
            </a>
          ) : (
            <span className={actionClass}>{label}</span>
          )}{' '}
          <span>
            {visual && 'Amazon '}
            <span>{t.paid}</span>
          </span>
        </div>
      </div>
    </>
  )
}

export function ProductRecommendation({
  block,
  article,
  t,
  preview,
}: {
  block: Recommendation
  article: Recommendations
  t: Labels
  preview: boolean
}) {
  const heading = block.heading || t[block.variant]
  const visual = block.variant === 'shop' || block.variant === 'carousel'
  const carousel = block.variant === 'carousel' && block.offers.length > 1
  const imageSizes = carousel
    ? `(max-width: 44rem) calc(100vw - 5.5rem), ${block.offers.length === 2 ? 344 : 224}px`
    : visual
      ? '(max-width: 38rem) calc(100vw - 3rem), 288px'
      : '(max-width: 35rem) 72px, 104px'
  const rows = block.offers.map((offer, index) => {
    const body = (
      <ProductContent
        offer={offer}
        visual={visual}
        imageSizes={imageSizes}
        preview={preview}
        t={t}
      />
    )
    if (preview || !offer.href) return <li key={offer.id}>{body}</li>
    return (
      <ProductRow
        key={offer.id}
        metrics={{
          product_id: offer.id,
          product_category: offer.category,
          merchant: offer.merchant,
          article_id: article.articleId,
          article_slug: article.slug,
          article_locale: article.locale,
          block_variant: block.variant,
          block_id: block.id,
          product_position: index + 1,
          marketplace: offer.marketplace,
        }}
      >
        {body}
      </ProductRow>
    )
  })
  return (
    <section
      className={`recommendation recommendation--${block.variant}${visual ? ' recommendation--visual' : ''}`}
      aria-label={heading}
      data-nosnippet=""
    >
      <div className="recommendation__label">{heading}</div>
      {block.commentary && (
        <p className="recommendation__intro">{block.commentary}</p>
      )}
      {carousel ? (
        <ProductCarousel
          key={block.offers.map((offer) => offer.id).join('-')}
          heading={heading}
          carouselRole={t.carouselRole}
          previous={t.previous}
          next={t.next}
          slides={block.offers.map((offer, index) => ({
            id: offer.id,
            image: offer.image?.url,
            label: t.show(offer.title),
            announcement: `${t.position(index + 1, block.offers.length)}. ${offer.title}`,
          }))}
        >
          {rows}
        </ProductCarousel>
      ) : (
        <ul role="list">{rows}</ul>
      )}
      <div className="recommendation__disclosure">
        {t.disclosure} <span lang="en">{amazonUSDisclosure}</span>
      </div>
    </section>
  )
}
