import { expect, test, type BrowserContext } from '@playwright/test'

import { fixtures } from './fixtures'

const subscribePage = fixtures.newsletter.subscribePage
const handoff = { name: 'Continue to Klaviyo', exact: true }
const providerVisit = { url: subscribePage, method: 'GET', body: null }

test.beforeEach(({ baseURL }) => {
  test.skip(
    !baseURL ||
      !['127.0.0.1', 'localhost', '[::1]'].includes(new URL(baseURL).hostname),
    'Signup tests use a disposable local site.',
  )
})

// Only the local app reaches the network. Capture requests to either Klaviyo
// domain so a new background request or form POST fails the assertions.
async function mockHostedForm(
  context: BrowserContext,
  baseURL: string,
  failFirstVisit = false,
) {
  const visits: Array<{ url: string; method: string; body: string | null }> = []
  const localOrigin = new URL(baseURL).origin
  await context.route('**/*', async (route) => {
    const request = route.request()
    const url = new URL(request.url())
    if (url.origin === localOrigin) return route.continue()
    if (!/(^|\.)(klaviyo\.com|kmail-lists\.com)$/.test(url.hostname)) {
      return route.abort()
    }

    visits.push({
      url: request.url(),
      method: request.method(),
      body: request.postData(),
    })
    const offline = failFirstVisit && visits.length === 1
    return route.fulfill({
      status: offline ? 503 : 200,
      contentType: 'text/html',
      body: offline
        ? '<h1>Temporarily unavailable</h1>'
        : '<h1>Hosted signup form</h1>',
    })
  })
  return visits
}

test('newsletter page allows a reader to retry a failed handoff with the same address', async ({
  page,
  context,
  baseURL,
}) => {
  const visits = await mockHostedForm(context, baseURL!, true)
  const email = 'playwright-newsletter-retry@example.test'
  for (const [attempt, heading] of [
    'Temporarily unavailable',
    'Hosted signup form',
  ].entries()) {
    await page.goto('/newsletter/')
    await page.getByRole('textbox', { name: 'Email address' }).fill(email)
    await page.getByRole('button', { name: 'Subscribe', exact: true }).click()
    await expect(page).toHaveURL(/\/newsletter\/?\?status=continue$/)
    const link = page.getByRole('link', handoff)
    await expect(link).toHaveAttribute('href', subscribePage)
    expect(visits).toHaveLength(attempt)
    await link.click()
    await expect(page.getByRole('heading', { name: heading })).toBeVisible()
  }
  expect(visits).toEqual([providerVisit, providerVisit])
})

test('header modal offers the hosted form in place and can be dismissed', async ({
  page,
  context,
  baseURL,
}) => {
  const visits = await mockHostedForm(context, baseURL!)
  await page.goto('/')
  await expect(page.locator('.site-header__actions[data-ready]')).toBeAttached()
  await page.locator('.site-header__subscribe').click()
  const dialog = page.getByRole('dialog')
  await dialog
    .getByLabel('Email address')
    .fill('playwright-header@example.test')
  await dialog.getByRole('button', { name: 'Subscribe', exact: true }).click()
  await expect(dialog.getByRole('link', handoff)).toHaveAttribute(
    'href',
    subscribePage,
  )
  expect(new URL(page.url()).pathname).toBe('/')
  await page.keyboard.press('Escape')
  await expect(dialog).toBeHidden()
  expect(visits).toEqual([])
})

test('inline article signup keeps the reader in place until they open the hosted form', async ({
  page,
  context,
  baseURL,
}) => {
  const visits = await mockHostedForm(context, baseURL!)
  const path = `/${fixtures.newsletter.articleSlug}/`
  await page.goto(path)
  const signup = page.locator('.module--signup')
  await signup
    .getByLabel('Email address')
    .fill('playwright-inline@example.test')
  await signup.getByRole('button', { name: 'Subscribe', exact: true }).click()
  const link = signup.getByRole('link', handoff)
  await expect(link).toHaveAttribute('href', subscribePage)
  expect(new URL(page.url()).pathname).toBe(path)
  expect(visits).toEqual([])
  await link.click()
  await expect(
    page.getByRole('heading', { name: 'Hosted signup form' }),
  ).toBeVisible()
  expect(visits).toEqual([providerVisit])
})

for (const [path, form] of [
  ['/', '.home-signup__form'],
  ['/journal/', '.newsletter-band__form'],
]) {
  test(`shared signup at ${path} offers the hosted form`, async ({
    page,
    context,
    baseURL,
  }) => {
    const visits = await mockHostedForm(context, baseURL!)
    await page.goto(path)
    const signup = page.locator(form)
    await signup
      .getByLabel('Email address')
      .fill('playwright-shared@example.test')
    await signup.getByRole('button', { name: 'Subscribe', exact: true }).click()
    await expect(page).toHaveURL(/\/newsletter\/?\?status=continue$/)
    await expect(page.getByRole('link', handoff)).toHaveAttribute(
      'href',
      subscribePage,
    )
    expect(visits).toEqual([])
  })
}
