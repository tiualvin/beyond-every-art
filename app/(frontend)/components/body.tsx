import type { Recommendations } from '@/lib/affiliates/resolve'
import { RichText } from '@payloadcms/richtext-lexical/react'

import {
  splitHtmlForAds,
  splitLexicalForAds,
  type InlinePlan,
} from '@/lib/ads/inline'
import type { Placement } from '@/lib/ads/placements'
import type { ArticleBody as ArticleBodyValue } from '@/lib/content/body'
import { studyPlacements, studySegments } from '@/lib/content/color-studies'
import { createAnchorAllocator, keptAnchors } from '@/lib/content/headings'
import type { PostCard } from '@/lib/content/queries'
import { DEFAULT_LOCALE, type Locale } from '@/lib/i18n/locales'

import { AdUnit } from './ad-unit'
import { ColorStudy } from './color-study'
import { InlinePromo } from './inline-promo'
import { buildConverters } from './blocks/registry'

/**
 * A document body, rendered whichever way it is stored.
 *
 * The two branches are not interchangeable and the split is the point of this
 * component. Rich text becomes typed React nodes, so an insertable module is a
 * real component with behavior. Preserved Ghost markup keeps going through
 * `dangerouslySetInnerHTML` exactly as it always has — that path is unchanged,
 * still the reason `lib/security/csp.ts` exists, and never sees a block.
 *
 * **In-article ads interleave with both**, when `adClient` is given, at the
 * boundaries `lib/ads/inline.ts` picks. Without it every line below renders
 * exactly what it rendered before, which is what a Page and a restricted
 * teaser get.
 *
 * **Each slot carries a piece to show when no ad is served.** They arrive as
 * data and are turned into elements here, on the server, because `AdUnit` is
 * the only thing that can know whether an ad came and has no business knowing
 * what goes there if it did not. Related pieces appear once each, in order.
 * Slots beyond that list link to the edition's archive or offer the newsletter
 * in preview. `docs/ADVERTISING.md` §8.
 *
 * The two branches need different shapes and it is worth knowing why, because
 * the HTML one looks like the odd one out and is not arbitrary:
 *
 * - **Rich text** hands each part to its own `RichText`, all inside one
 *   `.prose`. `RichText` renders its children straight into the parent, so
 *   several of them produce exactly the children one of them would have —
 *   none of `.prose`'s direct-child rules can tell the difference.
 * - **HTML** cannot do that: `dangerouslySetInnerHTML` needs an element to
 *   hang on, so each chunk is its own `.prose`. That is fine for the rules
 *   that match direct children — a paragraph is still a direct child of a
 *   `.prose` — and wrong for exactly one thing, the drop cap, which targets
 *   `.prose > p:first-of-type` and would otherwise land a 3.6em burgundy
 *   letter after every ad. `.prose--continued` in `app/globals.css` turns it
 *   off for every chunk after the first, the same way a body opening with a
 *   module already does.
 */
export function ArticleBody({
  body,
  recommendations,
  className = 'prose',
  preview = false,
  emptyMessage,
  adClient = null,
  inlinePromos = [],
  earlierFirstInline = false,
  allowStudies = false,
  inlinePlan = 'control',
  locale = DEFAULT_LOCALE,
}: {
  /** The page's language, for the words modules supply themselves. */
  locale?: Locale
  recommendations?: Recommendations
  body: ArticleBodyValue
  className?: string
  preview?: boolean
  emptyMessage?: string
  /** The publisher to run in-article units for, or null for none. */
  adClient?: string | null
  /**
   * One piece per in-article slot, for the slots no ad fills.
   *
   * The tail of the pool `lib/content/related.ts` divides. Shorter than the
   * number of slots is an ordinary state on a thin archive, not an error.
   */
  inlinePromos?: PostCard[]
  earlierFirstInline?: boolean
  allowStudies?: boolean
  inlinePlan?: InlinePlan
}) {
  if (body.kind === 'empty') {
    return emptyMessage ? <p className="muted">{emptyMessage}</p> : null
  }

  if (body.kind === 'html') {
    const chunks = adClient
      ? splitHtmlForAds(body.html, inlinePlan)
      : [body.html]

    return (
      <>
        {chunks.map((chunk, index) => (
          <ArticleBodyChunk key={index}>
            {index > 0 && (
              <InlineSlot
                client={adClient!}
                position={index - 1}
                promo={inlinePromos[index - 1]}
                locale={locale}
                preview={preview}
              />
            )}
            <div
              className={
                index === 0 ? className : `${className} prose--continued`
              }
              dangerouslySetInnerHTML={{ __html: chunk }}
            />
          </ArticleBodyChunk>
        ))}
      </>
    )
  }

  const parts = adClient
    ? splitLexicalForAds(body.content, earlierFirstInline, inlinePlan)
    : [body.content]
  const studies = allowStudies ? studyPlacements(body.content) : new Map()
  // One allocator across every part, so ids stay unique over the whole body
  // and agree with the contents list — see `buildConverters`. Seeded with the
  // anchors headings keep, so nothing derived from text can take one.
  const converters = buildConverters(
    preview,
    createAnchorAllocator(keptAnchors(body.content.root?.children)),
    locale,
    recommendations,
  )

  return (
    <div className={className}>
      {parts.map((part, index) => (
        <ArticleBodyChunk key={index}>
          {index > 0 && (
            <InlineSlot
              client={adClient!}
              position={index - 1}
              promo={inlinePromos[index - 1]}
              locale={locale}
              preview={preview}
            />
          )}
          {studySegments(part, studies).map((segment, i) =>
            segment.study ? (
              <ColorStudy
                key={segment.study}
                study={segment.study}
                original={segment.original}
                locale={locale}
              />
            ) : (
              <RichText
                key={i}
                data={segment.body as never}
                converters={converters}
                disableContainer
              />
            ),
          )}
        </ArticleBodyChunk>
      ))}
    </div>
  )
}

/**
 * Which of the three in-body units a slot is.
 *
 * Positions one to three carry their own ids so their fill can be read apart
 * — `docs/ADVERTISING.md` §8. Past the third they share `article-inline-3`,
 * because the tail is what one row is worth: the returns after the third are
 * thin enough that measuring the fourth apart from the fifth settles nothing,
 * and a name per position would be six units to keep in step for one of them.
 */
function inlinePlacement(position: number): Placement {
  if (position === 0) return 'article-inline-1'
  if (position === 1) return 'article-inline-2'
  return 'article-inline-3'
}

/**
 * One in-article unit, and the piece it shows when no ad is served.
 *
 * Both body branches render the same fallback, even after the supply of
 * related stories runs out.
 */
function InlineSlot({
  client,
  position,
  promo,
  locale,
  preview,
}: {
  client: string
  position: number
  promo?: PostCard
  locale: Locale
  preview: boolean
}) {
  return (
    <AdUnit
      placement={inlinePlacement(position)}
      client={client}
      inlinePosition={position + 1}
    >
      <InlinePromo post={promo} locale={locale} preview={preview} />
    </AdUnit>
  )
}

/**
 * A fragment, named so the two branches above read the same.
 *
 * It exists because a keyed list of two siblings needs a parent, and the one
 * thing this must not introduce is a real element: an extra `<div>` around
 * each chunk would put the body's paragraphs a level below `.prose` and take
 * the justification, the rhythm and the drop cap with them.
 */
function ArticleBodyChunk({ children }: { children: React.ReactNode }) {
  return <>{children}</>
}
