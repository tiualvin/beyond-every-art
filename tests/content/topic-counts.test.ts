import { afterEach, expect, it, vi } from 'vitest'

const { find, count } = vi.hoisted(() => ({
  find: vi.fn(),
  count: vi.fn(),
}))

vi.mock('@/lib/payload', () => ({
  getPayloadClient: async () => ({ find, count }),
}))

vi.mock('next/cache', () => ({
  unstable_cache: (read: () => unknown) => read,
}))

import { getTagsWithCounts } from '../../lib/content/queries'

afterEach(() => {
  vi.resetAllMocks()
  vi.useRealTimers()
})

it('counts subject tags once per live post with a single projected post read', async () => {
  const now = '2026-12-04T00:00:00.000Z'
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.setSystemTime(new Date(now))

  find
    .mockResolvedValueOnce({
      docs: [
        { id: 10, name: 'Studio', slug: 'studio' },
        { id: 20, name: 'Palette', slug: 'palette' },
        { id: 30, name: 'Colour', slug: 'colour' },
        { id: 40, name: 'Featured', slug: 'featured' },
        { id: 50, name: 'Unused', slug: 'unused' },
        { id: 60, name: '', slug: 'untitled' },
      ],
    })
    .mockResolvedValueOnce({
      docs: [
        { id: 1, tags: [10, 20, '20', 30, 40, 60, 999] },
        { id: 2, tags: [{ id: 20 }, 40] },
        { id: 3, tags: null },
      ],
    })

  await expect(getTagsWithCounts()).resolves.toEqual([
    { name: 'Palette', slug: 'palette', postCount: 2 },
    { name: 'Studio', slug: 'studio', postCount: 1 },
    { name: 'Colour', slug: 'colour', postCount: 1 },
  ])

  expect(find).toHaveBeenCalledTimes(2)
  expect(find).toHaveBeenCalledWith(
    expect.objectContaining({
      collection: 'posts',
      depth: 0,
      overrideAccess: true,
      pagination: false,
      limit: 0,
      select: { tags: true },
      where: {
        and: [
          { tags: { in: [10, 20, 30, 50] } },
          {
            and: [
              { _status: { equals: 'published' } },
              {
                or: [
                  { publishedAt: { less_than_equal: now } },
                  { publishedAt: { exists: false } },
                ],
              },
            ],
          },
        ],
      },
    }),
  )
  expect(count).not.toHaveBeenCalled()
})

it('skips the post read when there are no subjects', async () => {
  find.mockResolvedValueOnce({
    docs: [{ id: 40, name: 'Featured', slug: 'featured' }],
  })

  await expect(getTagsWithCounts()).resolves.toEqual([])
  expect(find).toHaveBeenCalledTimes(1)
  expect(count).not.toHaveBeenCalled()
})
