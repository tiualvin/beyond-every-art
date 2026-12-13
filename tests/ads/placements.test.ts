import { readFileSync } from 'node:fs'
import { join } from 'node:path'

import { describe, expect, it } from 'vitest'

import {
  AD_SLOTS,
  minViewportWidth,
  reservedHeight,
  SLOT_SIZES,
  slotIdsAreWellFormed,
  type Placement,
} from '@/lib/ads/placements'

const rail = readFileSync(
  join(process.cwd(), 'app/(frontend)/components/article-rail.tsx'),
  'utf8',
)
const body = readFileSync(
  join(process.cwd(), 'app/(frontend)/components/body.tsx'),
  'utf8',
)
const slugPage = readFileSync(
  join(process.cwd(), 'app/(frontend)/post-view.tsx'),
  'utf8',
)
const homePage = readFileSync(
  join(process.cwd(), 'app/(frontend)/page.tsx'),
  'utf8',
)
const archiveGroups = readFileSync(
  join(process.cwd(), 'app/(frontend)/components/archive-groups.tsx'),
  'utf8',
)

describe('the placement inventory', () => {
  // A slot id is interpolated into a `data-ad-slot` attribute. A malformed one
  // does not error anywhere — the unit simply never fills, which looks exactly
  // like an unsold impression and is the failure this area is prone to.
  it('holds only ids AdSense could have issued', () => {
    expect(slotIdsAreWellFormed()).toBe(true)
  })

  // Every placement reserves something before anything fills it, whichever
  // shape it is. Zero would be a unit that pushes the page down when it lands.
  it('gives every placement a height to reserve', () => {
    for (const placement of Object.keys(AD_SLOTS) as Placement[]) {
      expect(SLOT_SIZES[placement]).toBeTruthy()
      expect(reservedHeight(placement)).toBeGreaterThan(0)
    }
  })

  // docs/ADVERTISING.md §8: the rail carries a 300x250, because the rail is a
  // 300px track. A wider unit would overflow it and a responsive one would
  // reintroduce the layout shift the reservation exists to prevent.
  it('sizes the rail unit to the rail', () => {
    expect(SLOT_SIZES['rail-1']).toEqual({
      kind: 'fixed',
      width: 300,
      height: 250,
    })
  })

  // A fluid unit has no maximum, so §8's "reserve the maximum" cannot be
  // honoured literally; the floor is what there is. Saying which shape a slot
  // is, in the type, is what stops a renderer guessing.
  it('marks the in-article units as the ones with no fixed height', () => {
    for (const placement of [
      'article-inline-1',
      'article-inline-2',
      'article-inline-3',
    ] as Placement[]) {
      expect(SLOT_SIZES[placement].kind).toBe('fluid')
      expect(reservedHeight(placement)).toBeGreaterThanOrEqual(250)
    }
  })

  // The three billboards are Google's auto-sized display unit: one id serves
  // 970x250 on a desktop and 300x250 on a phone, so there is no single size to
  // pin. The reservation is the phone's height, held before anything fills.
  it('marks the billboards as responsive and reserves the mobile height', () => {
    for (const placement of [
      'article-end',
      'archive-inline',
      'home-mid',
    ] as Placement[]) {
      expect(SLOT_SIZES[placement].kind).toBe('responsive')
      expect(reservedHeight(placement)).toBeGreaterThanOrEqual(250)
    }
  })

  // Only placements with a call site. §8 has five placements and every one is
  // now rendered, so the inventory is exactly the ids and nothing speculative.
  it('lists only the placements something renders', () => {
    expect(Object.keys(AD_SLOTS)).toEqual([
      'rail-1',
      'article-inline-1',
      'article-inline-2',
      'article-inline-3',
      'article-end',
      'archive-inline',
      'home-mid',
    ])
    expect(rail).toContain('placement="rail-1"')
    // The in-body unit is chosen by position, so the three ids are in `body`
    // as the return values of `inlinePlacement`, not as literal JSX props.
    expect(body).toContain("'article-inline-1'")
    expect(body).toContain("'article-inline-2'")
    expect(body).toContain("'article-inline-3'")
  })
})

// §8's rule for every placement: decide what the space says when the network
// says nothing, because that is what a large share of readers actually see.
// Both built units now answer it, and the in-body one went a release without
// answering it while a test asserted only that the placement was named — which
// is why these check what is passed rather than that something renders.
describe('an unfilled slot', () => {
  it('gives the rail box something to hold', () => {
    expect(rail).toContain('<RailFallback')
  })

  // The defect: `<AdUnit placement="article-inline" client={adClient!} />`,
  // self-closing, in both body branches. It renders a labelled empty box on
  // every article a blocker or an unsold impression touches, and nothing about
  // it looks wrong at the call site.
  it('gives every in-body box something to hold', () => {
    expect(body).toContain('<InlinePromo post={promo} locale={locale}')
    expect(body).not.toMatch(/<AdUnit[^>]*\/>/)
  })

  // The three billboards reserve 250px and would otherwise be labelled empty
  // boxes. They reuse the editor's existing `railFallback` supply through
  // `HouseBand`, so there is one "when no ad is shown" surface rather than a
  // second field to configure and a second migration to run.
  it('gives every billboard something to hold', () => {
    // In the article template, with the page's language spread in for a
    // translation (nothing for English).
    expect(slugPage).toMatch(/<HouseBand\s+fallback=\{picks\.end\}/)
    expect(homePage).toContain('<HouseBand fallback={homePick} />')
    expect(archiveGroups).toContain('<HouseBand fallback={pick} />')
  })

  // House content is not the ad and is never handed to the network as though
  // it were: it is passed as children, which `AdUnit` renders beside the
  // `<ins>` and reveals only once Google has declined the slot.
  it('keeps the house content out of the unit', () => {
    expect(body).toMatch(/<AdUnit[^>]*>\s*<InlinePromo/)
  })
})

describe('a placement its track has hidden', () => {
  // The bug this exists to stop: `.article__rail` is `display: none` below
  // 1280px, the component mounts anyway, and every phone that opens an article
  // asks Google to fill a box nobody can see. CSS cannot prevent that, so the
  // breakpoint has to be readable from the code that does the asking.
  it('gives the rail unit the viewport its track needs', () => {
    expect(minViewportWidth('rail-1')).toBe(1280)
  })

  // The reading column exists at every width, so the in-article unit has no
  // requirement. A number here would stop it filling on phones, which is where
  // most of the reading happens.
  it('puts no requirement on a unit in the reading column', () => {
    expect(minViewportWidth('article-inline-1')).toBeNull()
  })

  it('asks the browser before pushing, and keeps listening', () => {
    const unit = readFileSync(
      join(process.cwd(), 'app/(frontend)/components/ad-unit.tsx'),
      'utf8',
    )

    // Read from the placement rather than written into the component, so the
    // stylesheet, the placement and the push cannot disagree.
    expect(unit).toMatch(/minViewportWidth\(placement\)/)
    expect(unit).toMatch(/matchMedia\(`\(min-width: \$\{min\}px\)`\)/)

    // Watched, not read once: a window dragged wider brings the track back.
    expect(unit).toMatch(/addEventListener\('change'/)
    expect(unit).toMatch(/removeEventListener\('change'/)
  })
})

describe('the rail unit', () => {
  // The loader lives in the layout and React dedupes it by `src`; the tag
  // throws if it is evaluated twice on one page. A unit that brought its own
  // loader would break as soon as a second unit appeared.
  it('does not bring its own loader', () => {
    const unit = readFileSync(
      join(process.cwd(), 'app/(frontend)/components/ad-unit.tsx'),
      'utf8',
    )
    expect(unit).not.toContain('pagead2.googlesyndication.com')
    expect(unit).not.toContain('adsenseScriptUrl')
  })

  // §8's rule for this slot specifically: it sits in a sticky group and is in
  // view for most of an article, which is the classic case for refresh and the
  // classic way to turn a rail into a nuisance.
  it('is pushed once and never refreshed', () => {
    const unit = readFileSync(
      join(process.cwd(), 'app/(frontend)/components/ad-unit.tsx'),
      'utf8',
    )
    expect(unit.match(/adsbygoogle\s*=\s*window\.adsbygoogle/g)!.length).toBe(1)
    expect(unit).not.toMatch(/setInterval/)
  })
})

describe('ad coverage instrumentation', () => {
  const unit = readFileSync(
    join(process.cwd(), 'app/(frontend)/components/ad-unit.tsx'),
    'utf8',
  )

  // Coverage is per placement and per country, and only GA4 can join the two —
  // AdSense reports per ad unit but not against the reader's country. The
  // observation has to run for every slot, not only the ones with a fallback:
  // a slot with nothing to show is the one most worth counting, and it used to
  // skip every measurement.
  it('observes every slot, fallback or not, and reports once', () => {
    expect(unit).toMatch(/reportAdSlot\(placement, next, \{/)
    expect(unit).toMatch(/reported\.current/)
    expect(unit).not.toMatch(/if \(!unit \|\| !children\) return/)
  })

  // Only a slot Google was asked to fill has a fill to report. `rail-1` is
  // never asked below 1280px, and a settle clock started at mount would report
  // it `unfilled` from every phone — the rail's coverage diluted by impressions
  // nobody requested. Starting the clock at the push also gives a slow tag its
  // full `SETTLE_MS`, rather than whatever the idle callback left of it.
  it('settles and reports only once the slot has been asked for', () => {
    expect(unit).toMatch(/if \(!unit \|\| !requested\) return/)
    expect(unit).toMatch(
      /\}, \[placement, requested, metrics, inlinePosition\]\)/,
    )
    const push = unit.indexOf('.push({})')
    expect(push).toBeGreaterThan(-1)
    expect(unit.indexOf('setRequested(true)', push)).toBeGreaterThan(push)
  })
})
