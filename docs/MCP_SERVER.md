# MCP server for Payload

## Summary

- **Status:** Phase 1 is built and off by default. `MCP_ENABLED=1` mounts
  `POST /api/mcp`; without it the endpoint does not exist. The sections below
  are the evaluation it was built from, kept because the reasoning still governs
  what may be added next.
- **Live on `cms.beyondeveryart.com`**, which is newer than the "not enabled
  yet" this and `DEPLOYMENT_STATUS.md` both used to say. Checked from outside
  the VPS on 19 Sep 2026 rather than inferred: `GET /api/mcp/` answers `405`,
  which is [Finding 9](#finding-9-get-apimcp-spent-the-guessing-budget--fixed)'s
  refusal and therefore proof the endpoint is mounted, while a neighbouring path
  that does not exist answers `404`. When `MCP_ENABLED=1` was set is not
  recorded anywhere; that it is set is re-checkable in one request, which is the
  more useful fact. What is still an operator action is the key — see
  [Turning it on](#turning-it-on) step 3.
- **What it does:** drafts and revises articles from Claude Code, Codex, or the
  Claude mobile app, writing bodies in Markdown, through the same role-based
  access control the admin panel uses. It reads an article's version history
  and reverts to it, always as a draft. It never publishes unless the key
  belongs to an administrator.
- **What it deliberately cannot reach:** `members`, `billing-events`,
  `newsletter-signups`, `users`, and every global. Deleting articles is off.
- **How to turn it on:** [What is built](#what-is-built).
- **A connector may now publish**, where its consent screen granted that and
  its user is an administrator — see
  [`MCP_OAUTH.md`](MCP_OAUTH.md#publishing--reversed-narrowly). That reverses
  the flat refusal this document's Decision 2 assumed for grants; Decision 2
  itself still governs API keys and is unchanged.
- **OAuth is built, and is off in production.** The connector dialogs that
  cannot send a bearer header now have an authorization server to talk to — see
  [`MCP_OAUTH.md`](MCP_OAUTH.md). It is off by default and separate from
  `MCP_ENABLED`, and the same check as above says it is unset on the VPS:
  `/.well-known/oauth-protected-resource` answers `404`, which is what
  `oauthEnabled()` returns when the flag is missing. So the endpoint currently
  takes bearer API keys only — enough for Claude Code and Codex, not enough for
  the claude.ai or ChatGPT connector dialogs.
- **Still open:** no key carries an expiry or a last-used stamp —
  [Finding 10](#finding-10-key-lifecycle--open). Note that an _OAuth_ grant does
  expire, after ninety days — see [`MCP_OAUTH.md`](MCP_OAUTH.md); this is about
  the bearer API keys.
- **Unchanged constraint:** none of this may displace migration or cutover work.
  See [`docs/CUTOVER_RUNBOOK.md`](CUTOVER_RUNBOOK.md).

## What is built

Configuration lives in [`lib/mcp/`](../lib/mcp): `plugin.ts` (allowlist, rate
limit, request logging), `tools.ts` (the drafting and version-history tools),
`markdown.ts`
(Markdown ⇄ Lexical), `legacy-html.ts` (finding and editing a migrated
article's HTML), `convert-legacy.ts` (checking and saving a migrated
article's conversion into the editor), `anchors.ts` (kept heading anchors
through Markdown), `response.ts` (keeping bodies out of find responses),
`api-keys.ts` (who may issue and revoke a key), `errors.ts` (the shape of a
refusal), `publish-guard.ts`, `rate-limit.ts`, and `audit.ts`.

The endpoint itself is covered end to end by
[`e2e/mcp.spec.ts`](../e2e/mcp.spec.ts), which the `browser-smoke` CI job runs
against a seeded disposable database: it asserts that an unauthenticated call is
refused, that a key is offered the drafting tools and nothing outside the
allowlist, that a Markdown body survives the round trip, that a migrated
article's HTML takes an exact edit as a draft while readers keep the live page,
and that an editor key is refused a publish. Everything else about MCP is
unit-tested under [`tests/mcp/`](../tests/mcp), but none of that can tell you
the endpoint is mounted.

### Turning it on

1. Apply migrations: `pnpm migrate:db`. The `payload-mcp-api-keys` table ships
   in `20260728_105928_add_mcp_api_keys`.
2. Set `MCP_ENABLED=1`. Unset, the plugin keeps its collection but mounts no
   endpoint, so the schema does not depend on the flag.
3. In Payload Admin, open **MCP → API Keys**, create a key, bind it to an
   **editor** user in the **User** field, tick the capabilities it needs, and
   copy the key once. Two details about that screen are worth knowing before
   you use it — see [Issuing and revoking keys](#issuing-and-revoking-keys).
4. Point a client at `https://<CMS_ADDRESS>/api/mcp` with
   `Authorization: Bearer <key>`.

Keys are encrypted with `PAYLOAD_SECRET`; rotating that secret invalidates every
key. Revoke one by deleting its document.

### Issuing and revoking keys

The plugin's own defaults on `payload-mcp-api-keys` made both halves of the
recommendation below impossible, and it took using the screen to notice. Its
`user` field refuses `create` and `update` outright, so a key always bound to
whoever made it — an administrator following step 3 could only ever mint an
admin-bound key, which is precisely the key
[Decision 1](#decisions-taken) says not to make, and one that may publish. And
`read`, `update`, and `delete` were all filtered to the requesting user's own
keys, so "revoke by deleting its document" was something only the key's holder
could do — backwards, since revocation matters most when that person is
unavailable or is the reason for it.

[`lib/mcp/api-keys.ts`](../lib/mcp/api-keys.ts) takes up the hook the plugin
provides for exactly this (`overrideApiKeyCollection`) and changes two things,
both access rules — no field moves, so the schema is untouched:

- an **administrator** may set **User** when creating a key, and may read,
  update, and delete anyone's. Everybody else still sees only their own, and
  their keys still bind to them.
- **rebinding stays refused for everyone, permanently.** Changing `user` on a
  live key does not change the key's secret, so the credential already sitting
  in an agent's configuration would silently begin acting as somebody else.
  Issue a new key and delete the old one; that is a revocation, and it is
  visible.

One more thing about that screen, because it runs the other way from the
collection checkboxes: **custom tools default to ticked.** Every tool in the
table below is enabled on a new key unless you untick it, while every collection
capability starts unticked. That is the plugin's default, not this project's
choice.

A tool added later reaches keys that already exist the same way — its column
arrives with the plugin's `DEFAULT true` — unless its migration says otherwise.
`listArticleVersions` and `readArticleVersion` do: an existing key or OAuth grant
gets them exactly when it already had `readArticleMarkdown`, because they read
the same text, and a grant whose approver unticked that tool should not gain a
second way to it by deploy. `restoreArticleVersion` writes, so an existing key
gets it only where it already had both `updateArticleMarkdown` and
`posts.update` — the two capabilities a restore can already be done with, by
hand.
`setKeyFactsBlock`, `setFAQBlock` and `setTableBlock` write the draft body and
nothing else — what `updateArticleMarkdown` already does — so an existing key
gets them exactly where it already had `updateArticleMarkdown`.
`publishArticle` is an update to a post, which `updatePosts` with
`_status: 'published'` already was, so an existing key gets it where it had
`posts.update`. That widens nobody's authority: whether the publish lands is
still `refuseMcpPublish`'s decision.
`editorialStatus` reads titles, addresses and dates of posts the key can already
read, so an existing key gets it where it had `posts.find`.
`readLegacyHtml` reads the body `readArticleMarkdown` reads, for the articles
that render from HTML, so an existing key or grant gets it where it had
`readArticleMarkdown`. `editLegacyHtml` writes a draft body, so it follows
`restoreArticleVersion`: an existing key gets it only where it had both
`updateArticleMarkdown` and `posts.update`. A new connector's consent screen
lists both, ticked, like every other custom tool — its rows are derived from
the tool list.
`convertLegacyArticle` replaces what a migrated article renders from, with a
draft, and takes an editor exactly as `editLegacyHtml` does, so an existing
key or grant gets it exactly where it has `editLegacyHtml`
(`20261024_144445_add_convert_legacy_capability`).
`saveTranslation` writes a draft body in another language and never English —
what `updateArticleMarkdown` already does — so an existing key gets it exactly
where it had `updateArticleMarkdown`; `translationStatus` reads what
`editorialStatus` reads, so it follows `posts.find`
(`20261117_131427_add_translation_tool_capabilities`). Setting alt text through
`saveTranslation` writes `media` in a translated language, which the plugin's
own `media` capability (find only) does not; it is limited to images the
article shows, and media's own `update` rule (editors and administrators)
still decides.

`localeWorkQueue` is a separate read capability and defaults off for API keys
and OAuth grants. Enable it on the credential used for editorial reviews.
Payload's post, version, and media access rules apply to the reads it makes.

### Tools

Product search and the three custom product capabilities require an editor
or administrator and default off on keys and OAuth grants. See
[Affiliates](AFFILIATES.md).

Generated by the plugin: `findPosts`, `createPosts`, `updatePosts`, `findTags`,
`findAuthors`, `findMedia`, `findProducts`. Per-key checkboxes decide which
tools a key sees. Leaving `tags.update` unticked hides `updateTags`.

Written for this project, because the generated ones cannot do the job:

| Tool                       | Does                                                                                                                                                                                                                                                                                                   |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `draftArticle`             | Creates a post from Markdown, always as a draft. Resolves tag and author slugs, refuses unknown ones. The `ghostID` is autofilled by the collection.                                                                                                                                                   |
| `readArticleMarkdown`      | Reads a post back as Markdown, including the draft body, with each module as a marker line and its contents in `blocks`. Says so when the page renders from `legacyHTML`.                                                                                                                              |
| `readLegacyHtml`           | Read-only. A migrated post's Ghost HTML exactly as stored, a page at a time — or, given text as a reader sees it, each match as the stored HTML it spans, with context, its heading and whether it is unique. Refused where the page renders from the rich-text body.                                  |
| `listArticleVersions`      | Lists a post's saved versions, newest first — id, time, title, status and a 100-character snippet each, never a body.                                                                                                                                                                                  |
| `readArticleVersion`       | Reads one saved version in exactly the shape `readArticleMarkdown` returns the draft. Read-only.                                                                                                                                                                                                       |
| `restoreArticleVersion`    | Reverts a post's body, or its whole article, to a saved version — as a draft, overwriting rather than merging. Has a dry run and an undo.                                                                                                                                                              |
| `updateArticleMarkdown`    | Replaces a body from Markdown, saved as a draft. Puts each marked module back as it was; reports which were kept and which removed.                                                                                                                                                                    |
| `editLegacyHtml`           | Exact find-and-replace edits to a migrated post's Ghost HTML, saved as a draft, all or none. New markup is links, `em`, `strong`, `i` and `b` only; a link to this site must name a live or scheduled article. Has a dry run. See [Editing a migrated article](#editing-a-migrated-article).           |
| `convertLegacyArticle`     | Converts one migrated post from its Ghost HTML into the rich-text body, so the module tools work on it. Dry run by default, with a report; saves a draft only when nothing is refused. See [Converting a migrated article](#converting-a-migrated-article).                                            |
| `setKeyFactsBlock`         | Sets an article's key facts card — label and value pairs — in place, or under a named body heading. Saved as a draft; the rest of the body is untouched.                                                                                                                                               |
| `setFAQBlock`              | Sets an article's FAQ — questions with Markdown answers — in place, under a named body heading, or in place of a Markdown FAQ section. Saved as a draft; the rest of the body is untouched.                                                                                                            |
| `setTableBlock`            | Sets a comparison table — caption, header row, rows with inline-Markdown cells — by key, in a named section, or read from the Markdown table under a heading. Saved as a draft; the rest of the body is untouched.                                                                                     |
| `uploadMedia`              | Adds an image to the Media library from base64 and returns its id, for `updatePosts` to set as a `featuredImage`.                                                                                                                                                                                      |
| `uploadMediaFromUrl`       | The same, from an https address the server fetches itself. The only one of the two that works from a phone or a scheduled run.                                                                                                                                                                         |
| `uploadGeneratedImage`     | Accepts a native ChatGPT file reference, creates AI-marked media, and optionally assigns it as a post's featured image.                                                                                                                                                                                |
| `getMissingFeaturedImages` | Lists posts without featured images by publishing status and locale, with pagination and a backlog total.                                                                                                                                                                                              |
| `publishArticle`           | Publishes a post as its newest version, in place, or schedules one that is not live — `"now"` or a zoned time ahead. Never moves a live article's date, slug or canonical URL; refuses to backdate. Has a dry run. Needs an administrator's key or a connector granted publishing.                     |
| `editorialStatus`          | Read-only. What is scheduled in the next days and what went live in the last, each with its address; and what is saved but not out — live or scheduled articles whose newest version is an unpublished draft, and drafts whose date has passed. The same lists as the admin dashboard.                 |
| `saveTranslation`          | Writes the translation of an existing article into one configured language as a draft. Refuses `en`; checks afterwards that English came back unchanged. Keeps block markers — from the translation if it has the module, else copied from English to be translated. Sets per-language image alt text. |
| `translationStatus`        | Read-only. For each article, newest first: whether each language's translation is published, scheduled, a draft or missing, its address, and whether English was republished since the translation was made.                                                                                           |
| `localeWorkQueue`          | Read-only. The Payload Locale Work Queue, including draft and publication state, English revision comparisons, shared cover changes, and missing localized cover alt text. Filter by locale, status, and review reason.                                                                                |
| `draftProduct`             | Create an inactive, unapproved Amazon US catalog entry.                                                                                                                                                                                                                                                |
| `setProductRecommendation` | Insert approved products into a draft or replace a placement by ID.                                                                                                                                                                                                                                    |
| `findProductArticles`      | Page through draft or published placements for a product and locale.                                                                                                                                                                                                                                   |

### Review a draft change before writing

Check the connected server's `tools/list` for a boolean `dryRun` parameter
on the specific tool before sending a preview. Older servers can ignore
unrecognized arguments and save the draft. Omitting the flag preserves
the original write behavior. A review response has `dryRun: true`.

- `updateArticleMarkdown` with `dryRun: true` parses the replacement and
  compares its block markers, kept heading anchors and body media IDs
  with the current draft. `rendersFromLegacyHTML` identifies a migrated
  body. Use `editLegacyHtml` for a small change to one of those articles.
- `saveTranslation` with `dryRun: true` also checks localized image text
  after applying proposed values in memory. It lists shared media fields
  that would be updated, modules still in English, omitted English modules
  and removals from the translation. Shared media text affects every use
  of that image in the target language, even if the article stays a draft.

Both report whether the plain text changed and its length before and after.
A formatting-only or link-only change may leave that text identical. The
translation report also names changed metadata fields supplied by the caller.

Neither review writes a version, updates an image or generates a preview
URL for an unsaved draft. These are content checks. Save-time permissions,
hooks and concurrent edits can still change the result. Read the latest
draft before submitting a write. Use `publishArticle` with `dryRun: true`
separately to check a saved draft for release.

### Translations

Article tools that take an optional `locale` include `draftArticle`,
`readArticleMarkdown`, `updateArticleMarkdown`, `setFAQBlock`, `setTableBlock`,
`setKeyFactsBlock`, `readLegacyHtml`, `editLegacyHtml`, `convertLegacyArticle`,
`publishArticle`, `listArticleVersions`, `readArticleVersion`, `editorialStatus`,
`setProductRecommendation` and `findProductArticles`. By default the
wrapper sets the request's language to English, which it already was
(`tests/mcp/translation-tools.test.ts`). With a translated language the tool
reads and writes that language's version; `slug` is the slug in that language,
and the English slug finds the article too. `findPosts` takes `locale` from the
plugin and returns that language's slugs.

Use `draftArticle` only for **new posts**. To translate an existing post,
keep its ID and use `saveTranslation`. A localized edit returns a preview
for that edition. English previews keep their existing address.

Check the connected client's tool definitions against the authenticated
server's `tools/list` after adding a language. The translation target list
comes from `PREFIXED_LOCALES` and includes French (`fr`). Refresh stale
client definitions before writing. Missing tools can also reflect the
credential's individual grants.

The loop for one article:

1. `readArticleMarkdown({ id })` — the English text, with block markers.
2. `saveTranslation({ id, locale: "es", title, slug?, excerpt, metaTitle,
metaDescription, markdown, imageAlt? })` — the translation as a draft, markers
   kept. It names any module still holding English (`untranslatedBlocks`) and any
   image without alt text in that language (`imagesMissingAlt`).
3. `setFAQBlock` / `setTableBlock` / `setKeyFactsBlock` with `locale: "es"` and the
   same keys — the modules, translated.
4. `publishArticle({ id, locale: "es", dryRun: true })`, then without `dryRun`,
   or with `publishAt` to schedule. Publishes Spanish only; refuses while English
   is unpublished, while a module is still English, or while an image has no
   Spanish alt text. A changed slug on a live translation is redirected (301).
5. `translationStatus({ locale: "es" })` — what is out, scheduled, drafted or
   missing, and where English has moved on since (`englishChangedSince`).

Link checks in `editLegacyHtml` accept `/es/{slug}/` as well as `/{slug}/`: a
translated address must be a published (or scheduled) translation. See
[`LOCALIZATION.md`](LOCALIZATION.md) for the model behind all of this.

### Locale Work Queue

`localeWorkQueue({ locale: "es", status: "published", reason: "english-content-changed" })`
returns the same data as **Locale Work Queue** in Payload. Omit filters to
list all accessible editions. Use `page` (starting at 1) and `limit` (1–100,
default 25), and read `hasNextPage` before requesting the next page. The
reason filter matches rows with the given reason. Available filters are shown
in the tool schema.

Each row is keyed by `postId` and `locale`. Its current publication status
and `hasNewerDraft` are independent. For a live translation, `sourceRevision`
comes from the live edition, and `currentEnglishRevision` refers to the
published English snapshot. An unpublished English edit leaves that comparison
alone. The changed fields are net differences between those snapshots. The
queue uses `source-unknown` when the recorded version cannot be verified in
retained history. A recorded reference shows what the save stored. Payload
cannot verify which English text a translator actually used.

`coverChanges` reports differences in the shared cover assignment once per
article, on the page containing its first matching locale row. The queue
checks the assigned media's actual alt text for each relevant edition.
The cover comparison uses the most recent retained published snapshot with
a different assignment. The cover upload tool can patch a snapshot in
place, so a change may be invisible when the previous assignment is gone.
The queue still checks the current cover. In-place file replacements under
the same media ID, precise change times, and attribution require other records.

Phase 2 will require translation saves to declare the English revision
actually used and the expected locale revision. The write must check both
revisions and reject stale edits atomically. A durable change log will record
the locale, changed fields, before and after revisions, editor or integration,
and batch ID in the same transaction as the save.

### Modules in a body

The modules an editor inserts into a body — key facts, FAQs, galleries,
callouts, and the rest of [`blocks/schema.ts`](../blocks/schema.ts) — are
Lexical block nodes inside `content`, not fields beside it, and none of them has
a Markdown form. Until the tools accounted for that, Payload's converter wrote
each as the words "Block Field": a read could not show what a module said, and a
revision replaced every module in the body with that line of text, which would
have published. That was true of modules an editor added in the admin panel, not
only of anything an agent wrote.

[`lib/mcp/blocks.ts`](../lib/mcp/blocks.ts) stands a marker in for each one, on
a line of its own:

```
<!-- block:keyFacts:65f0c0ffee0000000000abcd -->
```

The read tool returns the module's contents beside the Markdown, in `blocks`,
with the heading it sits under — and so does `readArticleVersion`, which shares
its format, so an old version's modules can be reviewed the same way. Rich text
inside a module — an FAQ answer, a callout, a dropdown panel — reads as
Markdown, converted with that field's own editor rather than the body's; a value
that is not editor state is reported exactly as stored, so a broken module
never reads as a blank one. The update tool swaps each marker back for the
module it names, exactly as stored: moving a marker moves the module, and
leaving one out removes it, which the response always reports. A marker naming
nothing in the current draft, used twice, or run into a paragraph is refused
before anything is saved, since saving it would print a literal comment on the
page. So is any other HTML comment: Markdown keeps a comment's
characters, and two live articles printed an agent's
`<!-- IMAGE PLACEHOLDER: ... -->` notes to readers for two weeks in October 2026. `draftArticle` and `updateArticleMarkdown` refuse one, and the renderer
drops a paragraph that is only a comment, so one already stored never reaches a
reader — an editor's preview still shows it.

Three modules have a tool that writes them. `setKeyFactsBlock` replaces an
article's key facts where they stand, or, if there are none, inserts them
directly under the body heading the call names — headings being the one address
in a body that an agent and an editor both see and that survives a revision.
`replacePipeTable` removes the Markdown table under that heading at the same
time: the editor has no table feature, so a table drafted in Markdown is stored
as a paragraph of literal pipes and printed as one. It refuses an article with
two sets of key facts, a heading that is missing or heads two sections, and any
article whose page renders from `legacyHTML`, where a body holding only the card
would replace the whole article.

`setFAQBlock` places an FAQ by the same rules, from the same code
([`lib/mcp/placement.ts`](../lib/mcp/placement.ts)), with two differences that
come from the block. An FAQ always shows a heading of its own, so inserting one
under a body heading such as `## FAQ` stacks two; `replaceExisting` instead puts
it in place of that heading's whole section — the heading and everything under
it, up to the next heading of the same or higher level — and gives it that
heading's text, so the outline and the section's `#faq` link survive. That is how
an FAQ drafted in Markdown, a bold question and its answer per paragraph, becomes
the module. It refuses when the section holds an image or another module, which would be lost, or whole sections of its own — the sign of a heading named above the article's sections rather than one of them. And an FAQ is never unheaded, so an existing one keeps its heading
when the call gives none, rather than being reset to "Frequently asked
questions" and moving its anchor. Answers are Markdown, converted with the answer
field's own editor, which has no module picker; an answer with a heading in it
is refused, since each question is itself a heading. A published FAQ is also
described to search engines as questions and answers (`FAQPage`), from the same
fields.

Two details keep this lossless. Articles are read at depth 0: populated, an
inline image exports as a Markdown image pointing at its URL, which the
converter does not read back, so a revision used to turn every image into its
own Markdown source; unpopulated it exports as `![media:7]()`, which it does.
`readArticleVersion` reads at the same depth, so a version and the draft still
come back identical where the article is. And whether an article renders from
`legacyHTML` is asked of the renderer (`toArticleBody`) rather than read off the
field, because the rich-text body wins whenever it holds anything.

`setTableBlock` writes a comparison table, and differs from the other two in
one respect: an article has one set of key facts and one FAQ, but any number of
tables, so replacing "the one it has" cannot be the only rule. A table is
addressed by `key` (from its marker line), or by `afterHeading` — the table in
that heading's section is replaced, and a section without one gets a new table
directly under the heading — or, with neither, as the article's only table.
Two tables in one section, or an article with several and no address, is
refused. The call's `columns` and `rows` read the way a Markdown table does:
the first column names the rows, so `columns[0]` is the block's row header and
each row's first cell its label. Leave both out and the table is read from the
Markdown one under the heading — converted back to Markdown with the body's own
converter first, so a species typed in italics inside the pipe table is still
in italics in the cell. A caption is required, as the block requires it at
publish; a blank column heading is refused, with a pointer to `setKeyFactsBlock`
when the table is really two columns of facts. Row labels and cells are inline
Markdown — italics, bold, code, links to this site or `https:` — read by
[`lib/content/inline-markdown.ts`](../lib/content/inline-markdown.ts), which
builds elements and never HTML. A cell stays a plain text field rather than
rich text: an editor per cell would put up to a hundred and fifty on one admin
screen.

Relationship nodes — a link card to another document, inserted from the editor's
toolbar — have the same problem modules had, and are not covered: one still
comes back from a revision as a line of text.

### Editing a migrated article

Every migrated article renders from `legacyHTML` while its rich-text body is
empty, and until these two tools existed none of them could be edited over MCP.
The find responses elide the field ([Finding 6](#finding-6-response-size--built)),
`readArticleMarkdown` can only say the page renders from it, and
`updateArticleMarkdown` writes `content` — which wins over the HTML the moment
it holds anything, so a one-word correction made that way would replace the
whole article with the Markdown sent. The work a migrated archive actually
needs is smaller than that: wrap a phrase in a link to a newer article, correct
a sentence.

`readLegacyHtml` gives the agent the exact characters to name. Given a query
it matches the text as a reader sees it — references decoded, curly quotes and
dashes matched by straight ones, across inline tags — and returns each match as
the stored HTML it spans, with context, its heading, and how often that exact
HTML occurs; without one it pages through the stored body. `editLegacyHtml`
then takes `find` and `replace` pairs, each `find` matched exactly and exactly
once, all applied or none, and saves the result as a draft through the same
update as `updateArticleMarkdown` — so the publish guard, the draft guard, the
`mcp_write` line and the authorship stamp all apply, and nothing but
`legacyHTML` changes.

The HTML is put on the page raw, so what an edit may do is decided on a parse
tree, with parse5 — the HTML standard's own tree-construction algorithm, which
is what the browser runs when React sets `innerHTML` — rather than with
patterns over the markup:

- **Markup an edit adds** — any start tag or comment it touches that is not
  copied verbatim from its own `find` — may be `<a href>` (`https://`, or a path
  from the site's root, with `rel` at most), `<em>`, `<strong>`, `<i>` or
  `<b>`. Script, iframe, style, object, embed, event handlers, style
  attributes, comments and `javascript:` or `data:` links are refused by name.
  A text edit that lands inside an existing tag changes that tag, and is judged
  as new markup.
- **An href may hold only URL characters.** The browser is not the only thing
  that reads this HTML: the ad splitter in
  [`lib/ads/inline.ts`](../lib/ads/inline.ts) finds a paragraph's end with a
  regular expression, so an href containing `</p><img …>` — harmless to a
  parser reading the whole body — could begin the next chunk with a live image.
  Anything else is percent-encoded.
- **Nothing in `find` that matters is lost.** An image, figure, embed or block
  element there must reappear in `replace` verbatim, and an edit inside a
  `<script>` or `<style>` is refused whatever it says.
- **Nothing is left for the browser to repair.** Tree construction repairs
  silently — a stray `</em>` vanishes, a `<p>` closed twice gains an empty
  paragraph — so the check reads repairs off the tree: elements nobody wrote,
  elements nobody closed, source the tree does not account for, content the
  parser moved, and syntax errors. It compares the body with itself before the
  edit, because Ghost's HTML is not always clean and an edit is not refused
  for a fault it did not make.
- **A link to this site must name an article readers can reach.** The reply
  says whether each target is live or scheduled; a scheduled one is warned
  about, since it answers 404 until its date, and one that does not exist or
  was never published is refused. A path that is not an article's — a tag, a
  page — is refused too, because `pages` is outside the allowlist and this
  tool cannot check it.
- **An author's key is refused before anything is tried.** `legacyHTML` takes
  an editor ([below](#why-it-fits-this-repositorys-access-model)), and Payload
  does not refuse a write to a field the user may not write: it keeps the
  stored value and reports success. The tool asks the field's own rule first,
  and checks what landed after.

What this does not do, and is not for: converting a migrated article to the
editor — that is `convertLegacyArticle`, [below](#converting-a-migrated-article)
— changing an image or its alt text (an `<img>` is not on the list), or
anything a person should see the page for. And the allowlist binds this tool,
not the key. `updatePosts` can still set `legacyHTML` wholesale for an editor's
key, exactly as an editor can in the admin panel; what `editLegacyHtml` adds is
a way for an agent to make the small edit without being able to make any
other.

### Converting a migrated article

`editLegacyHtml` changes a migrated article a phrase at a time, and that is
all it can do: the module tools — FAQ, key facts, tables — refuse any article
that renders from `legacyHTML`, because a rich-text body holding only the
module would replace the whole page. In October 2026 the 113 migrated articles
carried no FAQ, one table and no key facts between them, against FAQs on 29 of
48 new posts, while still ranking for question searches. `convertLegacyArticle`
moves one article's body into the editor, so those tools work on it.

**One article per call, and a dry run unless told otherwise.** The report is
the point of the tool:

- **plain text** — both bodies through `lib/content/plain-text.ts`, as the page
  renders them, compared with whitespace set aside; equal or the first
  difference;
- **heading ids** — every legacy heading's id beside the id the converted page
  will render, computed with the renderer's own allocator;
- **links and images** — counted on both sides, with anything missing or extra
  named, and each image matched to its Media document;
- **cards** — which Ghost cards became which modules;
- **round trip** — whether the body comes back unchanged through
  `readArticleMarkdown` then `updateArticleMarkdown`, the same functions in the
  same order;
- **refused** — everything that stops it, and **notes** — everything left out
  on purpose, with why that loses nothing.

`dryRun: false` saves only when nothing is refused and the rich-text body is
empty, writes `content` and `_status` and nothing else, as a draft through the
same update the other draft tools use — so the publish guard, the draft guard,
the `mcp_write` line and the authorship stamp all apply, and readers keep the
live page until someone publishes. `legacyHTML` is never written. The reply
names the version the draft replaced as `undo`; restoring it with
`restoreArticleVersion`, scope `"body"`, empties the body again and the page
renders from the HTML exactly as before. It takes an editor's key, for the
same reason `editLegacyHtml` does. `pnpm content:convert-legacy --slug …` runs
the same planning and saving from the server (`--write` to save; a dry run
otherwise), as the database rather than as a user.

**It refuses rather than approximates.**
[`lib/migration/legacy-to-lexical.ts`](../lib/migration/legacy-to-lexical.ts)
builds nodes in the posts editor's own shapes — byte for byte what the editor
or a Markdown import would store, down to a paragraph's `textFormat` — and
[`lib/mcp/convert-legacy.ts`](../lib/mcp/convert-legacy.ts) checks the result
from outside. What it carries: paragraphs, headings and their ids, links,
bold, italics, code, strikethrough, nested lists, quotes and rules; Ghost's
image, gallery, bookmark, callout, toggle and embed cards as the gallery,
bookmark, callout, accordion and embed modules (an image with a caption is a
gallery of one, the one image this editor captions); and a table as a
comparison table where it fits one. What it refuses, among others: an
attribute that changes what a reader gets (`style`, `class`, an `id` off a
heading, a link's `target`, any `rel` but `noopener`), an element with no node,
an image with no Media document or whose alt text differs from that
document's (the editor renders the document's), a table without a caption
(the block needs one to publish, and a conversion adds no words), and a
callout in a colour the module does not have.

Measured on 24 Oct 2026 against the stored HTML, no migrated body carries an
image, a figure, a quote or a Ghost card; one carries a raw HTML card holding a
table with no caption, which is refused. **Three things the editor can hold
are refused anyway**, because Markdown has no syntax for them and the first
revision through the Markdown tools would flatten them: subscript and
superscript (the chemical formulas in `ultramarine-science`), underline, and a
line break inside a paragraph (`why-burnt-sienna-behaves-differently-in-oil-than-in-watercolor`).
Giving the Markdown tools a form for those is what would unblock those two
articles; converting them first would leave a trap.

**Heading ids are kept, not re-derived.** Ghost's ids are not always what this
site's anchors would be — it numbers a repeated heading `pros-1` where the
renderer says `pros-2`, and drops characters the renderer turns into hyphens —
and they are the addresses search engines show as sitelinks; Google shows
about 18k impressions' worth under `most-expensive-colors-in-history` alone.
So each converted heading stores its id as Lexical node state,
`{ "$": { "anchor": "…" } }`, which the renderer and the contents rail use
before anything derived from text, and which no derived anchor may take
([`lib/content/headings.ts`](../lib/content/headings.ts)). Lexical carries
node state it does not recognise through a load and save, so an editor who
opens the article in the admin panel keeps every anchor —
`tests/content/kept-anchors.test.tsx` loads one through the posts editor to
check. The Markdown tools carry it as a suffix on the heading line:

```
## When Purple Was Worth More Than Your House {#when-purple-was-worth-more-than-your-house}
```

Keep the suffix when rewording a heading and the address stays; delete it and
the heading answers to its text, and `updateArticleMarkdown` lists the anchor
under `anchors.removed`. A malformed suffix, or one anchor on two headings, is
refused before anything is saved. Natively written articles have no kept
anchors and read exactly as before.

Two things that changed around it. `setFAQBlock` with `replaceExisting`
deletes a section and gives the FAQ that heading's text, from which its anchor
is derived — so on a converted article it now refuses when the section holds a
kept anchor the FAQ heading would not reproduce, and says to insert with
`afterHeading` instead. And the renderer used to build one anchor allocator
per part of an article split around its ad slots, so a heading repeated after
a slot got the first one's id while the contents rail linked to `-2`; it
builds one per article now.

### Images

The generated `createMedia` tool cannot carry a file, so a Media document made
through it would have no image attached. `uploadMedia` takes the bytes directly:
the agent sends base64 — a data: URL is accepted — along with the `alt` text the
collection requires.

Nothing the caller says about the bytes is trusted. The format is read from the
file's own leading bytes rather than from a claimed MIME type or a filename
extension, the size is checked before the string is decoded so a long string
cannot make the server allocate against it, and the filename is rebuilt from
scratch so it cannot climb out of the media directory. PNG, JPEG and WebP are
accepted, to 8MB.

**SVG is refused.** `Media` itself allows `image/*`, which includes it, but an
SVG is a document that can carry script, and one served from the media host
would be a stored cross-site scripting vector. No image generator emits SVG, so
nothing is lost on this path; uploading one through the admin panel, where a
person chose the file, is unchanged.

**`uploadMedia` cannot be used from a chat client, and `uploadMediaFromUrl`
exists because of it.** Base64 arrives inside the tool call, which means the
bytes pass through the model's context: eight megabytes of image is roughly
eleven megabytes of text, which no connector will ever emit and no model should
be asked to. The base64 path is for a CLI agent that already holds the file. Any
client that has a _link_ to an image — which is every client that just generated
one — should use the URL tool instead.

That tool makes this server fetch an address its caller chose, which is the
classic server-side request forgery shape: the process sits inside a private
network with a database, containers reachable by name, and on some hosts a
metadata service that hands credentials to anything that asks.
[`lib/security/outbound-fetch.ts`](../lib/security/outbound-fetch.ts) is the
guard, and four things hold:

- **https only.** `file:`, `data:` and plain `http:` are refused rather than
  upgraded — anyone who can answer for a name on the local network can answer
  plaintext.
- **Every resolved address is checked, not the hostname.** A name is not an
  address: `localtest.me` resolves to `127.0.0.1`, and anybody can publish a
  record pointing anywhere. All answers are checked, so a name resolving to one
  public and one private address is refused rather than gambled on.
- **The checked address is the one connected to.** Validating a name and then
  handing the name to an HTTP client re-resolves it, and a DNS server under the
  caller's control can answer differently the second time. The address is pinned
  through a custom `lookup`; TLS still verifies against the hostname, so pinning
  costs no certificate checking.
- **Redirects are followed by hand**, three at most, each re-validated. A public
  first hop redirecting to a private second one is exactly what automatic
  following would have missed.

Nothing the response says about the bytes is trusted either. Both tools end at
the same `vetImageBytes`, which reads the format from the file's leading bytes —
a `Content-Type: image/png` on a downloaded SVG buys nothing.

Uploading is one call; attaching is the next one. Either tool returns the new
document's id, and `updatePosts` sets it as `featuredImage`.

On a published article that second call lands as a **draft** over the live
version, like every other MCP write that is not a publish — see
[Publishing](#publishing-and-what-a-write-may-not-do). The picture reaches
readers when the article is next published, by `publishArticle` or from the
admin panel. (This paragraph used to say the call was refused outright on a
published post. That was true of an article with no pending draft, by accident
of how Payload fills `_status`, and false of one with a pending draft, where the
same call took the article off the site.)

Uploads are marked `aiGenerated` unless the call says otherwise. This
publication writes about specific works and materials, so which pictures are
synthetic has to stay an answerable question — the field is indexed and
filterable in the admin panel. Default-true is the deliberate direction to fail
in: an image wrongly marked as generated is a nuisance, one wrongly marked as a
photograph is a false claim about a work of art. Set `credit` as well when the
distinction should reach the reader rather than only an editor, because that is
the line the article page actually renders.

### Publishing, and what a write may not do

An editor-bound key cannot publish: `refuseMcpPublish` rejects any MCP write
that sets `_status: 'published'` unless the key's user is an administrator.
Everything that is not MCP — the admin panel, REST, GraphQL, seeds, the Ghost
importer — is untouched.

**Every other MCP write is a draft save, whatever the call asked for.**
`keepMcpWritesInDraft` sets `draft: true` on any MCP update that is not an
explicit publish, before Payload decides which row it lands on. The reason is
Payload's: a write is completed from the article's _newest version_, `_status`
included, so on a live article whose newest version is an unpublished draft, a
call that set one field and no `draft` flag — the plugin's `updatePosts`
defaults it to false — wrote the live row as a draft and took the article off
the site. No key needed publishing rights to do it, and `refuseMcpPublish`, which
guards the step _to_ published, could not see a step away from it. Reproduced
against a real database on 14 Oct 2026, while twenty live articles carried such
drafts. Taking an article off the site is now something MCP cannot do at all; it
is done in the admin panel.

**Which version a publish completes from depends on how it names the
article.** This section used to warn, flatly, that publishing through
`updatePosts` published the fields the call sent over the _old_ live body and
left the draft behind. Checked against Payload 3.90 that is half right. By
`id`, a write is completed from the newest version, so `updatePosts` with only
`_status: 'published'` publishes the draft as it stands, date and all — what
the admin panel's Publish button does. By `where`, Payload's bulk update reads
the _live row_ instead, so the same call publishes the older text and buries
the revision under it. MCP now refuses a publish by `where` from any caller who
could otherwise publish, and says to use `publishArticle`; the e2e suite holds
both halves.

**`publishArticle` is the way to publish over MCP**, and the one a phone or an
unattended run should use. `updatePosts` with `_status: 'published'` still
works and does the same thing at its core, but it will just as readily publish a
never-published draft whose date passed weeks ago — backdated, below everything
newer — or move a live article's date ahead and so take its page off the site.
`publishArticle` refuses both, keeps a live article's date, slug and canonical
URL as they are, and answers in terms of readers: whether the article was live,
scheduled or unpublished before, which it is now, its address, and which fields
changed. `dryRun: true` says all of that, and whether the key may publish at
all, without writing — which is what makes it usable from a phone, where the
admin panel's Live Preview is not to hand.

Scheduling is the same call with a time: `publishAt: "2026-11-04T20:00:00Z"` on
an article that is not live. The time must name its offset; `"20:00"` means a
different moment on every server.

**Every draft-only write says what readers see.** `updateArticleMarkdown`,
the three block tools and `restoreArticleVersion` used to answer
`status: 'draft'` and nothing else — true of the newest version, silent about
the page. On 7 Oct 2026 an agent revised twenty live articles, read that answer
twenty times as the end of the job, and left every revision unpublished. Their
replies now carry `readers` — `live`, `scheduled` or `unpublished`, read from
the live row — and, for the first two, a `note` saying readers do not have the
change and what would get it to them.

**`editorialStatus` is how to check on it afterwards.** It lists what is
scheduled ahead and what went live recently, each with its address, and the
work that is saved but not out — the state twenty live articles sat in for a
week without anyone being able to see it. It reads through
`lib/content/editorial-status.ts`, the function behind the admin dashboard's
rows, so a phone and the dashboard cannot disagree. Nothing wakes up at a
scheduled time; a scheduled article appears once cached pages turn over, within
`releaseWithinMinutes` of it, and a scheduled run that wants to confirm a slot
went out should check after that.

**A publish through the connector shows at once, as one from the admin does.**
It did not until 18 Nov 2026. Payload's `afterChange` hooks drop the site's
cached reads (`lib/cache/purge.ts`), and Next.js applies a route handler's
`revalidateTag` calls when the handler's promise resolves. The MCP transport
(`mcp-handler`) resolves that promise when it writes the response headers,
which for a streamed `tools/call` is before the tool runs — so every purge a
tool triggered was queued too late and dropped, and a connector publish, in any
language, reached readers only when `CONTENT_TTL_SECONDS` ran out. The REST
route now reads an MCP `POST` to its end before returning (`settled` in
`app/(payload)/api/[...slug]/route.ts`), and `e2e/mcp.spec.ts` checks a page
the moment after a publish. A write that bypasses Payload — a SQL fix, a
restore — still purges nothing and waits out the TTL.

### Version history

Payload keeps a version of a post on every save — autosave included, up to
`maxPerDoc` (fifty) per document. `listArticleVersions` finds a point in that
history and `readArticleVersion` reads it. From there, two ways back:

- **Merge by hand**, to keep what has been added since: read the version, read
  the current draft with `readArticleMarkdown`, reconcile them, and save the
  result with `updateArticleMarkdown`. Only text survives this route — see
  [the Markdown round trip](#the-markdown-round-trip-loses-blocks-and-images).
- **Revert with `restoreArticleVersion`**, which overwrites. `scope: "body"`
  replaces the body; `scope: "article"` also replaces the title, excerpt,
  featured image, SEO title and description, authors, and tags. Whatever is in
  scope is replaced wholesale — anything added to those fields since the
  version was saved is gone from the draft — and the tool's description says
  so in capitals, because a caller told to "restore Tuesday's version" could
  reasonably assume a merge. `dryRun: true` lists the fields that would change
  and writes nothing.

What a revert **never** touches, whatever the scope, is everything that decides
where, when, and to whom the post is served: the slug, visibility, canonical
URL, `noindex`, the homepage `featured` flag, `publishedAt`, owners, review
state, and the Ghost migration fields. Each would change a URL, a paywall, or
what crawlers are told the next time somebody pressed publish, with nothing on
the edit screen to say it had moved. `RESTORED_FIELDS` and `KEPT_ON_RESTORE` in
[`lib/mcp/tools.ts`](../lib/mcp/tools.ts) are allowlists, and
`tests/mcp/tools.test.ts` fails when a field on Posts is in neither — so a new
field is left alone by a revert until somebody decides otherwise.

A revert is always a **draft**. The published page does not change until a
person publishes from the admin panel. The draft it replaced stays in history,
and the response names it as `undo`: reverting to that version reverts the
revert. The body is copied exactly as stored, so a revert brings back blocks
and images that the Markdown route cannot carry.

**It is built on an ordinary draft update, not on Payload's `restoreVersion`.**
That operation does two things this tool must not. Without `draft: true` it
writes the snapshot over the live document, so reverting a published post to
an older draft would unpublish it. And with `draft: true` it still hands the
collection hooks the snapshot's own `_status`, so reverting to a _published_
version trips `refuseMcpPublish` for every editor key although nothing is being
published — checked by swapping it in: the e2e revert fails with the publish
guard's refusal. The update path runs the same access rules, publish guard,
audit line, and authorship stamp as `updateArticleMarkdown`.

#### The Markdown round trip loses blocks and images

Measured against the real editor config, and true of `readArticleMarkdown` →
`updateArticleMarkdown` as much as of a merge from history:

- **Blocks are destroyed.** A callout exports as the literal words "Block
  Field", which imports back as a paragraph reading "Block Field". No block in
  [`blocks/schema.ts`](../blocks/schema.ts) defines a Markdown converter, so
  this holds for every insertable module.
- **Inline images become text.** Read at the default depth, an image exports
  as a Markdown image with its address, which imports back as that literal text
  in a paragraph, not as an image. Read at depth 0 it exports as a `media:12`
  placeholder, which does import back as an image.

So an agent revising a post that holds a block or an inline image through
Markdown damages it. `restoreArticleVersion` is the way back from that.

A heading converted from a migrated article keeps its Ghost id through this
round trip as a `{#anchor}` suffix on its line — see
[Converting a migrated article](#converting-a-migrated-article).

Three things the tools do that are easy to break:

- **A version reads back byte-identical to the draft**, because both go through
  one function (`articleView` in [`lib/mcp/tools.ts`](../lib/mcp/tools.ts)) at
  the same population depth. The depth matters more than it looks: an image in
  the body converts to a Markdown image carrying its alt text and address only
  when its upload is populated, and to a bare `media:12` placeholder when it is
  not, so a shallower read of the version would show a difference the article
  does not have.
- **A slug means the same document as in `readArticleMarkdown`**, because
  `listArticleVersions` resolves it through the same `findArticle` — which is
  also what refuses a document the key cannot read before any history is
  looked at.
- **History is readable under the same rule as the document.** Payload does not
  derive `readVersions` from `read`, and left unset it lets any signed-in user
  read every version of every post — so an author whom `postsRead` keeps out of
  a colleague's draft could read it from the version table, over MCP or at
  `/api/posts/versions`. `versionsOf` in [`access/roles.ts`](../access/roles.ts)
  applies the document rule to each version's stored fields, on every versioned
  collection. Without it, `readArticleVersion` hands an author key an editor's
  draft; `e2e/mcp.spec.ts` checks that it does not.

### What gets logged

Five JSON lines, alongside the existing `request_error`, `not_found`, and
`csp_violation` ones. Read them with `docker compose logs app | grep mcp_`.

| Line          | Written when               | Carries                                                       |
| ------------- | -------------------------- | ------------------------------------------------------------- |
| `mcp_auth`    | a request authenticates    | key label, user, role                                         |
| `mcp_refused` | a request is turned away   | reason (`rate_limited` / `unauthorized`), caller, retry-after |
| `mcp_request` | a JSON-RPC call completes  | method, tool name, duration, transport status                 |
| `mcp_write`   | a document is written      | collection, document, operation, resulting status, user, role |
| `mcp_error`   | the transport itself fails | message, context, source, severity                            |

Payload's version history records what changed, never who, and autosave makes an
agent's edits look like a person's — these lines are the only trail from a
change back to the key that made it.

Three things about them are worth knowing before reading a log:

**There is no session line, because there is no session.** An earlier version of
this document promised one line per MCP session. The endpoint is Streamable HTTP
with SSE disabled, which `mcp-handler` serves from a single stateless server
with no session id generator, and `overrideAuth` runs per request — so
`mcp_auth` is per request, and is named for what it is. `SESSION_STARTED` and
`SESSION_ENDED` are never emitted on this transport.

**`mcp_auth` and `mcp_request` describe the same request from two sides.**
`overrideAuth` knows the key and not the tool; the plugin's `onEvent` hook knows
the tool and not the key. Neither can be reduced to the other, so a normal tool
call writes two lines, plus a third if it wrote a document.

**`mcp_request` deliberately records almost nothing about the call.**
`mcp-handler` passes the _request body_ to `onEvent`, so the tool's arguments are
available there — an entire 8MB base64 image on an `uploadMedia` call, the full
text of an article on a drafting one. Only `params.name` is read. Note also that
its `status` comes from the transport, not the tool: a handler that throws is
caught by the MCP SDK and returned as a JSON-RPC error, which the transport
still completes successfully. A refused publish reads as `success` here;
`mcp_write` is what says whether anything landed.

Refusals are the reason `mcp_refused` exists at all. Both the rate limit and an
unrecognised key are rejected inside `overrideAuth`, before the MCP handler is
entered, so neither reaches `onEvent` — without that line, a run of guessed keys
against a publicly reachable endpoint left no evidence anywhere.

## Decision status

This document evaluates whether Beyond Every Art should expose Payload to
Claude Code and Codex over the Model Context Protocol, so that articles can be
drafted and parts of the backend operated from an agent instead of the admin
panel.

The recommended direction is:

1. adopt the official `@payloadcms/plugin-mcp` rather than writing a bespoke
   server;
2. gate it behind an explicit, small collection allowlist — never the whole
   config;
3. bind every MCP key to a real Payload user so the existing role rules in
   [`access/roles.ts`](../access/roles.ts) remain the only authority on what an
   agent may do;
4. add one custom tool that accepts markdown and converts it to Lexical
   server-side, because that is the difference between "an agent can draft
   articles" and "an agent can technically write JSON blobs"; and
5. run it locally against a development database first, and treat exposing the
   endpoint on the production host as a separate, later decision.

It does not recommend enabling the plugin's experimental tools, which write
TypeScript collection files and edit `payload.config.ts` on disk.

## Why the official plugin, and not a custom server

The obvious hand-rolled alternative is a small stdio MCP server that imports
`getPayloadClient()` from [`lib/payload.ts`](../lib/payload.ts) and exposes a
handful of tools over Payload's Local API. It was considered and rejected:

- The Local API defaults to `overrideAccess: true`. A custom server that forgets
  to pass `overrideAccess: false` and a `user` hands an LLM unconditional
  administrative authority over every collection — including `members` and
  `billing-events` — with no role check anywhere in the path. That is one
  missing option away from a data-protection incident, and nothing in the type
  system flags it.
- It would need `DATABASE_URI` and `PAYLOAD_SECRET` in the agent's environment,
  which means production database credentials sitting in a developer's MCP
  client config.
- Tool schemas would have to be written and maintained by hand for every field
  of every collection, and would drift from the Payload config silently.

The official plugin resolves all three: it derives tool schemas from the Payload
config, authenticates over HTTP with a scoped key instead of database
credentials, and — verified in the published `3.88.0` source — calls
`payload.create`, `payload.update`, and `payload.delete` with
`overrideAccess: false` and an explicit `user`.

The remaining argument for a custom server is workflow-shaped tools ("draft an
article from this outline"), and the plugin covers that too through
`defineTool` / `defineCollectionTool` without giving up the security model.

## How the plugin works

Verified against the published `@payloadcms/plugin-mcp` package at 3.88.0
rather than the documentation, because the two disagree on the authorization header —
the docs describe Payload's generic `<collection> API-Key <key>` form, and the
shipped endpoint reads a plain `Bearer` token.

**Transport and endpoint.** The plugin registers `POST /api/mcp` and
`GET /api/mcp` as Payload endpoints, served through the existing
[`app/(payload)/api/[...slug]/route.ts`](<../app/(payload)/api/[...slug]/route.ts>)
catch-all. No new route file is needed. It is Streamable HTTP; the `GET` handler
exists only to answer `Method not allowed`, which is expected — clients use
`POST`. A stdio launcher (`npx payload-mcp`) also exists but does not hot-reload
and offers nothing this project needs, since both Claude Code and Codex speak
Streamable HTTP.

**Authentication.** The plugin adds a `payload-mcp-api-keys` collection with
`useAPIKey: true` and `disableLocalStrategy: true`. Each key document holds a
required `user` relationship into `users`, a label, a description, and a grid of
capability checkboxes. A request arrives as `Authorization: Bearer <key>`; the
endpoint HMAC-SHA256s the key with `payload.secret`, looks up the matching key
document, and runs the whole MCP session as that key's user with
`_strategy: 'mcp-api-key'`.

**Three independent gates.** Every MCP operation has to pass all three:

| Gate                                                     | Lives in                                | Who changes it                 |
| -------------------------------------------------------- | --------------------------------------- | ------------------------------ |
| Collection allowlist and per-operation `enabled` flags   | `payload.config.ts`                     | a developer, via a deploy      |
| Per-key capability checkboxes                            | the API Keys collection in admin        | an administrator, in real time |
| Payload access control (`overrideAccess: false`, `user`) | [`access/roles.ts`](../access/roles.ts) | already written                |

Nothing is exposed by default: `getEnabledSlugs` filters on the `collections`
map the plugin is configured with, so a collection that is not named is not
reachable. `members`, `billing-events`, `newsletter-signups`, and `users` stay
invisible unless someone deliberately lists them.

**Drafts.** `createResourceTool` and `updateResourceTool` both take a `draft`
boolean and pass it to Payload, so they compose correctly with the
`versions: { drafts: { autosave } }` config on `Posts` and `Pages`.

**Experimental tools.** The plugin can also expose tools that create collection
`.ts` files, rewrite `payload.config.ts`, define jobs, and perform auth
operations including `login`, `forgotPassword`, and `unlock`. They are disabled
by default, only surface when `NODE_ENV === 'development'`, and should stay off
here. `unlock` in particular runs with `overrideAccess: true`.

## Why it fits this repository's access model

Because the plugin runs as a real Payload user with access control on, the
existing role design does the security work unchanged. What an MCP key can do is
exactly what its user could do in the admin panel:

| Key bound to a… | Can                                                                | Cannot                                                         |
| --------------- | ------------------------------------------------------------------ | -------------------------------------------------------------- |
| `author`        | create posts, edit and delete posts they own that are still drafts | touch `pages`, `redirects`, globals, or another author's post  |
| `editor`        | manage posts, pages, tags, authors, media, products, redirects     | create users, read `members` or `billing-events`, edit globals |
| `admin`         | everything                                                         | —                                                              |

Two existing protections are worth naming because they survive intact:

- **`legacyHTML` stays editor-only.** The field carries `create` and `update`
  field access of `editorsAndAdminsField` on `Posts`, and
  [`toBodyHtml`](../lib/content/richtext.ts) hands it to
  `dangerouslySetInnerHTML`. Field access is enforced under
  `overrideAccess: false`, so an author-bound MCP key cannot use an agent to
  land stored XSS on the public site. An editor- or admin-bound key can — same
  as an editor with a browser. That is the trust decision already recorded in
  [`collections/Posts.ts`](../collections/Posts.ts), not a new one.
  Enforced means kept, not refused: Payload saves the rest of the write and
  leaves the field as it was, so `editLegacyHtml` asks the field's rule itself
  and refuses an author's key outright rather than reporting an edit that did
  not happen.
- **Gated posts stay gated.** `postsRead` keeps `members` and `paid` posts out
  of anonymous reads, and the MCP `find` tools inherit it.

The recommendation therefore is: **bind the first key to an `editor`, not an
`admin`.** Editorial work needs nothing more, and it removes `users`,
`members`, and the globals from the blast radius entirely.

## Findings

### Blocking prerequisite: schema migrations — resolved

Installing the plugin adds a `payload-mcp-api-keys` table, and when this
evaluation was written there was no mechanism for a new table to reach the
production database: no `migrations/` directory, no migrate script, and a
production container that runs `node server.js` and nothing else.

That gap — the same one recorded in
[`docs/INSERTABLE_CONTENT_MODULES.md`](INSERTABLE_CONTENT_MODULES.md) — has since
been closed. `push` is off in every environment, the schema is committed as SQL
under `migrations/`, the deploy applies pending migrations before it replaces
containers, and CI fails when a schema change arrives without one. See
[`docs/DATABASE_MIGRATIONS.md`](DATABASE_MIGRATIONS.md).

The existing VPS database was built by push and needed baselining once before
any schema change could deploy; that baseline is confirmed applied — see
"The migrations baseline, confirmed rather than inferred" in
[`DEPLOYMENT_STATUS.md`](DEPLOYMENT_STATUS.md).

### Finding 2: `ghostID` blocks authoring new articles — resolved

`Posts.ghostID` and `Pages.ghostID` are both `required: true, unique: true`.
That is correct for the migration — it is the idempotent external identifier the
importer upserts on — but it means the create path for a _new_ article demands a
Ghost identifier that does not exist. An agent asked to draft an article today
must invent one, which quietly pollutes the field that
`pnpm migrate:validate` reconciles against.

This affects human authoring in the admin panel identically; MCP only makes it
obvious. The fix belongs to the collection, not the MCP layer: after the final
import, relax `required` to false — or default it to a clearly synthetic,
non-Ghost value — and update `scripts/validate-migration.ts` to ignore records
without one. That change must not happen before the final import, because
`required: true` is currently what guarantees every migrated document carries
its identifier.

The interim answer needed no schema change at all. `draftArticle` minted a
namespaced synthetic identifier — `native:<uuid>` — which satisfied the field
without weakening it: it cannot collide with a Ghost ObjectID, and
`validateContent` in [`lib/migration/validate.ts`](../lib/migration/validate.ts)
keys on the IDs the export actually contains, so an extra natively authored post
produces no validation issue. `isClean` checks issues, not counts.

**The relaxation has since landed, ahead of the final import rather than after
it, because the guard it removed could be put somewhere better.** `required` is
now off and the field autofills the same `native:<uuid>` for any document
created without one — so an editor writing a page in the admin panel no longer
invents a Ghost identifier, which was the half of this finding no MCP tool could
reach. `draftArticle` stopped minting its own; the field does it for every
client at once.

What `required: true` was actually protecting — that no _migrated_ document
arrives without its Ghost identifier, because a rerun could not then match it
and would duplicate rather than update — is now enforced in
[`lib/migration/import.ts`](../lib/migration/import.ts), which refuses to upsert
a record with an empty `ghostID`. That is a better place for it: the check runs
where the failure means something, and it says so, instead of surfacing as a
required-field error on a form nobody filled in. `tests/migration/import.test.ts`
holds it.

### Finding 3: Lexical bodies need a markdown tool — built

The plugin derives its tool input schemas from `configToJSONSchema`. For a
`richText` field that yields the Lexical editor-state shape: a `root` object
with a `children` array of nodes carrying `type`, `version`, `format`, `indent`,
`direction`, and per-node extras. An LLM can produce that, but it is
token-expensive, easy to get subtly wrong, and a wrong `version` or a missing
`format` produces a document that saves cleanly and renders as an empty body.

`@payloadcms/richtext-lexical` exports `convertMarkdownToLexical` and
`convertLexicalToMarkdown`, with the editor config reachable through
`editorConfigFactory.fromField()`. One custom `defineCollectionTool` that takes
`{ title, slug, markdown, excerpt }`, converts server-side, and creates a draft
turns article drafting from "emit correct Lexical JSON" into "write the
article". A matching read tool that converts the stored body back to markdown
makes revision work equally cheap.

This was the single highest-value custom piece, and it is built —
[`lib/mcp/markdown.ts`](../lib/mcp/markdown.ts) and the three tools above. A
round trip through `convertMarkdownToLexical` and back preserves headings,
emphasis, lists, block quotes, and links.

One correction to the plan: **the plugin exports no `defineTool` or
`defineCollectionTool`** — not at `3.86.0`, where this was first written, and
still not at `3.88.0`, which the project now pins. Those helpers are documented
on Payload's main branch but have not shipped, so the tools are declared as
plain objects against the `mcp.tools` config type instead. Worth re-checking on
the next version bump: adopting the helpers is a refactor of
[`lib/mcp/tools.ts`](../lib/mcp/tools.ts), not a config change.

A second thing the plugin did not do, **fixed upstream since**: at `3.86.0` it
resolved the key's user, handed it to its own generated tools, and never put it
on the request. Custom tools receive only `req`, and so do collection hooks — so
the drafting tools ran anonymously and failed Posts' `authenticated` create
rule, while the publish guard and the audit log saw no role at all.
[`lib/mcp/plugin.ts`](../lib/mcp/plugin.ts) assigns `req.user` in `overrideAuth`
to close that. At `3.88.0` the plugin assigns it too, immediately after
`overrideAuth` returns, so the assignment here is now belt and braces rather
than load-bearing. It is kept: it costs nothing, it holds if that changes again,
and the audit line needs the user in hand anyway.

Note that migrated posts render from `legacyHTML` only while `content` is empty:
the rich-text body wins whenever it holds anything, so the first edit to a
migrated article in the editor — or over MCP — becomes what the page shows.
`readArticleMarkdown` asks the renderer which body applies, and says so rather
than returning an empty string when it is the migrated HTML — pointing at
`readLegacyHtml` and `editLegacyHtml`, which edit that HTML in place. It used
to add that a Markdown edit "would not change the published page", which was
backwards: it would replace the page.

### Finding 4: the endpoint is not behind the staging gate

> **Read the second half first.** The three bullets below were the original
> conclusion and no longer hold — source IP, mTLS, and tunnels are all ruled out
> by the decision to support mobile clients, and `disabled: true` is no longer
> the standing instruction. They are kept because the reasoning that replaced
> them only makes sense against them.

[`middleware.ts`](../middleware.ts) excludes `api` from its matcher, so
`STAGING_BASIC_AUTH` does not protect `/api/mcp`. On a staging deployment the
endpoint would be reachable from the internet with the Bearer key as the only
control. That is a deliberate exclusion and correct for the REST API, but it
means the MCP endpoint's exposure has to be decided explicitly rather than
inherited:

- ~~for the first phase, run it only against a local development server;~~
- ~~when it does go to a deployed host, restrict `/api/mcp` at
  [`Caddyfile`](../Caddyfile) level — source IP, mTLS, or a tunnel — instead of
  relying on the key alone;~~
- ~~keep `disabled: true` in production config until that is in place.~~ The
  plugin keeps its collection when disabled precisely so the schema stays
  stable.

**Superseded in part by the mobile decision.** Source IP, mTLS, and tunnels all
assume the client connects. Mobile connectors do not: Anthropic's and OpenAI's
servers make the connection, from addresses that are shared and unpublished, and
they will not present a client certificate or join a tunnel. Choosing mobile
therefore rules out all three, and the bearer key becomes the credential. What
was built instead:

- `/api/mcp` is served **only on `CMS_ADDRESS`** — the public site's hostname
  returns 404 for it, so the address readers use exposes no write endpoint;
- an in-application fixed-window rate limit, because Caddy's standard build has
  no rate limiting and every request — including one with a wrong key — costs a
  database lookup before it can be rejected. 120 requests per key per minute,
  tunable with `RATE_LIMIT_MCP_PER_MINUTE` like the site's other limiters. It is
  keyed on the presented credential rather than a source address, because the
  requests arrive from a vendor's cloud and share addresses. A refusal answers
  429 and says how many seconds remain in the window, so an agent waits instead
  of retrying in a loop — neither of which was true when this was first written,
  see [Finding 8](#finding-8-refusals-answered-500-not-429--fixed);
- **a second limit on failed authentications, keyed by source address.** The
  limit above cannot bound key guessing, and reading it as though it could was a
  hole rather than a subtlety: it buckets on what the caller presents, and the
  caller chooses that, so every guess arrived in a fresh bucket with a full
  allowance of 120 and still bought the key lookup the limit exists to protect.
  A thousand guesses were a thousand lookups and a thousand tracked windows.
  Ten failures per address per fifteen minutes now bounds it
  (`RATE_LIMIT_MCP_AUTH_FAILURES`), counted only on failure, so a caller holding
  a working key never touches it however much traffic it sends. Addresses are
  shared between MCP callers, so a client looping on a revoked key can spend the
  budget for another caller behind the same address — accepted, because the cost
  is a second misconfigured client waiting fifteen minutes and the alternative is
  unlimited guessing against the endpoint's only credential;
- a ceiling on how many windows any limiter will track
  (`lib/security/rate-limit.ts`), for the same reason. A caller-chosen key space
  is a caller-chosen number of `Map` entries, and the eviction pass ran over
  every entry on every request, so a flood of distinct keys cost quadratic work
  on top of the memory. Keys past the ceiling share one overflow bucket and the
  sweep runs once per window;
- keys scoped per key in the admin panel, acting as a real Payload user, unable
  to publish unless that user is an administrator;
- `MCP_ENABLED` unset by default, so the endpoint exists only where someone
  decided it should.

### Finding 5: edits are not attributable — built

Payload's version history records what changed and when, not who. With autosave
at 800ms on both `Posts` and `Pages`, an agent editing a document produces a
burst of versions indistinguishable from a human's. If more than one key exists,
or if an agent damages a document, there is no trail from the change back to the
key that made it.

Two cheap mitigations, in order of value:

1. a hook on `Posts` and `Pages` that writes a structured log line when
   `req.payloadAPI === 'MCP'` — the plugin sets that value, and the
   observability helpers in [`lib/observability`](../lib/observability) already
   define the JSON log conventions to follow;
2. one key per agent and per purpose, labelled, so revocation is surgical.

The first is built as an `afterChange` hook rather than `beforeChange`, so the
line records what actually landed rather than what was attempted — see
[What gets logged](#what-gets-logged). The second is an operating habit, not
code: label each key for the client that holds it.

### Finding 6: response size — built

Auto-generated `find` tools return whole documents, and a migrated post carries
its entire `legacyHTML` body. A handful of unbounded `findPosts` calls will fill
an agent's context with HTML nobody asked for. Configure the collection
descriptions to steer usage, instruct agents to pass `select`, and use the
plugin's `overrideResponse` hook on `posts` to strip `legacyHTML` from list
responses.

Built as [`lib/mcp/response.ts`](../lib/mcp/response.ts), which covers `content`
as well as `legacyHTML` — both are article bodies, and the Lexical one is no
cheaper to carry. Each is replaced by a note giving its size and pointing at
the tool that reads that body — `readArticleMarkdown`, or `readLegacyHtml` for
the HTML — so an agent can see that a body exists and ask for it deliberately.

Two implementation notes, because the hook is easy to get wrong. The response
text arrives **already serialised** — the plugin has built its header and one
`json` block per document before `overrideResponse` sees it — and the second
argument is the paginated result on a list, a bare document on `findByID`,
`create`, and `update`, and `{}` on the error paths. So the elided response is
rebuilt from the documents rather than edited as a string: a search-and-replace
over the plugin's formatting would fail silently the first time that formatting
changed. And when no document carried a body — a `select`ed query, a natively
authored post with no `legacyHTML` — the plugin's own response is returned
untouched, so this narrows responses without ever reformatting them for its own
sake.

### Finding 7: publishing authority

Nothing in the plugin distinguishes "save a draft" from "publish to the public
internet" — an `update` tool call with `_status: 'published'` does the latter,
and an editor-bound key is permitted to make it. Publication is an editorial
decision that should stay with a human.

Recommended: enable `create` and `update` but set `delete: false` for `posts`
and `pages` in the plugin config, and add a collection hook that refuses
`_status: 'published'` transitions from `req.payloadAPI === 'MCP'`. An agent
drafts; a person presses publish in the admin panel, where Live Preview shows
them what they are publishing.

Decided otherwise in part — see [Decisions taken](#decisions-taken): the refusal
is conditional on role, so an admin-bound key may publish while the editor key
may not.

### Finding 8: refusals answered 500, not 429 — fixed

A refusal written inside `overrideAuth` does not reach the caller the way it
reads at the throw site. Payload's `routeError` takes the HTTP status off the
error's own `status` property and falls back to 500, and then, unless the error
is marked public, throws the message away and substitutes
`Something went wrong.`:

```js
let status = err.status || httpStatus.INTERNAL_SERVER_ERROR
if (!isErrorPublic(err, config))
  response = formatErrors(new APIError('Something went wrong.'))
```

Both rate-limit refusals threw a plain `Error`, which carries neither property.
So the sentence this document promised — "a refusal says how many seconds remain
in the window, so an agent waits instead of retrying in a loop" — was not true of
anything the caller received: it got `500 Something went wrong.` and no seconds
at all. That is the worst available answer for an unattended client, because 500
is exactly the status a client retries immediately and 429 is the one it backs
off from.

[`lib/mcp/errors.ts`](../lib/mcp/errors.ts) now throws `APIError`s with a real
status and `isPublic: true`, so the text survives the trip. Nothing else changes:
a tool that throws is caught by the MCP SDK and returned as a JSON-RPC error, and
that path was always fine — which is why the publish guard's message always
arrived and these never did.

`Retry-After` is still not set, because Payload builds the response from the
error and a thrown error cannot carry headers. The seconds are in the message,
which is the part an agent reads.

### Finding 9: `GET /api/mcp` spent the guessing budget — fixed

The plugin registers `GET` alongside `POST` and routes it through the whole
authentication path, only to have `mcp-handler` answer `Method not allowed`
inside an HTTP 200. Every unauthenticated `GET` therefore cost a key lookup and,
worse, counted against the failed-authentication budget — which is keyed by
source address, and MCP callers arrive from a vendor's shared cloud. A crawler,
a client probing for an SSE stream, or a connector validating a URL could spend
another caller's allowance.

`overrideAuth` now refuses `GET` before any limiter or lookup runs, with a 405 —
which is also what the transport spec asks of a server that offers no SSE stream
at the endpoint, so clients get a clearer answer than they did.

### Finding 10: key lifecycle — open

An MCP key is a standing credential that will sit in Anthropic's or OpenAI's
cloud indefinitely, and the key document holds a label, a description, a user,
and capability checkboxes. It holds no expiry and no last-used stamp. Two
consequences, neither urgent and both real:

- a dormant key is indistinguishable from an active one, so there is no way to
  tell which of several keys is still in use before revoking it;
- nothing expires on its own, so a key outlives the client that held it unless
  somebody remembers it exists.

The fix is small in code and awkward in sequencing: `overrideApiKeyCollection`
already gives a clean place to add `lastUsedAt` and `expiresAt` fields
([`lib/mcp/api-keys.ts`](../lib/mcp/api-keys.ts) is that hook), and
`overrideAuth` already resolves the key document, so writing the stamp and
checking the expiry costs one update per authenticated request. But adding
fields is a schema change, so it needs a migration generated against a live
database — see [`DATABASE_MIGRATIONS.md`](DATABASE_MIGRATIONS.md) — and CI fails
a schema change that arrives without one. Sequence it with the next migration.

Until then, the operating habit in
[Finding 5](#finding-5-edits-are-not-attributable--built) is what stands in for
it: one key per client, labelled for the client that holds it.

### Finding 11: nothing watches the refusals — built

`mcp_refused` with `reason: unauthorized` is the line that says somebody is
guessing at the endpoint's only credential, and the only way it reached a person
was `docker compose logs app | grep mcp_`, typed by someone who already suspected
something. The evidence existed and the alarm did not.

[`lib/observability/alert.ts`](../lib/observability/alert.ts) closes it. Ten
failed authentications from one address inside five minutes posts once to
`ALERT_WEBHOOK_URL`, then stays quiet for fifteen minutes — an alarm that repeats
is an alarm that gets muted. Unset the variable and nothing is sent and no
outbound request is ever made, which is the default.

The threshold sits just under the rate limiter's own (ten failures per address
per fifteen minutes), so the refusal and the notice arrive together rather than
the refusal arriving alone. No credential is in the body: the refusal line
already truncates a presented key, and an alert ends up in a chat room.

## Recommended shape

### Phase 0 — prerequisites (not MCP work)

1. ~~Establish the Payload migration workflow.~~ Done — see
   [`DATABASE_MIGRATIONS.md`](DATABASE_MIGRATIONS.md). Baselining the existing
   VPS database is done too — see
   [`DEPLOYMENT_STATUS.md`](DEPLOYMENT_STATUS.md).

### Phases 1 and 2 — built

The narrow allowlist, the markdown drafting tools, the publish guard, the audit
log, and the rate limit all shipped together rather than in two passes; there was
no useful intermediate state where drafting existed but could not be trusted.
See [What is built](#what-is-built) for what they are and how to switch them on.

Verified end to end against a live server before merging: an unauthenticated
request is refused, a wrong key is refused, a key sees only the tools its
checkboxes allow, a Markdown body survives the round trip through Lexical, an
editor key is refused a publish and an administrator key is granted one, and a
collection that is not in the allowlist has no tool at all.

### Phase 3 — beyond drafting

Only after the cutover gates pass: `pages`, `redirects`, and the `site-settings`
/ `header` / `footer` globals, each bound to an admin key. Note that adding
`pages` is a decision to take in two places — the plugin's collection allowlist
and the markdown tools, which are posts-only for the same reason, so that the
allowlist never understates the real surface.
`members`, `billing-events`, `newsletter-signups`, and `users` are out of scope
permanently: they hold personal and billing data, there is no editorial reason
for an agent to reach them, and the plugin's opt-in allowlist means excluding
them costs nothing.

## Client configuration

Every client here speaks Streamable HTTP, so one endpoint serves them all. What
differs is how they authenticate, and that is what decides which ones work
today.

### Claude Code

[`.mcp.json`](../.mcp.json) is committed, and holds no credential:

```json
{
  "mcpServers": {
    "payload": {
      "type": "http",
      "url": "${PAYLOAD_MCP_URL:-https://cms.beyondeveryart.com/api/mcp/}",
      "headers": { "Authorization": "Bearer ${PAYLOAD_MCP_KEY}" }
    }
  }
}
```

Set `PAYLOAD_MCP_KEY` in the environment — a key from **MCP → API Keys**, bound
to an editor. For a Claude Code session in the browser, that means an
environment variable on the
[web environment](https://code.claude.com/docs/en/claude-code-on-the-web), not a
shell export: the container is built fresh from this repository each session and
holds nothing a previous one had. Locally, export it from a password manager or
a file outside the repository. `PAYLOAD_MCP_URL` overrides the endpoint —
`http://127.0.0.1:3000/api/mcp/` for a development server — and is otherwise not
needed.

**Three details, each of which produces a confusing failure rather than a clear
one.**

`trailingSlash: true` in [`next.config.ts`](../next.config.ts) applies to `/api`
as much as to a permalink, so `/api/mcp` answers `308` to `/api/mcp/` and the
configured URL carries the slash for that reason. Most clients follow a 308 with
the method and body intact and the only cost is a wasted round trip per call,
but an MCP client that treats a redirect as a transport error fails at
`initialize` with nothing that names the slash.

**Do not leave `PAYLOAD_MCP_KEY` unset.** The client does not skip a server
whose header will not expand — checked, because this config was committed a
session before the variable was set. Claude Code expanded the missing variable
to nothing, sent `Authorization: Bearer` with no token, and reported the
endpoint's own 401 back: `AUTH_HEADER_REJECTED`, carrying Payload's
`Unauthorized, you must be logged in to make this request.`

That is a real failed authentication, not a client-side refusal, so it is
counted: `overrideAuth` reaches it only by way of `getDefaultMcpAccessSettings()`
throwing, which is the path that calls `failedAuthLimiter.check` and
`recordMcpAuthFailure`. Failed authentications are bounded at ten per fifteen
minutes _per source address_, on an address shared by every MCP caller behind
the same vendor cloud
([Finding 4](#finding-4-the-endpoint-is-not-behind-the-staging-gate)), so a
client reconnecting on a loop with no key spends that budget for a correctly
configured one — and, at ten, also fires the alert in
[Finding 11](#finding-11-nothing-watches-the-refusals--built) about somebody
guessing at the endpoint's only credential. Set the variable or remove the
server from the config; the half-configured state is the one with a cost
attached.

**Setting the header at all opts the client out of OAuth**, which matters later
rather than now. Claude Code's refusal says it plainly — "OAuth fallback is
disabled when `headers.Authorization` is set" — so if `MCP_OAUTH_ENABLED` is
ever turned on ([`MCP_OAUTH.md`](MCP_OAUTH.md)) and this client should use it,
the header comes out of `.mcp.json` rather than being left to fall back. The two
credentials are alternatives here, not a chain.

**A committed config is a decision, and it reverses what this section used to
say.** It previously recommended leaving client config out of the repository
entirely. That advice assumed a workstation, where the file persists and can
stay untracked. It does not survive the browser sessions this endpoint was made
reachable for: an uncommitted `.mcp.json` is a file that does not exist there, so
the server would have to be re-added by hand every session. What made the old
advice safe — that no credential is in the repository — is unchanged, because
the key is still only ever an environment variable. `.mcp.json` is not in
[`.gitignore`](../.gitignore), and should stay out of it.

### Codex

`~/.codex/config.toml`, or a project-scoped `.codex/config.toml`, via
`codex mcp add` or a `url` plus `bearer_token_env_var` entry.

### Claude mobile and web

Two routes, and which one you need depends on what the connector dialog offers.

**If it has a Request headers section** (a beta, rolled out per account): point
a custom connector at `https://<CMS_ADDRESS>/api/mcp` and put the key there as
`Authorization: Bearer <key>`. Simplest, and no OAuth involved.

**If it only offers OAuth Client ID and Client Secret** — which is what most
accounts see — leave both fields empty and let the connector register itself.
That works because the OAuth layer exists now; see
[`MCP_OAUTH.md`](MCP_OAUTH.md). Do not paste an API key into the client secret
field: it is not a place for one, and the dialog will reject a secret with no
matching id.

Worth understanding: the connection is made by Anthropic's servers, not by the
phone. That is why the endpoint has to be publicly reachable, and why it cannot
be restricted by source IP, client certificate, or tunnel —
[Finding 4](#finding-4-the-endpoint-is-not-behind-the-staging-gate).

**Two client-side defects are worth knowing before relying on a schedule**, both
upstream and neither fixable here:

- a custom connector configured with request-header auth has been reported to
  ignore the header and start an OAuth flow against the server's origin instead,
  using the header's _name_ as the `client_id`
  ([`anthropics/claude-ai-mcp#644`](https://github.com/anthropics/claude-ai-mcp/issues/644)).
  Against this endpoint that fails as a 401, because there is no authorization
  server to answer it.
- cloud scheduled tasks have been reported not to load MCP connectors at all
  until a human message lands in the session
  ([`anthropics/claude-code#43397`](https://github.com/anthropics/claude-code/issues/43397),
  and others). The workaround people have found is to write the scheduled prompt
  so it delegates the work to a subagent, which does get its tools initialised.

Both mean an unattended schedule wants one supervised run before it is trusted.
Neither is a reason to change anything in this repository.

### ChatGPT

Settings → Apps → Advanced → Developer mode, then Connectors → Create. Its
dialog offers three authentication modes — none, API key, and OAuth — so either
credential works: paste a key in the API-key mode, or choose OAuth and let it
register itself against [`MCP_OAUTH.md`](MCP_OAUTH.md).

Two things worth knowing while testing. Keys belong in a header, never a URL
query parameter, which ChatGPT's safety screening flags. And a connector has to
be re-enabled per conversation, which is a common reason a working connector
looks broken.

This section previously said ChatGPT was out of reach because it required OAuth
and none existed. Both halves of that have since stopped being true.

### Native ChatGPT featured images

`getMissingFeaturedImages({ status: "live", limit: 5, page: 1 })` gives the
next five published articles missing a featured image. It returns each
article's ID, title, slug, excerpt, effective publishing status and date,
URL, and `hasFeaturedImage`. `totalRemaining` counts all matches for the
selected status and locale, including the current page. The default status
`all` lists live, then scheduled, then draft articles. Sort within a status
with `sort: "asc"` or `"desc"` (default), and choose a `limit` from 1 to 100
(default 20) and a one-based `page`. For translated editions,
the list uses that edition's text and publishing state without English
fallback. Scheduled translations become live when both publication dates
have arrived. Draft URLs are prospective.

`uploadGeneratedImage` takes a ChatGPT-provided `file` and required descriptive
`alt`. Provide `postId` or the article's English `slug` to assign it. Use the ID
from a localized backlog. Other options are `filename` (derived from the
article slug or alt text by default), `caption`, `credit` (defaults to
“AI-generated illustration”), `assignFeaturedImage` (defaults to `true`),
`overwrite` (defaults to `false`), and `dryRun` (defaults to `false`).
Set `assignFeaturedImage: false` to upload media alone. A dry run checks the
target and existing cover without downloading or writing.

For example, in a ChatGPT conversation with the plugin enabled:

> Find the next five published articles without featured images. Generate a
> relevant illustration for each with ChatGPT's built-in image generator.
> Send each image to uploadGeneratedImage using its native file reference,
> the matching article ID, and descriptive alt text. Keep any cover already
> assigned and confirm the media ID for each successful assignment.

The tool descriptor declares `_meta["openai/fileParams"] = ["file"]`. ChatGPT
supplies the required `file_id` and temporary HTTPS `download_url` and may
supply `mime_type` and `file_name`. The download is limited to 8 MB and 10
seconds across DNS, connections, and redirects. PNG, JPEG and WebP are
validated and decoded with a 24 megapixel ceiling, then Payload generates
its usual image sizes and stores them in the configured media backend. If
the link expires, select the image again for a fresh native reference.
Retries for the same editor, file ID, and article can reuse the media
already saved. If a cover or working revision changes during assignment,
review the article before retrying. A saved media item remains available
for another assignment attempt.

Assignment updates only the shared `featuredImage` relationship on the stored
article and its latest version. An existing cover on either is protected
unless `overwrite: true`. A live article can appear in the backlog if the live
cover is missing and a pending draft already has one. Publication status, dates, bodies, metadata and
translation content stay as saved. All editions share this cover. The media
alt text and caption are initially saved in English. Add localized media
text through the normal translation workflow.

**Permissions and rollout**

1. Apply the `add_native_image_tools` migration before replacing app containers.
   The normal CI deployment runs migrations first. Keep `MCP_ENABLED=1` and
   the existing API-key or OAuth settings for `/api/mcp`.
2. Enable the two tool capabilities on the key or OAuth grant used by
   ChatGPT. The backlog capability follows existing `posts.find` grants and
   respects Payload post read access. The upload capability defaults off
   for new and existing credentials and requires an editor or administrator.
   It permits a cover-only edit to a live or scheduled article. The
   separate “Publish to the live site” permission is for publication
   transitions and is unnecessary for this tool.
3. Refresh the plugin's tool list or run **Scan Tools** again, depending on
   the ChatGPT workspace controls. Reconnect or reauthorize if the existing
   OAuth grant lacks the tools, then refresh using that grant. Confirm both
   tools appear before testing with a disposable article on staging. See
   [OpenAI's custom MCP setup guide](https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt).

**Host requirement and fallback**

OpenAI documents native MCP file inputs, but its Plugins reference does not
guarantee that a built-in image generation result is selectable as a native
tool input in every ChatGPT host or workspace. Verify this handoff in the
intended ChatGPT workspace. If an image is available in ChatGPT's file
picker, select it there to authorize the transfer. If generated images are
unavailable to the plugin, the workflow can still list the backlog. It
cannot send those image bytes automatically in that session. Existing
`uploadMediaFromUrl` and `uploadMedia` remain available to clients that already
have an approved HTTPS image source or the image bytes. See the
[OpenAI Plugins file API reference](https://developers.openai.com/plugins/reference#define-file-inputs).

## Risks and non-goals

- **This is not migration work.** It does not help the Ghost cutover, and under
  [`AGENTS.md`](../AGENTS.md) it must not displace it. Everything here waits.
- **An MCP key is a standing credential.** It is a long-lived grant of a
  Payload user's authority to whatever process holds it. Scope it to an editor,
  label it, and revoke by deleting the key document.
- **Prompt injection reaches content.** An agent that reads a migrated post and
  then writes one is carrying attacker-controllable text between two Payload
  operations. Keeping `legacyHTML` editor-only, refusing agent-initiated
  publishing, and requiring a human to press publish are what contain that.
- **Not a mobile or public API.** This endpoint is a staff tool. The handoff's
  rule stands: future clients get secured network APIs, never administrative
  credentials.

## Decisions taken

1. **Key role: `editor`.** The first key binds to an editor user. Admin-bound
   keys are a later, separate decision.
2. **Publishing: draft-only for the editor key, permitted for a trusted admin
   key.** So the guard in [Finding 7](#finding-7-publishing-authority) is not a
   blanket refusal of `_status: 'published'` from MCP; it is conditional on the
   key's user being an admin. Implement it as a `beforeChange` hook that
   rejects a draft→published transition when `req.payloadAPI === 'MCP'` and
   `req.user.role !== 'admin'`, so the check lives with the collection rather
   than with the plugin config. Note the consequence honestly: whoever holds the
   admin key can publish to the live site through an agent, and the containment
   for prompt injection then rests on that key not being used for
   read-then-write work over untrusted content.
3. **Exposure: deployed, restricted at the reverse proxy.** The endpoint is
   reachable on the VPS rather than local-only. Hetzner is already the host —
   [`DEPLOYMENT_STATUS.md`](DEPLOYMENT_STATUS.md) records the VPS as provisioned
   there with Docker Compose, Caddy, and a working deploy on merge to `main`, so
   nothing about the hosting needs to change. What has to be added is the
   restriction in [Finding 4](#finding-4-the-endpoint-is-not-behind-the-staging-gate):
   `/api/mcp` gated in the [`Caddyfile`](../Caddyfile) by source IP, mTLS, or a
   tunnel, because `middleware.ts` excludes `/api` and `STAGING_BASIC_AUTH` will
   not cover it. Until that gate exists, keep the plugin disabled in production
   and work against a local database.

Still open: nothing from this review that blocks the endpoint. The `ghostID`
relaxation in
[Finding 2](#finding-2-ghostid-blocks-authoring-new-articles--resolved) has
landed; key lifecycle in [Finding 10](#finding-10-key-lifecycle--open) has not.

## References

- [Payload MCP plugin documentation](https://payloadcms.com/docs/plugins/mcp)
- [`@payloadcms/plugin-mcp` on npm](https://www.npmjs.com/package/@payloadcms/plugin-mcp)
- [Payload API key authentication](https://payloadcms.com/docs/authentication/api-keys)
- [Payload Lexical markdown converters](https://payloadcms.com/docs/rich-text/converting-markdown)
- [Payload access control](https://payloadcms.com/docs/access-control/overview)
- [Model Context Protocol](https://modelcontextprotocol.io)
- [Codex MCP configuration](https://developers.openai.com/codex/mcp)
