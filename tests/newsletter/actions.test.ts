import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

import {
  subscribeFromArticle,
  subscribeFromModal,
  subscribeToNewsletter,
} from '@/app/(frontend)/newsletter/actions'
import { FixedWindowRateLimiter } from '@/lib/security/rate-limit'

const { create, find, findByID, headers } = vi.hoisted(() => ({
  create: vi.fn(),
  find: vi.fn(),
  findByID: vi.fn(),
  headers: vi.fn(),
}))
vi.mock('@/lib/payload', () => ({
  getPayloadClient: async () => ({ create, find, findByID }),
}))
vi.mock('next/headers', () => ({ headers }))
vi.mock('next/navigation', () => ({
  redirect: (url: string) => {
    throw new Error(url)
  },
}))

const subscribePage = 'https://manage.kmail-lists.com/subscriptions/subscribe'
const url = `${subscribePage}?a=TEST01&g=YkdPSk`
const handoff = { status: 'continue', url }
const email = 'reader@example.test'
const noRows = { docs: [], totalDocs: 0 }
const existing = {
  docs: [{ id: 1, email, source: 'newsletter-page' }],
  totalDocs: 1,
}
let clientNumber = 0

function form(address = email, campaign?: string) {
  const data = new FormData()
  data.set('email', address)
  if (campaign) data.set('campaign', campaign)
  return data
}

beforeEach(() => {
  vi.stubEnv('KLAVIYO_SUBSCRIBE_PAGE_URL', url)
  vi.stubGlobal('fetch', vi.fn())
  headers.mockResolvedValue(
    new Headers({ 'x-forwarded-for': `192.0.2.${++clientNumber}` }),
  )
  find.mockResolvedValue(noRows)
})

afterEach(() => {
  try {
    // Repeating a site action must never contact the ESP, including when the
    // reader is already in Payload and may since have unsubscribed at Klaviyo.
    expect(fetch).not.toHaveBeenCalled()
  } finally {
    vi.unstubAllGlobals()
    vi.unstubAllEnvs()
    vi.restoreAllMocks()
    vi.resetAllMocks()
  }
})

describe('newsletter signup actions', () => {
  it('redirects the page to its next step with no address or provider URL in the redirect', async () => {
    await expect(
      subscribeToNewsletter(form('  Reader@Example.Test ')),
    ).rejects.toThrow(/^\/newsletter\/\?status=continue$/)
    expect(create).toHaveBeenCalledWith(
      expect.objectContaining({
        collection: 'newsletter-signups',
        data: { email, source: 'newsletter-page' },
      }),
    )
  })

  it('offers the same hosted form on a duplicate without rewriting the first source', async () => {
    await expect(subscribeFromModal(null, form())).resolves.toEqual(handoff)
    find.mockResolvedValue({
      ...existing,
      docs: [{ id: 1, email, source: 'subscribe-modal' }],
    })
    await expect(
      subscribeFromArticle(null, form(email, '27')),
    ).resolves.toEqual(handoff)
    expect(create).toHaveBeenCalledTimes(1)
    expect(findByID).not.toHaveBeenCalled()
    expect(create).toHaveBeenCalledWith(
      expect.objectContaining({ data: { email, source: 'subscribe-modal' } }),
    )
    expect(find).toHaveBeenCalledWith(
      expect.objectContaining({ where: { email: { equals: email } } }),
    )
  })

  it.each([
    [true, 'article-signup:studio-notes'],
    [false, 'article-signup'],
  ] as const)(
    'uses the stored article campaign when active=%s',
    async (active, source) => {
      findByID.mockResolvedValue({ id: 27, slug: 'studio-notes', active })
      const data = form(email, '27')
      data.set('source', 'forged-source')
      await expect(subscribeFromArticle(null, data)).resolves.toEqual(handoff)
      expect(create).toHaveBeenCalledWith(
        expect.objectContaining({ data: { email, source } }),
      )
    },
  )

  it('recovers a concurrent insert only after finding the address', async () => {
    find.mockResolvedValueOnce(noRows).mockResolvedValueOnce(existing)
    create.mockRejectedValueOnce(
      Object.assign(new Error('Unique constraint'), { code: '23505' }),
    )
    await expect(subscribeFromModal(null, form())).resolves.toEqual(handoff)
    expect(find).toHaveBeenCalledTimes(2)
    expect(find).toHaveBeenLastCalledWith(
      expect.objectContaining({ where: { email: { equals: email } } }),
    )
    expect(create).toHaveBeenCalledTimes(1)
  })

  it('reports a failed save when Payload rejects a field and there is no matching row', async () => {
    create.mockRejectedValueOnce(
      Object.assign(new Error('Invalid field'), { name: 'ValidationError' }),
    )
    await expect(subscribeFromModal(null, form())).resolves.toEqual({
      status: 'error',
    })
  })

  it.each(['', 'https://example.test/signup'])(
    'keeps local capture distinct from an unavailable handoff and permits an explicit retry (%j)',
    async (config) => {
      vi.stubEnv('KLAVIYO_SUBSCRIBE_PAGE_URL', config)
      await expect(subscribeToNewsletter(form())).rejects.toThrow(
        /^\/newsletter\/\?status=unavailable$/,
      )
      expect(create).toHaveBeenCalledTimes(1)

      vi.stubEnv('KLAVIYO_SUBSCRIBE_PAGE_URL', url)
      find.mockResolvedValue(existing)
      await expect(subscribeFromModal(null, form())).resolves.toEqual(handoff)
      expect(create).toHaveBeenCalledTimes(1)
    },
  )

  it.each([
    ['credentials', url.replace('https://', 'https://fixture:fixture@')],
    [
      'unapproved destination',
      url.replace('manage.kmail-lists.com', 'example.test'),
    ],
    ['plaintext HTTP', url.replace('https:', 'http:')],
    ['a different list', `${subscribePage}?a=TEST01&g=TEST02`],
    ['extra query data', `${url}&email=reader@example.test`],
    ['duplicate list parameter', `${url}&g=YkdPSk`],
    ['a fragment', `${url}#fixture`],
    ['a missing account', `${subscribePage}?g=YkdPSk`],
  ])('withholds a configured URL containing %s', async (_scenario, value) => {
    vi.stubEnv('KLAVIYO_SUBSCRIBE_PAGE_URL', value)
    await expect(subscribeFromModal(null, form())).resolves.toEqual({
      status: 'unavailable',
    })
  })

  it('rejects invalid and throttled article submissions before any address or campaign lookup', async () => {
    await expect(
      subscribeFromArticle(null, form('invalid', '27')),
    ).resolves.toEqual({ status: 'invalid' })
    vi.spyOn(FixedWindowRateLimiter.prototype, 'check').mockReturnValueOnce({
      allowed: false,
      remaining: 0,
      resetAt: Date.now() + 60_000,
    })
    await expect(
      subscribeFromArticle(null, form(email, '27')),
    ).resolves.toEqual({
      status: 'error',
    })
    expect(findByID).not.toHaveBeenCalled()
    expect(find).not.toHaveBeenCalled()
    expect(create).not.toHaveBeenCalled()
  })
})
