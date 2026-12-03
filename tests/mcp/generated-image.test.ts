import type { PayloadRequest } from 'payload'
import sharp from 'sharp'
import { beforeEach, describe, expect, it, vi } from 'vitest'

import { getMissingFeaturedImages } from '../../lib/mcp/featured-image-backlog'
import { uploadGeneratedImage } from '../../lib/mcp/generated-image'
import { MAX_UPLOAD_BYTES } from '../../lib/mcp/upload'
import {
  fetchPublicBytes,
  OutboundFetchError,
} from '../../lib/security/outbound-fetch'

vi.mock('../../lib/security/outbound-fetch', async (importOriginal) => ({
  ...(await importOriginal<
    typeof import('../../lib/security/outbound-fetch')
  >()),
  fetchPublicBytes: vi.fn(),
}))
vi.mock('../../lib/mcp/audit', () => ({
  logMcpEvent: vi.fn(),
  mcpWriteLogEntry: vi.fn(),
}))

const download = vi.mocked(fetchPublicBytes)
const args = {
  file: {
    file_id: 'file_fixture',
    download_url: 'https://files.example.com/fixture?sig=private-test-value',
  },
  postId: 7,
  alt: 'A blue ceramic bowl on an ochre table',
}

function pack(bytes: Buffer, contentType: string | null = 'image/png') {
  return {
    bytes,
    contentType,
    resolvedAddress: '1.1.1.1',
    url: args.file.download_url,
  }
}

function setup({
  cover = null,
  workingCover = cover,
  missing = false,
  role = 'editor',
}: {
  cover?: number | null
  workingCover?: number | null
  missing?: boolean
  role?: string
} = {}) {
  let live = {
    id: 7,
    slug: 'studio-visit',
    _status: 'published',
    publishedAt: '2099-05-01T18:00:00.000Z',
    updatedAt: '2026-12-03T12:00:00.000Z',
    featuredImage: cover,
    excerpt: 'Live standfirst',
    title: { en: 'Studio visit', es: 'Visita al estudio' },
  }
  let working = {
    ...live,
    _status: 'draft',
    excerpt: 'Pending revision',
    featuredImage: workingCover,
  }
  let saved: { id: number; filename: string; url: string } | undefined
  const db = {
    beginTransaction: vi.fn(async () => 'test-transaction'),
    commitTransaction: vi.fn(),
    rollbackTransaction: vi.fn(),
    findVersions: vi.fn(async () => ({
      docs: [{ id: 81, updatedAt: working.updatedAt, version: working }],
    })),
    updateOne: vi.fn(
      async ({ data }: { data: { featuredImage: number } }) =>
        (live = { ...live, ...data }),
    ),
    updateVersion: vi.fn(
      async ({
        versionData,
      }: {
        versionData: { version: { featuredImage: number } }
      }) => {
        working = { ...working, ...versionData.version }
      },
    ),
  }
  const updateAccess = vi.fn(async () => true)
  const payload = {
    collections: { posts: { config: { access: { update: updateAccess } } } },
    find: vi.fn(async ({ collection }: { collection: string }) => ({
      docs:
        collection === 'media' ? (saved ? [saved] : []) : missing ? [] : [live],
    })),
    findByID: vi.fn(async () => live),
    create: vi.fn(
      async () =>
        (saved = {
          id: 99,
          filename: 'studio-visit.png',
          url: '/api/media/file/studio-visit.png',
        }),
    ),
    secret: 'generated-image-unit-test',
    db,
  }
  const req = {
    payload,
    user: role ? { id: 1, collection: 'users', role } : null,
  } as unknown as PayloadRequest
  return {
    req,
    payload,
    db,
    updateAccess,
    live: () => live,
    working: () => working,
  }
}

async function call(
  req: PayloadRequest,
  input: Record<string, unknown> = args,
) {
  const result = await uploadGeneratedImage.handler(input, req)
  return JSON.parse(result.content[0].text)
}

const raster = sharp({
  create: { width: 32, height: 16, channels: 3, background: 'blue' },
})

beforeEach(async () => {
  download.mockReset()
  download.mockResolvedValue(pack(await raster.clone().png().toBuffer()))
})

describe('uploadGeneratedImage', () => {
  it.each(['png', 'jpeg', 'webp'] as const)(
    'accepts a native %s file with only the two required reference fields',
    async (format) => {
      const { req, payload, db, live, working } = setup()
      download.mockResolvedValue(
        pack(
          await raster.clone().toFormat(format).toBuffer(),
          'application/octet-stream',
        ),
      )
      const before = live()
      const beforeDraft = working()

      expect(await call(req)).toMatchObject({
        outcome: 'assigned',
        mediaId: 99,
      })
      expect(download).toHaveBeenCalledWith(
        args.file.download_url,
        MAX_UPLOAD_BYTES,
        { httpsPortOnly: true },
      )
      expect(payload.create).toHaveBeenCalledWith(
        expect.objectContaining({
          collection: 'media',
          data: expect.objectContaining({
            aiGenerated: true,
            alt: args.alt,
            credit: 'AI-generated illustration',
            generatedUploadKey: expect.stringMatching(/^[a-f0-9]{64}$/),
          }),
          file: expect.objectContaining({ mimetype: `image/${format}` }),
          overrideAccess: false,
        }),
      )
      expect(db.updateOne).toHaveBeenCalledWith(
        expect.objectContaining({
          collection: 'posts',
          data: { featuredImage: 99, updatedAt: before.updatedAt },
          options: { atomic: true },
        }),
      )
      expect(db.commitTransaction).toHaveBeenCalled()
      expect(live()).toEqual({ ...before, featuredImage: 99 })
      expect(working()).toEqual({ ...beforeDraft, featuredImage: 99 })
    },
  )

  it.each([
    [
      'invalid signature',
      Buffer.from('<svg></svg>'),
      'image/png',
      /Unrecognised image/,
    ],
    [
      'invalid MIME',
      Buffer.from('<svg></svg>'),
      'image/svg+xml',
      /Unrecognised image/,
    ],
    [
      'oversized image',
      Buffer.alloc(MAX_UPLOAD_BYTES + 1),
      'image/png',
      /larger than/,
    ],
    [
      'corrupt raster',
      Buffer.from([0xff, 0xd8, 0xff, 0xff]),
      'image/jpeg',
      /corrupt/,
    ],
  ] as const)(
    'refuses %s before writing',
    async (_name, bytes, mime, message) => {
      const { req, payload } = setup()
      download.mockResolvedValue(pack(bytes, mime))
      await expect(call(req)).rejects.toThrow(message)
      expect(payload.create).not.toHaveBeenCalled()
    },
  )

  it('refuses a MIME declaration that disagrees with the image', async () => {
    const { req, payload } = setup()
    await expect(
      call(req, { ...args, file: { ...args.file, mime_type: 'image/webp' } }),
    ).rejects.toThrow(/MIME type does not match/)
    expect(payload.create).not.toHaveBeenCalled()
  })

  it('asks for a fresh file reference on expiry without echoing the signed URL', async () => {
    const { req, payload } = setup()
    download.mockRejectedValue(
      new OutboundFetchError(args.file.download_url, 403),
    )
    await expect(call(req)).rejects.toThrow(
      /^The ChatGPT file link expired or is inaccessible\. Select the image again to obtain a fresh native file reference\.$/,
    )
    expect(payload.create).not.toHaveBeenCalled()
  })

  it('gives unsupported hosts an actionable validation error', async () => {
    const { req } = setup()
    await expect(call(req, { ...args, file: undefined })).rejects.toThrow(
      /native file reference/,
    )
    expect(download).not.toHaveBeenCalled()
  })

  it('does not download for a missing article', async () => {
    const { req } = setup({ missing: true })
    await expect(call(req)).rejects.toThrow(/Article not found/)
    expect(download).not.toHaveBeenCalled()
  })

  it.each([{ cover: 17 }, { workingCover: 17 }])(
    'protects an existing cover by default',
    async (covers) => {
      const { req, payload, db } = setup(covers)
      expect(await call(req)).toMatchObject({
        outcome: 'skipped',
        featuredImageId: 17,
      })
      expect(download).not.toHaveBeenCalled()
      expect(payload.create).not.toHaveBeenCalled()
      expect(db.updateOne).not.toHaveBeenCalled()
    },
  )

  it('requires an explicit overwrite to replace an existing featured image', async () => {
    const { req, live } = setup({ cover: 17 })
    expect(await call(req, { ...args, overwrite: true })).toMatchObject({
      outcome: 'assigned',
    })
    expect(live().featuredImage).toBe(99)
  })

  it('checks dry-run eligibility without downloading or writing', async () => {
    const { req, payload, db } = setup()
    expect(await call(req, { ...args, dryRun: true })).toMatchObject({
      outcome: 'dryRun',
      postId: 7,
      wouldAssign: true,
    })
    expect(download).not.toHaveBeenCalled()
    expect(payload.create).not.toHaveBeenCalled()
    expect(db.updateOne).not.toHaveBeenCalled()
  })

  it('reuses media when a concurrent cover change interrupts assignment', async () => {
    const { req, payload, db } = setup()
    db.updateOne.mockImplementationOnce(async () => null as never)
    await expect(call(req)).rejects.toThrow(/Media 99 was saved/)
    expect(db.rollbackTransaction).toHaveBeenCalled()
    expect(await call(req)).toMatchObject({
      outcome: 'assigned',
      reused: true,
      mediaId: 99,
    })
    expect(download).toHaveBeenCalledTimes(1)
    expect(payload.create).toHaveBeenCalledTimes(1)
  })

  it('can upload to the Media library without an article', async () => {
    const { req, db } = setup()
    expect(
      await call(req, {
        file: args.file,
        alt: args.alt,
        assignFeaturedImage: false,
      }),
    ).toMatchObject({ outcome: 'uploaded', mediaId: 99 })
    expect(db.updateOne).not.toHaveBeenCalled()
  })

  it.each(['', 'author'])(
    'refuses an unauthorized request before touching Payload (%s)',
    async (role) => {
      const { req, payload } = setup({ role })
      await expect(call(req)).rejects.toThrow(
        /requires an editor or administrator/,
      )
      expect(payload.find).not.toHaveBeenCalled()
      expect(download).not.toHaveBeenCalled()
    },
  )

  it('checks post update access before an assign', async () => {
    const { req, updateAccess } = setup()
    updateAccess.mockResolvedValue(false)
    await expect(call(req)).rejects.toThrow()
    expect(download).not.toHaveBeenCalled()
  })
})

describe('getMissingFeaturedImages', () => {
  it('lists live first by default, paginates, and reports the total backlog', async () => {
    const { req, payload } = setup()
    const docs = [
      { id: 1, title: 'Draft', _status: 'draft' },
      {
        id: 2,
        title: 'Older live',
        slug: 'older',
        _status: 'published',
        publishedAt: '2020-01-01',
      },
      {
        id: 3,
        title: 'Scheduled',
        _status: 'published',
        publishedAt: '2099-01-01',
      },
      {
        id: 4,
        title: 'Newer live',
        slug: 'newer',
        _status: 'published',
        publishedAt: '2021-01-01',
        excerpt: 'An excerpt',
      },
      { id: 5, title: 'With a cover', _status: 'published', featuredImage: 18 },
    ]
    payload.find
      .mockResolvedValueOnce({ docs } as never)
      .mockResolvedValueOnce({ docs: [docs[0]] } as never)
    const result = await getMissingFeaturedImages.handler(
      { page: 1, limit: 2 },
      req,
    )
    expect(JSON.parse(result.content[0].text)).toMatchObject({
      page: 1,
      totalRemaining: 4,
      totalPages: 2,
      articles: [
        {
          id: 4,
          status: 'live',
          excerpt: 'An excerpt',
          hasFeaturedImage: false,
        },
        { id: 2, status: 'live' },
      ],
    })
    expect(payload.find).toHaveBeenCalledWith(
      expect.objectContaining({
        overrideAccess: false,
        fallbackLocale: false,
        locale: 'en',
      }),
    )
    expect(payload.create).not.toHaveBeenCalled()
  })

  it('uses the later of the English and translation publication dates', async () => {
    const { req, payload } = setup()
    payload.find.mockResolvedValueOnce({
      docs: [
        {
          id: 1,
          title: 'Visita',
          slug: 'visita',
          _status: 'published',
          publishedAt: '2020-01-01',
          translationStatus: 'published',
          translationPublishedAt: '2099-03-01',
        },
        {
          id: 2,
          title: 'Draft',
          _status: 'published',
          translationStatus: 'draft',
        },
      ],
    } as never)
    const result = await getMissingFeaturedImages.handler(
      { locale: 'es', status: 'scheduled' },
      req,
    )
    expect(JSON.parse(result.content[0].text)).toMatchObject({
      totalRemaining: 1,
      articles: [
        {
          id: 1,
          status: 'scheduled',
          publicationDate: '2099-03-01',
          url: expect.stringMatching(/\/es\/visita\/$/),
        },
      ],
    })
  })
})
