import { expect, test, type Page } from '@playwright/test'

import { fixtures } from './fixtures'

// Use the local suite's GA4 test tag. Keep the bootstrap queue in memory.
async function events(page: Page) {
  return page.evaluate(() => {
    const queue =
      (window as Window & { dataLayer?: IArguments[] }).dataLayer ?? []
    return queue
      .filter(
        (hit) => hit[0] === 'event' && String(hit[1]).startsWith('article_'),
      )
      .map((hit) => String(hit[1]))
  })
}

test('reading ends at the body, counts once and skips member teasers', async ({
  page,
}) => {
  await page.route('https://www.googletagmanager.com/**', (route) =>
    route.abort(),
  )
  await page.goto('/' + fixtures.readingGuide.slug + '/')
  await expect.poll(() => events(page)).toEqual(['article_exposure'])
  const end = page.locator('[data-article-end]')
  await end.scrollIntoViewIfNeeded()
  await expect
    .poll(() => events(page))
    .toEqual(['article_exposure', 'article_complete'])
  await page.locator('h1').first().scrollIntoViewIfNeeded()
  await end.scrollIntoViewIfNeeded()
  const links = page.locator('.read-next__item')
  const hrefs = await links.evaluateAll((nodes) =>
    nodes.map((node) => node.getAttribute('href')),
  )
  expect(new Set(hrefs).size).toBe(hrefs.length)
  await links.first().evaluate((link) => {
    link.addEventListener('click', (event) => event.preventDefault(), {
      once: true,
    })
    link.dispatchEvent(
      new MouseEvent('click', { bubbles: true, cancelable: true }),
    )
  })
  expect(await events(page)).toEqual([
    'article_exposure',
    'article_complete',
    'article_next_click',
  ])
  await page.goto('/' + fixtures.privatePost.slug + '/')
  await expect(page.locator('.prose--teaser')).toBeVisible()
  await expect(page.locator('[data-article-end]')).toHaveCount(0)
  expect(await events(page)).toEqual([])
})
