'use client'

import {
  createContext,
  useContext,
  useEffect,
  useRef,
  useState,
  type ReactNode,
} from 'react'

import type { ArticleMetrics } from '@/lib/ads/inline-test'
import { reportArticle } from '@/lib/analytics/events'

// PostView keys this provider by localized path. Remounted rows share the
// same impression history until the next page view.
export const AffiliateViews = createContext<Set<string> | null>(null)

export const ArticleContext = createContext<ArticleMetrics | null>(null)

export function ArticleTracking({
  metrics,
  children,
}: {
  metrics: ArticleMetrics | null
  children: ReactNode
}) {
  const [seen] = useState(() => new Set<string>())
  const exposed = useRef(false)
  useEffect(() => {
    if (!metrics || !document.documentElement.dataset.analyticsTag) return
    function expose() {
      if (!metrics || exposed.current || document.visibilityState !== 'visible')
        return
      exposed.current = true
      reportArticle('article_exposure', metrics)
    }
    function next(event: MouseEvent) {
      if (!metrics || !(event.target instanceof Element) || event.button > 1)
        return
      const link = event.target.closest('.read-next__item')
      if (!link || !link.parentElement) return
      reportArticle('article_next_click', metrics, {
        next_position: [...link.parentElement.children].indexOf(link) + 1,
      })
    }
    expose()
    document.addEventListener('visibilitychange', expose)
    document.addEventListener('click', next, true)
    document.addEventListener('auxclick', next, true)
    return () => {
      document.removeEventListener('visibilitychange', expose)
      document.removeEventListener('click', next, true)
      document.removeEventListener('auxclick', next, true)
    }
  }, [metrics])
  return (
    <ArticleContext.Provider value={metrics}>
      <AffiliateViews.Provider value={seen}>{children}</AffiliateViews.Provider>
    </ArticleContext.Provider>
  )
}

// The end of the body stays above the author, final ad, recommendations and footer.
export function ArticleEnd() {
  const metrics = useContext(ArticleContext)
  const end = useRef<HTMLSpanElement>(null)
  const sent = useRef(false)
  useEffect(() => {
    if (
      !end.current ||
      !metrics ||
      sent.current ||
      !document.documentElement.dataset.analyticsTag ||
      typeof IntersectionObserver === 'undefined'
    )
      return
    let inView = false
    const complete = () => {
      if (!inView || sent.current || document.visibilityState !== 'visible')
        return
      sent.current = true
      reportArticle('article_complete', metrics)
      observer.disconnect()
    }
    const observer = new IntersectionObserver((entries) => {
      inView = entries[entries.length - 1].isIntersecting
      complete()
    })
    observer.observe(end.current)
    document.addEventListener('visibilitychange', complete)
    return () => {
      document.removeEventListener('visibilitychange', complete)
      observer.disconnect()
    }
  }, [metrics])
  return metrics ? (
    <span
      ref={end}
      data-article-end=""
      aria-hidden="true"
      style={{ display: 'block', height: 1 }}
    />
  ) : null
}
