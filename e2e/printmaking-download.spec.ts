import { createHash } from 'node:crypto'

import { expect, test } from '@playwright/test'

test('serves the exact printmaking worksheet without redirecting or indexing it', async ({
  request,
}) => {
  const path = '/downloads/printmaking-look-guess-verify.pdf'
  const options = { maxRedirects: 0 }
  const get = await request.get(path, options)
  for (const response of [await request.head(path, options), get]) {
    expect(response.status()).toBe(200)
    expect(response.headers()['content-type']).toMatch(
      /^application\/pdf(?:;|$)/i,
    )
    expect(response.headers()['x-robots-tag']).toBe('noindex')
    expect(response.headers()['content-disposition'] ?? '').not.toMatch(
      /^attachment/i,
    )
  }
  const body = await get.body()
  expect(body.subarray(0, 5).toString('ascii')).toBe('%PDF-')
  expect(createHash('sha256').update(body).digest('hex')).toBe(
    '0879e2817bd7e9ef05df6dbbbedcbbf773588e3881689da0ac2ba0df8a528750',
  )
})
