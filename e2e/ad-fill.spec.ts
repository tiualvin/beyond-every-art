import { expect, test } from '@playwright/test'

import { observeFill } from '../lib/ads/observe-fill'

// Exercise the real observer and stylesheet in a browser without a publisher
// ID, network access, seeded content or an opt-in environment variable.
for (const [placement, width] of [
  ['article-inline-1', 390],
  ['article-inline-3', 1363],
  ['rail-1', 1363],
  ['article-end', 390],
] as const) {
  test(
    placement + ' recovers retained empty frames and yields to Google',
    async ({ page }) => {
      await page.setViewportSize({ width, height: 850 })
      const billboard = placement === 'article-end'
      const height = placement === 'rail-1' ? 250 : 280
      const inline = placement.startsWith('article-inline')
      const link = inline
        ? '<div class="inline-promo"><a class="inline-promo__item" href="#next"><span class="inline-promo__image"></span><span class="inline-promo__title">Another story</span></a></div>'
        : '<a href="#next">Another story</a>'
      await page.setContent(`<!doctype html>
      <div class="${billboard ? 'billboard' : placement === 'rail-1' ? 'rail__slot' : 'article__text'}">
        <div class="ad-slot" data-has-fallback="true" data-placement="${placement}">
          <p class="ad-slot__label">Advertisement</p>
          <ins class="adsbygoogle" style="display:block;height:${height}px">
            <iframe title="Fixture" style="display:block;border:0;width:100%;height:${height}px"></iframe>
          </ins>
          ${billboard ? '' : '<div class="ad-slot__fallback">' + link + '</div>'}
        </div>
        ${billboard ? '<div class="billboard__promo">' + link + '</div>' : ''}
      </div>`)
      await page.addStyleTag({ path: 'app/globals.css' })
      const frame = page.locator('iframe')
      const house = page.getByText('Another story')
      const label = page.getByText('Advertisement')
      const ins = page.locator('ins')
      const reservation = () =>
        page
          .locator('body > div')
          .evaluate((el) => el.getBoundingClientRect().height)
      const before = await reservation()
      // Production AdSense can also override the parent reservation.
      // A retained iframe then disappears, leaving only the 9px label.
      if (inline) {
        await page.locator('.ad-slot').evaluate((el) => {
          el.style.cssText =
            'height: auto !important; min-height: 0px !important;'
        })
      }
      await ins.evaluate((el) => el.setAttribute('data-ad-status', 'unfilled'))
      await page.addScriptTag({
        content: `(${observeFill.toString()})(document.querySelector("ins"), (outcome, source) => {
      document.body.dataset.result = outcome + '-' + source
    })`,
      })
      await expect(page.locator('body')).toHaveAttribute(
        'data-result',
        'unfilled-provider',
      )
      await expect(frame).toBeHidden()
      await expect(label).toBeHidden()
      expect(await reservation()).toBe(before)
      if (inline) {
        expect(
          await page
            .locator('.ad-slot')
            .evaluate((el) => el.getBoundingClientRect().height),
        ).toBeGreaterThanOrEqual(295)
      }
      await house.click({ trial: true, timeout: 3000 })
      for (const status of ['unfill-optimized', 'filled']) {
        await ins.evaluate(
          (el, value) => el.setAttribute('data-ad-status', value),
          status,
        )
        await expect(house).toBeHidden()
        await expect(label).toBeVisible()
        await expect(frame).toBeVisible()
        await expect(page.locator('body')).toHaveAttribute(
          'data-result',
          status === 'filled' ? 'filled-provider' : 'optimized-provider',
        )
        expect(await reservation()).toBe(before)
      }
      if (inline) {
        // Reserving 280px must still allow a taller paid creative.
        await ins.evaluate((el) => {
          el.style.height = '380px'
        })
        expect(await reservation()).toBe(before + 100)
      }
    },
  )
}

test('a silent loader is unknown and a late frame retains priority', async ({
  page,
}) => {
  await page.setContent(
    '<div><ins><iframe style="height:0"></iframe></ins></div>',
  )
  await page.clock.install()
  await page.addScriptTag({
    content: `(${observeFill.toString()})(document.querySelector("ins"), (outcome, source) => {
    document.body.dataset.result = outcome + '-' + source
  })`,
  })
  const slot = page.locator('div')
  await expect(slot).not.toHaveAttribute('data-inline-house')
  await page.clock.fastForward(3100)
  await expect(page.locator('body')).toHaveAttribute(
    'data-result',
    'unknown-timeout',
  )
  await expect(slot).toHaveAttribute('data-inline-house')
  await page.locator('iframe').evaluate((frame) => {
    frame.style.height = '250px'
  })
  await expect(slot).not.toHaveAttribute('data-inline-house')
  await expect(page.locator('body')).toHaveAttribute(
    'data-result',
    'unknown-timeout',
  )
  await page
    .locator('ins')
    .evaluate((el) => el.setAttribute('data-ad-status', 'filled'))
  await expect(page.locator('body')).toHaveAttribute(
    'data-result',
    'filled-provider',
  )
})
