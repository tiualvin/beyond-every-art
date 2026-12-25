import config from '@payload-config'
import { getPayload, type Payload } from 'payload'

import { live } from '../lib/content/schedule'
import { markdownToBlockRichText, markdownToLexical } from '../lib/mcp/markdown'

import { fixtures } from './fixtures'

type CreateOptions = Parameters<Payload['create']>[0]
type UpdateOptions = Parameters<Payload['update']>[0]

function assertSafeDatabase(): void {
  if (process.env.NODE_ENV === 'production') {
    throw new Error('The e2e seed refuses to run with NODE_ENV=production.')
  }

  const connection = process.env.DATABASE_URI
  if (!connection) throw new Error('DATABASE_URI is required for the e2e seed.')

  let hostname: string
  try {
    hostname = new URL(connection).hostname
  } catch {
    throw new Error('DATABASE_URI must be a valid PostgreSQL URL.')
  }

  // A Compose service named `postgres` can also be the production database;
  // only loopback is intrinsically safe. Remote/disposable CI networks must
  // opt in explicitly with E2E_ALLOW_REMOTE_SEED.
  const localHosts = new Set(['localhost', '127.0.0.1', '::1'])
  if (!localHosts.has(hostname) && process.env.E2E_ALLOW_REMOTE_SEED !== '1') {
    throw new Error(
      `Refusing to seed non-local database host ${hostname}. ` +
        'Set E2E_ALLOW_REMOTE_SEED=1 only for a disposable test database.',
    )
  }
}

/**
 * An app left unpublished. `pnpm seed:dev` supplies the published ones; this
 * is the counterpart the roadmap page must not show.
 */
async function upsertDraftApp(payload: Payload): Promise<void> {
  const data = {
    name: fixtures.draftApp.title,
    slug: fixtures.draftApp.slug,
    tagline: 'Synthetic draft, never visible to a reader.',
    summary: 'Seeded unpublished so the page and the route can be checked.',
    stage: 'concept',
    plate: 'reader',
    order: 99,
    _status: 'draft',
  }

  const existing = await payload.find({
    collection: 'apps',
    where: { slug: { equals: fixtures.draftApp.slug } },
    limit: 1,
    depth: 0,
    overrideAccess: true,
  })

  if (existing.docs.length > 0) {
    await payload.update({
      collection: 'apps',
      id: existing.docs[0].id,
      data,
      draft: true,
      overrideAccess: true,
    } as unknown as UpdateOptions)
    return
  }

  await payload.create({
    collection: 'apps',
    data,
    draft: true,
    overrideAccess: true,
  } as unknown as CreateOptions)
}

/**
 * A published issue. Readers must still get a 404 for it until the publication
 * system launches, so the spec checks the gate rather than an empty table.
 */
async function upsertPublishedPublication(payload: Payload): Promise<void> {
  const data = {
    title: fixtures.publishedPublication.title,
    slug: fixtures.publishedPublication.slug,
    description: 'Synthetic published issue, hidden from readers until launch.',
    publishedAt: '2025-03-01T09:00:00.000Z',
    _status: 'published',
  }

  const existing = await payload.find({
    collection: 'publications',
    where: { slug: { equals: fixtures.publishedPublication.slug } },
    limit: 1,
    depth: 0,
    overrideAccess: true,
  })

  if (existing.docs.length > 0) {
    await payload.update({
      collection: 'publications',
      id: existing.docs[0].id,
      data,
      overrideAccess: true,
    } as unknown as UpdateOptions)
  } else {
    await payload.create({
      collection: 'publications',
      data,
      overrideAccess: true,
    } as unknown as CreateOptions)
  }

  // The spec's 404s prove the launch gate only if this issue is one the site
  // would otherwise show. A seed that left it a draft, future-dated or
  // missing would let every assertion pass for the wrong reason, so the
  // premise is checked here, with the same filter the site reads through.
  const visible = await payload.find({
    collection: 'publications',
    where: {
      and: [{ slug: { equals: fixtures.publishedPublication.slug } }, live()],
    },
    limit: 1,
    depth: 0,
    overrideAccess: true,
  })
  if (visible.docs.length === 0) {
    throw new Error(
      'The seeded publication is not live, so e2e/publication.spec.ts would ' +
        'prove nothing about the launch gate.',
    )
  }
}

async function upsertPost(
  payload: Payload,
  slug: string,
  data: Record<string, unknown>,
) {
  const existing = await payload.find({
    collection: 'posts',
    where: { slug: { equals: slug } },
    limit: 1,
    depth: 0,
    overrideAccess: true,
    draft: true,
  })

  if (existing.docs[0]) {
    return payload.update({
      collection: 'posts',
      id: existing.docs[0].id,
      data,
      overrideAccess: true,
    } as unknown as UpdateOptions)
  }

  return payload.create({
    collection: 'posts',
    data,
    overrideAccess: true,
  } as unknown as CreateOptions)
}

// An early block ends the server's conservative heading walk. Test the
// remaining rendered anchors, including the FAQ and a long unbroken term.
async function seedReadingGuide(payload: Payload) {
  const paragraphs = Array.from({ length: 15 }, (_, i) => [
    '## ' +
      (i === 3
        ? 'FarbwahrnehmungsunterschiedeundHintergrundfarben'
        : `Study ${i + 1}`),
    'A color can appear different beside another color. '.repeat(12),
  ])
  const content = markdownToLexical(
    payload,
    'posts',
    ['A guide to comparing colors.', ...paragraphs.flat()].join('\n\n'),
  )
  // The translated guide uses the original Ghost anchors, with localized
  // text and no uploaded English diagrams. Keep the 16-section fixture.
  const anchors = [
    'the-traditional-color-wheel-and-its-limitations',
    'color-dimensions-hue-value-and-saturation',
    'simultaneous-contrast-and-context-effects',
  ]
  const headings = content.root.children.filter(
    (node) => node.type === 'heading',
  )
  anchors.forEach((anchor, index) =>
    Object.assign(headings[4 + index * 2], { $: { anchor } }),
  )
  const columns = ['First', 'Second', 'Third', 'Fourth']
  content.root.children.splice(7, 0, {
    type: 'block',
    version: 2,
    format: '',
    fields: {
      id: '3b0ecaccbbd122b9fb3d4431',
      blockType: 'comparisonTable',
      caption: 'Compare the samples',
      rowHeader: 'Farbwahrnehmungsunterschiede',
      columns: columns.map((label) => ({ label })),
      rows: [
        { label: 'Background', cells: columns.map((value) => ({ value })) },
      ],
    },
  })
  content.root.children.push({
    type: 'block',
    version: 2,
    format: '',
    fields: {
      id: '3b0ecaccbbd122b9fb3d4433',
      blockType: 'comparisonTable',
      caption: 'These colors are screen approximations.',
      rowHeader: 'Color',
      columns: [
        { label: 'Approx. hex' },
        { label: 'Source' },
        { label: 'Seen in' },
      ],
      rows: [
        ['Comic red', '#E4002B'],
        ['Canvas white', '#FFFFFF'],
      ].map(([label, hex]) => ({
        label,
        cells: [hex, 'Printing ink', 'Packaging'].map((value) => ({ value })),
      })),
    },
  })
  content.root.children.push({
    type: 'block',
    version: 2,
    format: '',
    fields: {
      id: '3b0ecaccbbd122b9fb3d4432',
      blockType: 'faq',
      heading: 'Common questions',
      items: [
        {
          question: 'What changes?',
          answer: markdownToBlockRichText(
            payload,
            'posts',
            'faq',
            ['items', 'answer'],
            'The background changes.',
          ),
        },
      ],
    },
  })
  await upsertPost(payload, fixtures.readingGuide.slug, {
    ...fixtures.readingGuide,
    content,
    visibility: 'public',
    publishedAt: '2020-01-01T09:00:00.000Z',
    _status: 'published',
    ghostID: 'e2e-reading-guide',
  })
}

async function seedInlineAdArticles(payload: Payload): Promise<void> {
  const sentence = 'Pigments look different in a thin layer of dried paint. '
  const paragraphs = Array.from({ length: 12 }, (_, index) =>
    `Body paragraph ${index + 1}. ${sentence.repeat(12)}`.trim(),
  )
  const legacyHTML = paragraphs
    .map((paragraph) => `<p>${paragraph}</p>`)
    .join('')
  const published = {
    visibility: 'public',
    publishedAt: '2021-02-01T09:00:00.000Z',
    _status: 'published',
  } as const

  const subject = { name: 'Lacquer fixture', slug: 'e2e-lacquer-fixture' }
  const existing = await payload.find({
    collection: 'tags',
    where: { slug: { equals: subject.slug } },
    limit: 1,
    overrideAccess: true,
  })
  const tag =
    existing.docs[0] ??
    (await payload.create({
      collection: 'tags',
      data: subject,
      overrideAccess: true,
    }))

  // Three recommendations end the article, the fourth fills the first slot,
  // and the second slot falls back to the Journal.
  for (let index = 1; index <= 4; index++) {
    const slug = `e2e-glazing-note-${index}`
    await upsertPost(payload, slug, {
      ...published,
      slug,
      title: `Glazing fixture note ${index}`,
      tags: [tag.id],
      legacyHTML:
        '<p>A synthetic companion for the inline advertising tests.</p>',
    })
  }

  const rich = fixtures.inlineAds.rich
  await upsertPost(payload, rich.slug, {
    ...published,
    ...rich,
    tags: [tag.id],
    content: markdownToLexical(payload, 'posts', paragraphs.join('\n\n')),
  })

  const legacy = fixtures.inlineAds.legacy
  const english = await upsertPost(payload, legacy.slug, {
    ...published,
    ...legacy,
    legacyHTML,
  })
  await payload.update({
    collection: 'posts',
    id: english.id,
    locale: 'es',
    overrideAccess: true,
    data: {
      ...fixtures.inlineAds.spanish,
      legacyHTML,
      translationStatus: 'published',
    },
  })
}

async function seedEarlierMobileInlineGuide(payload: Payload): Promise<void> {
  const slug = 'what-is-a-life-size-sculpture'
  const ghostID = 'e2e-earlier-mobile-inline-guide'
  const existing = await payload.find({
    collection: 'posts',
    where: { slug: { equals: slug } },
    locale: 'en',
    draft: true,
    limit: 1,
    depth: 0,
    overrideAccess: true,
  })
  if (existing.docs[0] && existing.docs[0].ghostID !== ghostID) {
    throw new Error('The pilot slug already belongs to a non-fixture article')
  }

  const words = (count: number) => ' material'.repeat(count)
  const content = markdownToLexical(
    payload,
    'posts',
    [
      `Fixture opening context.${words(60)}`,
      '## Fixture first answer',
      `Fixture explains the scale.${words(150)}`,
      `Fixture completes the first answer.${words(85)}`,
      '## Fixture scale comparison',
      `Fixture introduces the table.${words(35)}`,
      `Fixture ends the desktop opening.${words(85)}`,
      ...Array.from(
        { length: 10 },
        (_, index) => `Fixture continuation ${index + 1}.${words(205)}`,
      ),
      '## Fixture closing section',
      'Fixture closing paragraph.',
    ].join('\n\n'),
  )
  content.root.children.splice(6, 0, {
    type: 'block',
    version: 2,
    format: '',
    fields: {
      id: '3b0ecaccbbd122b9fb3d4420',
      blockType: 'comparisonTable',
      caption: 'Fixture comparison of sculpture scales',
      columns: [{ label: 'Proportion' }],
      rows: [{ label: 'Life size', cells: [{ value: 'One to one' }] }],
    },
  })

  const media = await payload.find({ collection: 'media', limit: 1, depth: 0 })
  const featuredImage = media.docs[0]?.id
  if (!featuredImage)
    throw new Error('Seed image required for the pilot fixture')

  const published = {
    _status: 'published',
    publishedAt: '2021-02-01T09:00:00.000Z',
  } as const
  const guide = await upsertPost(payload, slug, {
    ...published,
    slug,
    ghostID,
    title: 'Life-size sculpture dimensions',
    visibility: 'public',
    featuredImage,
    content,
  })
  const translations = [
    {
      locale: 'es',
      slug: 'que-es-una-escultura-a-tamano-natural-tamano-natural-heroico-y-colosal-explicados',
      title: 'Escultura a tamaño natural de prueba',
    },
    {
      locale: 'de',
      slug: 'was-ist-eine-lebensgrosse-skulptur-lebensgross-vs-heroisch-vs-kolossal-erklaert',
      title: 'Lebensgroße Skulptur zum Testen',
    },
  ] as const
  for (const { locale, slug, title } of translations) {
    await payload.update({
      collection: 'posts',
      id: guide.id,
      locale,
      overrideAccess: true,
      data: { slug, title, content, translationStatus: 'published' },
    })
  }

  for (const visibility of ['members', 'paid'] as const) {
    const restrictedSlug = `e2e-long-${visibility}-ad-control`
    await upsertPost(payload, restrictedSlug, {
      ...published,
      slug: restrictedSlug,
      title: `Long ${visibility} article fixture`,
      visibility,
      content,
    })
  }
}

async function upsertRedirect(payload: Payload): Promise<void> {
  const { source, destination } = fixtures.redirect
  const existing = await payload.find({
    collection: 'redirects',
    where: { source: { equals: source } },
    limit: 1,
    depth: 0,
    overrideAccess: true,
  })
  const data = {
    source,
    destination,
    statusCode: '301',
    enabled: true,
    notes: 'Synthetic fixture for the Playwright browser smoke suite.',
  }

  if (existing.docs[0]) {
    await payload.update({
      collection: 'redirects',
      id: existing.docs[0].id,
      data,
      overrideAccess: true,
    } as unknown as UpdateOptions)
    return
  }

  await payload.create({
    collection: 'redirects',
    data,
    overrideAccess: true,
  } as unknown as CreateOptions)
}

/**
 * A user and an MCP key bound to it, for the endpoint smoke suite.
 *
 * Written through the Local API with `overrideAccess: true`, so the field
 * access that `adminIssuableApiKeys` governs in the admin panel does not apply
 * here — the seed is not the path being tested. What is being tested is that
 * the endpoint resolves the key, runs as this user, and lets `access/roles.ts`
 * decide the rest.
 *
 * `apiKeyIndex` is derived by Payload from `apiKey` and `PAYLOAD_SECRET` on
 * save, which is the same HMAC the plugin looks a presented bearer key up by —
 * so seeding the plaintext is enough to make the key work.
 */
async function upsertKeyedUser(
  payload: Payload,
  {
    email,
    key,
    role,
    tools = {},
  }: {
    email: string
    key: string
    role: string
    /** Custom tools to set otherwise than ticked. */
    tools?: Record<string, boolean>
  },
): Promise<void> {
  const existing = await payload.find({
    collection: 'users',
    where: { email: { equals: email } },
    limit: 1,
    depth: 0,
    overrideAccess: true,
  })

  const user =
    existing.docs[0] ??
    (await payload.create({
      collection: 'users',
      data: {
        email,
        name: `E2E MCP ${role}`,
        password: fixtures.mcp.password,
        role,
      },
      overrideAccess: true,
    } as unknown as CreateOptions))

  const capabilities = {
    // Mirrors the plugin's allowlist in `lib/mcp/plugin.ts`. A capability the
    // config does not enable has no checkbox, so ticking it here would be a
    // field that does not exist.
    authors: { find: true },
    media: { find: true },
    posts: { create: true, find: true, update: true },
    tags: { find: true, update: true },
    // Custom tools default to enabled on a new key; set explicitly so the
    // suite does not depend on that default staying put.
    'payload-mcp-tool': {
      draftArticle: true,
      readArticleMarkdown: true,
      readLegacyHtml: true,
      listArticleVersions: true,
      readArticleVersion: true,
      restoreArticleVersion: true,
      updateArticleMarkdown: true,
      editLegacyHtml: true,
      convertLegacyArticle: true,
      setKeyFactsBlock: true,
      setFAQBlock: true,
      setTableBlock: true,
      uploadMedia: true,
      uploadMediaFromUrl: true,
      uploadGeneratedImage: true,
      getMissingFeaturedImages: true,
      publishArticle: true,
      editorialStatus: true,
      localeWorkQueue: true,
      ...tools,
    },
  }

  const keys = await payload.find({
    collection: 'payload-mcp-api-keys',
    where: { label: { equals: email } },
    limit: 1,
    depth: 0,
    overrideAccess: true,
  })

  const data = {
    ...capabilities,
    apiKey: key,
    description: 'Synthetic key for the Playwright MCP endpoint suite.',
    enableAPIKey: true,
    label: email,
    user: user.id,
  }

  if (keys.docs[0]) {
    await payload.update({
      collection: 'payload-mcp-api-keys',
      id: keys.docs[0].id,
      data,
      overrideAccess: true,
    } as unknown as UpdateOptions)
    return
  }

  await payload.create({
    collection: 'payload-mcp-api-keys',
    data,
    overrideAccess: true,
  } as unknown as CreateOptions)
}

async function seed(): Promise<void> {
  assertSafeDatabase()
  const payload = await getPayload({ config })

  await upsertPost(payload, fixtures.draftPost.slug, {
    title: fixtures.draftPost.title,
    slug: fixtures.draftPost.slug,
    excerpt: 'Synthetic draft content that must never appear publicly.',
    legacyHTML:
      '<p>This draft is visible only through authenticated preview.</p>',
    visibility: 'public',
    _status: 'draft',
    ghostID: 'e2e-draft-post',
  })

  // The opening paragraph is deliberately longer than the teaser allowance, so
  // the second paragraph is always the withheld part no matter where the cut
  // lands. Both markers are distinctive enough to assert on anywhere.
  await upsertPost(payload, fixtures.privatePost.slug, {
    title: fixtures.privatePost.title,
    slug: fixtures.privatePost.slug,
    excerpt: 'Synthetic member content whose body is gated, not hidden.',
    legacyHTML:
      `<p>${fixtures.privatePost.teaserMarker}. Conservation notes open with a long passage about surface cleaning, consolidation, and the way a varnish yellows over the course of a century, written at length so that this opening paragraph on its own carries the teaser past the point where the rest of the body is withheld from a reader who is not yet a member, which is exactly the boundary that these browser tests exist to hold in place across the archive, the feed, the search results, and the post page itself.</p>` +
      `<p>${fixtures.privatePost.gatedMarker}.</p>`,
    visibility: 'members',
    publishedAt: '2025-02-01T09:00:00.000Z',
    _status: 'published',
    ghostID: 'e2e-private-post',
  })

  await upsertPost(payload, fixtures.duplicateTitlePost.slug, {
    title: fixtures.duplicateTitlePost.title,
    slug: fixtures.duplicateTitlePost.slug,
    excerpt: 'Synthetic post whose imported body repeats its own title.',
    legacyHTML:
      `<h1>${fixtures.duplicateTitlePost.title}</h1>` +
      '<p>The heading above came from Ghost and must not reach the page.</p>',
    visibility: 'public',
    publishedAt: '2025-02-02T09:00:00.000Z',
    _status: 'published',
    ghostID: 'e2e-duplicate-title-post',
  })

  const newsletterContent = markdownToLexical(
    payload,
    'posts',
    'A synthetic article with an inline newsletter signup.',
  )
  newsletterContent.root.children.push({
    type: 'block',
    version: 2,
    format: '',
    fields: {
      blockType: 'signup',
      id: '65f0c0ffee0000000000bead',
      heading: 'Studio dispatches',
      submitLabel: 'Subscribe',
    },
  })
  await upsertPost(payload, fixtures.newsletter.articleSlug, {
    title: 'E2E Newsletter Article',
    slug: fixtures.newsletter.articleSlug,
    content: newsletterContent,
    visibility: 'public',
    publishedAt: '2020-10-01T09:00:00.000Z',
    _status: 'published',
  })

  await seedReadingGuide(payload)
  if (process.env.E2E_INLINE_ADS === '1') await seedInlineAdArticles(payload)
  if (process.env.E2E_EARLIER_MOBILE_INLINE === '1') {
    await seedEarlierMobileInlineGuide(payload)
  }

  await upsertDraftApp(payload)
  await upsertPublishedPublication(payload)
  await upsertRedirect(payload)

  await upsertKeyedUser(payload, {
    email: fixtures.mcp.editorEmail,
    key: fixtures.mcp.editorKey,
    role: 'editor',
  })
  await upsertKeyedUser(payload, {
    email: fixtures.mcp.adminEmail,
    key: fixtures.mcp.adminKey,
    role: 'admin',
  })
  await upsertKeyedUser(payload, {
    email: fixtures.mcp.authorEmail,
    key: fixtures.mcp.authorKey,
    role: 'author',
  })
  await upsertKeyedUser(payload, {
    email: fixtures.mcp.limitedEmail,
    key: fixtures.mcp.limitedKey,
    role: 'editor',
    tools: {
      editLegacyHtml: false,
      readLegacyHtml: false,
      convertLegacyArticle: false,
      uploadGeneratedImage: false,
      localeWorkQueue: false,
    },
  })

  payload.logger.info(
    'E2E seed complete: draft, members post, duplicate-title post, ' +
      'draft app, published issue, redirect, MCP keys.',
  )
}

seed()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error('E2E seed failed:', error)
    process.exit(1)
  })
