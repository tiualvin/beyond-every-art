'use client'

import { useContext, useEffect, useRef, useState } from 'react'

import { ArticleContext } from './article-tracking'
import { observeSlot } from '@/lib/analytics/visibility'
import { reportArticle, reportAdSlot } from '@/lib/analytics/events'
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
 * Four things about that request are deliberate:
 *
 * **It is deferred to idle.** `docs/ADVERTISING.md` §8 excludes any unit above
 * the featured image because the image is the LCP element and anything above
 * it competes for the same network. The rail unit is beside the image rather
 * than above it, which is the same network — so the fill is pushed to the
 * first idle callback, with a 2s timeout so a busy page still fills it. This
 * is one of the few places where the UX-friendly choice is also the
 * revenue-friendly one: a unit that arrives after the article is painted has
 * better viewability, not worse.
 *
 * **It is pushed once.** `adsbygoogle.push()` throws
 * "All ins elements in the DOM with class=adsbygoogle already have ads in
 * them" if it is called twice for one `<ins>`, and React's development
 * double-invoked effects are a reliable way to get there. The ref guard and
 * the `data-adsbygoogle-status` check are both needed: the ref catches a
 * second effect in the same mount, the attribute catches a remount over an
 * `<ins>` the tag has already claimed.
 *
 * **It is not asked for where it cannot be seen.** `rail-1` sits in a track
 * that is `display: none` below 1280px, which hides the box and does nothing
 * at all to this effect — so without a guard every phone that loads an article
 * requests an ad for a slot no reader will ever see. The placement carries the
 * breakpoint (`minViewportWidth`) and the push waits on a `matchMedia` that
 * keeps listening, so a window dragged wider still fills.
 *
 * **It is not refreshed.** The rail unit sits in a sticky group and is in view
 * for most of an article, which is the classic case for refresh and the
 * classic way to turn a rail into a nuisance. One impression, high
 * viewability, no reload — §8's rule, and there is no timer here to break it.
 *
 * **It knows whether it filled, and says so.** An ad network declines
 * impressions routinely — no demand, no consent, a blocker — and the slot
 * holds its reserved height either way, so a reader gets a labelled empty box
 * unless something else goes in it. `children` is that something, rendered by
 * the server and revealed only once the slot is known to be empty.
 *
 * Two signals, because one of them is missing in the case that matters most.
 * Google sets `data-ad-status` on the `<ins>`, which settles it when the tag
 * ran. When a blocker stopped the loader the attribute never arrives at all,
 * and that is the single most common reason a slot is blank — so a timeout
 * inspects the iframe. Inline slots look for a visible creative because
 * the provider can insert a hidden or zero-size frame before it fills.
 */
/** What the slot turned out to hold, once anything is known about it. */
type Fill = 'pending' | 'filled' | 'unfilled'

/** How long to wait for a tag that may never answer, after asking it to fill. */
const SETTLE_MS = 3000

/** An iframe with no visible viewport is still a placeholder. */
function hasVisibleFrame(unit: HTMLModElement): boolean {
  return [...unit.querySelectorAll('iframe')].some((frame) => {
    if (frame.clientWidth === 0 || frame.clientHeight === 0) return false
    const { width, height } = frame.getBoundingClientRect()
    return (
      width > 0 &&
      height > 0 &&
      getComputedStyle(frame).visibility === 'visible'
    )
  })
}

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

  useEffect(() => {
    const unit = ref.current
    if (!unit || pushed.current) return
    // Already claimed by the tag, so it was asked on an earlier mount.
    if (unit.dataset.adsbygoogleStatus) {
      setRequested(true)
      return
    }

    const fill = () => {
      if (pushed.current) return
      pushed.current = true
      try {
        ;(window.adsbygoogle = window.adsbygoogle ?? []).push({})
      } catch {
        // A blocked or absent loader is the normal case here, not a failure:
        // the reservation below is what keeps the rail whole without one.
      }
      // Asked either way. A push that threw is the blocked loader, which is
      // the slot most in need of settling to its fallback.
      setRequested(true)
    }

    let idle: number | undefined
    let timer: number | undefined

    const schedule = () => {
      if (typeof window.requestIdleCallback === 'function') {
        idle = window.requestIdleCallback(fill, { timeout: 2000 })
      } else {
        timer = window.setTimeout(fill, 1200)
      }
    }

    // A placement its track has hidden must not ask for an ad. `display: none`
    // stops nothing here — the component still mounts and this effect still
    // runs — so the breakpoint the stylesheet uses is read back from
    // `lib/ads/placements.ts` and asked directly.
    const min = minViewportWidth(placement)
    const query =
      min === null ? null : window.matchMedia(`(min-width: ${min}px)`)

    // Watched rather than read once: a window dragged wider, or a tablet
    // turned landscape, brings the track back, and the unit inside it should
    // then fill like any other. The listener is dropped on the way past so
    // nothing can push twice.
    const onChange = () => {
      if (!query?.matches) return
      query.removeEventListener('change', onChange)
      schedule()
    }

    if (!query) schedule()
    else if (query.matches) schedule()
    else query.addEventListener('change', onChange)

    return () => {
      query?.removeEventListener('change', onChange)
      if (idle !== undefined) window.cancelIdleCallback?.(idle)
      if (timer !== undefined) window.clearTimeout(timer)
    }
  }, [placement])

  // Whether anything arrived, and what to tell analytics about it. It runs for
  // every slot, not only the ones with a fallback, because the coverage this
  // feeds is about all of them — a slot with nothing to show is exactly the one
  // the ad layer most needs counted. `data-fill` still drives the label and the
  // fallback; `reported` keeps the event to one per slot.
  //
  // It starts when the slot is asked for, not when it mounts. The push waits
  // on an idle callback of up to 2s, so a clock started at mount could guess
  // `unfilled` a second after asking — and the guess is what gets reported.
  useEffect(() => {
    const unit = ref.current
    if (!unit || !requested) return
    const observedSlot =
      SLOT_SIZES[placement].kind !== 'fixed' ? unit.parentElement : null
    let timedOut = false

    const settle = (
      next: Exclude<Fill, 'pending'>,
      source: 'provider' | 'timeout' = 'provider',
    ) => {
      setFill(next)
      if (reported.current) return
      reported.current = true
      reportAdSlot(placement, next, {
        ...metrics,
        ...(inlinePosition ? { inline_position: inlinePosition } : {}),
        fill_source: source,
      })
    }

    // Deliberately not latched. The timeout below guesses `unfilled` when the
    // tag has said nothing, and a tag that was merely slow can still answer
    // afterwards — at which point the fallback is sitting over a real ad,
    // which is both a wasted impression and something an ad network would
    // rightly object to. So Google's word always wins, whenever it arrives.
    const updateHouse = (status: string | null) => {
      if (!observedSlot) return
      const empty =
        (status === 'unfilled' || (!status && timedOut)) &&
        !hasVisibleFrame(unit)
      // Write to our wrapper in the observer, before the browser paints a
      // newly inserted ad frame. React's fill state still drives reporting.
      observedSlot.toggleAttribute('data-inline-house', empty)
    }

    const read = () => {
      const status = unit.getAttribute('data-ad-status')
      updateHouse(status)
      if (status === 'filled' || status === 'unfilled') {
        settle(status)
        return true
      }
      return false
    }

    const resize =
      observedSlot && typeof ResizeObserver !== 'undefined'
        ? new ResizeObserver(() =>
            updateHouse(unit.getAttribute('data-ad-status')),
          )
        : null
    const watchFrames = () => {
      if (!resize) return
      resize.disconnect()
      for (const frame of unit.querySelectorAll('iframe')) resize.observe(frame)
    }
    const observer = new MutationObserver((records) => {
      if (records.some((record) => record.type === 'childList')) watchFrames()
      read()
    })
    observer.observe(unit, {
      attributes: true,
      attributeFilter: observedSlot
        ? ['data-ad-status', 'style', 'class', 'hidden']
        : ['data-ad-status'],
      childList: Boolean(observedSlot),
      subtree: Boolean(observedSlot),
    })
    watchFrames()
    // An `<ins>` claimed on an earlier mount may have answered already, and
    // the observer only hears changes.
    read()

    // If an observed slot still has no status, settle using the same visibility
    // check as the house band. Keep the existing inference for other slots
    // and for provider-owned states such as unfill-optimized.
    const timer = window.setTimeout(() => {
      timedOut = true
      if (read()) return
      const hasCreative =
        observedSlot && !unit.getAttribute('data-ad-status')
          ? hasVisibleFrame(unit)
          : Boolean(unit.querySelector('iframe'))
      settle(hasCreative ? 'filled' : 'unfilled', 'timeout')
    }, SETTLE_MS)
    return () => {
      observer.disconnect()
      resize?.disconnect()
      window.clearTimeout(timer)
      observedSlot?.removeAttribute('data-inline-house')
    }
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
      <ins
        ref={ref}
        className="adsbygoogle"
        data-ad-client={client}
        data-ad-slot={AD_SLOTS[placement]}
        {...insProps}
      />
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
