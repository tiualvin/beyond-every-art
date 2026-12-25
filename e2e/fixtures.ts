export const fixtures = {
  publicPost: {
    slug: 'titanium-white-vs-lead-white',
    title: 'Why Titanium White Behaves Differently Than Lead White',
  },
  page: { slug: 'about', title: 'About' },
  tag: { slug: 'materials', title: 'Materials' },
  author: { slug: 'livia-calderon', title: 'Livia M. Calderon' },
  draftPost: {
    slug: 'e2e-unpublished-studio-notes',
    title: 'E2E Unpublished Studio Notes',
  },
  // A members-only post is published: it is listed, searchable, and its URL
  // resolves to a teaser. Only the body past the teaser is withheld.
  privatePost: {
    slug: 'e2e-members-conservation-notes',
    title: 'E2E Members Conservation Notes',
    teaserMarker: 'E2E teaser paragraph any reader may see',
    gatedMarker: 'E2E gated paragraph no anonymous reader may see',
  },
  // Imported Ghost bodies open with their own title heading; the template
  // prints the title too, which showed it twice on every migrated post.
  duplicateTitlePost: {
    slug: 'e2e-duplicate-title-heading',
    title: 'E2E Duplicate Title Heading',
  },
  newsletter: {
    articleSlug: 'e2e-newsletter-article',
    subscribePage:
      'https://manage.kmail-lists.com/subscriptions/subscribe?a=TEST01&g=YkdPSk',
  },
  readingGuide: {
    slug: 'e2e-reading-guide',
    title: 'Comparing colors across backgrounds',
  },
  inlineAds: {
    rich: { slug: 'lacquer-oxidation', title: 'Lacquer Oxidation' },
    legacy: { slug: 'e2e-legacy-ad-article', title: 'E2E Legacy Ad Article' },
    spanish: { slug: 'e2e-articulo-con-anuncios', title: 'Artículo de prueba' },
  },
  // Seeded published by `pnpm seed:dev`; the roadmap page reads from it.
  publishedApp: { slug: 'dapple', title: 'Dapple' },
  // An unpublished app must stay invisible to the page, the route, and the
  // sitemap — the same rule drafts follow everywhere else.
  draftApp: {
    slug: 'e2e-unpublished-app',
    title: 'E2E Unpublished App',
  },
  // Published, and still a 404: the publication routes stay closed to readers
  // until the owner signs off the launch (lib/publications/launch.ts). A
  // published issue is what makes that a test of the gate rather than of an
  // empty table.
  publishedPublication: {
    slug: 'e2e-published-issue',
    title: 'E2E Published Issue',
  },
  // MCP keys for the endpoint smoke suite. Both are literals rather than
  // generated values because the spec has to present them, and the seed runs in
  // a different process — they are only ever valid against a disposable test
  // database that `assertSafeDatabase` refuses to leave localhost for.
  //
  // Two roles, because the interesting behaviour is the difference between
  // them: the editor key may draft and may not publish, and the whole publish
  // guard is that one distinction.
  mcp: {
    editorKey: 'e2e-mcp-editor-key-2f9c4a17d05b48e1',
    editorEmail: 'e2e-mcp-editor@example.test',
    adminKey: 'e2e-mcp-admin-key-7b1ec3d94a6f2085',
    adminEmail: 'e2e-mcp-admin@example.test',
    /**
     * The least privileged role. `postsRead` keeps it out of other people's
     * drafts, and version history has to keep it out of theirs too.
     */
    authorKey: 'e2e-mcp-author-key-c83d1f0e6a9b4527',
    authorEmail: 'e2e-mcp-author@example.test',
    /**
     * An editor whose key has the two legacy-HTML tools unticked, so the suite
     * can show that a capability left off removes the tool rather than merely
     * refusing it.
     */
    limitedKey: 'e2e-mcp-limited-key-5e0b7a3c19d24f86',
    limitedEmail: 'e2e-mcp-limited@example.test',
    password: 'e2e-mcp-Password-1!',
    /** Collections that must have no tool at all, whatever a key allows. */
    forbiddenCollections: [
      'members',
      'billingEvents',
      'newsletterSignups',
      'users',
    ],
  },
  redirect: {
    source: '/e2e-legacy-white-pigments/',
    destination: '/titanium-white-vs-lead-white/',
  },
} as const
