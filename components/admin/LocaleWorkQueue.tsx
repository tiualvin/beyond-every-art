import { DefaultTemplate } from '@payloadcms/next/templates'
import { Gutter } from '@payloadcms/ui'
import { redirect } from 'next/navigation'
import type { AdminViewServerProps, ServerProps } from 'payload'
import { formatAdminURL } from 'payload/shared'

import { isLocale, LOCALES, localeConfig } from '../../lib/i18n/locales'
import { LOCALE_WORK_FIELD_LABELS } from '../../lib/i18n/locale-work-diff'
import {
  LOCALE_WORK_REASONS,
  LOCALE_WORK_REASON_LABELS,
  LOCALE_WORK_STATUSES,
  readLocaleWorkQueue,
} from '../../lib/i18n/locale-work-queue'
import { absoluteUrl } from '../../lib/seo/site'

const statusLabels = {
  published: 'Live',
  scheduled: 'Scheduled',
  draft: 'Draft',
  missing: 'Missing',
} satisfies Record<(typeof LOCALE_WORK_STATUSES)[number], string>

type Queue = Awaited<ReturnType<typeof readLocaleWorkQueue>>
type Revision = Queue['rows'][number]['sourceRevision']

function revisionDate(value: string) {
  return new Intl.DateTimeFormat('en-GB', {
    dateStyle: 'medium',
    timeStyle: 'short',
    timeZone: 'UTC',
  }).format(new Date(value))
}

function RevisionCell({ revision }: { revision: Revision }) {
  if (!revision?.englishModifiedAt && !revision?.version) return '—'
  return (
    <>
      {revision.englishModifiedAt && (
        <time dateTime={revision.englishModifiedAt}>
          {revisionDate(revision.englishModifiedAt)} UTC
        </time>
      )}
      {revision.version && (
        <div>
          <small>Version {revision.version}</small>
        </div>
      )}
    </>
  )
}

export function LocaleWorkQueueNav({
  payload,
  permissions,
  viewType,
}: ServerProps) {
  if (!permissions?.canAccessAdmin) return null
  const href = formatAdminURL({
    adminRoute: payload.config.routes.admin,
    path: '/locale-work-queue',
  })
  return (
    <a
      className="bea-locale-queue-nav"
      href={href}
      aria-current={viewType === 'locale-work-queue' ? 'page' : undefined}
    >
      Locale Work Queue
    </a>
  )
}

export async function LocaleWorkQueue({
  initPageResult,
  params,
  searchParams,
  user,
}: AdminViewServerProps) {
  const {
    locale: adminLocale,
    permissions,
    req,
    visibleEntities,
  } = initPageResult
  const { payload } = req
  const adminRoute = payload.config.routes.admin
  const queueUrl = formatAdminURL({ adminRoute, path: '/locale-work-queue' })
  // Payload allows custom views to handle their own authentication.
  if (!req.user) {
    const loginUrl = formatAdminURL({
      adminRoute,
      path: payload.config.admin.routes.login,
    })
    redirect(`${loginUrl}?${new URLSearchParams({ redirect: queueUrl })}`)
  }
  if (!permissions.canAccessAdmin) {
    redirect(
      formatAdminURL({
        adminRoute,
        path: payload.config.admin.routes.unauthorized,
      }),
    )
  }

  // Payload owns the `locale` query parameter for its own localization.
  const locale = isLocale(searchParams?.queueLocale)
    ? searchParams.queueLocale
    : undefined
  const status = LOCALE_WORK_STATUSES.find(
    (value) => value === searchParams?.status,
  )
  const reason = LOCALE_WORK_REASONS.find(
    (value) => value === searchParams?.reason,
  )
  const requestedPage =
    typeof searchParams?.page === 'string' ? Number(searchParams.page) : 1
  const page =
    Number.isSafeInteger(requestedPage) && requestedPage > 0 ? requestedPage : 1

  const query = new URLSearchParams()
  if (locale) query.set('queueLocale', locale)
  if (status) query.set('status', status)
  if (reason) query.set('reason', reason)
  const pageUrl = (pageNumber: number) => {
    const next = new URLSearchParams(query)
    next.set('page', String(pageNumber))
    return `${queueUrl}?${next}`
  }

  let queue: Queue | undefined
  try {
    queue = await readLocaleWorkQueue(payload, {
      user: req.user,
      locale,
      status,
      reason,
      page,
    })
  } catch {
    // Keep the admin shell and filters usable when an editorial read fails.
  }

  return (
    <DefaultTemplate
      i18n={req.i18n}
      locale={adminLocale}
      params={params}
      payload={payload}
      permissions={permissions}
      req={req}
      searchParams={searchParams}
      user={user}
      viewType="locale-work-queue"
      visibleEntities={{
        collections: visibleEntities.collections,
        globals: visibleEntities.globals,
      }}
    >
      <Gutter className="bea-locale-queue">
        <h1>Locale Work Queue</h1>
        <form
          action={queueUrl}
          className="bea-locale-queue__filters"
          method="get"
        >
          <label>
            Locale
            <select defaultValue={locale ?? ''} name="queueLocale">
              <option value="">All locales</option>
              {LOCALES.map(({ code, label }) => (
                <option key={code} value={code}>
                  {label}
                </option>
              ))}
            </select>
          </label>
          <label>
            Live status
            <select defaultValue={status ?? ''} name="status">
              <option value="">All statuses</option>
              {LOCALE_WORK_STATUSES.map((value) => (
                <option key={value} value={value}>
                  {statusLabels[value]}
                </option>
              ))}
            </select>
          </label>
          <label>
            Review reason
            <select defaultValue={reason ?? ''} name="reason">
              <option value="">All reasons</option>
              {LOCALE_WORK_REASONS.map((value) => (
                <option key={value} value={value}>
                  {LOCALE_WORK_REASON_LABELS[value]}
                </option>
              ))}
            </select>
          </label>
          <button type="submit">Apply filters</button>
          {query.size > 0 && <a href={queueUrl}>Clear filters</a>}
        </form>

        {!queue && (
          <p role="status">
            The queue could not be loaded. Reload the page to try again.
          </p>
        )}
        {queue && queue.rows.length === 0 && (
          <p>No articles match these filters.</p>
        )}
        {queue && queue.coverChanges.length > 0 && (
          <section
            aria-labelledby="bea-locale-queue-covers"
            className="bea-locale-queue__covers"
          >
            <h2 id="bea-locale-queue-covers">Shared cover changes</h2>
            <ul>
              {queue.coverChanges.map(
                ({ postId, title, adminUrl, previousMediaId, mediaId }) => (
                  <li key={postId}>
                    <a href={adminUrl}>{title}</a>
                    {' · '}
                    {previousMediaId === null
                      ? 'No cover'
                      : `Media ${previousMediaId}`}
                    {' → '}
                    {mediaId === null ? 'No cover' : `Media ${mediaId}`}
                  </li>
                ),
              )}
            </ul>
          </section>
        )}
        {queue && queue.rows.length > 0 && (
          <div
            className="bea-locale-queue__table-wrap"
            role="region"
            aria-label="Articles and locales"
            tabIndex={0}
          >
            <table className="bea-locale-queue__table">
              <thead>
                <tr>
                  <th scope="col">Article</th>
                  <th scope="col">Locale</th>
                  <th scope="col">Live status</th>
                  <th scope="col">Newer draft</th>
                  <th scope="col">English revision used</th>
                  <th scope="col">Published English revision</th>
                  <th scope="col">Review</th>
                </tr>
              </thead>
              <tbody>
                {queue.rows.map((row) => {
                  const reasons = row.reviewReasons.filter(
                    (reason) => reason !== 'cover-changed',
                  )
                  return (
                    <tr key={`${row.postId}:${row.locale}`}>
                      <th scope="row">
                        <a href={row.adminUrl}>{row.title}</a>
                        {row.status === 'published' && row.articleUrl && (
                          <div>
                            <a href={absoluteUrl(row.articleUrl)}>View live</a>
                          </div>
                        )}
                      </th>
                      <td>{localeConfig(row.locale).label}</td>
                      <td>{statusLabels[row.status]}</td>
                      <td>{row.hasNewerDraft ? 'Yes' : 'No'}</td>
                      <td>
                        <RevisionCell revision={row.sourceRevision} />
                      </td>
                      <td>
                        <RevisionCell revision={row.currentEnglishRevision} />
                      </td>
                      <td>
                        {reasons.length > 0 ? (
                          <ul>
                            {reasons.map((reason) => (
                              <li key={reason}>
                                {LOCALE_WORK_REASON_LABELS[reason]}
                              </li>
                            ))}
                          </ul>
                        ) : (
                          '—'
                        )}
                        {Boolean(row.changedFields?.length) && (
                          <div>
                            <small>
                              {row.changedFields
                                ?.map(
                                  (field) => LOCALE_WORK_FIELD_LABELS[field],
                                )
                                .join(', ')}
                            </small>
                          </div>
                        )}
                      </td>
                    </tr>
                  )
                })}
              </tbody>
            </table>
          </div>
        )}
        {queue && (queue.page > 1 || queue.hasNextPage) && (
          <nav
            aria-label="Queue pagination"
            className="bea-locale-queue__pagination"
          >
            {queue.page > 1 && (
              <a href={pageUrl(queue.page - 1)} rel="prev">
                Previous
              </a>
            )}
            <span>Page {queue.page}</span>
            {queue.hasNextPage && (
              <a href={pageUrl(queue.page + 1)} rel="next">
                Next
              </a>
            )}
          </nav>
        )}
      </Gutter>
    </DefaultTemplate>
  )
}
