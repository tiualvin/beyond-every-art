import { expect, test } from '@playwright/test'
import { fixtures } from './fixtures'
import { variants } from '../lib/affiliates/catalog'
import { blockNode, objectId, withChildren } from '../lib/mcp/placement'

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
  const login = await request.post('/api/users/login/', {
    data: { email: fixtures.mcp.limitedEmail, password: fixtures.mcp.password },
  })
  expect(login.ok()).toBe(true)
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
  const body = (items = fields.items) =>
    withChildren(null, [
      {
        type: 'paragraph',
        version: 1,
        children: [
          { type: 'text', version: 1, text: 'Look at the first line.' },
        ],
      },
      blockNode({ ...fields, items }),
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
  for (const slug of slugs) {
    const created = await request.post('/api/posts/?locale=en', {
      data: { ...article, slug },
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
  for (const html of await readBoth()) {
    expect(html).toContain('A study in lines')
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
    const login = await page.request.post('/api/users/login/', {
      data: {
        email: fixtures.mcp.limitedEmail,
        password: fixtures.mcp.password,
      },
    })
    expect(login.ok()).toBeTruthy()
    const response = await page.goto(
      '/api/preview/?collection=posts&slug=bea-colour-study-' + variant,
    )
    const recommendation = page.locator('.recommendation--' + variant)
    expect(await response?.text()).toContain(
      'As an Amazon Associate I earn from qualifying purchases.',
    )
    await expect(recommendation).toBeVisible()
    await expect(recommendation.locator('li')).toHaveCount(
      variant === 'single' ? 1 : 2,
    )
    await expect(
      recommendation.getByText('(paid link)', { exact: true }),
    ).toHaveCount(variant === 'single' ? 1 : 2)
    await expect(recommendation.locator('a[href*="amazon.com"]')).toHaveCount(0)
    await expect(recommendation.locator('ins')).toHaveCount(0)
    for (const width of [320, 390, 1440]) {
      await page.setViewportSize({ width, height: 900 })
      expect(
        await recommendation.evaluate((el) => el.scrollWidth <= el.clientWidth),
      ).toBe(true)
    }
  })
}
