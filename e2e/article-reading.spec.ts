import { expect, test } from '@playwright/test'

import { fixtures } from './fixtures'

for (const width of [360, 1440]) {
  test(`sections follow the rendered article at ${width}px`, async ({
    page,
  }) => {
    await page.setViewportSize({ width, height: 800 })
    await page.emulateMedia({ reducedMotion: 'reduce' })
    await page.goto(`/${fixtures.readingGuide.slug}/`)
    const nav = page.locator('.sections')
    const toggle = nav.locator('summary')
    await expect(toggle).toContainText('16')
    await expect(page.locator('.article__byline')).toContainText('min read')
    await expect(page.locator('.article__header h1')).toHaveCSS('opacity', '1')
    await expect(page.locator('.article__text .prose > p').first()).toHaveCSS(
      'text-align',
      width === 360 ? 'start' : 'justify',
    )
    await expect(nav).toHaveCSS('transition-duration', '0s')
    if (width === 1440) {
      await expect(toggle).toBeHidden()
      await page
        .locator('.rail__toc')
        .getByText('Study 3', { exact: true })
        .click()
      await expect(toggle).toContainText('3 / 16')
    }
    await expect(toggle).toBeVisible()
    expect(
      await page.evaluate(() => document.documentElement.scrollWidth),
    ).toBe(width)

    await toggle.press('Enter')
    await expect(nav.getByRole('link')).toHaveCount(16)
    const link = nav.getByRole('link', { name: 'Study 10', exact: true })
    const heading = page.getByRole('heading', { name: 'Study 10', exact: true })
    const id = await heading.getAttribute('id')
    expect(id).toBeTruthy()
    await expect(link).toHaveAttribute('href', '#' + id)
    await link.press('Enter')
    await expect(heading).toBeFocused()
    await expect(toggle).toContainText('10 / 16')
    await expect(nav.locator('ol')).toBeHidden()
    await expect.poll(() => page.evaluate(() => location.hash)).toBe('#' + id)
    await expect
      .poll(async () => {
        const bar = await toggle.boundingBox()
        const target = await heading.boundingBox()
        return bar && target && bar.y >= 0 && bar.y + bar.height <= target.y
      })
      .toBe(true)

    // A small reversal should not bring back the header, a real one should.
    await page.evaluate(() => window.scrollBy(0, -5))
    await expect(page.locator('.site-header--hidden')).toHaveCount(1)
    await page.evaluate(() => window.scrollBy(0, -90))
    await expect(
      page.locator('.site-header--fixed:not(.site-header--hidden)'),
    ).toHaveCount(1)
    await expect
      .poll(async () => {
        const bar = await toggle.boundingBox()
        const header = await page.locator('.site-header').boundingBox()
        return bar && header && bar.y >= Math.floor(header.height)
      })
      .toBe(true)

    await toggle.click()
    await nav.getByRole('link').first().focus()
    await page.keyboard.press('Escape')
    await expect(toggle).toBeFocused()
    await expect(nav.locator('ol')).toBeHidden()
    const faq = page.locator('.faq__summary')
    await faq.press('Space')
    await expect(page.locator('.faq__answer')).toBeVisible()
    await faq.press('Enter')
    await expect(page.locator('.faq__answer')).toBeHidden()

    if (width === 360) {
      const table = page.getByRole('region', { name: 'Compare the samples' })
      const first = table.locator('tr').first().locator('th').first()
      expect((await first.boundingBox())!.width).toBeLessThanOrEqual(124)
      await table.press('ArrowRight')
      await expect
        .poll(() => table.evaluate((el) => el.scrollLeft))
        .toBeGreaterThan(0)
      expect(await page.evaluate(() => window.scrollX)).toBe(0)
    }
  })
}

test('a gated teaser carries neither a full reading estimate nor a section list', async ({
  page,
}) => {
  await page.goto(`/${fixtures.privatePost.slug}/`)
  await expect(page.locator('.prose--teaser')).toBeVisible()
  await expect(page.locator('.sections')).toHaveCount(0)
  await expect(page.locator('.article__meta')).not.toContainText('min read')
})
