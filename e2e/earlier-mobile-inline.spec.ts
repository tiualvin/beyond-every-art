import {
  devices,
  expect,
  test,
  type BrowserContext,
  type Page,
} from '@playwright/test'

import { fixtures } from './fixtures'

test.skip(
  process.env.E2E_EARLIER_MOBILE_INLINE !== '1',
  'requires the ad-enabled production fixture and pilot seed',
)

const phone = { width: 390, height: 844 }
const desktop = { width: 1440, height: 900 }
const guides = [
  {
    locale: 'en',
    path: '/what-is-a-life-size-sculpture/',
    fallback: '/journal/',
  },
  {
    locale: 'es',
    path: '/es/que-es-una-escultura-a-tamano-natural-tamano-natural-heroico-y-colosal-explicados/',
    fallback: '/es/',
  },
  {
    locale: 'de',
    path: '/de/was-ist-eine-lebensgrosse-skulptur-lebensgross-vs-heroisch-vs-kolossal-erklaert/',
    fallback: '/de/',
  },
]

async function blockProvider(context: BrowserContext, baseURL: string) {
  const origin = new URL(baseURL)
  expect(origin.hostname).toBe('127.0.0.1')
  await context.route('**/*', (route) =>
    new URL(route.request().url()).origin === origin.origin
      ? route.continue()
      : route.abort(),
  )
  await context.addInitScript(() => {
    window.adsbygoogle = []
  })
}

async function articlePlan(page: Page) {
  return page.locator('.article__reading').evaluate((reading) => {
    const inline = [
      ...reading.querySelectorAll('[data-placement^="article-inline-"]'),
    ]
    const nearbyText = (element: Element | null) =>
      element?.textContent?.trim().slice(0, 42) ?? ''
    return {
      slots: inline.map((slot) => ({
        placement: slot.getAttribute('data-placement'),
        id: slot.querySelector('ins')?.getAttribute('data-ad-slot'),
        before: nearbyText(slot.previousElementSibling),
        after: nearbyText(slot.nextElementSibling),
      })),
      anchors: [
        ...reading.querySelectorAll('.prose h2[id], .prose figcaption[id]'),
      ].map((anchor) => anchor.id),
    }
  })
}

async function settledRequests(page: Page) {
  const visible = page.locator('.ad-slot:visible')
  const count = await visible.count()
  expect(count).toBeGreaterThan(0)
  await expect(
    page.locator('.ad-slot[data-fill="unfilled"]:visible'),
  ).toHaveCount(count)
  const pushes = await page.evaluate(() => window.adsbygoogle?.length ?? 0)
  expect(pushes).toBe(count)
  return pushes
}

async function serverFirstSlot(page: Page, html: string) {
  return page.evaluate((markup) => {
    const parsed = new DOMParser().parseFromString(markup, 'text/html')
    const slots = parsed.querySelectorAll('[data-placement="article-inline-1"]')
    return {
      count: slots.length,
      before: slots[0]?.previousElementSibling?.textContent,
      after: slots[0]?.nextElementSibling?.textContent,
    }
  }, html)
}

function reservationGeometry(slot: ReturnType<Page['locator']>) {
  return slot.evaluate((element) => ({
    height: element.getBoundingClientRect().height,
    nextTop:
      (element.nextElementSibling?.getBoundingClientRect().top ?? 0) +
      window.scrollY,
  }))
}

for (const guide of guides) {
  test(`moves only the first inline unit on the ${guide.locale} guide for phones`, async ({
    browser,
    baseURL,
  }) => {
    if (!baseURL) throw new Error('PLAYWRIGHT_BASE_URL is required')
    const control = await browser.newContext({
      ...devices['Desktop Chrome'],
      baseURL,
      viewport: desktop,
      screen: desktop,
    })
    const mobile = await browser.newContext({
      ...devices['Pixel 7'],
      baseURL,
      viewport: phone,
      screen: phone,
      deviceScaleFactor: 2,
    })
    try {
      await Promise.all([
        blockProvider(control, baseURL),
        blockProvider(mobile, baseURL),
      ])
      const [wide, narrow] = await Promise.all([
        control.newPage(),
        mobile.newPage(),
      ])
      const [wideResponse, narrowResponse] = await Promise.all([
        wide.goto(guide.path),
        narrow.goto(guide.path),
      ])
      if (!wideResponse || !narrowResponse)
        throw new Error('Missing guide response')
      for (const response of [wideResponse, narrowResponse]) {
        expect(response.status()).toBe(200)
        expect(response.headers()['cache-control']).toContain('no-store')
      }
      const wideServer = await serverFirstSlot(wide, await wideResponse.text())
      expect(wideServer.count).toBe(1)
      expect(wideServer.before).toMatch(/^Fixture ends the desktop opening/)
      const mobileServer = await serverFirstSlot(
        narrow,
        await narrowResponse.text(),
      )
      expect(mobileServer.count).toBe(1)
      expect(mobileServer.before).toMatch(/^Fixture completes the first answer/)
      expect(mobileServer.after).toBe('Fixture scale comparison')
      await expect(narrow.locator('html')).toHaveAttribute('lang', guide.locale)
      await expect(narrow.locator('.article__hero img')).toHaveCount(1)
      await expect(
        narrow.getByRole('table', {
          name: 'Fixture comparison of sculpture scales',
        }),
      ).toBeVisible()

      const [desktopPlan, mobilePlan] = await Promise.all([
        articlePlan(wide),
        articlePlan(narrow),
      ])
      expect(desktopPlan.slots).toHaveLength(3)
      expect(mobilePlan.slots).toHaveLength(3)
      expect(desktopPlan.slots[0]?.before).toMatch(
        /^Fixture ends the desktop opening/,
      )
      expect(mobilePlan.slots[0]?.before).toMatch(
        /^Fixture completes the first answer/,
      )
      expect(mobilePlan.slots[0]?.after).toBe('Fixture scale comparison')
      expect(mobilePlan.slots[0]?.id).toBe(desktopPlan.slots[0]?.id)
      expect(mobilePlan.slots.slice(1)).toEqual(desktopPlan.slots.slice(1))
      expect(mobilePlan.anchors.length).toBeGreaterThan(2)
      expect(mobilePlan.anchors).toEqual(desktopPlan.anchors)
      expect(new Set(mobilePlan.anchors).size).toBe(mobilePlan.anchors.length)

      const [, phonePushes] = await Promise.all([
        settledRequests(wide),
        settledRequests(narrow),
      ])
      const first = narrow.locator('[data-placement="article-inline-1"]')
      const fallback = first.locator('.ad-slot__fallback')
      await expect(fallback.getByRole('link')).toHaveAttribute(
        'href',
        guide.fallback,
      )
      await expect(fallback).toBeVisible()
      await expect(
        first.getByText('Advertisement', { exact: true }),
      ).toBeHidden()
      const reserved = await reservationGeometry(first)

      await first.locator('ins').evaluate((unit) => {
        const frame = document.createElement('iframe')
        frame.title = 'Simulated creative'
        frame.srcdoc = '<p>Fixture advertisement</p>'
        frame.style.cssText = 'display:block;width:100%;height:250px;border:0'
        unit.append(frame)
      })
      await expect(fallback).toBeHidden()
      await expect(
        first.getByText('Advertisement', { exact: true }),
      ).toBeVisible()
      await expect(first.locator('ins')).not.toHaveAttribute('data-ad-status')
      expect(await reservationGeometry(first)).toEqual(reserved)

      await narrow.setViewportSize({ width: phone.height, height: phone.width })
      expect(await articlePlan(narrow)).toEqual(mobilePlan)
      expect(await narrow.evaluate(() => window.adsbygoogle?.length ?? 0)).toBe(
        phonePushes,
      )
    } finally {
      await Promise.all([control.close(), mobile.close()])
    }
  })
}

test('legacy, short, and restricted articles keep their ad controls', async ({
  browser,
  baseURL,
}) => {
  if (!baseURL) throw new Error('PLAYWRIGHT_BASE_URL is required')
  const mobile = await browser.newContext({
    ...devices['Pixel 7'],
    baseURL,
    viewport: phone,
    screen: phone,
    deviceScaleFactor: 2,
  })
  try {
    await blockProvider(mobile, baseURL)
    const page = await mobile.newPage()
    await page.goto(`/${fixtures.inlineAds.legacy.slug}/`)
    const first = page.locator('[data-placement="article-inline-1"]')
    await expect(first).toHaveCount(1)
    expect(
      await first.evaluate(
        (unit) =>
          unit.previousElementSibling?.querySelector('p:last-of-type')
            ?.textContent,
      ),
    ).toMatch(/^Body paragraph 4\./)

    await page.goto(`/${fixtures.publicPost.slug}/`)
    await expect(
      page.locator('[data-placement^="article-inline-"]'),
    ).toHaveCount(0)
    await expect(page.locator('[data-placement="article-end"]')).toHaveCount(1)

    for (const visibility of ['members', 'paid']) {
      await page.goto(`/e2e-long-${visibility}-ad-control/`)
      await expect(page.locator('.prose--teaser')).toBeVisible()
      await expect(page.locator('.ad-slot')).toHaveCount(0)
      expect(await page.evaluate(() => window.adsbygoogle?.length ?? 0)).toBe(0)
    }
  } finally {
    await mobile.close()
  }
})
