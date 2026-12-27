// Ad-slot coverage, as an event a GA4 report can split.
//
// The number the ad layer is judged on is coverage: of the slots a page asks
// Google to fill, how many come back with an ad. AdSense reports it per ad
// unit, but not against the reader's country — and the country mix is what
// decides what the inventory is worth. A GA4 event carries the country on the
// hit itself, so one event naming the placement and the outcome is enough to
// read coverage by placement *and* by country, which is the pair of questions
// `docs/ADVERTISING.md` §8 keeps answering by hand.
//
// Pure and separately testable, in the same shape as the rest of `lib/`: the
// payload is a function, and the send is a function over a target object, so
// the two tag modes can be asserted without a browser.
//
// One caveat worth stating here rather than discovering in a report. This is
// not the only coverage number, and it does not replace AdSense's. It counts
// what a browser was allowed to report: a reader with JavaScript off, or a
// blocker that stops GA4 as well as AdSense, is in neither. It is a *relative*
// signal — which placement fills better, and in which country — not an
// absolute fill rate.

import type { AdOutcome, AdSource } from '@/lib/ads/observe-fill'
import type { ArticleMetrics } from '@/lib/ads/inline-test'
import type { AnalyticsTag } from './tag'

/** What a slot turned out to hold, once anything is known about it. */
export type AdSlotFill = AdOutcome

/** The GA4 event name. One name, two parameters, so no report is a lookup. */
export const AD_SLOT_EVENT = 'ad_slot'

/** The parameters every `ad_slot` event carries. */
export function adSlotParams(
  placement: string,
  fill: AdSlotFill,
): { placement: string; fill: AdSlotFill } {
  return { placement, fill }
}

/** What a custom event needs from the page the tag was rendered into. */
export type TagTarget = {
  /**
   * Which tag the server rendered — `<html data-analytics-tag>`, written by
   * the layout from `resolveAnalyticsTag()`. Absent when there is none.
   */
  tag?: string
  gtag?: (...args: unknown[]) => void
  dataLayer?: unknown[]
}

/**
 * Send one `ad_slot` event through whichever tag is loaded.
 *
 * Two modes, because the site loads two kinds of tag and they take an event
 * differently (`docs/ANALYTICS.md`). The GA4 tag, loaded directly, takes a
 * `gtag('event', …)` command. A Tag Manager container takes a `dataLayer`
 * push in its own `{ event }` shape, which a Custom Event trigger matches and a
 * GA4 event tag in the container turns into a hit; a `gtag` command pushes an
 * `arguments` object instead, which no such trigger ever sees.
 *
 * **The mode is the server's word, not a guess from the window.** `gtag` is no
 * signal: the consent bootstrap (`lib/analytics/consent.ts`) defines it in the
 * head of every page that loads any Google tag, a container included, so
 * testing for it would send every event down the GA4 path under the Tag
 * Manager setup production runs. The layout writes which tag it rendered onto
 * `<html>`, and that decides.
 *
 * It is one or the other, never both: in the GA4-direct case `dataLayer` is
 * also an array, so pushing as well would send the event twice.
 *
 * No analytics tag is a no-op — staging, a local build, or a page carrying
 * AdSense alone, where `gtag` and `dataLayer` exist for the consent defaults
 * and nothing would consume the event. Not an error.
 */
export function sendAdSlot(
  target: TagTarget,
  placement: string,
  fill: AdSlotFill,
  details: SlotDetails = {},
): void {
  sendEvent(target, AD_SLOT_EVENT, {
    ...adSlotParams(placement, fill),
    ...details,
  })
}

export type SlotDetails = Partial<ArticleMetrics> & {
  inline_position?: number
  fill_source?: AdSource
}

export type ArticleEvent =
  | 'article_exposure'
  | 'article_complete'
  | 'article_next_click'
  | 'ad_slot_visible'

export function sendEvent(
  target: TagTarget,
  name:
    AffiliateEvent | ArticleEvent | typeof AD_SLOT_EVENT | 'ad_slot_resolution',
  params: Record<string, string | number>,
) {
  if (target.tag === ('gtm' satisfies AnalyticsTag['kind'])) {
    if (Array.isArray(target.dataLayer)) {
      target.dataLayer.push({ event: name, ...params })
    }
    return
  }

  if (
    target.tag === ('ga4' satisfies AnalyticsTag['kind']) &&
    typeof target.gtag === 'function'
  ) {
    target.gtag('event', name, params)
  }
}

function pageTarget(): TagTarget {
  if (typeof window === 'undefined') return {}
  const { gtag, dataLayer } = window as Window & Omit<TagTarget, 'tag'>
  return { tag: document.documentElement.dataset.analyticsTag, gtag, dataLayer }
}

export function reportAdSlot(
  placement: string,
  fill: AdSlotFill,
  details: SlotDetails,
) {
  sendAdSlot(pageTarget(), placement, fill, details)
}

export function reportAdResolution(
  placement: string,
  fill: AdSlotFill,
  details: SlotDetails,
) {
  sendEvent(pageTarget(), 'ad_slot_resolution', { placement, fill, ...details })
}

export function reportArticle(
  name: ArticleEvent,
  metrics: ArticleMetrics,
  details: Record<string, string | number> = {},
) {
  sendEvent(pageTarget(), name, { ...metrics, ...details })
}

export type AffiliateMetrics = {
  product_id: number
  product_category: string
  merchant: string
  article_id: string
  article_slug: string
  article_locale: string
  block_variant: string
  block_id: string
  product_position: number
  marketplace: string
}
export type AffiliateEvent =
  'affiliate_product_impression' | 'affiliate_product_click'

export function reportAffiliate(
  name: AffiliateEvent,
  metrics: AffiliateMetrics,
) {
  if (document.documentElement.dataset.analyticsConsent !== 'granted') return
  sendEvent(pageTarget(), name, metrics)
}
