import { createHmac } from 'node:crypto'

import {
  commitTransaction,
  executeAccess,
  initTransaction,
  killTransaction,
  type PayloadRequest,
  type Where,
} from 'payload'
import sharp from 'sharp'
import { z } from 'zod'

import { isEditor } from '../../access/roles'
import { CONTENT_TAGS, revalidateContent } from '../cache/content'
import { DEFAULT_LOCALE } from '../i18n/locales'
import {
  fetchPublicBytes,
  OutboundFetchError,
} from '../security/outbound-fetch'
import { logMcpEvent, mcpWriteLogEntry } from './audit'
import { MAX_UPLOAD_BYTES, vetImageBytes } from './upload'

const nativeFileRequired =
  'ChatGPT must supply a native file reference with file_id and download_url. ' +
  'Use a ChatGPT plugin session that supports file inputs and select the generated image in that session.'

const parameters = {
  file: z
    .strictObject(
      {
        download_url: z.string({ error: nativeFileRequired }).min(1).max(8192),
        file_id: z.string({ error: nativeFileRequired }).trim().min(1).max(512),
        mime_type: z.string().max(100).optional(),
        file_name: z.string().max(255).optional(),
      },
      { error: nativeFileRequired },
    )
    .describe(nativeFileRequired),
  postId: z
    .union([z.string().trim().min(1), z.number().int().positive()])
    .optional(),
  slug: z
    .string()
    .trim()
    .min(1)
    .optional()
    .describe(
      'English article slug. Use the ID for a translated backlog result.',
    ),
  alt: z.string().trim().min(1).describe('Describe what the image shows.'),
  filename: z
    .string()
    .optional()
    .describe(
      'Preferred SEO-friendly filename. The extension is determined from the image.',
    ),
  caption: z.string().optional(),
  credit: z.string().default('AI-generated illustration'),
  assignFeaturedImage: z.boolean().default(true),
  overwrite: z.boolean().default(false),
  dryRun: z
    .boolean()
    .default(false)
    .describe(
      'Check article and overwrite eligibility without downloading or writing.',
    ),
}

const inputSchema = z.object(parameters)
const allowedMimes = new Set(['image/png', 'image/jpeg', 'image/webp'])

type ID = number | string
type Article = {
  id: ID
  slug?: string
  updatedAt: string
  _status?: string
  featuredImage?: ID | null
}
type CoverVersion = {
  id: ID
  updatedAt: string
  version: { featuredImage?: ID | null }
}

const postSelect = {
  slug: true,
  updatedAt: true,
  _status: true,
  featuredImage: true,
} as const

function reads(req: PayloadRequest) {
  return {
    depth: 0,
    fallbackLocale: false,
    locale: DEFAULT_LOCALE,
    overrideAccess: false,
    req,
    user: req.user,
  } as const
}

async function findTarget(
  req: PayloadRequest,
  postId: ID | undefined,
  slug?: string,
) {
  const result = await req.payload.find({
    ...reads(req),
    collection: 'posts',
    limit: 2,
    select: postSelect,
    where:
      postId !== undefined
        ? { id: { equals: postId } }
        : { slug: { equals: slug } },
  })
  const [post, second] = result.docs as unknown as Article[]
  if (
    !post ||
    (postId !== undefined && slug !== undefined && slug !== post.slug)
  ) {
    throw new Error(
      'Article not found. Check its ID or English slug and your post access.',
    )
  }
  if (second)
    throw new Error('More than one article has that slug. Use postId.')
  return post
}

async function latestVersion(req: PayloadRequest, id: ID) {
  const { docs } = await req.payload.db.findVersions({
    collection: 'posts',
    req,
    limit: 1,
    pagination: false,
    sort: ['-updatedAt', '-id'],
    select: { updatedAt: true, version: { featuredImage: true } },
    where: { parent: { equals: id } },
  })
  return docs[0] as CoverVersion | undefined
}

async function downloadImage(
  file: z.infer<typeof parameters.file>,
  name: string,
) {
  const declared = file.mime_type?.trim().toLowerCase()
  if (declared && !allowedMimes.has(declared)) {
    throw new Error('The file must be a PNG, JPEG or WebP image.')
  }

  let fetched
  try {
    fetched = await fetchPublicBytes(file.download_url, MAX_UPLOAD_BYTES, {
      httpsPortOnly: true,
    })
  } catch (error) {
    const status =
      error instanceof OutboundFetchError ? error.status : undefined
    if (status && [401, 403, 404, 410].includes(status)) {
      throw new Error(
        'The ChatGPT file link expired or is inaccessible. Select the image again to obtain a fresh native file reference.',
      )
    }
    throw new Error(
      'Could not download the ChatGPT image. Use a fresh native file reference with a public HTTPS download endpoint. The limit is 8 MB and 10 seconds.',
    )
  }

  const raw = vetImageBytes(fetched.bytes, name)
  const contentType = fetched.contentType?.split(';', 1)[0].trim().toLowerCase()
  if (
    (declared && declared !== raw.mimetype) ||
    (contentType &&
      contentType !== 'application/octet-stream' &&
      contentType !== raw.mimetype)
  ) {
    throw new Error(
      'The declared MIME type does not match the image bytes. Send a PNG, JPEG or WebP.',
    )
  }

  // Decode and re-encode a bounded raster, stripping embedded metadata. Payload
  // then generates the same card and Open Graph derivatives as other uploads.
  let bytes: Buffer
  try {
    bytes = await sharp(raw.data, {
      limitInputPixels: 24_000_000,
      failOn: 'warning',
    })
      .autoOrient()
      .toBuffer()
  } catch {
    throw new Error('The image is corrupt or exceeds the 24 megapixel limit.')
  }
  return vetImageBytes(bytes, name)
}

async function findUpload(req: PayloadRequest, key: string) {
  const { docs } = await req.payload.find({
    ...reads(req),
    collection: 'media',
    limit: 1,
    where: { generatedUploadKey: { equals: key } },
    select: { filename: true, url: true },
  })
  return docs[0]
}

async function upload(
  req: PayloadRequest,
  input: z.infer<typeof inputSchema>,
  post?: Article,
) {
  // Stable across fresh signed URLs, scoped to the editor and resolved article.
  // Persist only the keyed hash so a partial association can be retried after
  // the temporary URL expires or the server restarts.
  const generatedUploadKey = createHmac('sha256', req.payload.secret)
    .update(
      JSON.stringify([req.user!.id, post?.id ?? null, input.file.file_id]),
    )
    .digest('hex')
  const prior = await findUpload(req, generatedUploadKey)
  if (prior) return { media: prior, reused: true }

  const file = await downloadImage(
    input.file,
    input.filename ?? post?.slug ?? input.alt,
  )
  try {
    const media = await req.payload.create({
      ...reads(req),
      collection: 'media',
      data: {
        aiGenerated: true,
        alt: input.alt,
        caption: input.caption,
        credit: input.credit,
        generatedUploadKey,
      },
      file,
    })
    return { media, reused: false }
  } catch {
    // A concurrent upload may have won the unique-key write.
    const winner = await findUpload(req, generatedUploadKey)
    if (winner) return { media: winner, reused: true }
    throw new Error(
      'Payload could not save the image. Check media permissions and storage, then retry the tool.',
    )
  }
}

function sameCover(value: ID | null | undefined): Where {
  return {
    featuredImage: value == null ? { exists: false } : { equals: value },
  }
}

async function assignCover(
  req: PayloadRequest,
  post: Article,
  before: CoverVersion | undefined,
  mediaId: ID,
) {
  const ownsTransaction = await initTransaction(req)
  if (!ownsTransaction)
    throw new Error('Could not start a transaction for the featured image.')
  try {
    // A normal Payload update here could promote the newest draft into the
    // live row. Patch only the shared upload relationship. The expected image
    // prevents clobbering a cover added after this tool decided to proceed.
    const updated = await req.payload.db.updateOne({
      collection: 'posts',
      data: { featuredImage: mediaId, updatedAt: post.updatedAt },
      options: { atomic: true },
      req,
      where: {
        and: [
          { id: { equals: post.id } },
          { updatedAt: { equals: post.updatedAt } },
          { deletedAt: { exists: false } },
          sameCover(post.featuredImage),
        ],
      },
    })
    if (!updated)
      throw new Error('Article or featured image changed during upload.')

    const latest = await latestVersion(req, post.id)
    if (
      latest?.id !== before?.id ||
      latest?.updatedAt !== before?.updatedAt ||
      (latest?.version.featuredImage ?? null) !==
        (before?.version.featuredImage ?? null)
    ) {
      throw new Error('The article revision changed during upload.')
    }

    // Keep the current working version aligned so the next edit or publish
    // sees the new cover. Preserve every other version field and older revisions.
    if (latest && latest.version.featuredImage !== mediaId) {
      await req.payload.db.updateVersion({
        collection: 'posts',
        id: latest.id,
        req,
        versionData: {
          updatedAt: latest.updatedAt,
          version: { featuredImage: mediaId },
        },
      })
    }

    const readBack = await req.payload.findByID({
      ...reads(req),
      collection: 'posts',
      id: post.id,
      select: { featuredImage: true },
    })
    if (
      readBack.featuredImage !== mediaId ||
      (latest &&
        (await latestVersion(req, post.id))?.version.featuredImage !== mediaId)
    ) {
      throw new Error('Could not verify the featured image.')
    }
    await commitTransaction(req)
  } catch {
    await killTransaction(req)
    throw new Error(
      `Media ${mediaId} was saved, but the article update could not be verified. Recheck the article, then retry with the same file to reuse the media.`,
    )
  }

  revalidateContent([CONTENT_TAGS.posts])
  logMcpEvent(
    mcpWriteLogEntry({
      collection: 'posts',
      documentId: post.id,
      operation: 'assignFeaturedImage',
      role: (req.user as { role?: string } | null)?.role,
      status: post._status,
      userId: req.user?.id,
    }),
  )
}

export const uploadGeneratedImage = {
  name: 'uploadGeneratedImage',
  description:
    'Upload an illustration generated in ChatGPT using its native file reference. ' +
    'Optionally set the shared featured image on an article by ID or English slug. ' +
    'Existing covers are skipped by default. Only the cover is changed, including on live and scheduled articles.',
  _meta: { 'openai/fileParams': ['file'] },
  annotations: {
    readOnlyHint: false,
    destructiveHint: true,
    idempotentHint: true,
    openWorldHint: true,
  },
  defaultEnabled: false,
  parameters,
  handler: async (args: Record<string, unknown>, req: PayloadRequest) => {
    if (!isEditor(req.user))
      throw new Error(
        'Uploading generated images requires an editor or administrator.',
      )
    const input = inputSchema.parse(args)
    const targeted = input.postId !== undefined || input.slug !== undefined
    if (input.assignFeaturedImage && !targeted) {
      throw new Error(
        'Provide postId or an English slug, or set assignFeaturedImage to false for media-only upload.',
      )
    }

    const post = targeted
      ? await findTarget(req, input.postId, input.slug)
      : undefined
    let latest: CoverVersion | undefined
    if (post && input.assignFeaturedImage) {
      // This cover-only write uses the adapter, so enforce the collection's
      // normal update rule explicitly before any download or write.
      const config = req.payload.collections.posts.config
      const access = await executeAccess(
        { collectionConfig: config, id: post.id, req },
        config.access?.update,
      )
      if (access !== true)
        throw new Error(
          'This account does not have permission to set the featured image.',
        )
      latest = await latestVersion(req, post.id)
      const existing = post.featuredImage ?? latest?.version.featuredImage
      if (existing != null && !input.overwrite) {
        return response({
          outcome: 'skipped',
          reason: 'existingFeaturedImage',
          postId: post.id,
          featuredImageId: existing,
        })
      }
    }

    if (input.dryRun) {
      return response({
        outcome: 'dryRun',
        postId: post?.id,
        wouldAssign: input.assignFeaturedImage,
      })
    }
    const { media, reused } = await upload(req, input, post)
    if (post && input.assignFeaturedImage) {
      if (
        post.featuredImage !== media.id ||
        (latest && latest.version.featuredImage !== media.id)
      ) {
        await assignCover(req, post, latest, media.id)
      }
    }
    return response({
      outcome: input.assignFeaturedImage ? 'assigned' : 'uploaded',
      postId: post?.id,
      mediaId: media.id,
      filename: media.filename,
      url: media.url,
      aiGenerated: true,
      reused,
    })
  },
}

function response(value: unknown) {
  return {
    content: [{ type: 'text' as const, text: JSON.stringify(value, null, 2) }],
  }
}
