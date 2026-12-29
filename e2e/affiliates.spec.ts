import { expect, test, type APIRequestContext } from '@playwright/test'
import { fixtures } from './fixtures'
import { variants } from '../lib/affiliates/catalog'
import { blockNode, objectId, withChildren } from '../lib/mcp/placement'

// CI enables the R2 admin plugin against an intentionally nonexistent bucket.
// Serve only the three local studio fixtures to exercise real image decoding.
test.beforeEach(async ({ page, baseURL }) => {
  if (process.env.PLAYWRIGHT_BASE_URL) return
  await page.route(/\/_next\/image\/?\?/, (route) => {
    const url = new URL(route.request().url())
    const media = url.searchParams
      .get('url')
      ?.match(
        /^\/api\/media\/file\/seed-studio-(paintbox|brushes|palette)(?:-\d+)?\.webp\/?$/,
      )
    if (url.origin !== baseURL || !media) return route.fallback()
    return route.fulfill({
      path: `scripts/fixtures/affiliates/${media[1]}.webp`,
    })
  })
})

async function signIn(request: APIRequestContext) {
  const login = await request.post('/api/users/login/', {
    data: { email: fixtures.mcp.limitedEmail, password: fixtures.mcp.password },
  })
  expect(login.ok()).toBe(true)
}

test('the catalog and draft previews are private', async ({ request }) => {
  expect((await request.get('/api/products/')).status()).toBe(403)
  expect((await request.get('/bea-colour-study-single/')).status()).toBe(404)
  expect(
    (
      await request.get(
        '/api/preview/?collection=posts&slug=bea-colour-study-single',
      )
    ).status(),
  ).toBe(401)
})

test.describe.configure({ mode: 'serial' })
test('a shared product reflects edits and deactivation on every cached article', async ({
  request,
  page,
}) => {
  test.skip(
    !process.env.CI || Boolean(process.env.PLAYWRIGHT_BASE_URL),
    'Only the disposable loopback CI server has the synthetic tracking tag.',
  )
  // This context signs in for writes. The page context stays anonymous.
  await signIn(request)
  const stamp = Date.now()
  const created = await request.post('/api/products/', {
    data: {
      internalName: 'E2E shared ' + stamp,
      title: 'A study in lines',
      category: 'art-books',
      description: 'Trace the way a single line changes direction.',
      approval: 'approved',
      active: true,
      asin: 'BEADEMO123',
      notes: 'Internal rights review',
    },
  })
  expect(created.status()).toBe(201)
  const { doc } = await created.json()
  const fields = {
    blockType: 'productRecommendation',
    id: objectId(),
    variant: 'single',
    items: [{ id: objectId(), product: doc.id }],
  }
  const body = (items = fields.items, variant = 'single') =>
    withChildren(null, [
      {
        type: 'paragraph',
        version: 1,
        children: [
          { type: 'text', version: 1, text: 'Look at the first line.' },
        ],
      },
      blockNode({ ...fields, variant, items }),
    ])
  const article = {
    title: 'A line exercise',
    _status: 'published',
    publishedAt: '2018-01-01T00:00:00.000Z',
    visibility: 'public',
    content: body(),
  }
  const slugs = [`e2e-lines-${stamp}`, `e2e-lines-again-${stamp}`]
  const invalid = await request.post('/api/posts/?locale=en', {
    data: {
      ...article,
      slug: slugs[0],
      content: body([...fields.items, { id: objectId(), product: doc.id }]),
    },
  })
  expect(invalid.status()).toBe(400)
  for (const [index, slug] of slugs.entries()) {
    const created = await request.post('/api/posts/?locale=en', {
      data: {
        ...article,
        slug,
        content: body(fields.items, index === 0 ? 'single' : 'shop'),
      },
    })
    expect(created.status()).toBe(201)
  }

  async function readBoth() {
    return Promise.all(
      slugs.map(async (slug) => {
        const response = await page.request.get('/' + slug + '/')
        expect(response.status()).toBe(200)
        return response.text()
      }),
    )
  }
  for (const [index, html] of (await readBoth()).entries()) {
    expect(html).toContain('A study in lines')
    expect(html).toContain(index === 0 ? 'View on Amazon' : 'Shop now')
    expect(html).toContain(
      'https://www.amazon.com/dp/BEADEMO123/ref=nosim?tag=bea-e2e-20',
    )
    expect(html).not.toContain('Internal rights review')
  }
  const path = '/api/products/' + doc.id + '/'
  // An explicit locale in a REST body must win over the default on writes.
  const translated = await request.patch(path, {
    data: {
      locale: 'es',
      title: 'Un estudio de líneas',
      description: 'Sigue los cambios de dirección de una sola línea.',
    },
  })
  expect(translated.ok()).toBe(true)
  const update = await request.patch(path, {
    data: { title: 'Lines in motion' },
  })
  expect(update.ok()).toBe(true)
  const editions = await request.get(path + '?locale=all')
  expect((await editions.json()).title).toMatchObject({
    en: 'Lines in motion',
    es: 'Un estudio de líneas',
  })
  for (const html of await readBoth()) {
    expect(html).toContain('Lines in motion')
    expect(html).not.toContain('A study in lines')
  }
  const disable = await request.patch(path, { data: { active: false } })
  expect(disable.ok()).toBe(true)
  for (const html of await readBoth()) {
    expect(html).toContain('Look at the first line.')
    expect(html).not.toMatch(/Lines in motion|BEADEMO123|data-affiliate-link/)
  }
})

for (const variant of variants) {
  test(`editor preview of ${variant} has inseparable disclosures and no live links`, async ({
    page,
  }) => {
    await signIn(page.request)
    const response = await page.goto(
      '/api/preview/?collection=posts&slug=bea-colour-study-' + variant,
    )
    const recommendation = page.locator('.recommendation--' + variant)
    expect(await response?.text()).toContain(
      'As an Amazon Associate I earn from qualifying purchases.',
    )
    await expect(recommendation).toBeVisible()
    await expect(
      recommendation.locator('.recommendation__disclosure'),
    ).toHaveText(
      'We use affiliate links. As an Amazon Associate I earn from qualifying purchases.',
    )
    const count = { single: 1, reading: 2, materials: 2, shop: 1, carousel: 3 }[
      variant
    ]
    await expect(recommendation.locator('li')).toHaveCount(count)
    await expect(
      recommendation.getByText('Shop now', { exact: true }),
    ).toHaveCount(variant === 'carousel' || variant === 'shop' ? count : 0)
    await expect(
      recommendation.getByText('(paid link)', { exact: true }),
    ).toHaveCount(count)
    await expect(recommendation.locator('a[href*="amazon.com"]')).toHaveCount(0)
    await expect(recommendation.locator('ins')).toHaveCount(0)
    if (variant === 'shop' || variant === 'carousel') {
      await recommendation.scrollIntoViewIfNeeded()
      const cover = recommendation.locator('.recommendation__image img').first()
      await cover.evaluate((img: HTMLImageElement) => img.decode())
    }
    for (const width of [320, 390, 1440]) {
      await page.setViewportSize({ width, height: 900 })
      expect(
        await recommendation.evaluate((el) => el.scrollWidth <= el.clientWidth),
      ).toBe(true)
      if (variant === 'carousel') {
        const controls = recommendation.locator('.recommendation__controls')
        const track = recommendation.locator('.recommendation__track')
        const cards = track.locator('li')
        if (width < 704) {
          await expect(controls).toBeVisible()
          await expect(track.locator('li[inert]')).toHaveCount(2)
          await expect(
            recommendation.locator('[aria-roledescription="carousel"]'),
          ).toBeVisible()
          expect(
            await controls.evaluate((el) => el.clientHeight),
          ).toBeLessThanOrEqual(56)
          const peek = await track.evaluate((list) => {
            const [first, second] = [...list.children].map((item) =>
              item.getBoundingClientRect(),
            )
            const rect = list.getBoundingClientRect()
            return {
              left: first.left - rect.left,
              next: rect.right - second.left,
              width: first.width,
            }
          })
          expect(Math.abs(peek.left)).toBeLessThan(1)
          expect(peek.next).toBeGreaterThan(20)
          expect(peek.next).toBeLessThan(peek.width / 4)
        } else {
          await expect(controls).toBeHidden()
          await expect(track.locator('li[inert]')).toHaveCount(0)
          await expect(
            recommendation.locator('[aria-roledescription]'),
          ).toHaveCount(0)
          const row = await cards.evaluateAll((items) =>
            items.map((item) => {
              const { left, right, top, width } = item.getBoundingClientRect()
              const action = item
                .querySelector('.button')!
                .getBoundingClientRect()
              return { left, right, top, width, action: action.top }
            }),
          )
          expect(
            await track.evaluate((el) => el.scrollWidth),
          ).toBeLessThanOrEqual(704)
          for (const [index, item] of row.entries()) {
            expect(item.top).toBe(row[0].top)
            expect(item.action).toBe(row[0].action)
            expect(item.width).toBeGreaterThan(200)
            if (index) expect(item.left).toBeGreaterThan(row[index - 1].right)
          }
        }
      }
    }
  })
}

async function recommendationCopy(
  request: APIRequestContext,
  status: 'draft' | 'published',
  variant: 'materials' | 'carousel' = 'materials',
) {
  test.skip(
    Boolean(process.env.PLAYWRIGHT_BASE_URL),
    'Create temporary fixture posts only on the disposable local server.',
  )
  await signIn(request)
  const source = await request.get(
    '/api/posts/?where[slug][equals]=bea-colour-study-' +
      variant +
      '&draft=true&depth=0',
  )
  const [draft] = (await source.json()).docs
  const created = await request.post(
    '/api/posts/?locale=en&draft=' + (status === 'draft'),
    {
      data: {
        title: 'Materials preview',
        slug: 'e2e-' + variant + '-preview-' + Date.now(),
        content: draft.content,
        authors: draft.authors,
        visibility: 'public',
        publishedAt: '2018-01-01T00:00:00.000Z',
        _status: status,
      },
    },
  )
  expect(created.status()).toBe(201)
  const { doc } = await created.json()
  return doc as { id: number; slug: string }
}

test('an editor can change heading, order and layout in an open Live Preview', async ({
  page,
  baseURL,
}) => {
  test.setTimeout(60_000)
  const doc = await recommendationCopy(page.request, 'draft')
  await page.route('**/*', (route) =>
    new URL(route.request().url()).origin === baseURL
      ? route.continue()
      : route.abort(),
  )
  await page.setViewportSize({ width: 1400, height: 960 })
  await page.goto('/admin/collections/posts/' + doc.id + '/')
  await expect(
    page.getByText('BEA fixture — Matte colour paper', { exact: true }).first(),
  ).toBeVisible()
  if (!(await page.locator('iframe:visible').count())) {
    await page.getByRole('button', { name: 'Live Preview' }).first().click()
  }
  const frame = page.frameLocator('iframe:visible').first()
  const label = frame.locator('.recommendation__label')
  await expect(label).toHaveText('Try this technique')
  await expect(
    frame.locator('.site-header__actions[data-ready]'),
  ).toBeAttached()

  const heading = page.locator('main input[name$=heading]').first()
  await heading.fill('Materials for this project')
  await heading.blur()
  await expect(label).toHaveText('Materials for this project')
  await page.locator('main .array-actions__button').first().click()
  await page.getByText('Move Down', { exact: true }).click()
  await expect(frame.locator('.recommendation__title')).toHaveText([
    'Removable drafting tape',
    'Matte colour paper',
  ])
  // Switching presentation should preserve the edited heading and order.
  const selector = page.locator('main .rs__control')
  await selector
    .filter({ hasText: 'Materials and tools' })
    .click({ timeout: 8_000 })
  await page
    .getByText('Shop carousel', { exact: true })
    .click({ timeout: 8_000 })
  const carousel = frame.locator('.recommendation--carousel')
  await expect(carousel).toBeVisible()
  await expect(label).toHaveText('Materials for this project')
  await expect(carousel.locator('.recommendation__title')).toHaveText([
    'Removable drafting tape',
    'Matte colour paper',
  ])
  await expect(carousel.locator('.recommendation__controls')).toBeHidden()
  await expect(carousel.locator('li[inert]')).toHaveCount(0)
  await selector.filter({ hasText: 'Shop carousel' }).click({ timeout: 8_000 })
  await page
    .getByText('Materials and tools', { exact: true })
    .click({ timeout: 8_000 })
  await expect(
    frame.locator('.recommendation--materials .recommendation__title'),
  ).toHaveText(['Removable drafting tape', 'Matte colour paper'])
  await expect(frame.locator('[data-affiliate-link]')).toHaveCount(0)
})

test('keyboard navigation works with or without consent and sends one click only when granted', async ({
  page,
  request,
  context,
  baseURL,
}) => {
  test.skip(
    !process.env.CI,
    'Requires the loopback server with synthetic tags.',
  )
  const doc = await recommendationCopy(request, 'published')
  // Fulfil navigations ourselves. No connection to a merchant or Google.
  const destination =
    'https://www.amazon.com/dp/BEADEMO002/ref=nosim?tag=bea-e2e-20'
  await context.route('**/*', (route) => {
    const url = route.request().url()
    if (new URL(url).origin === baseURL) return route.continue()
    if (url === destination)
      return route.fulfill({ contentType: 'text/html', body: 'Fixture' })
    return route.abort()
  })
  await page.setViewportSize({ width: 1440, height: 960 })
  await page.goto('/' + doc.slug + '/')
  await expect(page.locator('.site-header__actions[data-ready]')).toBeAttached()
  const link = page.locator('a[data-affiliate-link]').first()
  await page.locator('.recommendation').scrollIntoViewIfNeeded()
  const events = () =>
    page.evaluate(() =>
      (
        window as unknown as { dataLayer: (IArguments & { event?: string })[] }
      ).dataLayer
        .map((entry) => entry.event ?? (entry[0] === 'event' ? entry[1] : ''))
        .filter((name) => String(name).startsWith('affiliate_product_')),
    )
  const consent = (value: string) =>
    page.evaluate((analytics_storage) => {
      const { gtag } = window as unknown as {
        gtag: (...args: unknown[]) => void
      }
      gtag('consent', 'update', { analytics_storage })
    }, value)
  async function follow() {
    const popup = context.waitForEvent('page')
    await link.press('Enter')
    const tab = await popup
    await expect(tab).toHaveURL(destination)
    await tab.waitForLoadState()
    expect(
      await tab.evaluate(() => ({
        isolated: window.opener === null,
        referrer: document.referrer,
      })),
    ).toEqual({
      isolated: true,
      referrer: baseURL + '/',
    })
    await tab.close()
  }
  await follow()
  expect(await events()).toEqual([])
  await consent('granted')
  const impressions = [
    'affiliate_product_impression',
    'affiliate_product_impression',
  ]
  await expect.poll(events).toEqual(impressions)
  await follow()
  await consent('denied')
  await follow()
  expect(await events()).toEqual([...impressions, 'affiliate_product_click'])
})

test('carousel buttons, thumbnails and keyboard move one product without moving the article', async ({
  page,
}) => {
  await signIn(page.request)
  await page.setViewportSize({ width: 390, height: 844 })
  await page.goto(
    '/api/preview/?collection=posts&slug=bea-colour-study-carousel',
  )
  const card = page.locator('.recommendation--carousel')
  const track = card.getByRole('list')
  const current = track.locator('li:not([inert])')
  await expect(current).toHaveCount(1)
  await expect(page.locator('.site-header__actions[data-ready]')).toBeAttached()
  await page.evaluate(() => document.fonts.ready)
  // Start with the entire carousel in view and the fixed masthead in place.
  // Otherwise Chromium can finish scrolling to the controls during the test.
  await card.evaluate((el) =>
    el.scrollIntoView({ block: 'center', behavior: 'instant' }),
  )
  await expect(page.locator('.site-header__spacer')).toBeAttached()
  await expect(card).toBeInViewport({ ratio: 0.99 })
  const position = () =>
    card.evaluate((el) => {
      const { height, top } = el.getBoundingClientRect()
      return { height, top, scroll: window.scrollY }
    })
  const start = await position()
  async function expectStable() {
    const now = await position()
    expect(now.scroll).toBe(start.scroll)
    expect(Math.abs(now.height - start.height)).toBeLessThan(1)
    expect(Math.abs(now.top - start.top)).toBeLessThan(1)
  }
  const next = card.getByRole('button', { name: 'Next product' })
  await next.click()
  await expect(current).toContainText('Round watercolour brushes')
  await expect(next).toBeFocused()
  await expect(card.getByRole('status')).toContainText('Product 2 of 3')
  await expectStable()
  await card
    .getByRole('button', { name: 'Show Porcelain mixing palette' })
    .click()
  await expect(current).toContainText('Porcelain mixing palette')
  const previousEdge = await track.evaluate(
    (list) =>
      list.children[1].getBoundingClientRect().right -
      list.getBoundingClientRect().left,
  )
  expect(previousEdge).toBeGreaterThan(20)
  expect(previousEdge).toBeLessThan(65)
  await expect(card.locator('[aria-current]')).toHaveAttribute(
    'aria-label',
    'Show Porcelain mixing palette',
  )
  await expectStable()
  await next.click()
  await expect(current).toContainText('Pocket watercolour set')
  await expectStable()
  await card.getByRole('button', { name: 'Previous product' }).click()
  await expect(current).toContainText('Porcelain mixing palette')
  await expectStable()
  // Tab back through the thumbnails, just as a keyboard reader would.
  for (let step = 0; step < 4; step++) await page.keyboard.press('Shift+Tab')
  await expect(track).toBeFocused()
  await expectStable()
  for (const [key, title] of [
    ['Home', 'Pocket watercolour set'],
    ['ArrowRight', 'Round watercolour brushes'],
    ['ArrowLeft', 'Pocket watercolour set'],
    ['End', 'Porcelain mixing palette'],
  ]) {
    await page.keyboard.press(key)
    await expect(current).toContainText(title)
    await expect(current).toBeInViewport({ ratio: 0.95 })
    await expectStable()
  }
  await page.setViewportSize({ width: 1440, height: 960 })
  await card.scrollIntoViewIfNeeded()
  await expect(current).toHaveCount(3)
  await expect(track).not.toHaveAttribute('tabindex')
  await expect(next).toBeHidden()
  for (const item of await current.all()) {
    await expect(item).toBeInViewport({ ratio: 0.95 })
  }
  await page.setViewportSize({ width: 390, height: 844 })
  await expect(current).toHaveCount(1)
  await expect(track).toHaveAttribute('tabindex', '0')
  await expect(next).toBeVisible()
})

test.describe('touch navigation', () => {
  test.use({
    viewport: { width: 390, height: 844 },
    hasTouch: true,
    isMobile: true,
  })

  test('swiping from the exposed edge snaps to the next card and back', async ({
    page,
    context,
  }) => {
    await signIn(page.request)
    await page.goto(
      '/api/preview/?collection=posts&slug=bea-colour-study-carousel',
    )
    const card = page.locator('.recommendation--carousel')
    const track = card.getByRole('list')
    await expect(track.locator('li[inert]')).toHaveCount(2)
    await expect(
      page.locator('.site-header__actions[data-ready]'),
    ).toBeAttached()
    await page.evaluate(() => document.fonts.ready)
    await card.evaluate((el) => el.scrollIntoView({ block: 'center' }))
    await expect(card).toBeInViewport({ ratio: 0.99 })
    const { left, right, y } = await track.evaluate((el) => {
      const rect = el.getBoundingClientRect()
      return { left: rect.left, right: rect.right, y: rect.top + 70 }
    })
    // Chromium drives native scrolling and CSS snap, including a touch
    // starting on the inert preview. No component methods are called.
    const session = await context.newCDPSession(page)
    for (const [x, distance, index] of [
      [right - 15, -220, 1],
      [left + 25, 220, 0],
    ]) {
      await session.send('Input.dispatchTouchEvent', {
        type: 'touchStart',
        touchPoints: [{ x, y }],
      })
      // Slow down before lifting the finger to avoid flinging past a card.
      for (let step = 1; step <= 16; step++) {
        const travel = distance * Math.sin((Math.PI * step) / 32)
        await session.send('Input.dispatchTouchEvent', {
          type: 'touchMove',
          touchPoints: [{ x: x + travel, y }],
        })
        await page.evaluate(() => new Promise(requestAnimationFrame))
      }
      await session.send('Input.dispatchTouchEvent', {
        type: 'touchEnd',
        touchPoints: [],
      })
      const item = track.locator('li').nth(index)
      await expect(item).not.toHaveAttribute('inert')
      await expect(item).toBeInViewport({ ratio: 0.99 })
      await expect(card.getByRole('status')).toContainText(
        `Product ${index + 1} of 3`,
      )
    }
  })
})

test.describe('without JavaScript', () => {
  test.use({ javaScriptEnabled: false })
  test('all carousel products and paid labels remain readable', async ({
    page,
  }) => {
    await signIn(page.request)
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto(
      '/api/preview/?collection=posts&slug=bea-colour-study-carousel',
      { waitUntil: 'domcontentloaded' },
    )
    const section = page.locator('.recommendation--carousel')
    await expect(section.locator('.recommendation__controls')).toBeHidden()
    const track = section.locator('.recommendation__track')
    await expect(track.locator('li')).toHaveCount(3)
    expect(await track.evaluate((el) => el.scrollWidth <= el.clientWidth)).toBe(
      true,
    )
    await expect(section.getByText('(paid link)', { exact: true })).toHaveCount(
      3,
    )
  })
})

test('count visible products across mobile and desktop without counting a peek or navigation', async ({
  page,
  request,
  baseURL,
  context,
}) => {
  test.skip(
    !process.env.CI,
    'Requires the loopback server with synthetic tags.',
  )
  const doc = await recommendationCopy(request, 'published', 'carousel')
  const destination =
    'https://www.amazon.com/dp/BEADEMO005/ref=nosim?tag=bea-e2e-20'
  await context.route('**/*', (route) => {
    const url = route.request().url()
    if (new URL(url).origin === baseURL) return route.continue()
    if (url === destination)
      return route.fulfill({ contentType: 'text/html', body: 'Fixture' })
    return route.abort()
  })
  await page.setViewportSize({ width: 390, height: 844 })
  await page.goto('/' + doc.slug + '/')
  const card = page.locator('.recommendation--carousel')
  const next = card.getByRole('button', { name: 'Next product' })
  const links = card
    .locator('li:not([inert])')
    .getByRole('link', { name: /Shop now/ })
  await expect(links).toHaveCount(1)
  await card.scrollIntoViewIfNeeded()
  await card.getByRole('list').focus()
  await page.keyboard.press('Tab')
  await expect(links).toBeFocused()
  await page.keyboard.press('Tab')
  await expect(
    card.getByRole('button', { name: 'Show Pocket watercolour set' }),
  ).toBeFocused()
  await page.evaluate(() => {
    const { gtag } = window as unknown as { gtag: (...args: unknown[]) => void }
    gtag('consent', 'update', { analytics_storage: 'granted' })
  })
  const events = () =>
    page.evaluate(() => {
      const { dataLayer } = window as unknown as {
        dataLayer: (IArguments & {
          event?: string
          product_position?: number
          block_variant?: string
        })[]
      }
      return dataLayer.flatMap((entry) => {
        const name = entry.event ?? (entry[0] === 'event' ? entry[1] : '')
        const fields = entry.event ? entry : entry[2]
        return fields?.block_variant === 'carousel'
          ? [[name, fields.product_position]]
          : []
      })
    })
  const first = ['affiliate_product_impression', 1]
  const second = ['affiliate_product_impression', 2]
  await expect.poll(events).toEqual([first])
  await next.click()
  await expect.poll(events).toEqual([first, second])
  await expect(links).toHaveAttribute('href', destination)
  const popup = context.waitForEvent('page')
  await links.press('Enter')
  const tab = await popup
  await expect(tab).toHaveURL(destination)
  await tab.close()
  await card.getByRole('button', { name: 'Previous product' }).click()
  await expect(links).toHaveAccessibleName(/Pocket watercolour set/)
  // Stay past the threshold on an already-counted slide.
  await page.waitForTimeout(1200)
  expect(await events()).toEqual([
    first,
    second,
    ['affiliate_product_click', 2],
  ])

  // The desktop row exposes the third product for the first time. Products
  // already seen on the phone stay deduplicated across the breakpoint.
  await page.setViewportSize({ width: 1440, height: 960 })
  await card.scrollIntoViewIfNeeded()
  await expect(links).toHaveCount(3)
  await links.first().focus()
  for (const index of [1, 2]) {
    await page.keyboard.press('Tab')
    await expect(links.nth(index)).toBeFocused()
  }
  await expect
    .poll(events)
    .toEqual([
      first,
      second,
      ['affiliate_product_click', 2],
      ['affiliate_product_impression', 3],
    ])
})
