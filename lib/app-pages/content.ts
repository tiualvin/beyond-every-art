import { isSubmittableEmail } from '../security/email'

export const topics = [
  'Using the app',
  'Missing artwork',
  'Bug report',
  'Feature request',
  'Purchases',
  'Privacy or deletion',
  'Artwork rights',
] as const
export const notices = {
  privacy: [
    'Privacy Policy',
    'How personal information is handled and how to exercise your privacy rights.',
  ],
  terms: [
    'Terms of Use',
    'Terms for using the app, coloring illustrations and purchases.',
  ],
  'data-deletion': [
    'Data deletion',
    'How to remove local drawings, preferences and request deletion of support data.',
  ],
  licensing: [
    'Artwork licensing',
    'Copyright, sharing finished pieces, commercial permissions and reporting infringement.',
  ],
}
export type Notice = keyof typeof notices
export type Section = Notice | 'support' | ''
export const sections: Section[] = [
  '',
  'support',
  'privacy',
  'terms',
  'data-deletion',
  'licensing',
]
export type Article = { heading: string; body: string }[]
export type Product = {
  slug: string
  name: string
  title: string
  description: string
  faq: Article
  drafts: Record<Notice, Article>
}
export function pathFor(app: Pick<Product, 'slug'>, section: Section = '') {
  return `/${app.slug}/${section ? section + '/' : ''}`
}
export function storeLink(stage: string | undefined, url?: string | null) {
  if (
    stage !== 'available' ||
    !url ||
    !/^https:\/\/apps\.apple\.com\/(?:[a-z]{2}\/)?app\/(?:[^/?#\s]+\/)?id\d+\/?(?:\?[^\s]*)?$/i.test(
      url,
    )
  )
    return null
  return url
}
export function readRequest(form: FormData) {
  const field = (key: string) => {
    const values = form.getAll(key)
    return values.length === 1 && typeof values[0] === 'string'
      ? values[0].trim()
      : ''
  }
  const email = field('email')
  const message = field('message')
  const topic = topics.find((t) => t === field('topic'))
  if (
    form.getAll('website').some(Boolean) ||
    !topic ||
    !isSubmittableEmail(email) ||
    message.length < 10 ||
    message.length > 3000 ||
    message.includes('\0')
  )
    return null
  return { email, message, topic }
}

export type DocumentRecord = {
  key: string
  approved: boolean
  _status: string
  effective: string
  sections: Article
}
export function isReleased(doc: DocumentRecord, now = Date.now()) {
  return (
    doc.approved === true &&
    doc._status === 'published' &&
    Date.parse(doc.effective) <= now &&
    Boolean(doc.sections?.length) &&
    doc.sections.every(
      ({ heading, body }) =>
        heading?.trim() &&
        body?.trim() &&
        !/\[VERIFY|\b(TODO|TBD)\b/i.test(heading + body),
    )
  )
}
