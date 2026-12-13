import { expect, test } from '@playwright/test'

for (const width of [360, 1363]) {
  test('search clears a taller masthead at ' + width, async ({ page }) => {
    await page.setViewportSize({ width, height: 936 })
    await page.goto('/')
    const header = page.locator('.site-header')
    const open = header.getByRole('button', { name: 'Open search' })
    await expect(
      page.locator('.site-header__actions[data-ready]'),
    ).toBeVisible()
    // Simulate a translated header wrapping or a text-size change.
    await header.evaluate((node) => {
      node.style.minHeight = '182px'
    })
    await open.click()
    const search = page.locator('input[type="search"]:visible').first()
    await expect(search).toBeFocused()
    const close = page.getByRole('button', { name: 'Close search' })
    await expect(close).toBeVisible()
    await expect
      .poll(async () => {
        const bar = await header.boundingBox()
        const field = await search.boundingBox()
        const button = await close.boundingBox()
        if (!bar || !field || !button) return false
        return Math.min(field.y, button.y) >= bar.y + bar.height
      })
      .toBe(true)
    await page.keyboard.press('Escape')
    await expect(open).toBeFocused()
  })

  test('empty billboard retains space at ' + width, async ({ page }) => {
    await page.setViewportSize({ width, height: 936 })
    await page.goto('/')
    // Public CSS, without a live request to the ad network.
    const sample = await page.evaluateHandle(() => {
      const wrapper = document.createElement('div')
      wrapper.className = 'billboard'
      wrapper.innerHTML =
        '<div class="ad-slot" data-placement="home-mid"></div><div class="billboard__promo"><a href="/">Story</a></div>'
      document.body.append(wrapper)
      return wrapper
    })
    const initial = await sample.evaluate((el) => el.offsetHeight)
    expect(initial).toBeGreaterThanOrEqual(295)
    const after = await sample.evaluate((el) => {
      const slot = el.children[0] as HTMLElement
      slot.style.cssText = 'min-height:0;height:auto'
      slot.setAttribute('data-inline-house', '')
      const promo = el.children[1]
      const link = promo.children[0].getBoundingClientRect()
      const bounds = el.getBoundingClientRect()
      return {
        height: el.offsetHeight,
        visible: link.height > 0,
        inside: link.top >= bounds.top && link.bottom <= bounds.bottom,
      }
    })
    expect(after).toEqual({ height: initial, visible: true, inside: true })
    await sample.evaluate((el) =>
      el.children[0].removeAttribute('data-inline-house'),
    )
    expect(
      await sample.evaluate(
        (el) => el.children[1].getBoundingClientRect().height,
      ),
    ).toBe(0)
  })
}
