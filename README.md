# Beyond Every Art

Migration-first Next.js and Payload CMS foundation for moving Beyond Every Art from Ghost. Read `docs/GHOST_TO_PAYLOAD_HANDOFF_WITH_APP_STRATEGY.md` before making implementation decisions.

## Local setup

1. Install Node 24 LTS and enable Corepack: `corepack enable`.
2. Copy `.env.example` to `.env` and replace the development secret.
3. Start PostgreSQL: `docker compose up -d postgres`.
4. Install dependencies: `pnpm install` (commit the generated `pnpm-lock.yaml`).
5. Generate Payload types: `pnpm generate:types`.
6. Build the database schema: `pnpm migrate:db`.
7. Start the application: `pnpm dev`.

Step 6 is not optional. Automatic schema push is off in every environment, so a
new database has no tables until the committed migrations have run. Schema
changes need a migration committed alongside them, and CI fails without one —
see [`docs/DATABASE_MIGRATIONS.md`](docs/DATABASE_MIGRATIONS.md).

Payload Admin is available at <http://localhost:3000/admin>.

The evaluated architecture for Ghost-style insertable blocks, reusable
snippets, signup modules, carousels, and affiliate product recommendations is
documented in
[`docs/INSERTABLE_CONTENT_MODULES.md`](docs/INSERTABLE_CONTENT_MODULES.md).
It is a post-migration evolution plan, not part of the cutover scope.

## Create the first administrator

Public account creation is disabled. With an empty `users` collection, set the
three temporary bootstrap variables documented in `.env.example`, then run:

```bash
pnpm bootstrap:admin
```

The command creates exactly one administrator and refuses to run once any user
exists. Remove the bootstrap values from your environment immediately afterward.
Additional accounts must be created by an administrator in Payload Admin.

For an existing administrator, see [Recover an existing administrator over SSH](docs/EMAIL.md#recover-an-existing-administrator-over-ssh).

## Editorial roles

- Administrators manage accounts, all editorial collections, migration member
  records, and site-wide globals.
- Editors manage editorial collections and redirects, but not accounts, member
  records, or site-wide globals.
- Authors may create posts, publish posts privately assigned to them, and delete
  their assigned drafts. They cannot delete published posts or manage pages.

Public author profiles and private CMS accounts are separate. The private
`owners` field controls post editing; the `authors` field controls public bylines.

Ghost member records are preserved in an administrator-only collection and are
not CMS login accounts. Keep the original member export encrypted outside Git,
with its decryption key stored separately.

Posts migrated with Ghost's `members` or `paid` visibility stay gated: the
frontend, feed, and sitemap only publish `visibility: public` posts, and the
REST and GraphQL APIs apply the same rule for anonymous readers. Phase 1 does
not rebuild subscriber access, so those posts remain visible to staff only.
[`docs/ACCOUNT_MODEL.md`](docs/ACCOUNT_MODEL.md) records how reader accounts and
subscriptions are meant to work when that is built, and the one Stripe item that
must be settled before Ghost is cancelled.

## Apps

The Dapple native pilot is an independent Expo project in [apps/dapple](apps/dapple/README.md).

`/apps` presents the app ecosystem described in
[`docs/GHOST_TO_PAYLOAD_HANDOFF_WITH_APP_STRATEGY.md`](docs/GHOST_TO_PAYLOAD_HANDOFF_WITH_APP_STRATEGY.md)
— the companion app, Dapple, Morrow, and Echo Garden. None of them have
shipped, so the page reads as a roadmap rather than a shop: it says outright
that nothing exists yet, and the only claim it makes is the order.

Apps are documents in the `apps` collection, drafted and published like pages.
An editor writes the copy, sets the status (Concept, In development, Coming
soon, Available), and orders them; nothing needs a deploy. An app with no hero
image gets a drawing of what it does — a page of set type, an outline being
coloured, a month of daily marks, marks sounding on night — chosen per app.
There are deliberately no mocked screenshots: nothing has been designed, and a
mocked interface would say otherwise.

Readers can ask to hear when one opens. The form takes one address against any
number of apps and writes a row per `(email, app)` pair into `app-waitlist`, an
administrator-only collection the public API cannot read or write. Once an app
reaches Available and has store URLs, its page offers those instead of the
form.

Add "Apps" to the header nav under **Globals → Header** to surface the route;
the built-in fallback nav already includes it.

## Migration dry run

Only synthetic fixtures belong in Git. Never commit Ghost exports, member CSVs, database dumps, site archives, or credentials.

```bash
pnpm migrate:ghost --dry-run --input tests/fixtures/ghost-export.json
```

Drop the `--dry-run` flag to write posts, pages, authors, tags, and media into
Payload. The importer accepts both the Ghost 6.x flat `{ meta, data }` export
shape and the legacy `db[0].data` shape from older Ghost versions, and is safe
to rerun (it upserts by `ghostID`).

Redirects and members are migrated separately, since Ghost exports them as
their own files:

```bash
pnpm migrate:redirects --dry-run --input ghost-export/redirects.json
pnpm migrate:members --dry-run --input ghost-export/ghost-members.csv
```

Both also accept a real run without `--dry-run` and are safe to rerun.

After importing, validate that Payload matches the Ghost export (missing
records, draft/published drift, lost feature images, changed slugs or dates):

```bash
pnpm migrate:validate --input ghost-export/ghost-content.json
```

### Recovering media whose files are gone

Every `media` row records the URL it was migrated from. If the stored files are
lost but the rows survive — a container rebuild that discarded an unmounted
media directory, say — that URL is the way back:

```bash
pnpm restore:media --dry-run     # what would be refetched, and from where
pnpm restore:media               # download and hand each file back to Payload
```

**Prefer the site archive when you have it.** A Ghost export zip carries every
media file under `content/images/…`, laid out exactly as the stored URLs address
them, so `--from-dir` restores from disk with no network at all — it cannot 404,
cannot be rate-limited, and does not depend on the old site still being up,
which at the point this is needed is not a safe assumption:

```bash
unzip ghost-export.zip -d ghost-archive
pnpm restore:media --from-dir ghost-archive --dry-run
pnpm restore:media --from-dir ghost-archive
```

Payload rewrites the file and regenerates every derivative under the **same
document id and the same filename**, so no post loses its featured image and no
`<img src>` in a migrated body changes. Rows with no `ghostURL` were authored
here rather than migrated and are reported rather than restored — only a
database backup recovers those.

`pnpm migrate:ghost` is not the tool for this: it matches on `ghostURL` and
skips rows that already exist, so it reports everything reused and uploads
nothing.

### Regenerating image derivatives

Payload generates the sizes declared in `collections/Media.ts` when a file is
uploaded, and only then — so a size added to the collection later does not exist
for anything already in the library. Nothing breaks (`lib/content/media.ts`
falls back to the original), but the benefit only reaches new uploads until the
existing ones are rewritten:

```bash
pnpm backfill:media --dry-run     # what is missing, per size
pnpm backfill:media               # hand each original back to Payload
```

It keeps every stored filename, so no published image URL changes, and it is
safe to rerun: a document that already has every size it can have is skipped.
Sizes Payload would omit as too small for their source are not counted as
missing, so a rerun does not chase them forever. Add `--base-url` when originals
live in R2 and the media URLs are root-relative.

During the staging rehearsal, compare the live Ghost surface with the migrated
site using `pnpm migration:compare`. It records redirects, canonicals, metadata,
robots directives, images, links, and per-URL status evidence without reading
private exports. See
[`docs/MIGRATION_WEBSITE_COMPARATOR.md`](docs/MIGRATION_WEBSITE_COMPARATOR.md).

CI runs both halves against a throwaway Postgres service on every push, using
two synthetic fixtures:

- `tests/fixtures/ghost-export.json` carries deliberate conflicts (duplicate
  slugs, missing authors and tags) and is only ever dry-run, so the conflict
  reporting stays covered.
- `tests/fixtures/ghost-export-clean.json` is conflict-free and is imported for
  real (twice, to prove reruns are safe) and then validated, so the importer and
  the validator have to agree end to end. Media import is skipped there: the
  fixture's asset URLs are synthetic and cannot be downloaded.

## Staging and launch

Protect a pre-launch staging deployment from indexing and public access:

- `NEXT_PUBLIC_NOINDEX=1` — `robots.txt` disallows all and pages emit a
  `noindex` meta tag.
- `STAGING_BASIC_AUTH=user:password` — gates the whole site behind HTTP Basic
  Auth.

`/health` returns a JSON liveness + database readiness probe for the reverse
proxy, container healthcheck, and uptime monitoring. The app also writes
structured JSON log lines for the two failures that matter during cutover:
`{"event":"request_error"}` for server errors and `{"event":"not_found"}` for a
post, page, tag, or author URL that no longer resolves (asset and scanner
probes are filtered out). Follow
[`docs/MIGRATION_REHEARSAL.md`](docs/MIGRATION_REHEARSAL.md) and
[`docs/CUTOVER_RUNBOOK.md`](docs/CUTOVER_RUNBOOK.md) for the rehearsal and
production switch.

A Content-Security-Policy ships in **report-only** mode by default: the browser
reports what it would have blocked and blocks nothing, writing one
`{"event":"csp_violation"}` line per violation. Read those with
`docker compose logs app | grep csp_violation`, fill in `CSP_FRAME_SRC` from
what they show, and only then set `CSP_MODE=enforce`.
[`docs/CONTENT_SECURITY_POLICY.md`](docs/CONTENT_SECURITY_POLICY.md) has the
directive rationale, the rollout phases, and what this policy does and does not
protect against.

The public hostname serves the website and nothing else: Payload Admin, the REST
and GraphQL collection endpoints, and the MCP endpoint are answered with a 404
there and reachable only on `CMS_ADDRESS`. The exceptions are `/api/media`,
which serves uploaded images, and `/api/preview`, which carries an editor's
draft session. Public endpoints that reach the database — search, the two signup
forms, `/api/preview`, the OAuth endpoints, and Payload's own login and
password-reset routes — are rate limited per source address by
`lib/security/rate-limit.ts`.

Slug routes are bounded differently, because throttling a reader who is reading
would be the wrong answer. A slug that does not match the pattern
`fields/slug.ts` enforces on write cannot name a document, so it is answered 404
without a query at all; a well-formed slug that resolves to nothing is counted,
and a source that spends its allowance of those stops reaching the database.
Reading real articles costs nothing here — only misses are counted. See
`lib/security/slug-requests.ts`.

`/_next/image` is not a route in this repository but it is a public endpoint
that runs sharp on demand, and Caddy does not cover it. `lib/security/images.ts`
is what bounds it: one permitted quality instead of a hundred, and uploads as
the only local path it may be pointed at — which also closes the gap where the
optimizer would dispatch any local URL through the application's own handler,
reaching `/api/*` on the hostname where Caddy refuses it.

Those limiters are per-container and bound one noisy source; they are not a
defence against a distributed attacker, and nothing in front of the origin is.
**Cloudflare is DNS-only, so the VPS currently absorbs every request directly.**
[`docs/EDGE_PROTECTION.md`](docs/EDGE_PROTECTION.md) has the procedure, and the
reason the Cloudflare proxy must not simply be switched on — it breaks HTTP-01
certificate renewal and the site fails at the next renewal, not immediately.

Merges to `main` deploy the exact commit that passed CI. Deployments to the VPS
are serialized, wait for Compose health checks, and verify `/health` from inside
the app container, so pre-DNS deployments do not depend on a public hostname or
TLS certificate. See [`docs/DEPLOYMENT_STATUS.md`](docs/DEPLOYMENT_STATUS.md)
for the current operator actions and deployment caveats.

## Drafting from Claude or Codex

An MCP server exposes a narrow slice of Payload to Claude Code, Codex, and the
Claude mobile app: draft an article from Markdown, read it back, revise it. It
is off unless `MCP_ENABLED=1`, exposes no member, billing, or account data, and
cannot publish unless the key belongs to an administrator.

```bash
MCP_ENABLED=1 pnpm dev    # serves POST /api/mcp
```

Create keys in Payload Admin under **MCP → API Keys**, bound to an editor user.
[`docs/MCP_SERVER.md`](docs/MCP_SERVER.md) covers the tools, the three access
gates, what is logged, client setup, and why ChatGPT is not supported yet.

## Editorial product recommendations

Editors can reuse approved Products in Lexical post drafts as editorial
recommendations, shop cards or reader-controlled carousels. Preview the
result while public recommendations are disabled. See the
[setup guide, screenshots and activation checklist](docs/AFFILIATES.md).

## Database backups

Nightly PostgreSQL backups are dumped, gzipped, and uploaded to Cloudflare R2,
with old backups pruned to a retention count. In production the `backup` service
in `docker-compose.yml` runs them on a schedule. On demand:

```bash
pnpm backup:db --dry-run          # show the plan, write nothing
pnpm backup:db                    # dump, upload, prune
pnpm restore:db --latest --dry-run  # verify the newest backup
```

See [`docs/BACKUP_AND_RESTORE.md`](docs/BACKUP_AND_RESTORE.md) for the full
restore procedure and recovery checklist. CI runs the whole drill — back up,
restore into a scratch database, compare — on every change, so the restore path
is exercised by something other than an emergency.

## Billing reconciliation

The `reconcile` service asks Stripe nightly what it is actually billing and
records the answer, because webhooks are an optimisation over polling and not a
guarantee. It stays inert until `STRIPE_SECRET_KEY` is set, and each run emits
one `reconcile_ok` or `reconcile_failed` JSON line. On demand:

```bash
pnpm reconcile:billing --dry-run  # compare and report, write nothing
pnpm reconcile:billing            # also record what Stripe currently says
```

The Stripe takeover checklist in
[`docs/CUTOVER_RUNBOOK.md`](docs/CUTOVER_RUNBOOK.md) has to be worked through
before Ghost's Stripe connection is removed.

## Checks

```bash
pnpm format:check
pnpm lint
pnpm typecheck
pnpm migrate:db      # against a local PostgreSQL; the checks below need a schema
pnpm test
pnpm test:e2e:local # with a disposable local PostgreSQL database
pnpm build
docker compose config
```

The Playwright launch-smoke suite and its database safety boundary are
documented in [`e2e/README.md`](e2e/README.md). CI runs the suite against a
fresh PostgreSQL service before production deployment.
