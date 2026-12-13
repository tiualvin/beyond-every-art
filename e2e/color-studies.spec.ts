import { expect, test } from '@playwright/test'

import { fixtures } from './fixtures'

for (const width of [360, 1440]) {
  test(
    'color comparisons and exact clipboard output at ' + width + 'px',
    async ({ page }) => {
      await page.setViewportSize({ width, height: 800 })
      await page.emulateMedia({ reducedMotion: 'reduce' })
      await page.addInitScript(() => {
        Object.defineProperty(navigator, 'clipboard', {
          value: {
            writeText: async (value: string) => {
              if (value === '#FFFFFF') throw new Error('Permission denied')
              document.documentElement.dataset.copied = value
            },
          },
        })
      })
      await page.goto('/' + fixtures.readingGuide.slug + '/')
      await expect(page.locator('.study')).toHaveCount(3)
      await expect(page.locator('.study__ramp > span')).toHaveCount(24)
      const mix = page.getByRole('checkbox', {
        name: 'Hide blue light and yellow ink',
      })
      await mix.press('Space')
      await expect(
        page.locator('.study__disks circle:last-child').first(),
      ).toHaveCSS('opacity', '0')
      const centers = page.locator('.study__gray')
      const gray = async () =>
        centers.evaluateAll((nodes) =>
          nodes.map((n) => getComputedStyle(n).backgroundColor),
        )
      const reference = Array(3).fill('rgb(128, 128, 128)')
      expect(await gray()).toEqual(reference)
      const surround = page.locator('.study__surround').first()
      const toggle = page.getByRole('checkbox', { name: 'Hide backgrounds' })
      await expect(surround).toHaveCSS('transition-duration', '0s')
      const before = await surround.boundingBox()
      await toggle.press('Space')
      await expect(toggle).toBeChecked()
      await expect(surround).toHaveCSS('background-color', 'rgba(0, 0, 0, 0)')
      expect(await gray()).toEqual(reference)
      expect((await surround.boundingBox())?.height).toBe(before?.height)
      await toggle.click()
      await expect(surround).toHaveCSS('background-color', 'rgb(213, 50, 50)')

      const palette = page.locator('table[data-palette]')
      await expect(palette.locator('.palette-name__chip')).toHaveCount(2)
      const copy = palette.getByRole('button', { name: 'Copy hex #E4002B' })
      await expect(copy).toBeEnabled()
      await copy.press('Enter')
      await expect(copy).toBeFocused()
      await expect(page.locator('html')).toHaveAttribute(
        'data-copied',
        '#E4002B',
      )
      await expect(copy).toContainText('Copied')
      await expect(copy).toContainText('Copy hex')
      await palette.getByRole('button', { name: 'Copy hex #FFFFFF' }).click()
      await expect(palette.getByRole('status').last()).toContainText('manually')
      expect(await page.evaluate(() => window.getSelection()?.toString())).toBe(
        '#FFFFFF',
      )
      expect(
        await page.evaluate(() => document.documentElement.scrollWidth),
      ).toBe(width)
    },
  )
}

test('a palette row label does not cover the code at 200% text', async ({
  page,
}) => {
  await page.setViewportSize({ width: 320, height: 800 })
  await page.goto('/' + fixtures.readingGuide.slug + '/')
  const palette = page.locator('table[data-palette]')
  const button = palette.getByRole('button', { name: 'Copy hex #E4002B' })
  await expect(button).toBeEnabled()
  const header = palette.getByRole('rowheader').first()
  await expect(header).toHaveCSS('position', 'sticky')
  await page.evaluate(() => {
    document.documentElement.style.fontSize = '200%'
  })
  await expect(header).toHaveCSS('position', 'static')
  await button.evaluate((el) =>
    el.scrollIntoView({ behavior: 'instant', inline: 'center' }),
  )
  const name = (await header.boundingBox())!
  const code = (await palette.locator('code').first().boundingBox())!
  expect(name.x + name.width).toBeLessThanOrEqual(code.x)
  expect(code.x + code.width).toBeLessThanOrEqual(320)
})

test('the diagrams work and values remain selectable with scripting off', async ({
  browser,
  baseURL,
}) => {
  const context = await browser.newContext({
    javaScriptEnabled: false,
    baseURL,
  })
  try {
    const page = await context.newPage()
    await page.goto('/' + fixtures.readingGuide.slug + '/')
    await page.getByRole('checkbox', { name: 'Hide backgrounds' }).check()
    await expect(page.locator('.study__surround').first()).toHaveCSS(
      'background-color',
      'rgba(0, 0, 0, 0)',
    )
    await expect(page.locator('.palette-code code').first()).toHaveText(
      '#E4002B',
    )
    await expect(page.locator('.palette-code__copy').first()).toBeHidden()
  } finally {
    await context.close()
  }
})
