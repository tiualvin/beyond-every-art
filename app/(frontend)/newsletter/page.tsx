import type { Metadata } from 'next'

import { en } from '@/lib/i18n/dictionaries/en'
import { getNewsletterSubscribeUrl } from '@/lib/newsletter/subscribe-page'
import { absoluteUrl, getSiteUrl, NEWSLETTER_PATH } from '@/lib/seo/site'

import { FadeIn } from '../components/motion/fade-in'
import { NewsletterHandoff } from '../components/newsletter-handoff'

import { subscribeToNewsletter } from './actions'

// Rendered per request so canonical URLs, feeds and JSON-LD come from the
// running container's environment rather than the build's; the database reads
// behind it are cached and purged on publish (lib/cache/content.ts).
export const dynamic = 'force-dynamic'

type SearchParams = { status?: string }

export function generateMetadata(): Metadata {
  const canonical = absoluteUrl(NEWSLETTER_PATH, getSiteUrl())
  return { title: 'Newsletter', alternates: { canonical } }
}

function failureMessage(status?: string) {
  switch (status) {
    case 'invalid':
      return 'Enter a valid email address.'
    case 'error':
      return 'Something went wrong. Please try again.'
    case 'unavailable':
    case 'continue': // The configuration changed after the redirect.
      return en.subscribe.unavailable
  }
}

export default async function NewsletterPage({
  searchParams,
}: {
  searchParams: Promise<SearchParams>
}) {
  const { status } = await searchParams
  const url = status === 'continue' ? getNewsletterSubscribeUrl() : null
  const message = url ? undefined : failureMessage(status)

  return (
    <main>
      <section className="section">
        <div className="container">
          <FadeIn>
            <div className="archive__head">
              <p className="eyebrow">Newsletter</p>
              <h1>{url ? en.subscribe.handoffTitle : 'Stay in the loop'}</h1>
              {url ? (
                <NewsletterHandoff url={url} />
              ) : (
                <>
                  <p className="muted" style={{ maxWidth: '40rem' }}>
                    New articles, color stories, and creative prompts — no spam,
                    unsubscribe anytime.
                  </p>
                  <form className="search-form" action={subscribeToNewsletter}>
                    <input
                      className="search-form__input"
                      type="email"
                      name="email"
                      required
                      autoComplete="email"
                      placeholder="you@example.com"
                      aria-label="Email address"
                    />
                    <button className="button button--primary" type="submit">
                      Subscribe
                    </button>
                  </form>
                </>
              )}
              {message && (
                <FadeIn direction="none" delay={0.1}>
                  <p className="muted" role="status">
                    {message}
                  </p>
                </FadeIn>
              )}
            </div>
          </FadeIn>
        </div>
      </section>
    </main>
  )
}
