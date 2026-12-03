import { EventEmitter } from 'node:events'

import { afterEach, describe, expect, it, vi } from 'vitest'

import { fetchPublicBytes } from '../../lib/security/outbound-fetch'

const { lookup, request } = vi.hoisted(() => ({
  lookup: vi.fn(),
  request: vi.fn(),
}))
vi.mock('node:dns/promises', () => ({ lookup }))
vi.mock('node:https', () => ({ request }))

const initialUrl = 'https://files.example.test/image?signature=fixture-secret'

function respond(
  statusCode: number,
  headers: Record<string, string> = {},
  chunks: Buffer[] = [],
) {
  request.mockImplementationOnce((_options, handleResponse) => {
    const req = new EventEmitter()
    const res = Object.assign(new EventEmitter(), {
      statusCode,
      headers,
      destroy: vi.fn(),
    })
    return Object.assign(req, {
      end: () => {
        handleResponse(res)
        for (const chunk of chunks) res.emit('data', chunk)
        res.emit('end')
      },
    })
  })
}

afterEach(() => {
  lookup.mockReset()
  request.mockReset()
  vi.useRealTimers()
})

describe('downloading native image files', () => {
  it('pins the connection and refuses a redirect to a non-public destination', async () => {
    lookup.mockResolvedValueOnce([{ address: '1.1.1.1', family: 4 }])
    respond(302, { location: 'https://internal.example.test/redirect' })
    lookup.mockResolvedValueOnce([{ address: '192.168.1.1', family: 4 }])

    await expect(
      fetchPublicBytes(initialUrl, 8, { httpsPortOnly: true }),
    ).rejects.toThrow(/not a public address/)
    expect(request).toHaveBeenCalledTimes(1)
    const [options] = request.mock.calls[0]
    expect(options.path).toBe('/image?signature=fixture-secret')
    expect(options.headers).not.toHaveProperty('Authorization')
    const callback = vi.fn()
    options.lookup('files.example.test', {}, callback)
    expect(callback).toHaveBeenCalledWith(null, '1.1.1.1', 4)
  })

  it('enforces the byte cap against the stream even without a content length', async () => {
    lookup.mockResolvedValueOnce([{ address: '1.1.1.1', family: 4 }])
    respond(200, {}, [Buffer.alloc(5), Buffer.alloc(4)])
    await expect(fetchPublicBytes(initialUrl, 8)).rejects.toThrow(/larger than/)
  })

  it('starts the total deadline before DNS and opens no socket after timeout', async () => {
    vi.useFakeTimers()
    let finishLookup: (value: unknown) => void = () => {}
    lookup.mockReturnValueOnce(
      new Promise((resolve) => {
        finishLookup = resolve
      }),
    )
    const fetch = fetchPublicBytes(initialUrl, 8)
    const assertion = expect(fetch).rejects.toThrow(/too long to download/)
    await vi.advanceTimersByTimeAsync(10_000)
    await assertion
    finishLookup([{ address: '1.1.1.1', family: 4 }])
    await Promise.resolve()
    expect(request).not.toHaveBeenCalled()
  })

  it('returns an actionable status without exposing signed URL details', async () => {
    lookup.mockResolvedValueOnce([{ address: '1.1.1.1', family: 4 }])
    respond(403)
    await expect(fetchPublicBytes(initialUrl, 8)).rejects.toMatchObject({
      status: 403,
      message: 'files.example.test answered 403 rather than serving an image.',
    })
  })
})
