import { expect, test } from '@playwright/test'

import { fixtures } from './fixtures'

for (const viewport of [
  { width: 390, height: 844 },
  { width: 360, height: 640 },
]) {
  test.describe(`homepage cover at ${viewport.width}×${viewport.height}`, () => {
    test.use({
      viewport,
      screen: viewport,
      deviceScaleFactor: 2,
      isMobile: true,
      hasTouch: true,
      javaScriptEnabled: false,
    })

    test('loads one mobile AVIF and navigates to the journal without JavaScript', async ({
      page,
    }) => {
      const coverRequests: string[] = []
      page.on('request', (request) => {
        if (new URL(request.url()).pathname.includes('/ultramarine-')) {
          coverRequests.push(request.url())
        }
      })

      await page.goto('/')
      const selected = await page
        .locator('.cover__art img')
        .evaluate(async (image: HTMLImageElement) => {
          await image.decode()
          return image.currentSrc
        })
      expect(new URL(selected).pathname).toMatch(
        /\/ultramarine-800(?:\.[^/.]+)?\.avif$/,
      )
      expect(coverRequests).toEqual([selected])
      await page.getByRole('link', { name: 'Read the journal' }).click()
      await expect(page).toHaveURL(/\/journal\/$/)
    })
  })
}

test.describe('representative public journeys', () => {
  test('just above the mobile crop breakpoint only the wide WebP loads', async ({
    page,
  }) => {
    await page.setViewportSize({ width: 641, height: 844 })
    const coverRequests: string[] = []
    page.on('request', (request) => {
      if (new URL(request.url()).pathname.includes('/ultramarine-')) {
        coverRequests.push(request.url())
      }
    })
    await page.goto('/')
    const selected = await page
      .locator('.cover__art img')
      .evaluate((image: HTMLImageElement) => image.currentSrc)

    expect(new URL(selected).pathname).toMatch(
      /\/ultramarine-(?:1080|1536)(?:\.[^/.]+)?\.webp$/,
    )
    expect(coverRequests).toEqual([selected])
  })

  test('homepage leads into the seeded journal', async ({ page }) => {
    await page.goto('/')

    // The cover's wording is editorial and changes with the design; what this
    // journey guards is that the page has exactly one first-level heading and
    // that it renders. Naming the copy here only made a redesign look like a
    // regression.
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible()
    await expect(
      page.getByText(fixtures.publicPost.title).first(),
    ).toBeVisible()
    await expect(
      page.getByRole('link', { name: 'Read the journal' }),
    ).toHaveAttribute('href', '/journal/')
  })

  for (const viewport of [
    { width: 390, height: 844 },
    { width: 360, height: 640 },
  ]) {
    test(`the newest story is discoverable at ${viewport.width}×${viewport.height}`, async ({
      page,
    }) => {
      await page.setViewportSize(viewport)
      await page.goto('/')
      await page.evaluate(() => document.fonts.ready)

      const latest = page.getByRole('region', { name: 'Latest', exact: true })
      // Other specs publish their own articles in parallel. Use the lead
      // chosen by the CMS on this request.
      const lead = latest.getByRole('link').filter({
        has: page.getByRole('heading', { level: 2 }),
      })
      await expect(lead).toHaveAttribute('href', /^\/[^/]+\/$/)
      await expect(lead.getByRole('heading', { level: 2 })).toBeInViewport({
        ratio: 1,
      })

      const horizontalOverflow = await page.evaluate(() => {
        const { clientWidth, scrollWidth } = document.documentElement
        return scrollWidth - clientWidth
      })
      expect(horizontalOverflow).toBe(0)
    })
  }

  test('journal and article preserve the public reading path', async ({
    page,
  }) => {
    await page.goto('/journal/')

    await expect(
      page.getByRole('heading', { level: 1, name: 'Journal' }),
    ).toBeVisible()
    await page.getByRole('link', { name: fixtures.publicPost.title }).click()
    await expect(page).toHaveURL(new RegExp(`/${fixtures.publicPost.slug}/?$`))
    await expect(
      page.getByRole('heading', { level: 1, name: fixtures.publicPost.title }),
    ).toBeVisible()
    await expect(
      page.getByRole('heading', {
        level: 2,
        name: 'Why the difference matters',
      }),
    ).toBeVisible()
  })

  test('page, tag, and author archives render seeded content', async ({
    page,
  }) => {
    await page.goto(`/${fixtures.page.slug}/`)
    await expect(
      page.getByRole('heading', { level: 1, name: fixtures.page.title }),
    ).toBeVisible()

    await page.goto(`/tag/${fixtures.tag.slug}/`)
    await expect(
      page.getByRole('heading', { level: 1, name: fixtures.tag.title }),
    ).toBeVisible()
    await expect(
      page.getByText(fixtures.publicPost.title).first(),
    ).toBeVisible()

    await page.goto(`/author/${fixtures.author.slug}/`)
    await expect(
      page.getByRole('heading', { level: 1, name: fixtures.author.title }),
    ).toBeVisible()
    await expect(
      page.getByText(fixtures.publicPost.title).first(),
    ).toBeVisible()
  })

  test('search returns a public article and noindexes result pages', async ({
    page,
  }) => {
    await page.goto('/search/')
    await page
      .getByRole('searchbox', { name: 'Search articles' })
      .fill('Titanium')
    // `exact`: the masthead's "Open search" button also contains "Search".
    await page.getByRole('button', { name: 'Search', exact: true }).click()

    await expect(page).toHaveURL(/\/search\/?\?q=Titanium$/)
    await expect(
      page.getByText(fixtures.publicPost.title).first(),
    ).toBeVisible()
    await expect(page.locator('meta[name="robots"]')).toHaveAttribute(
      'content',
      /noindex/,
    )
  })

  // The rail's signup used to be a plain link to /newsletter/, which took a
  // reader out of the piece they were half way through. It opens the masthead's
  // modal now — the same one the membership gate opens — and the thing worth
  // guarding is that it is still a real link underneath, so a click that lands
  // before hydration goes somewhere sensible rather than nowhere at all.
  test('the rail signup opens the subscribe modal without leaving the post', async ({
    page,
  }) => {
    await page.goto(`/${fixtures.publicPost.slug}/`)

    const signup = page.locator('.rail__signup').getByRole('link', {
      name: 'Join the list',
    })
    await expect(signup).toHaveAttribute('href', '/newsletter/')

    // The modal is React state inside `SiteChrome`; `data-ready` is how the
    // other specs wait for that component to hydrate before clicking anything
    // wired to it.
    await expect(
      page.locator('.site-header__actions[data-ready]'),
    ).toBeAttached()
    await signup.click()

    await expect(page.getByRole('dialog')).toBeVisible()
    await expect(page).toHaveURL(new RegExp(`/${fixtures.publicPost.slug}/?$`))
  })

  test('newsletter accepts an idempotent synthetic signup', async ({
    page,
  }) => {
    await page.goto('/newsletter/')
    await expect(
      page.getByRole('heading', { level: 1, name: 'Stay in the loop' }),
    ).toBeVisible()

    await page
      .getByRole('textbox', { name: 'Email address' })
      .fill('playwright-smoke@example.test')
    await page.getByRole('button', { name: 'Subscribe' }).click()

    await expect(page).toHaveURL(/\/newsletter\/?\?status=success$/)
    await expect(page.getByRole('status')).toContainText("You're subscribed")
  })
})
