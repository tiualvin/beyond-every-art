import type { PayloadRequest } from 'payload'
import { beforeEach, describe, expect, it, vi } from 'vitest'

import { readLocaleWorkQueue } from '../../lib/i18n/locale-work-queue'
import { mcpTools } from '../../lib/mcp/tools'
import { capabilityDocument, TOOL_GROUP } from '../../lib/oauth/capabilities'

vi.mock('../../lib/i18n/locale-work-queue', async (importOriginal) => ({
  ...(await importOriginal<
    typeof import('../../lib/i18n/locale-work-queue')
  >()),
  readLocaleWorkQueue: vi.fn(),
}))

const read = vi.mocked(readLocaleWorkQueue)
const tool = mcpTools.find(({ name }) => name === 'localeWorkQueue')!
const user = { collection: 'users', id: 7, role: 'author' }
const payload = {}
const req = { payload, user, locale: 'de' } as unknown as PayloadRequest

beforeEach(() => {
  read.mockReset()
})

describe('localeWorkQueue MCP tool', () => {
  it('returns the shared queue with the caller and filters intact', async () => {
    const args = {
      locale: 'fr',
      status: 'published',
      reason: 'english-content-changed',
      page: 2,
      limit: 20,
    }
    const queue = {
      rows: [],
      coverChanges: [],
      page: 2,
      limit: 20,
      hasNextPage: false,
    }
    read.mockResolvedValueOnce(queue)

    const result = await tool.handler(args, req, undefined)

    expect(read).toHaveBeenCalledExactlyOnceWith(payload, { ...args, user })
    expect(req.locale).toBe('de')
    expect(result).toEqual({
      content: [{ type: 'text', text: JSON.stringify(queue) }],
    })
  })

  it('is read-only and separately grantable, defaulting off', () => {
    expect(tool.annotations?.readOnlyHint).toBe(true)
    expect(tool.defaultEnabled).toBe(false)
    expect(
      capabilityDocument(new Set(['posts.find']))[TOOL_GROUP],
    ).toHaveProperty('localeWorkQueue', false)
    expect(
      capabilityDocument(new Set(['tool.localeWorkQueue']))[TOOL_GROUP],
    ).toHaveProperty('localeWorkQueue', true)
  })

  it('refuses an unauthenticated request before reading', async () => {
    await expect(
      tool.handler({}, { ...req, user: null }, undefined),
    ).rejects.toThrow(/authenticated/)
    expect(read).not.toHaveBeenCalled()
  })

  it.each([
    { locale: 'fr-FR' },
    { status: 'unknown' },
    { reason: 'typo' },
    { page: 0 },
    { limit: 101 },
  ])('rejects invalid queue filters %o before reading', async (args) => {
    await expect(tool.handler(args, req, undefined)).rejects.toThrow()
    expect(read).not.toHaveBeenCalled()
  })
})
