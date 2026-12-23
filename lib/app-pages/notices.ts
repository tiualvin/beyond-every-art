import { cache } from 'react'
import { getPayloadClient } from '@/lib/payload'
import {
  isReleased,
  notices,
  type Product,
  type DocumentRecord,
  type Notice,
  pathFor,
} from './content'

export const releasedNotices = cache(async (app: Product) => {
  const keys = Object.keys(notices).map((name) => app.slug + '/' + name)
  try {
    const payload = await getPayloadClient()
    const result = await payload.find({
      collection: 'app-notices',
      overrideAccess: true,
      draft: false,
      depth: 0,
      limit: keys.length,
      where: {
        and: [
          { key: { in: keys } },
          { _status: { equals: 'published' } },
          { approved: { equals: true } },
        ],
      },
    })
    return new Map(
      (result.docs as unknown as DocumentRecord[])
        .filter((doc) => isReleased(doc))
        .map((doc) => [doc.key, doc]),
    )
  } catch {
    console.error('Cannot load published app notices for', app.slug)
    return new Map<string, DocumentRecord>()
  }
})

export async function productEntries(app: Product, siteUrl: string) {
  const released = await releasedNotices(app)
  const paths = [pathFor(app), pathFor(app, 'support')]
  for (const key of Object.keys(notices) as Notice[]) {
    if (released.has(app.slug + '/' + key)) paths.push(pathFor(app, key))
  }
  return paths.map((path) => ({ url: siteUrl + path }))
}
