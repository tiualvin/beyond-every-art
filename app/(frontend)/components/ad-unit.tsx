'use client'

import { useContext, useEffect, useRef, useState } from 'react'

import { ArticleContext } from './article-tracking'
import { observeFill, type AdOutcome } from '@/lib/ads/observe-fill'
import { observeSlot } from '@/lib/analytics/visibility'
import {
  reportArticle,
  reportAdSlot,
  reportAdResolution,
} from '@/lib/analytics/events'
import {
  AD_SLOTS,
  minViewportWidth,
  SLOT_SIZES,
  type Placement,
} from '@/lib/ads/placements'

declare global {
  interface Window {
    adsbygoogle?: unknown[]
  }
}

/**
 * One AdSense display unit, with the label the site puts above every one.
 *
 * The loader is not here. `app/(frontend)/layout.tsx` renders it once for the
 * document (`components/adsense.tsx`), React dedupes it by `src`, and the tag
 * throws if it is evaluated twice on one page — so a unit that brought its own
 * loader would break the moment a second unit appeared. This component renders
 * the `<ins>` and asks the already-loaded tag to fill it.
 *
 * Each visible placement gets one request, even across resizes and
 * Strict Mode effects. Keep the sticky rail out of the provider queue on
 * phones. A generic push can otherwise find its hidden tag before the next
 * responsive unit. Never refresh a sticky unit.
 */
type Fill = 'pending' | AdOutcome

export function AdUnit({
  placement,
  inlinePosition,
  client,
  children,
}: {
  placement: Placement
  inlinePosition?: number
  client: string
  /** Shown in the reserved box when no ad is served. */
  children?: React.ReactNode
}) {
  const metrics = useContext(ArticleContext)
  const visible = useRef(false)
  const ref = useRef<HTMLModElement>(null)
  const pushed = useRef(false)
  const reported = useRef(false)
  const pushFailed = useRef(false)
  const resolved = useRef(false)
  const [fill, setFill] = useState<Fill>('pending')
  // Whether Google has been asked to fill this slot. Nothing is known about a
  // slot before then, so nothing is settled or reported: `rail-1` below its
  // breakpoint is never asked, and counting it would put an `unfilled` in the
  // coverage report for every phone that opened an article.
  const [requested, setRequested] = useState(false)
  // Whether this slot has content to show in the empty state. Drives the label
  // rather than the fill state: an unfilled slot with nothing to show keeps its
  // "Advertisement" cap, where one with house content replaces it.
  const hasFallback = Boolean(children)

  const min = minViewportWidth(placement)
  const [wide, setWide] = useState(false)
  const enabled = min === null || wide || requested

  useEffect(() => {
    if (min === null || requested) return
    const query = window.matchMedia(`(min-width: ${min}px)`)
    const onChange = () => setWide(query.matches)
    query.addEventListener('change', onChange)
    onChange()
    return () => query.removeEventListener('change', onChange)
  }, [min, requested])

  useEffect(() => {
    const unit = ref.current
    const box = unit?.parentElement
    if (!enabled || !unit || !box || pushed.current) return
    if (unit.dataset.adsbygoogleStatus) {
      setRequested(true)
      return
    }

    let idle: number | undefined
    let timer: number | undefined
    let resize: ResizeObserver | undefined
    const ready = () =>
      box.clientWidth > 0 &&
      (min === null || window.matchMedia(`(min-width: ${min}px)`).matches)

    const fill = () => {
      idle = timer = undefined
      if (pushed.current || !ready()) return
      resize?.disconnect()
      pushed.current = true
      try {
        ;(window.adsbygoogle = window.adsbygoogle ?? []).push({})
      } catch {
        pushFailed.current = true
      }
      setRequested(true)
    }

    // Preserve the first paint. Bound the wait on busy pages and on
    // browsers without requestIdleCallback, including mobile Safari.
    const schedule = () => {
      if (
        idle !== undefined ||
        timer !== undefined ||
        pushed.current ||
        !ready()
      )
        return
      if (typeof window.requestIdleCallback === 'function') {
        idle = window.requestIdleCallback(fill, { timeout: 750 })
      } else {
        timer = window.setTimeout(fill, 250)
      }
    }
    if (typeof ResizeObserver !== 'undefined') {
      resize = new ResizeObserver(schedule)
      resize.observe(box)
    } else window.addEventListener('resize', schedule)
    schedule()
    return () => {
      resize?.disconnect()
      window.removeEventListener('resize', schedule)
      if (idle !== undefined) window.cancelIdleCallback?.(idle)
      if (timer !== undefined) window.clearTimeout(timer)
    }
  }, [enabled, min, placement])

  // Start the clock at the request. A late provider reply may resolve one
  // unknown result without counting a second opportunity.
  useEffect(() => {
    const unit = ref.current
    if (!unit || !requested) return
    return observeFill(
      unit,
      (next, source) => {
        setFill(next)
        const details = {
          ...metrics,
          ...(inlinePosition ? { inline_position: inlinePosition } : {}),
          fill_source: source,
        }
        if (!reported.current) {
          reported.current = true
          resolved.current = source === 'provider'
          reportAdSlot(placement, next, { ...details })
        } else if (!resolved.current && source === 'provider') {
          // One separate correction after a timeout, never another request.
          resolved.current = true
          reportAdResolution(placement, next, details)
        }
      },
      pushFailed.current,
    )
  }, [placement, requested, metrics, inlinePosition])

  useEffect(() => {
    const unit = ref.current
    if (
      !unit ||
      !metrics ||
      fill !== 'filled' ||
      visible.current ||
      !document.documentElement.dataset.analyticsTag
    )
      return
    return observeSlot(unit, () => {
      if (visible.current) return
      visible.current = true
      reportArticle('ad_slot_visible', metrics, {
        placement,
        ...(inlinePosition ? { inline_position: inlinePosition } : {}),
      })
    })
  }, [fill, metrics, placement, inlinePosition])

  const size = SLOT_SIZES[placement]
  // Google's shapes. A fixed unit is sized by its own inline style; a fluid
  // one is sized by the creative, and is told which layout to use; a
  // responsive one is told to size itself to the box it lands in, with the
  // full-width flag so Google may serve a 970x250 on a desktop and a 300x250
  // on a phone from the one id.
  const insProps =
    size.kind === 'fixed'
      ? {
          style: {
            display: 'inline-block',
            width: size.width,
            height: size.height,
          },
        }
      : size.kind === 'fluid'
        ? {
            style: { display: 'block', textAlign: 'center' as const },
            'data-ad-format': 'fluid',
            'data-ad-layout': size.layout,
          }
        : {
            style: { display: 'block' },
            'data-ad-format': 'auto',
            'data-full-width-responsive': 'true',
          }

  const billboard = size.kind === 'responsive'
  const slot = (
    <div
      className="ad-slot"
      data-fill={fill}
      data-placement={placement}
      data-has-fallback={hasFallback ? 'true' : 'false'}
    >
      {/* Hidden with the unit when nothing was served. Labelling the house
          promo below "Advertisement" would be both wrong and, since it is our
          own content, a claim we should not be making. */}
      <p className="ad-slot__label">Advertisement</p>
      {enabled && (
        <ins
          ref={ref}
          className="adsbygoogle"
          data-ad-client={client}
          data-ad-slot={AD_SLOTS[placement]}
          {...insProps}
        />
      )}
      {!billboard && children && (
        <div className="ad-slot__fallback">{children}</div>
      )}
    </div>
  )

  if (!billboard) return slot
  return (
    <div className="billboard">
      {slot}
      {children && <div className="billboard__promo">{children}</div>}
    </div>
  )
}
