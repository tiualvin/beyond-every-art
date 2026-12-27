// @vitest-environment happy-dom
import { act } from 'react'
import { createRoot, type Root } from 'react-dom/client'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { ArticleTracking } from '@/app/(frontend)/components/article-tracking'
import { ProductRow } from '@/app/(frontend)/components/blocks/product-row'

const metrics = {
  article_id: '15',
  article_locale: 'en',
  article_slug: 'paper',
  product_category: 'art-books',
  merchant: 'amazon',
  marketplace: 'US',
  block_id: 'abc',
  block_variant: 'reading',
  product_id: 5,
  product_position: 1,
}
let root: Root
let unit: HTMLElement
let notify: (ratio: number) => void
const layer: unknown[] = []
const gtag = vi.fn()

async function render(page = 1, row = 1) {
  await act(async () =>
    root.render(
      <ArticleTracking key={page} metrics={null}>
        <ul>
          <ProductRow key={row} metrics={metrics}>
            <a data-affiliate-link="" href="#test">
              Read
            </a>
          </ProductRow>
        </ul>
      </ArticleTracking>,
    ),
  )
}
beforeEach(async () => {
  vi.stubGlobal('IS_REACT_ACT_ENVIRONMENT', true)
  vi.useFakeTimers()
  vi.stubGlobal(
    'IntersectionObserver',
    class {
      constructor(
        callback: IntersectionObserverCallback,
        options: IntersectionObserverInit,
      ) {
        expect(options.threshold).toBe(0.5)
        notify = (ratio) =>
          callback(
            [
              {
                intersectionRatio: ratio,
                boundingClientRect: { width: 280, height: 170 },
              } as IntersectionObserverEntry,
            ],
            this as unknown as IntersectionObserver,
          )
      }
      observe(el: HTMLElement) {
        expect(el.tagName).toBe('LI')
      }
      disconnect() {}
    },
  )
  Object.assign(window, { dataLayer: layer, gtag })
  layer.length = 0
  gtag.mockClear()
  document.documentElement.dataset.analyticsTag = 'gtm'
  delete document.documentElement.dataset.analyticsConsent
  unit = document.createElement('div')
  document.body.append(unit)
  root = createRoot(unit)
  await render()
})
afterEach(async () => {
  await act(async () => root.unmount())
  unit.remove()
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

async function consent(value: string) {
  document.documentElement.dataset.analyticsConsent = value
  await vi.advanceTimersByTimeAsync(1)
}
it('requires a continuous visible second per item and remembers it through row remounts', async () => {
  await consent('granted')
  notify(0.5)
  vi.advanceTimersByTime(999)
  notify(0.49)
  vi.advanceTimersByTime(3000)
  expect(layer).toEqual([])
  notify(0.5)
  vi.advanceTimersByTime(1000)
  expect(layer).toEqual([{ event: 'affiliate_product_impression', ...metrics }])
  await render(1, 2)
  vi.advanceTimersByTime(2000)
  expect(layer).toHaveLength(1)
  await render(2, 3)
  notify(1)
  vi.advanceTimersByTime(1000)
  expect(layer).toHaveLength(2)
  expect(gtag).not.toHaveBeenCalled()
})
it('withdrawal cancels the timer and suppresses clicks until a new grant', async () => {
  const link = unit.querySelector('a')!
  function click() {
    const event = new MouseEvent('click', { bubbles: true, cancelable: true })
    link.dispatchEvent(event)
    expect(event.defaultPrevented).toBe(false)
  }
  click()
  await consent('granted')
  notify(0.9)
  vi.advanceTimersByTime(700)
  await consent('denied')
  vi.advanceTimersByTime(500)
  click()
  expect(layer).toEqual([])
  await consent('granted')
  click()
  expect(layer).toEqual([{ event: 'affiliate_product_click', ...metrics }])
  expect(gtag).not.toHaveBeenCalled()
  document.documentElement.dataset.analyticsTag = 'ga4'
  click()
  expect(layer).toHaveLength(1)
  expect(gtag).toHaveBeenCalledExactlyOnceWith(
    'event',
    'affiliate_product_click',
    metrics,
  )
})
it('tracks middle clicks only on merchant links and never when the tag is absent', async () => {
  await consent('granted')
  const link = unit.querySelector('a')!
  const click = (element: Element, button: number) =>
    element.dispatchEvent(new MouseEvent('auxclick', { button, bubbles: true }))
  click(link, 2)
  click(unit.querySelector('li')!, 1)
  expect(layer).toEqual([])
  click(link, 1)
  expect(layer).toEqual([{ event: 'affiliate_product_click', ...metrics }])
  delete document.documentElement.dataset.analyticsTag
  click(link, 1)
  expect(layer).toHaveLength(1)
  expect(gtag).not.toHaveBeenCalled()
})
it('ignores time in a hidden tab', async () => {
  await consent('granted')
  notify(1)
  vi.advanceTimersByTime(600)
  const visibility = vi
    .spyOn(document, 'visibilityState', 'get')
    .mockReturnValue('hidden')
  document.dispatchEvent(new Event('visibilitychange'))
  vi.advanceTimersByTime(1000)
  visibility.mockRestore()
  document.dispatchEvent(new Event('visibilitychange'))
  vi.advanceTimersByTime(999)
  expect(layer).toEqual([])
  vi.advanceTimersByTime(1)
  expect(layer).toHaveLength(1)
})
