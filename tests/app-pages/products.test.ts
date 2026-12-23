import { describe, expect, it, vi } from 'vitest'
import { AppNotices, AppRequests } from '../../collections/AppSupport'
import { isReleased, readRequest, storeLink } from '../../lib/app-pages/content'
import { gleam } from '../../lib/app-pages/gleam'
import { productEntries } from '../../lib/app-pages/notices'

const find = vi.fn()
vi.mock('@/lib/payload', () => ({ getPayloadClient: async () => ({ find }) }))

describe('app documents', () => {
  const published = {
    key: 'gleam/privacy',
    _status: 'published',
    approved: true,
    effective: '2026-01-01',
    sections: [{ heading: 'Privacy', body: 'Approved text' }],
  }
  it('withholds unapproved, future and incomplete documents', () => {
    expect(isReleased(published, Date.parse('2026-01-02'))).toBe(true)
    for (const change of [
      { approved: false },
      { _status: 'draft' },
      { effective: 'invalid' },
      { effective: '2999-01-01' },
      { sections: [] },
      ...Object.values(gleam.drafts).map((sections) => ({ sections })),
    ]) {
      expect(
        isReleased({ ...published, ...change }, Date.parse('2026-01-02')),
      ).toBe(false)
    }
  })
  it('only lists released documents and stable routes in the sitemap', async () => {
    find.mockResolvedValue({
      docs: [published, { ...published, key: 'gleam/terms', approved: false }],
    })
    expect(await productEntries(gleam, 'https://example.org')).toEqual(
      ['', 'support/', 'privacy/'].map((slug) => ({
        url: 'https://example.org/gleam/' + slug,
      })),
    )
  })
  it('accepts only available Apple listings', () => {
    const url = 'https://apps.apple.com/us/app/example/id12345678'
    expect(storeLink('available', url)).toBe(url)
    expect(storeLink('concept', url)).toBeNull()
    for (const bad of [
      'javascript:alert(1)',
      'https://apps.apple.com.example.com/app/id1',
      'https://apps.apple.com/',
    ])
      expect(storeLink('available', bad)).toBeNull()
  })
})
describe('support requests', () => {
  const data = {
    topic: 'Artwork rights',
    email: 'support-test@example.org',
    message: 'Please check the license.',
  }
  function form() {
    const form = new FormData()
    for (const [k, v] of Object.entries(data)) form.set(k, v)
    return form
  }
  it('preserves the request and ignores attempts to mark resolved', () => {
    const valid = form()
    valid.set('resolved', 'true')
    expect(readRequest(valid)).toEqual(data)
  })
  it('rejects malformed, duplicate and spam fields', () => {
    for (const [key, value] of [
      ['website', 'spam'],
      ['topic', 'other'],
      ['email', 'invalid'],
      ['email', 'a'.repeat(256) + '@example.com'],
      ['message', '      '],
      ['message', 'a'.repeat(3001)],
    ]) {
      const input = form()
      input.set(key, value)
      expect(readRequest(input)).toBeNull()
    }
    const input = form()
    input.append('topic', 'Purchases')
    expect(readRequest(input)).toBeNull()
  })
  it('restricts both collections and history to admins', async () => {
    for (const collection of [AppNotices, AppRequests])
      for (const rule of Object.values(collection.access ?? {})) {
        for (const role of [null, 'author', 'editor', 'admin']) {
          expect(
            await rule({ req: { user: role ? { role } : null } } as never),
          ).toBe(role === 'admin')
        }
      }
  })
})
