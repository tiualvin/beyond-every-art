import { expect, test, type Locator, type Page } from '@playwright/test'

import { fixtures } from './fixtures'

// Use the ad-enabled standalone fixture; the normal e2e server disables ads
// on loopback. All external requests, including the ad loader, are blocked.
test.skip(process.env.E2E_INLINE_ADS !== '1', 'requires the inline-ad fixtures')

const mobile = { width: 390, height: 844 }
const desktop = { width: 1440, height: 900 }

test.beforeEach(async ({ page, baseURL }) => {
  const origin = new URL(baseURL ?? 'http://127.0.0.1:3000')
  expect(origin.hostname).toBe('127.0.0.1')
  await page
    .context()
    .route('**/*', (route) =>
      new URL(route.request().url()).origin === origin.origin
        ? route.continue()
        : route.abort(),
    )
})

async function openSlot(page: Page, path: string, title: string) {
  await page.goto(path)
  await expect(
    page.getByRole('heading', { level: 1, name: title }),
  ).toBeVisible()
  await page.evaluate(() => document.fonts.ready)
  const slot = page.locator('[data-placement="article-inline-1"]').first()
  await expect(slot).toBeVisible()
  return slot
}

async function layout(slot: Locator) {
  return slot.evaluate((element) => {
    const nextParagraph = [...document.querySelectorAll('p')].find(
      (paragraph) =>
        paragraph.textContent?.startsWith('Body paragraph ') &&
        (element.compareDocumentPosition(paragraph) &
          Node.DOCUMENT_POSITION_FOLLOWING) !==
          0,
    )
    if (!nextParagraph) throw new Error('No article paragraph follows the slot')

    return {
      height: element.getBoundingClientRect().height,
      nextTop: nextParagraph.getBoundingClientRect().top + window.scrollY,
    }
  })
}

async function providerUpdate(
  slot: Locator,
  state: 'filled' | 'unfilled' | null,
  height = 250,
) {
  await slot.locator('ins').evaluate(
    (unit, { state, height }) => {
      const frame = document.createElement('iframe')
      frame.title = 'Simulated advertisement'
      frame.srcdoc = '<p>Test advertisement</p>'
      frame.style.cssText =
        height === 0
          ? 'display:block;width:0;height:0;border:2px solid transparent;box-sizing:content-box'
          : `display:block;width:100%;height:${height}px;border:0`
      unit.replaceChildren(frame)
      unit.style.display = state === 'unfilled' ? 'none' : 'block'
      if (state) unit.setAttribute('data-ad-status', state)
    },
    { state, height },
  )
  if (state) await expect(slot).toHaveAttribute('data-fill', state)
}

async function expectBorderOnlyFrame(frame: Locator) {
  expect(
    await frame.evaluate((element) => {
      const { width, height } = element.getBoundingClientRect()
      return [element.clientWidth, element.clientHeight, width, height]
    }),
  ).toEqual([0, 0, 4, 4])
}

test('a rich text slot on mobile shows its fallback and yields to a late ad', async ({
  page,
}) => {
  await page.setViewportSize(mobile)
  const { slug, title } = fixtures.inlineAds.rich
  const slot = await openSlot(page, `/${slug}/`, title)
  const fallback = slot.locator('.ad-slot__fallback')
  const initial = await layout(slot)

  await expect(fallback).toBeHidden()
  await providerUpdate(slot, 'unfilled')
  const promoted = fallback.getByRole('link')
  await expect(promoted).toBeVisible()
  await expect(promoted).toHaveAttribute('href', /^\/e2e-glazing-note-\d\/$/)
  const readNext = await page
    .locator('.read-next__item')
    .evaluateAll((links) => links.map((link) => link.getAttribute('href')))
  expect(readNext).toHaveLength(3)
  expect(readNext).not.toContain(await promoted.getAttribute('href'))
  await expect(slot.getByText('Advertisement', { exact: true })).toBeHidden()
  expect(await layout(slot)).toEqual(initial)

  // A no-fill can retain a full-size blank iframe, even with display:block.
  await slot.locator('ins').evaluate((unit) => {
    unit.style.display = 'block'
  })
  await expect(slot.getByTitle('Simulated advertisement')).toBeHidden()
  await expect(promoted).toBeVisible()
  expect(await layout(slot)).toEqual(initial)

  // If the provider clears that answer a live frame has priority again.
  await slot
    .locator('ins')
    .evaluate((unit) => unit.removeAttribute('data-ad-status'))
  await expect(slot.getByTitle('Simulated advertisement')).toBeVisible()
  await expect(fallback).toBeHidden()
  expect(await layout(slot)).toEqual(initial)

  await providerUpdate(slot, 'filled')
  await expect(slot.getByTitle('Simulated advertisement')).toBeVisible()
  await expect(fallback).toBeHidden()
  await expect(slot.getByText('Advertisement', { exact: true })).toBeVisible()
  expect(await layout(slot)).toEqual(initial)

  const nextSlot = page.locator('[data-placement="article-inline-2"]').first()
  await providerUpdate(nextSlot, 'unfilled')
  await expect(
    nextSlot.locator('.ad-slot__fallback').getByRole('link'),
  ).toHaveAttribute('href', '/journal/')
})

test('a migrated HTML slot on desktop shows a filled ad without house content', async ({
  page,
}) => {
  await page.setViewportSize(desktop)
  const { slug, title } = fixtures.inlineAds.legacy
  const slot = await openSlot(page, `/${slug}/`, title)
  const initial = await layout(slot)

  await providerUpdate(slot, 'filled')
  await expect(slot.getByTitle('Simulated advertisement')).toBeVisible()
  await expect(slot.locator('.ad-slot__fallback')).toBeHidden()
  await expect(slot.getByText('Advertisement', { exact: true })).toBeVisible()
  expect(await layout(slot)).toEqual(initial)
})

test('Google suggestions keep the house fallback hidden without an iframe', async ({
  page,
}) => {
  await page.setViewportSize(desktop)
  const { slug, title } = fixtures.inlineAds.legacy
  const slot = await openSlot(page, `/${slug}/`, title)
  const initial = await layout(slot)
  await providerUpdate(slot, 'unfilled')
  const fallback = slot.locator('.ad-slot__fallback')
  await expect(fallback).toBeVisible()

  await slot.locator('ins').evaluate((unit) => {
    unit.replaceChildren(
      document.createTextNode('Simulated provider suggestions'),
    )
    unit.style.display = 'block'
    unit.setAttribute('data-ad-status', 'unfill-optimized')
  })

  await expect(slot.getByText('Simulated provider suggestions')).toBeVisible()
  await expect(fallback).toBeHidden()
  await expect(slot.getByText('Advertisement', { exact: true })).toBeVisible()
  expect(await layout(slot)).toEqual(initial)
})

test('a localized slot with no related articles settles when the loader is blocked', async ({
  page,
}) => {
  await page.setViewportSize(mobile)
  const { slug, title } = fixtures.inlineAds.spanish
  await openSlot(page, `/es/${slug}/`, title)
  const slots = page.locator('[data-placement^="article-inline-"]')
  await expect(slots).toHaveCount(2)
  const reservations = await slots.all()
  const initial = await Promise.all(reservations.map(layout))
  const first = slots.first()
  const second = slots.nth(1)

  // A zero-height iframe already present at the deadline is still an unknown response.
  await expect(second).toHaveAttribute('data-fill', 'pending')
  await providerUpdate(second, null, 0)
  await expectBorderOnlyFrame(second.getByTitle('Simulated advertisement'))

  for (const slot of reservations) {
    await expect(slot).toHaveAttribute('data-fill', 'unknown')
    await expect(slot.locator('ins')).not.toHaveAttribute('data-ad-status')
    const fallback = slot.locator('.ad-slot__fallback')
    await expect(fallback.getByRole('link')).toBeVisible()
    await expect(fallback.getByRole('link')).toHaveAttribute('href', '/es/')
    await expect(fallback).toContainText('Más de la revista')
    await expect(slot.getByText('Advertisement', { exact: true })).toBeHidden()
  }
  expect(await Promise.all(reservations.map(layout))).toEqual(initial)

  // A frame inserted after the deadline must also leave the house content up
  // until it acquires visible dimensions, even if AdSense sends no status.
  await providerUpdate(first, null, 0)
  const firstFrame = first.getByTitle('Simulated advertisement')
  await expectBorderOnlyFrame(firstFrame)
  await expect(first.locator('.ad-slot__fallback')).toBeVisible()
  await expect(first.getByText('Advertisement', { exact: true })).toBeHidden()
  await expect(first.locator('ins')).not.toHaveAttribute('data-ad-status')
  expect(await Promise.all(reservations.map(layout))).toEqual(initial)

  await firstFrame.evaluate((frame) => {
    frame.style.width = '100%'
    frame.style.height = '250px'
  })
  expect(await firstFrame.evaluate((frame) => frame.clientHeight)).toBe(250)
  await expect(first.locator('.ad-slot__fallback')).toBeHidden()

  // Resize the second frame through its wrapper so nothing inside the ins
  // changes. The resize observer must detect the new visible area.
  await page.addStyleTag({
    content:
      '[data-fixture-ad-expanded] iframe { width: 100% !important; height: 250px !important }',
  })
  await second.evaluate((slot) => {
    slot.setAttribute('data-fixture-ad-expanded', '')
  })
  expect(
    await second
      .getByTitle('Simulated advertisement')
      .evaluate((frame) => frame.clientHeight),
  ).toBe(250)
  await expect(second.locator('.ad-slot__fallback')).toBeHidden()

  for (const slot of reservations) {
    await expect(slot.getByText('Advertisement', { exact: true })).toBeVisible()
    await expect(slot.locator('ins')).not.toHaveAttribute('data-ad-status')
  }
  expect(await Promise.all(reservations.map(layout))).toEqual(initial)
})
