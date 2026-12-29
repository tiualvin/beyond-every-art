import { expect, test, type APIRequestContext } from '@playwright/test'

import { LOCALE_CODES, PREFIXED_LOCALES } from '../lib/i18n/locales'
import { fixtures } from './fixtures'

// The MCP endpoint, over the wire.
//
// Everything else about MCP is unit-tested — the limiter, the markdown round
// trip, the publish guard's predicate, the upload decoder, the response
// elision. What none of that can show is whether the endpoint is mounted, whether
// a bearer key resolves to the right Payload user, which tools a key is actually
// offered, and whether the guards hold when a real HTTP request goes through the
// whole stack. Until this file existed that was verified by hand once, before a
// merge, and nothing would have caught a regression from the next `3.x` bump.
//
// The endpoint exists here because `playwright.config.ts` sets `MCP_ENABLED=1`
// for the test server, and the keys exist because `e2e/seed.ts` creates them.

const ENDPOINT = '/api/mcp'

/**
 * Streamable HTTP, as the transport requires it.
 *
 * `Accept` must list both types or the MCP SDK answers 406 before it looks at
 * the body — a detail worth encoding once here rather than rediscovering per
 * test. The server is stateless (SSE is disabled, so no session id is minted),
 * which is why every call below stands alone and none carries `Mcp-Session-Id`.
 */
const headers = (key?: string): Record<string, string> => ({
  Accept: 'application/json, text/event-stream',
  'Content-Type': 'application/json',
  ...(key ? { Authorization: `Bearer ${key}` } : {}),
})

let nextId = 0

/**
 * Reads a JSON-RPC result out of the response.
 *
 * Responses come back SSE-framed rather than as bare JSON: the SDK only returns
 * `application/json` when `enableJsonResponse` is set, and the plugin does not
 * set it. So the payload arrives as `event: message` / `data: {...}` lines.
 */
function parseRpc(body: string): Record<string, unknown> {
  const line = body
    .split('\n')
    .find((candidate) => candidate.startsWith('data:'))
  expect(line, `no SSE data frame in response: ${body}`).toBeTruthy()
  return JSON.parse(line!.slice('data:'.length).trim())
}

async function rpc(
  request: APIRequestContext,
  key: string,
  method: string,
  params?: Record<string, unknown>,
) {
  const response = await request.post(ENDPOINT, {
    headers: headers(key),
    data: { id: (nextId += 1), jsonrpc: '2.0', method, params },
  })
  expect(response.status()).toBe(200)
  return parseRpc(await response.text())
}

/**
 * Calls a tool that is expected to succeed and returns its parsed JSON reply.
 *
 * The custom tools answer with one text block holding JSON, so a failure here
 * names the tool's own error rather than a parse error three lines later.
 */
async function callToolJson(
  request: APIRequestContext,
  key: string,
  name: string,
  args: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  const message = await rpc(request, key, 'tools/call', {
    arguments: args,
    name,
  })
  const result = message.result as
    { content?: Array<{ text?: string }>; isError?: boolean } | undefined
  expect(result?.isError, JSON.stringify(message)).toBeFalsy()
  return JSON.parse(result!.content![0].text!)
}

/** Calls a tool and returns its text content, whether it succeeded or not. */
async function callTool(
  request: APIRequestContext,
  key: string,
  name: string,
  args: Record<string, unknown>,
): Promise<string> {
  const message = await rpc(request, key, 'tools/call', {
    arguments: args,
    name,
  })
  return JSON.stringify(message)
}

test.describe('MCP endpoint', () => {
  test.describe('localized fixture edits', () => {
    test.describe.configure({ mode: 'serial' })
    for (const sample of [
      {
        locale: 'es',
        title: 'Dos pigmentos blancos',
        body: 'Un borrador sobre los pigmentos.',
        alt: 'Dos pigmentos blancos bajo luz rasante',
      },
      {
        locale: 'fr',
        title: 'Deux pigments blancs',
        body: 'Un brouillon sur les pigments.',
        alt: 'Deux pigments blancs éclairés en lumière rasante',
      },
    ])
      test(`saves a ${sample.locale} draft and its image alt without changing English`, async ({
        request,
      }) => {
        const key = fixtures.mcp.editorKey
        const englishSlug = fixtures.publicPost.slug
        const english = await callToolJson(
          request,
          key,
          'readArticleMarkdown',
          {
            slug: englishSlug,
          },
        )
        const response = await request.get(
          `/api/posts/?where[slug][equals]=${englishSlug}&depth=0`,
        )
        expect(response.ok()).toBe(true)
        const [post] = (await response.json()).docs
        expect(post.featuredImage).toBeTruthy()
        const { locale, title, body, alt } = sample

        const input = {
          englishSlug,
          locale,
          title,
          markdown: body,
          imageAlt: [{ mediaId: post.featuredImage, alt }],
        }
        const history = () =>
          callToolJson(request, key, 'listArticleVersions', {
            id: String(post.id),
            limit: 1,
          })
        const mediaAlt = async () => {
          const response = await request.get(
            `/api/media/${post.featuredImage}/?locale=${locale}&fallback-locale=none`,
          )
          expect(response.ok()).toBe(true)
          return (await response.json()).alt
        }
        const before = await history()
        const previousAlt = await mediaAlt()
        const review = await callToolJson(request, key, 'saveTranslation', {
          ...input,
          dryRun: true,
        })
        expect(review).toMatchObject({
          dryRun: true,
          locale,
          imagesMissingAlt: [],
          sharedMediaUpdates: [
            { mediaId: post.featuredImage, fields: ['alt'] },
          ],
        })
        expect(await history()).toEqual(before)
        expect(await mediaAlt()).toEqual(previousAlt)

        const saved = await callToolJson(request, key, 'saveTranslation', input)
        expect(saved).toMatchObject({
          englishUnchanged: true,
          locale,
          status: 'draft',
        })
        expect(
          (
            await request.get(`/${locale}/${saved.slug}/`, { maxRedirects: 0 })
          ).status(),
        ).toBe(404)
        expect(saved).not.toHaveProperty('imagesMissingAlt')

        const translation = await callToolJson(
          request,
          key,
          'readArticleMarkdown',
          {
            id: String(post.id),
            locale,
          },
        )
        expect(translation.title).toBe(title)
        expect(saved.preview).toContain(`locale=${locale}`)
        const edit = { id: String(post.id), locale, markdown: body + ' …' }
        const savedHistory = await history()
        expect(
          await callToolJson(request, key, 'updateArticleMarkdown', {
            ...edit,
            dryRun: true,
          }),
        ).toMatchObject({ dryRun: true, locale })
        expect(await history()).toEqual(savedHistory)
        const revision = await callToolJson(
          request,
          key,
          'updateArticleMarkdown',
          edit,
        )
        expect(revision.preview).toContain(`locale=${locale}`)
        expect(revision.status).toBe('draft')
        expect(
          await callToolJson(request, key, 'readArticleMarkdown', {
            id: String(post.id),
            locale,
          }),
        ).toMatchObject({
          title,
          markdown: expect.stringContaining(body + ' …'),
        })

        expect(
          await callToolJson(request, key, 'readArticleMarkdown', {
            slug: englishSlug,
          }),
        ).toMatchObject({ ...english, status: 'draft' })

        // Payload versions share draft status across locales. The public English
        // row still serves the previously published version.
        const live = await request.get(`/api/posts/${post.id}/?depth=0`)
        expect(live.ok()).toBe(true)
        expect(await live.json()).toMatchObject({
          _status: 'published',
          title: english.title,
        })
        expect(await mediaAlt()).toEqual(alt)
      })
  })
  // The refusals, first. Each one runs before the MCP handler is entered, so
  // they are the paths Payload's `routeError` shapes rather than the SDK.
  test('refuses GET with 405 and says so in the body', async ({ request }) => {
    const response = await request.get(ENDPOINT, { headers: headers() })

    // 405 is what the transport spec asks a server with no SSE stream to
    // answer, and the plugin on its own returns a JSON-RPC error inside a 200.
    expect(response.status()).toBe(405)

    // This is also the end-to-end proof for the refusal shape generally.
    // `routeError` reads `status` off the thrown error and replaces the message
    // with "Something went wrong." unless the error is marked public — so a
    // plain `Error` here would surface as 500 with no usable text, which is
    // exactly what the rate-limit refusals used to do. See `lib/mcp/errors.ts`.
    const body = await response.text()
    expect(body).toContain('POST')
    expect(body).not.toContain('Something went wrong')
  })

  test('refuses a request with no credential', async ({ request }) => {
    const response = await request.post(ENDPOINT, {
      headers: headers(),
      data: { id: 1, jsonrpc: '2.0', method: 'tools/list' },
    })
    expect(response.status()).toBe(401)
  })

  test('refuses an unrecognised key', async ({ request }) => {
    const response = await request.post(ENDPOINT, {
      headers: headers('not-a-real-key-000000000000000000'),
      data: { id: 1, jsonrpc: '2.0', method: 'tools/list' },
    })
    expect(response.status()).toBe(401)
  })

  test('completes the initialize handshake for a valid key', async ({
    request,
  }) => {
    const message = await rpc(request, fixtures.mcp.editorKey, 'initialize', {
      capabilities: {},
      clientInfo: { name: 'playwright', version: '0' },
      protocolVersion: '2025-06-18',
    })

    expect(message.error).toBeUndefined()
    expect(message.result).toMatchObject({ serverInfo: expect.anything() })
  })

  test('offers the drafting tools and nothing outside the allowlist', async ({
    request,
  }) => {
    const message = await rpc(request, fixtures.mcp.editorKey, 'tools/list')
    const descriptors =
      (
        message.result as {
          tools?: Array<Record<string, unknown> & { name: string }>
        }
      )?.tools ?? []
    const tools = descriptors.map((tool) => tool.name)

    // Test what a client discovers over MCP, including newly added languages.
    for (const name of [
      'draftArticle',
      'readArticleMarkdown',
      'updateArticleMarkdown',
      'setFAQBlock',
      'setKeyFactsBlock',
      'setTableBlock',
      'convertLegacyArticle',
      'readLegacyHtml',
      'editLegacyHtml',
      'listArticleVersions',
      'readArticleVersion',
      'publishArticle',
      'getMissingFeaturedImages',
      'saveTranslation',
    ]) {
      expect(
        descriptors.find((tool) => tool.name === name),
        name,
      ).toMatchObject({
        inputSchema: {
          properties: {
            locale: {
              enum:
                name === 'saveTranslation' ? PREFIXED_LOCALES : LOCALE_CODES,
            },
          },
        },
      })
    }

    expect(
      descriptors.find((tool) => tool.name === 'uploadGeneratedImage'),
    ).toMatchObject({
      _meta: { 'openai/fileParams': ['file'] },
      inputSchema: {
        required: expect.arrayContaining(['file', 'alt']),
        properties: {
          file: {
            required: ['download_url', 'file_id'],
            properties: {
              download_url: { type: 'string' },
              file_id: { type: 'string' },
              mime_type: { type: 'string' },
              file_name: { type: 'string' },
            },
          },
        },
      },
    })
    expect(
      descriptors.find((tool) => tool.name === 'getMissingFeaturedImages'),
    ).toMatchObject({
      annotations: { readOnlyHint: true },
    })
    expect(
      descriptors.find((tool) => tool.name === 'localeWorkQueue'),
    ).toMatchObject({
      annotations: { readOnlyHint: true },
    })

    expect(tools).toEqual(
      expect.arrayContaining([
        'draftArticle',
        'readArticleMarkdown',
        'readLegacyHtml',
        'listArticleVersions',
        'readArticleVersion',
        'restoreArticleVersion',
        'updateArticleMarkdown',
        'editLegacyHtml',
        'convertLegacyArticle',
        'setKeyFactsBlock',
        'setFAQBlock',
        'setTableBlock',
        'uploadMedia',
        'publishArticle',
        'editorialStatus',
        'findPosts',
      ]),
    )

    // One tool writes history back, and its description says it overwrites.
    // A second one would have to be decided, not merely added.
    expect(tools.filter((name) => /restore/i.test(name))).toEqual([
      'restoreArticleVersion',
    ])

    // The allowlist is the whole security story for reach, so assert the
    // absence rather than trusting the config to have been read correctly.
    // These collections hold personal, billing, and credential data and are
    // permanently out of scope — a tool for any of them means the allowlist
    // grew without anyone deciding it should.
    for (const forbidden of fixtures.mcp.forbiddenCollections) {
      const capitalised = forbidden.charAt(0).toUpperCase() + forbidden.slice(1)
      expect(tools).not.toContain(`find${capitalised}`)
      expect(tools).not.toContain(`create${capitalised}`)
      expect(tools).not.toContain(`update${capitalised}`)
    }

    // `delete: false` on posts, because an agent that removes an article is not
    // a workflow this project wants.
    expect(tools).not.toContain('deletePosts')
  })

  // A custom tool is offered by its checkbox on the key, and an unticked one
  // is not merely refused: it is absent from the list, so a client cannot
  // select it at all.
  test('offers opt-in tools only to a key that has them', async ({
    request,
  }) => {
    const list = async (key: string) =>
      (
        (
          (await rpc(request, key, 'tools/list')).result as {
            tools?: Array<{ name: string }>
          }
        )?.tools ?? []
      ).map((tool) => tool.name)

    const limited = await list(fixtures.mcp.limitedKey)
    expect(limited).toContain('readArticleMarkdown')
    expect(limited).not.toContain('readLegacyHtml')
    expect(limited).not.toContain('editLegacyHtml')
    expect(limited).not.toContain('convertLegacyArticle')
    expect(limited).not.toContain('uploadGeneratedImage')
    expect(limited).not.toContain('localeWorkQueue')

    for (const name of [
      'readLegacyHtml',
      'editLegacyHtml',
      'convertLegacyArticle',
      'uploadGeneratedImage',
      'localeWorkQueue',
      'findProducts',
      'draftProduct',
      'setProductRecommendation',
      'findProductArticles',
    ]) {
      const refused = await callTool(request, fixtures.mcp.limitedKey, name, {
        slug: fixtures.duplicateTitlePost.slug,
      })
      expect(refused).toContain(`Tool ${name} not found`)
    }
  })

  test('filters locale work by the key user’s post access', async ({
    request,
  }) => {
    const args = { locale: 'en', status: 'draft', limit: 100 }
    const editor = await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'localeWorkQueue',
      args,
    )
    expect(editor).toMatchObject({
      rows: expect.arrayContaining([
        expect.objectContaining({
          title: fixtures.draftPost.title,
          locale: 'en',
          status: 'draft',
        }),
      ]),
      page: 1,
      limit: 100,
    })

    const author = await callToolJson(
      request,
      fixtures.mcp.authorKey,
      'localeWorkQueue',
      args,
    )
    expect(author.rows).not.toContainEqual(
      expect.objectContaining({ title: fixtures.draftPost.title }),
    )
  })

  // The one place an edit meets Payload's real save — field access, the
  // draft guard, Postgres — and the HTML the page will render is read back.
  test("edits a migrated article's HTML a phrase at a time, as a draft over the live page", async ({
    request,
  }) => {
    const key = fixtures.mcp.editorKey
    const slug = `e2e-mcp-legacy-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    const legacyHTML =
      '<h2>Ancient purples</h2>\n' +
      '<p>Made from murex snails, Tyrian&nbsp;<em>purple</em> was worth its weight in silver.</p>'
    const liveDoc = async () => {
      const response = await request.get(
        `/api/posts/?where[slug][equals]=${slug}&depth=0`,
      )
      return (
        (await response.json()) as { docs: Array<Record<string, unknown>> }
      ).docs[0]
    }

    // Shaped as the Ghost import leaves an article: HTML, no rich-text body,
    // live under a date from before the cutover. The old date is also what
    // keeps it below every fixture in the journal, whose first page other
    // specs look for theirs on — an article published "now" on every run
    // would push them off it.
    const created = await callTool(
      request,
      fixtures.mcp.adminKey,
      'createPosts',
      {
        _status: 'published',
        legacyHTML,
        publishedAt: '2019-05-14T09:00:00.000Z',
        slug,
        title: 'E2E MCP Migrated Article',
        visibility: 'public',
      },
    )
    expect(created).not.toContain('"isError":true')
    expect((await liveDoc())?._status).toBe('published')

    const found = await callToolJson(request, key, 'readLegacyHtml', {
      query: 'Tyrian purple',
      slug,
    })
    const [match] = found.matches as Array<Record<string, unknown>>
    expect(match).toMatchObject({
      heading: 'Ancient purples',
      html: 'Tyrian&nbsp;<em>purple',
      storedOccurrences: 1,
    })

    const find = `${match.html}</em>`
    const replace = `<a href="/${fixtures.duplicateTitlePost.slug}/">${find}</a>`
    const edits = [{ find, replace }]

    const dry = await callToolJson(request, key, 'editLegacyHtml', {
      dryRun: true,
      edits,
      slug,
    })
    expect(dry).toMatchObject({ dryRun: true, readers: 'live' })
    expect(dry.links).toEqual([
      expect.objectContaining({
        slug: fixtures.duplicateTitlePost.slug,
        status: 'live',
      }),
    ])
    const untouched = await callToolJson(request, key, 'readLegacyHtml', {
      slug,
    })
    expect(untouched.html).toBe(legacyHTML)

    const saved = await callToolJson(request, key, 'editLegacyHtml', {
      edits,
      slug,
    })
    expect(saved).toMatchObject({
      dryRun: false,
      readers: 'live',
      status: 'draft',
    })
    expect(saved.note).toMatch(/readers still see the published version/)

    const draft = await callToolJson(request, key, 'readLegacyHtml', { slug })
    expect(draft.html).toBe(legacyHTML.replace(find, replace))

    // Readers still have the page as it was, and it is still on the site.
    const live = await liveDoc()
    expect(live?._status).toBe('published')
    expect(live?.legacyHTML).toBe(legacyHTML)

    // A refused edit writes nothing, whichever of its edits is refused.
    const refused = await callTool(request, key, 'editLegacyHtml', {
      edits: [
        { find: 'in silver', replace: 'in gold' },
        { find: 'Ancient', replace: '<img src=x onerror=alert(1)>Ancient' },
      ],
      slug,
    })
    expect(refused).toContain('adds <img>')
    const after = await callToolJson(request, key, 'readLegacyHtml', { slug })
    expect(after.html).toBe(legacyHTML.replace(find, replace))
  })

  // The conversion meets Payload's real save here: Postgres takes the body with
  // its kept heading anchors, the draft guard keeps the live row where it was,
  // and the module tools that refused the article before now take it.
  test('converts a migrated article into the editor as a draft, keeping its heading ids', async ({
    request,
  }) => {
    const key = fixtures.mcp.editorKey
    const slug = `e2e-mcp-convert-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    // Ghost's ids, including the `-1` it gives a repeated heading where this
    // site's own anchors would say `-2`.
    const legacyHTML =
      '<h2 id="ancient-purples">Ancient purples</h2>' +
      '<p>Made from murex snails, Tyrian&nbsp;<em>purple</em> was worth its weight in silver.</p>' +
      '<h2 id="pros">Pros</h2><ul><li><strong>Colourfast</strong>: it does not fade.</li></ul>' +
      '<h2 id="pros-1">Pros</h2><p>See <a href="https://www.beyondeveryart.com/purple-color-history/">the history</a>.</p>'
    const liveDoc = async () => {
      const response = await request.get(
        `/api/posts/?where[slug][equals]=${slug}&depth=0`,
      )
      return (
        (await response.json()) as { docs: Array<Record<string, unknown>> }
      ).docs[0]
    }

    const created = await callTool(
      request,
      fixtures.mcp.adminKey,
      'createPosts',
      {
        _status: 'published',
        legacyHTML,
        publishedAt: '2019-05-13T09:00:00.000Z',
        slug,
        title: 'E2E MCP Converted Article',
        visibility: 'public',
      },
    )
    expect(created).not.toContain('"isError":true')

    // Before: the module tools refuse it, for the reason this tool exists.
    const before = await callTool(request, key, 'setKeyFactsBlock', {
      afterHeading: 'Ancient purples',
      facts: [{ label: 'Source', value: 'Murex snails' }],
      slug,
    })
    expect(before).toContain('renders from migrated Ghost HTML')

    const dry = await callToolJson(request, key, 'convertLegacyArticle', {
      slug,
    })
    expect(dry).toMatchObject({
      convertible: true,
      dryRun: true,
      readers: 'live',
      refused: [],
      plainText: { equal: true },
      headingIds: { equal: true },
      links: { legacy: 1, converted: 1 },
      roundTrip: { unchanged: true },
    })
    expect(
      (
        dry.headingIds as { headings: Array<{ converted: string }> }
      ).headings.map((heading) => heading.converted),
    ).toEqual(['ancient-purples', 'pros', 'pros-1'])
    // A dry run saves nothing.
    expect(
      (await callToolJson(request, key, 'readArticleMarkdown', { slug }))
        .markdown,
    ).toMatch(/renders from migrated Ghost HTML/)

    // An author's key is refused before anything is tried.
    const byAuthor = await callTool(
      request,
      fixtures.mcp.authorKey,
      'convertLegacyArticle',
      { dryRun: false, slug },
    )
    expect(byAuthor).toContain('takes an editor')

    const saved = await callToolJson(request, key, 'convertLegacyArticle', {
      dryRun: false,
      slug,
    })
    expect(saved).toMatchObject({
      convertible: true,
      dryRun: false,
      readers: 'live',
      status: 'draft',
    })
    expect(saved.undo).toEqual(expect.any(String))

    // The draft holds the body, anchors and all; readers keep the live page.
    const read = await callToolJson(request, key, 'readArticleMarkdown', {
      slug,
    })
    expect(read.markdown).toContain('## Pros {#pros}')
    expect(read.markdown).toContain('## Pros {#pros-1}')
    const live = await liveDoc()
    expect(live?._status).toBe('published')
    expect(live?.legacyHTML).toBe(legacyHTML)

    // A second conversion is refused: the body is no longer empty.
    const again = await callTool(request, key, 'convertLegacyArticle', {
      dryRun: false,
      slug,
    })
    expect(again).toContain('already holds something')

    // And the module tools take it now.
    const faq = await callToolJson(request, key, 'setFAQBlock', {
      afterHeading: 'Ancient purples',
      items: [
        {
          question: 'What was Tyrian purple made from?',
          answer: 'Murex snails.',
        },
      ],
      slug,
    })
    expect(faq).toMatchObject({ readers: 'live', status: 'draft' })
    const withFaq = await callToolJson(request, key, 'readArticleMarkdown', {
      slug,
    })
    expect(withFaq.markdown).toContain('## Pros {#pros-1}')
    expect(withFaq.blocks).toEqual([
      expect.objectContaining({ blockType: 'faq' }),
    ])
  })

  test('drafts an article from Markdown and reads it back', async ({
    request,
  }) => {
    // Unique per run, because the slug is unique in the database and CI retries
    // the whole spec rather than rolling anything back.
    const slug = `e2e-mcp-draft-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    const body =
      '## Ground layers\n\nA short body with *emphasis* and a list:\n\n- one\n- two\n'

    const created = await callTool(
      request,
      fixtures.mcp.editorKey,
      'draftArticle',
      {
        markdown: body,
        slug,
        title: 'E2E MCP Drafted Article',
      },
    )

    expect(created).toContain(slug)
    expect(created).toContain('draft')

    const read = await callTool(
      request,
      fixtures.mcp.editorKey,
      'readArticleMarkdown',
      { slug },
    )

    // The round trip through Lexical has to keep the structure, not just the
    // words: a body that saves cleanly and renders empty is the failure mode
    // the markdown tools exist to avoid.
    expect(read).toContain('Ground layers')
    expect(read).toContain('emphasis')
  })

  test('sets key facts on a draft, and a revision keeps them', async ({
    request,
  }) => {
    // The one place the written block meets Payload's real save — its hooks,
    // its rich-text validation, Postgres — rather than a stub.
    const key = fixtures.mcp.editorKey
    const slug = `e2e-mcp-facts-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    const facts = [
      { label: 'Insect', value: 'Dactylopius coccus' },
      { label: 'Yield', value: '~70,000 insects per lb' },
    ]
    type Read = {
      markdown: string
      blocks: Array<{ fields: { items: unknown[] } }>
    }

    await callToolJson(request, key, 'draftArticle', {
      markdown:
        '## The short answer\n\n| | |\n|---|---|\n| Insect | Dactylopius coccus |\n\n' +
        '## The insect\n\nA scale insect.\n',
      slug,
      title: 'E2E MCP Key Facts',
    })

    const set = await callToolJson(request, key, 'setKeyFactsBlock', {
      afterHeading: 'The short answer',
      facts,
      replacePipeTable: true,
      slug,
    })
    expect(set).toMatchObject({
      placement: 'inserted',
      removedTable: true,
      status: 'draft',
    })
    const { key: blockKey, marker } = set.keyFacts as {
      key: string
      marker: string
    }

    const read = (await callToolJson(request, key, 'readArticleMarkdown', {
      slug,
    })) as Read
    expect(read.markdown).toContain(marker)
    expect(read.markdown).not.toContain('|---|')
    expect(read.blocks).toHaveLength(1)
    expect(read.blocks[0].fields.items).toEqual([
      expect.objectContaining(facts[0]),
      expect.objectContaining(facts[1]),
    ])

    const revised = await callToolJson(request, key, 'updateArticleMarkdown', {
      markdown: read.markdown.replace(
        'A scale insect.',
        'A small scale insect.',
      ),
      slug,
    })
    expect(revised.blocks).toEqual({
      kept: [{ key: blockKey, blockType: 'keyFacts' }],
      removed: [],
    })

    const reread = (await callToolJson(request, key, 'readArticleMarkdown', {
      slug,
    })) as Read
    expect(reread.markdown).toContain('A small scale insect.')
    expect(reread.blocks).toEqual(read.blocks)
  })

  test('converts a Markdown FAQ to an FAQ module, and a revision keeps it', async ({
    request,
  }) => {
    // Rich-text answers meet Payload's real save here, validation and all.
    const key = fixtures.mcp.editorKey
    const slug = `e2e-mcp-faq-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    type Read = {
      markdown: string
      blocks: Array<{
        blockType: string
        fields: { heading: string; items: Array<{ answer: string }> }
      }>
    }

    await callToolJson(request, key, 'draftArticle', {
      markdown:
        '## The insect\n\nA scale insect.\n\n## FAQ\n\n' +
        '**What is it made from?** Dried insects.\n\n' +
        '**Is it still used?** Yes.\n\n## The claim\n\nRed.\n',
      slug,
      title: 'E2E MCP FAQ',
    })

    const set = await callToolJson(request, key, 'setFAQBlock', {
      afterHeading: 'FAQ',
      items: [
        { question: 'What is it made from?', answer: 'Dried **insects**.' },
        { question: 'Is it still used?', answer: 'Yes, as E120.' },
      ],
      replaceExisting: true,
      slug,
    })
    expect(set).toMatchObject({
      placement: 'inserted',
      replacedSection: 'FAQ',
      status: 'draft',
    })
    const { marker } = set.faq as { marker: string }

    const read = (await callToolJson(request, key, 'readArticleMarkdown', {
      slug,
    })) as Read
    expect(read.markdown).toContain(marker)
    expect(read.markdown).not.toContain('**What is it made from?**')
    expect(read.blocks).toHaveLength(1)
    expect(read.blocks[0].fields.heading).toBe('FAQ')
    expect(read.blocks[0].fields.items[0].answer).toBe('Dried **insects**.')

    const revised = await callToolJson(request, key, 'updateArticleMarkdown', {
      markdown: read.markdown.replace('Red.', 'A red worth an empire.'),
      slug,
    })
    expect((revised.blocks as { kept: unknown[] }).kept).toHaveLength(1)

    const reread = (await callToolJson(request, key, 'readArticleMarkdown', {
      slug,
    })) as Read
    expect(reread.markdown).toContain('A red worth an empire.')
    expect(reread.blocks).toEqual(read.blocks)
  })

  test('converts a Markdown table to a comparison table, and a revision keeps it', async ({
    request,
  }) => {
    // Read from the pipe table itself, then saved through Payload's real
    // validation — the caption and labels publish would otherwise refuse.
    const key = fixtures.mcp.editorKey
    const slug = `e2e-mcp-table-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    type Read = {
      markdown: string
      blocks: Array<{
        blockType: string
        fields: {
          caption: string
          rowHeader?: string
          columns: Array<{ label: string }>
          rows: Array<{ label: string; cells: Array<{ value: string }> }>
        }
      }>
    }

    await callToolJson(request, key, 'draftArticle', {
      markdown:
        '## How the reds compare\n\n' +
        '| Pigment | Source | Lightfastness |\n|---|---|---|\n' +
        '| Carmine | *Dactylopius coccus* | Poor |\n' +
        '| Vermilion | Cinnabar | Fair |\n\n## After\n\nText.\n',
      slug,
      title: 'E2E MCP Table',
    })

    const set = await callToolJson(request, key, 'setTableBlock', {
      afterHeading: 'How the reds compare',
      caption: 'Where two reds come from, and how well they last',
      slug,
    })
    expect(set).toMatchObject({
      placement: 'inserted',
      removedTable: true,
      status: 'draft',
      table: { parsedFromPipeTable: true, columns: 2, rows: 2 },
    })
    const { marker } = set.table as { marker: string }

    const read = (await callToolJson(request, key, 'readArticleMarkdown', {
      slug,
    })) as Read
    expect(read.markdown).toContain(marker)
    expect(read.markdown).not.toContain('|---|')
    expect(read.blocks).toHaveLength(1)
    expect(read.blocks[0].fields).toMatchObject({
      rowHeader: 'Pigment',
      columns: [{ label: 'Source' }, { label: 'Lightfastness' }],
    })
    expect(read.blocks[0].fields.rows[0]).toMatchObject({
      label: 'Carmine',
      cells: [{ value: '*Dactylopius coccus*' }, { value: 'Poor' }],
    })

    const revised = await callToolJson(request, key, 'updateArticleMarkdown', {
      markdown: read.markdown.replace('Text.', 'More text.'),
      slug,
    })
    expect((revised.blocks as { kept: unknown[] }).kept).toHaveLength(1)

    const reread = (await callToolJson(request, key, 'readArticleMarkdown', {
      slug,
    })) as Read
    expect(reread.markdown).toContain('More text.')
    expect(reread.blocks).toEqual(read.blocks)
  })

  // Version history, over the wire: a real Lexical round trip against a real
  // versions table, which is the part a unit test with a stub cannot show.
  test("lists an article's versions and reads an old one without changing the draft", async ({
    request,
  }) => {
    const key = fixtures.mcp.editorKey
    const slug = `e2e-mcp-versions-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    const first =
      '## Ground layers\n\nThe first draft talks about *chalk* grounds.\n'
    const second =
      '## Ground layers\n\nThe revision talks about *lead white* instead.\n'

    await callToolJson(request, key, 'draftArticle', {
      markdown: first,
      slug,
      title: 'E2E MCP Versioned Article',
    })
    await callToolJson(request, key, 'updateArticleMarkdown', {
      markdown: second,
      slug,
    })

    const listed = await callToolJson(request, key, 'listArticleVersions', {
      slug,
    })
    const versions = listed.versions as Array<{
      latest: boolean
      snippet: string
      versionId: string
    }>

    // Newest first, bodies summarised rather than returned.
    expect(versions.length).toBeGreaterThanOrEqual(2)
    expect(versions[0].latest).toBe(true)
    expect(versions[0].snippet).toContain('lead white')
    expect(JSON.stringify(listed)).not.toContain('"markdown"')

    const older = versions.find((version) => version.snippet.includes('chalk'))
    expect(older, JSON.stringify(versions)).toBeDefined()

    const old = await callToolJson(request, key, 'readArticleVersion', {
      versionId: older!.versionId,
    })
    expect(old.markdown).toContain('chalk')
    expect(old.markdown).not.toContain('lead white')
    expect(old).toMatchObject({
      slug,
      status: 'draft',
      versionId: older!.versionId,
    })

    // The same conversion as the live read: the newest version and the draft
    // must come back byte for byte identical, or a comparison between them
    // would show differences that are not in the article.
    const latest = await callToolJson(request, key, 'readArticleVersion', {
      versionId: versions[0].versionId,
    })
    const current = await callToolJson(request, key, 'readArticleMarkdown', {
      slug,
    })
    expect(latest.markdown).toBe(current.markdown)

    // And reading history wrote nothing: the draft is still the revision.
    expect(current.markdown).toContain('lead white')
    const after = await callToolJson(request, key, 'listArticleVersions', {
      slug,
    })
    expect(after.totalVersions).toBe(listed.totalVersions)
  })

  // The revert, over the wire and on the case it exists for: a body holding a
  // block, which the Markdown route destroys. The version restored is a
  // published one, which is the case Payload's own `restoreVersion` gets wrong
  // for an editor key — it hands the publish guard the snapshot's status.
  test('reverts to a published version exactly, as a draft, and can be undone', async ({
    request,
  }) => {
    const slug = `e2e-mcp-restore-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    const where = JSON.stringify({ slug: { equals: slug } })
    const paragraph = (words: string) => ({
      children: [
        {
          detail: 0,
          format: 0,
          mode: 'normal',
          style: '',
          text: words,
          type: 'text',
          version: 1,
        },
      ],
      direction: 'ltr',
      format: '',
      indent: 0,
      textFormat: 0,
      type: 'paragraph',
      version: 1,
    })
    const root = (children: unknown[]) => ({
      root: {
        children,
        direction: 'ltr',
        format: '',
        indent: 0,
        type: 'root',
        version: 1,
      },
    })

    await callToolJson(request, fixtures.mcp.editorKey, 'draftArticle', {
      markdown: 'A first body.',
      slug,
      title: 'E2E MCP Restored Article',
    })
    // The generated tools answer in prose rather than JSON, so these two are
    // checked for success rather than parsed.
    const withBlock = await callTool(
      request,
      fixtures.mcp.editorKey,
      'updatePosts',
      {
        content: root([
          paragraph('Block survivor opens the article.'),
          {
            fields: {
              blockName: '',
              blockType: 'callout',
              content: root([paragraph('A callout Markdown cannot carry.')]),
              emoji: '',
              id: '65f0c0ffee0000000000abcd',
              tone: 'accent',
            },
            format: '',
            type: 'block',
            version: 2,
          },
        ]),
        where,
      },
    )
    expect(withBlock).not.toContain('"isError":true')
    // Published one article at a time: a publish by `where` is completed from
    // the live row rather than the newest version, so it would have put out
    // "A first body." and buried the callout — MCP refuses it now.
    const byWhere = await callTool(
      request,
      fixtures.mcp.adminKey,
      'updatePosts',
      { _status: 'published', where },
    )
    expect(byWhere).toContain('publishArticle')
    await callToolJson(request, fixtures.mcp.adminKey, 'publishArticle', {
      slug,
    })

    // An agent's revision through Markdown: the callout does not survive it.
    await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'updateArticleMarkdown',
      {
        markdown: 'Rewritten body, with no callout.',
        slug,
      },
    )

    const { versions } = (await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'listArticleVersions',
      { slug },
    )) as { versions: Array<{ status: string; versionId: string }> }
    const published = versions.find((version) => version.status === 'published')
    expect(published, JSON.stringify(versions)).toBeDefined()

    const preview = await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'restoreArticleVersion',
      { dryRun: true, scope: 'body', versionId: published!.versionId },
    )
    expect(preview).toMatchObject({ changes: ['content'], dryRun: true })

    // An editor key, reverting to a published version, and not refused.
    const restored = await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'restoreArticleVersion',
      { scope: 'body', versionId: published!.versionId },
    )
    expect(restored).toMatchObject({
      changed: ['content'],
      slug,
      status: 'draft',
    })
    expect(restored.undo).toBeTruthy()

    // The block came back as stored, which only an administrator's REST read
    // can show: Markdown has no way to express it.
    const login = await request.post('/api/users/login/', {
      data: { email: fixtures.mcp.adminEmail, password: fixtures.mcp.password },
    })
    expect(login.status()).toBe(200)
    const { token } = (await login.json()) as { token: string }
    const draft = await request.get(
      `/api/posts/${restored.id}/?draft=true&depth=0`,
      { headers: { Authorization: `JWT ${token}` } },
    )
    const draftBody = JSON.stringify(
      ((await draft.json()) as { content: unknown }).content,
    )
    expect(draftBody).toContain('"blockType":"callout"')
    expect(draftBody).toContain('A callout Markdown cannot carry.')
    expect(draftBody).not.toContain('Rewritten body')

    // Undo: the draft it replaced comes back.
    await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'restoreArticleVersion',
      {
        scope: 'body',
        versionId: restored.undo,
      },
    )
    const undone = await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'readArticleMarkdown',
      { slug },
    )
    expect(undone.markdown).toContain('Rewritten body')

    // And through all of it the live article neither changed nor went back to
    // draft: two restores, one of them to a draft version, and the page a
    // reader gets is still the one an administrator published.
    const live = await request.get(
      `/api/posts/?where[slug][equals]=${slug}&depth=0`,
    )
    const [liveDoc] = (
      (await live.json()) as { docs: Array<Record<string, unknown>> }
    ).docs
    expect(liveDoc?._status).toBe('published')
    expect(JSON.stringify(liveDoc.content)).toContain('"blockType":"callout"')
    expect(JSON.stringify(liveDoc.content)).not.toContain('Rewritten body')
  })

  // An author may read their own drafts and published articles, and not a
  // colleague's draft — `postsRead` says so for the document, and the rule on
  // its versions has to say the same, or history becomes the way around it.
  test("keeps an author key out of a colleague's draft history", async ({
    request,
  }) => {
    const slug = `e2e-mcp-versions-private-${Date.now()}-${Math.floor(Math.random() * 1e6)}`

    await callToolJson(request, fixtures.mcp.editorKey, 'draftArticle', {
      markdown: 'An editor draft no author should read, now or in history.',
      slug,
      title: 'E2E MCP Private Draft',
    })
    const listed = await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'listArticleVersions',
      { slug },
    )
    const [{ versionId }] = listed.versions as Array<{ versionId: string }>

    const byList = await callTool(
      request,
      fixtures.mcp.authorKey,
      'listArticleVersions',
      { slug },
    )
    expect(byList).toContain('"isError":true')
    expect(byList).not.toContain('no author should read')

    const byId = await callTool(
      request,
      fixtures.mcp.authorKey,
      'readArticleVersion',
      { versionId },
    )
    expect(byId).toContain('"isError":true')
    expect(byId).not.toContain('no author should read')
  })

  // The guard on `uploadMediaFromUrl`, over the wire rather than in isolation.
  // This tool makes the server fetch an address its caller chose, and the server
  // can reach a database, sibling containers by name, and on some hosts a
  // metadata service that hands out credentials. The unit tests cover the
  // address rules; this proves those rules are wired into the tool a client can
  // actually call, which is the part a refactor could quietly break.
  test('refuses to fetch anything that is not a public https address', async ({
    request,
  }) => {
    const refused = [
      'http://127.0.0.1:3000/health',
      'https://127.0.0.1/x.png',
      'https://169.254.169.254/latest/meta-data/',
      'https://[::1]/x.png',
      'https://localhost/x.png',
      'file:///etc/passwd',
    ]

    for (const url of refused) {
      const result = await callTool(
        request,
        fixtures.mcp.editorKey,
        'uploadMediaFromUrl',
        { alt: 'A probe that must never be fetched.', url },
      )

      // The refusal has to name the reason — the caller is a model, and a
      // generic failure invites it to retry the same way.
      expect(result, url).toMatch(
        /not a public address|Only https URLs|not a valid URL/,
      )
      // And nothing may have been stored. `sourceUrl` is only in the success
      // response, so its absence is the check — `id` appears in the JSON-RPC
      // envelope of every reply, error or not.
      expect(result, url).toContain('"isError":true')
      expect(result, url).not.toContain('sourceUrl')
    }
  })

  // The state twenty live articles were in on 14 Oct 2026: an agent's
  // revision saved as a draft over a published article, nobody publishing it.
  // Three things have to hold. The revision must not reach readers until it is
  // published; no MCP write short of a publish may take the article off the
  // site (one that set a single field with no `draft` flag used to); and the
  // revision must be publishable over MCP, by a key allowed to publish.
  test("publishes an agent's revision of a live article in place, and only that way", async ({
    request,
  }) => {
    const slug = `e2e-mcp-publish-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    const liveDoc = async () => {
      const response = await request.get(
        `/api/posts/?where[slug][equals]=${slug}&depth=0`,
      )
      return (
        (await response.json()) as { docs: Array<Record<string, unknown>> }
      ).docs[0]
    }

    await callToolJson(request, fixtures.mcp.editorKey, 'draftArticle', {
      markdown: 'The body readers first saw.',
      slug,
      title: 'E2E MCP Published Revision',
    })
    const first = await callToolJson(
      request,
      fixtures.mcp.adminKey,
      'publishArticle',
      { publishAt: 'now', slug },
    )
    expect(first).toMatchObject({ after: 'live', status: 'published' })
    const { publishedAt } = first as { publishedAt: string }

    await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'updateArticleMarkdown',
      {
        markdown: 'The revised body.',
        slug,
      },
    )
    // A one-field write with no `draft` flag, the way `updatePosts` defaults.
    const touched = await callTool(
      request,
      fixtures.mcp.editorKey,
      'updatePosts',
      {
        excerpt: 'Set by an agent.',
        where: JSON.stringify({ slug: { equals: slug } }),
      },
    )
    expect(touched).not.toContain('"isError":true')

    const meanwhile = await liveDoc()
    expect(meanwhile?._status).toBe('published')
    expect(JSON.stringify(meanwhile?.content)).toContain(
      'The body readers first saw.',
    )

    const refused = await callTool(
      request,
      fixtures.mcp.editorKey,
      'publishArticle',
      { slug },
    )
    expect(refused).toContain('administrator')

    const preview = await callToolJson(
      request,
      fixtures.mcp.adminKey,
      'publishArticle',
      { dryRun: true, slug },
    )
    expect(preview).toMatchObject({
      before: 'live',
      dryRun: true,
      mayPublish: true,
    })
    expect(preview.changes).toEqual(
      expect.arrayContaining(['content', 'excerpt']),
    )

    const published = await callToolJson(
      request,
      fixtures.mcp.adminKey,
      'publishArticle',
      { slug },
    )
    expect(published).toMatchObject({ after: 'live', publishedAt })

    const after = await liveDoc()
    expect(after?._status).toBe('published')
    expect(after?.publishedAt).toBe(publishedAt)
    expect(after?.excerpt).toBe('Set by an agent.')
    expect(JSON.stringify(after?.content)).toContain('The revised body.')
  })

  test('reports a revision nobody published, and stops once it is', async ({
    request,
  }) => {
    const slug = `e2e-mcp-status-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    const pending = async () => {
      const status = (await callToolJson(
        request,
        fixtures.mcp.editorKey,
        'editorialStatus',
        {},
      )) as {
        savedButNotOut: { liveWithChanges: Array<{ slug: string }> }
        wentLive: { articles: Array<{ slug: string }> }
      }
      return {
        pending: status.savedButNotOut.liveWithChanges.some(
          (article) => article.slug === slug,
        ),
        live: status.wentLive.articles.some((article) => article.slug === slug),
      }
    }

    await callToolJson(request, fixtures.mcp.editorKey, 'draftArticle', {
      markdown: 'First.',
      slug,
      title: 'E2E MCP Status',
    })
    await callToolJson(request, fixtures.mcp.adminKey, 'publishArticle', {
      publishAt: 'now',
      slug,
    })
    expect(await pending()).toEqual({ live: true, pending: false })

    await callToolJson(
      request,
      fixtures.mcp.editorKey,
      'updateArticleMarkdown',
      {
        markdown: 'Second.',
        slug,
      },
    )
    expect(await pending()).toEqual({ live: true, pending: true })

    await callToolJson(request, fixtures.mcp.adminKey, 'publishArticle', {
      slug,
    })
    expect(await pending()).toEqual({ live: true, pending: false })
  })

  // The page, not the API: the REST reads above are uncached, so they pass
  // whether or not a publish drops the site's cached reads. This one asks for
  // the page first so its 404 is cached, then publishes, then asks again — the
  // order in which a reader would meet a stale page. It failed for every
  // connector write until the MCP route waited for its tool to finish
  // (`settled` in `app/(payload)/api/[...slug]/route.ts`).
  test('shows a publish through the connector on the page at once', async ({
    request,
  }) => {
    const slug = `e2e-mcp-purge-${Date.now()}-${Math.floor(Math.random() * 1e6)}`
    await callToolJson(request, fixtures.mcp.editorKey, 'draftArticle', {
      markdown: 'Published through the connector.',
      slug,
      title: 'E2E MCP Purge',
    })

    const before = await request.get(`/${slug}/`, { maxRedirects: 0 })
    expect(before.status()).toBe(404)

    await callToolJson(request, fixtures.mcp.adminKey, 'publishArticle', {
      publishAt: 'now',
      slug,
    })

    const after = await request.get(`/${slug}/`, { maxRedirects: 0 })
    expect(after.status()).toBe(200)
    expect(await after.text()).toContain('E2E MCP Purge')
  })

  test('refuses an editor key trying to publish', async ({ request }) => {
    const slug = `e2e-mcp-guard-${Date.now()}-${Math.floor(Math.random() * 1e6)}`

    await callTool(request, fixtures.mcp.editorKey, 'draftArticle', {
      markdown: 'A draft nobody may publish through an editor key.',
      slug,
      title: 'E2E MCP Publish Guard',
    })

    const attempt = await callTool(
      request,
      fixtures.mcp.editorKey,
      'updatePosts',
      {
        _status: 'published',
        where: JSON.stringify({ slug: { equals: slug } }),
      },
    )

    // The guard is a `beforeChange` hook, so its message comes back as tool
    // output rather than an HTTP status — see `lib/mcp/publish-guard.ts`.
    expect(attempt).toContain('administrator')
  })
})

test('product capabilities propose inactive records and place approved products in drafts only', async ({
  request,
}) => {
  const { editorKey, limitedKey } = fixtures.mcp
  const tools = await rpc(request, editorKey, 'tools/list')
  const names = (tools.result as { tools: Array<{ name: string }> }).tools.map(
    (t) => t.name,
  )
  expect(names).toEqual(
    expect.arrayContaining([
      'findProducts',
      'draftProduct',
      'findProductArticles',
      'setProductRecommendation',
    ]),
  )
  for (const forbidden of [
    'updateProducts',
    'createProducts',
    'deleteProducts',
  ])
    expect(names).not.toContain(forbidden)
  const limited = await rpc(request, limitedKey, 'tools/list')
  expect(JSON.stringify(limited.result)).not.toMatch(
    /findProducts|draftProduct|findProductArticles|setProductRecommendation/,
  )
  const stamp = Date.now()
  const product = await callToolJson(request, editorKey, 'draftProduct', {
    internalName: 'E2E ' + stamp,
    title: 'A studio notebook',
    description: 'A place to keep the first colour studies together.',
    category: 'art-supplies',
    asin: 'BEADEMO999',
  })
  expect(product).toMatchObject({ active: false, approval: 'draft' })
  const slug = 'e2e-placements-' + stamp
  await callToolJson(request, editorKey, 'draftArticle', {
    slug,
    title: 'A studio exercise',
    markdown: 'A small study in grey.',
  })
  const article = await callToolJson(
    request,
    editorKey,
    'readArticleMarkdown',
    { slug },
  )
  const articleId = Number(article.id)
  const refused = await callTool(
    request,
    editorKey,
    'setProductRecommendation',
    { articleId, variant: 'single', products: [product.id] },
  )
  expect(refused).toContain('"isError":true')
  async function findProduct(asin: string) {
    const found = await rpc(request, editorKey, 'tools/call', {
      name: 'findProducts',
      arguments: {
        where: JSON.stringify({ asin: { equals: asin } }),
        depth: 0,
      },
    })
    const catalog = (found.result as { content: { text: string }[] }).content[0]
      .text
    expect(catalog).not.toContain('Synthetic fixture')
    return JSON.parse(catalog.split('\n').find((line) => line.startsWith('{'))!)
  }
  const approved = await findProduct('BEADEMO000')
  expect(approved.title).toBe('Interaction of Color')
  const saved = await callToolJson(
    request,
    editorKey,
    'setProductRecommendation',
    { articleId, variant: 'single', products: [approved.id] },
  )
  expect(saved).toMatchObject({ status: 'draft', blockId: expect.any(String) })
  const replaced = await callToolJson(
    request,
    editorKey,
    'setProductRecommendation',
    {
      articleId,
      blockId: saved.blockId,
      products: [approved.id],
      variant: 'reading',
      heading: 'Explore colour',
    },
  )
  expect(replaced).toMatchObject({ blockId: saved.blockId, status: 'draft' })
  const card = await callToolJson(
    request,
    editorKey,
    'setProductRecommendation',
    {
      articleId,
      blockId: saved.blockId,
      variant: 'shop',
      products: [approved.id],
    },
  )
  expect(card).toMatchObject({ blockId: saved.blockId, status: 'draft' })
  const second = await findProduct('BEADEMO001')
  const items = {
    articleId,
    blockId: saved.blockId,
    products: [second.id, approved.id],
  }
  const tooMany = await callTool(
    request,
    editorKey,
    'setProductRecommendation',
    { ...items, variant: 'shop' },
  )
  expect(tooMany).toContain('"isError":true')
  const carousel = await callToolJson(
    request,
    editorKey,
    'setProductRecommendation',
    { ...items, variant: 'carousel' },
  )
  expect(carousel).toMatchObject({ blockId: saved.blockId, status: 'draft' })
  const matches: unknown[] = []
  let page = 1
  do {
    const used = await callToolJson(request, editorKey, 'findProductArticles', {
      productId: approved.id,
      drafts: true,
      page,
    })
    matches.push(...(used.matches as unknown[]))
    page = Number(used.nextPage)
  } while (page)
  expect(matches).toEqual(
    expect.arrayContaining([
      expect.objectContaining({ slug, blocks: [saved.blockId] }),
    ]),
  )
  expect((await request.get('/' + slug + '/')).status()).toBe(404)
})
