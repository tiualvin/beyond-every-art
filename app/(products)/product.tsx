import type { Metadata } from 'next'
import Link from 'next/link'
import { getSiteUrl } from '@/lib/seo/site'
import { robotsDirective } from '@/lib/seo/indexing'
import {
  notices,
  pathFor,
  sections,
  type Product,
  type Section,
  type Notice,
} from '@/lib/app-pages/content'
import { releasedNotices } from '@/lib/app-pages/notices'
import { Outward } from './outward'
import { Contact } from './contact'

function label(section: Section) {
  return !section
    ? 'Overview'
    : section === 'support'
      ? 'Support'
      : notices[section][0]
}

export async function productMetadata(
  app: Product,
  section: Section,
): Promise<Metadata> {
  const canonical = getSiteUrl() + pathFor(app, section)
  const title =
    (section ? label(section) + ' | ' + app.name : app.title) +
    ' | Beyond Every Art'
  const description = !section
    ? app.description
    : section === 'support'
      ? `Get help with ${app.name}, report a bug or contact Beyond Every Art.`
      : notices[section][1]
  const pending =
    section !== '' &&
    section !== 'support' &&
    !(await releasedNotices(app)).has(app.slug + '/' + section)
  return {
    title,
    description,
    alternates: { canonical },
    robots: robotsDirective(pending),
    openGraph: { title, description, url: canonical, type: 'website' },
  }
}

async function Legal({ app, section }: { app: Product; section: Notice }) {
  const record = (await releasedNotices(app)).get(app.slug + '/' + section)
  const preview =
    process.env.NODE_ENV === 'development' &&
    process.env.APP_NOTICE_DRAFTS === '1'
  const content = record?.sections ?? (preview ? app.drafts[section] : null)
  return (
    <article className="reading">
      <p className="overline">{app.name} / Information</p>
      <h1>{label(section)}</h1>
      {record ? (
        <p>
          Effective{' '}
          <time dateTime={record.effective}>
            {new Date(record.effective).toLocaleDateString('en-US', {
              dateStyle: 'long',
              timeZone: 'UTC',
            })}
          </time>
        </p>
      ) : content ? (
        <strong>Review draft · No effective date · Not legally reviewed</strong>
      ) : (
        <p>
          This document is being prepared for {app.name}’s release. For help
          now, contact our team below.
        </p>
      )}
      {content && (
        <>
          <nav aria-label="On this page">
            <ol>
              {content.map(({ heading }, i) => (
                <li key={i}>
                  <a href={'#part-' + i}>{heading}</a>
                </li>
              ))}
            </ol>
          </nav>
          {content.map(({ heading, body }, i) => (
            <section key={i} id={'part-' + i}>
              <h2>{heading}</h2>
              <p>{body}</p>
            </section>
          ))}
        </>
      )}
      {section === 'data-deletion' && !content && (
        <p>
          For help removing support records, select “Privacy or deletion” and
          use your original contact email. Deleting the app won’t remove prior
          requests. Keep copies of important drawings before changing device
          storage.
        </p>
      )}
      <p>
        <Link href={pathFor(app, 'support') + '#contact'}>
          Contact {app.name} support →
        </Link>
      </p>
    </article>
  )
}

function Support({ app, result }: { app: Product; result?: string }) {
  return (
    <article className="reading">
      <p className="overline">{app.name} / Help</p>
      <h1>Support &amp; FAQ</h1>
      <p>
        Find an answer below or <a href="#contact">send us a message</a>.
      </p>
      {app.faq.map(({ heading, body }) => (
        <details key={heading}>
          <summary>{heading}</summary>
          <p>{body}</p>
        </details>
      ))}
      <p>
        <a href="https://support.apple.com/118428">
          Manage Apple subscriptions
        </a>{' '}
        · <a href="https://reportaproblem.apple.com/">Request a refund</a> ·{' '}
        <Link href={pathFor(app, 'data-deletion')}>Data deletion</Link>
      </p>
      <Contact slug={app.slug} result={result} />
    </article>
  )
}

export function ProductPage({
  app,
  section,
  icon,
  cover,
  result,
}: {
  app: Product
  section: Section
  icon: React.ReactNode
  result?: string
  cover: React.ReactNode
}) {
  function link(to: Section, text = label(to)) {
    return (
      <Link
        key={to}
        href={pathFor(app, to)}
        aria-current={section === to ? 'page' : undefined}
      >
        {text}
      </Link>
    )
  }
  return (
    <>
      <a className="skip-link" href="#main">
        Skip to content
      </a>
      <header>
        <div className="frame">
          <Link className="wordmark" href={pathFor(app)}>
            {icon}
            {app.name}
          </Link>
          <nav aria-label={app.name}>
            {link('')}
            {link('support')}
            {link('privacy', 'Privacy')}
            {link('terms', 'Terms')}
          </nav>
          <Link href="/" className="publisher">
            Beyond Every Art <Outward />
          </Link>
        </div>
      </header>
      <main id="main">
        {!section ? (
          cover
        ) : section === 'support' ? (
          <Support app={app} result={result} />
        ) : (
          <Legal app={app} section={section} />
        )}
      </main>
      <footer>
        <div className="frame">
          <Link href="/">
            Beyond Every Art <Outward />
          </Link>
          <nav aria-label="All app pages">{sections.map((to) => link(to))}</nav>
        </div>
      </footer>
    </>
  )
}
