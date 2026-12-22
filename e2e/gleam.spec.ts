import { test, expect } from '@playwright/test'

const pages = [
  '',
  'support/',
  'privacy/',
  'terms/',
  'data-deletion/',
  'licensing/',
]

for (const width of [320, 768, 1440]) {
  test(`Gleam navigation and reflow at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 })
    await page.emulateMedia({
      colorScheme: width === 768 ? 'dark' : 'light',
      reducedMotion: 'reduce',
    })
    const titles = new Set()
    for (const section of pages) {
      const path = '/gleam/' + section
      const response = await page.goto(path)
      expect(response?.status()).toBe(200)
      titles.add(await page.title())
      await expect(page.locator('link[rel=canonical]')).toHaveAttribute(
        'href',
        new RegExp(path + '$'),
      )
      await expect(page.locator('h1')).toHaveCount(1)
      await expect(page.locator('footer nav a')).toHaveCount(6)
      await expect(page.locator('footer [aria-current=page]')).toHaveAttribute(
        'href',
        path,
      )
      await expect(page.locator('body')).not.toContainText('[VERIFY')
      await expect(
        page.locator(
          'script[src*="googletagmanager"],script[src*="adsbygoogle"]',
        ),
      ).toHaveCount(0)
      await page.evaluate(() => document.fonts.ready)
      expect(
        await page.evaluate(() => document.documentElement.scrollWidth),
      ).toBeLessThanOrEqual(width)
    }
    expect(titles.size).toBe(6)
    await page.locator('footer').getByRole('link', { name: 'Overview' }).click()
    await expect(page).toHaveURL(/\/gleam\/$/)
    await page.getByRole('radio', { name: 'Blue' }).check()
    await expect(page.locator('#artwork img')).not.toHaveCSS('filter', 'none')
  })
}

test('draft notices stay out of public search results', async ({ request }) => {
  const sitemap = await (await request.get('/sitemap.xml')).text()
  expect(sitemap).toContain('/gleam/support/')
  for (const path of pages.slice(2)) {
    const html = await (await request.get('/gleam/' + path)).text()
    expect(html).toContain('noindex')
    expect(html).not.toContain('[VERIFY')
    expect(sitemap).not.toContain('/gleam/' + path)
  }
  expect((await request.get('/gleam/unknown/')).status()).toBe(404)
})

for (const javaScriptEnabled of [false, true]) {
  test.describe(`support with JavaScript ${javaScriptEnabled}`, () => {
    test.use({ javaScriptEnabled })
    test('opens FAQ and delivers a private message', async ({
      page,
      request,
    }) => {
      await page.goto('/gleam/support/')
      await page.locator('summary').first().click()
      await expect(page.locator('details[open] p')).toBeVisible()
      await page.getByLabel('Reply email').fill('gleam-test@example.org')
      await page.getByLabel('Topic').selectOption('Bug report')
      await page
        .getByLabel('Message (')
        .fill('Local test of support inbox delivery.')
      await page.getByRole('button', { name: 'Send request' }).click()
      await expect(page.locator('#contact [role=status]')).toContainText(
        'support inbox',
      )
      const result = await request.get('/api/app-requests/')
      expect([401, 403]).toContain(result.status())
    })
  })
}

test('rejects a filled honeypot without claiming delivery', async ({
  page,
}) => {
  await page.goto('/gleam/support/')
  await page.getByLabel('Reply email').fill('gleam-test@example.org')
  await page.getByLabel('Topic').selectOption('Bug report')
  await page
    .getByLabel('Message (')
    .fill('Honeypot test. This must never be stored.')
  await page
    .locator('input[name=website]')
    .evaluate((field: HTMLInputElement) => {
      field.value = 'spam'
    })
  await page.getByRole('button', { name: 'Send request' }).click()
  await expect(page.locator('#contact [role=alert]')).toContainText(
    'Check the email',
  )
  await expect(page.getByLabel('Reply email')).toBeVisible()
})
