import Image from 'next/image'
import type { Recommendation, Recommendations } from '@/lib/affiliates/resolve'
import { attributionHref } from '@/lib/content/attribution'
import { dictionaryFor, type Dictionary } from '@/lib/i18n/dictionaries'
import { ProductRow } from './product-row'

export function ProductRecommendation({
  block,
  article,
  t,
  preview,
}: {
  block: Recommendation
  article: Recommendations
  t: Dictionary['blocks']['affiliate']
  preview: boolean
}) {
  const heading = block.heading || t[block.variant]
  return (
    <section
      className={`recommendation recommendation--${block.variant}`}
      aria-label={heading}
      data-nosnippet=""
    >
      <div className="recommendation__label">{heading}</div>
      {block.commentary && (
        <p className="recommendation__intro">{block.commentary}</p>
      )}
      <ul role="list">
        {block.offers.map((offer, index) => {
          const { image } = offer
          const credit = attributionHref(image?.creditURL)
          const label = (
            <>
              {t.cta}{' '}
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
          const body = (
            <>
              {image && (
                <div className="recommendation__image">
                  <Image
                    src={image.url}
                    alt={image.alt}
                    width={image.width}
                    height={image.height}
                    sizes="(max-width: 35rem) 72px, 104px"
                  />
                  {image.credit && (
                    <small>
                      {credit ? (
                        <a href={credit}>{image.credit}</a>
                      ) : (
                        image.credit
                      )}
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
                      data-affiliate-link=""
                      href={offer.href}
                      target="_blank"
                      rel="sponsored nofollow noopener"
                      referrerPolicy="strict-origin-when-cross-origin"
                      aria-label={`${t.cta} — ${offer.title} ${t.paid}`}
                    >
                      {label}
                    </a>
                  ) : (
                    <span>{label}</span>
                  )}{' '}
                  <span>{t.paid}</span>
                </div>
              </div>
            </>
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
        })}
      </ul>
      <div className="recommendation__disclosure">
        {t.disclosure}
        {article.locale !== 'en' && (
          <div lang="en">{dictionaryFor('en').blocks.affiliate.disclosure}</div>
        )}
      </div>
    </section>
  )
}
