'use client'

import { useContext, useEffect, useRef, type ReactNode } from 'react'
import { reportAffiliate, type AffiliateMetrics } from '@/lib/analytics/events'
import { observeSlot } from '@/lib/analytics/visibility'
import { AffiliateViews } from '../article-tracking'

export function ProductRow({
  metrics,
  children,
}: {
  metrics: AffiliateMetrics
  children: ReactNode
}) {
  const row = useRef<HTMLLIElement>(null)
  const seen = useContext(AffiliateViews)
  useEffect(() => {
    const item = row.current
    const root = document.documentElement
    if (!item || !seen || !root.dataset.analyticsTag) return
    const key = metrics.block_id + ':' + metrics.product_id
    let stop: (() => void) | undefined
    function sync() {
      stop?.()
      if (
        !item ||
        !seen ||
        seen.has(key) ||
        root.dataset.analyticsConsent !== 'granted'
      )
        return
      stop = observeSlot(item, () => {
        if (seen.has(key) || root.dataset.analyticsConsent !== 'granted') return
        seen.add(key)
        reportAffiliate('affiliate_product_impression', metrics)
      })
    }
    // The CMP bridge supplies the effective grant, including withdrawal.
    // A regional Consent Mode default in dataLayer is not proof of consent.
    const consent = new MutationObserver(sync)
    consent.observe(root, {
      attributes: true,
      attributeFilter: ['data-analytics-consent'],
    })
    sync()
    return () => {
      stop?.()
      consent.disconnect()
    }
  }, [metrics, seen])

  function click(event: React.MouseEvent) {
    if (
      event.button > 1 ||
      !(event.target instanceof Element) ||
      !event.target.closest('a[data-affiliate-link]')
    )
      return
    reportAffiliate('affiliate_product_click', metrics)
  }
  return (
    <li ref={row} onClickCapture={click} onAuxClickCapture={click}>
      {children}
    </li>
  )
}
