import type { ArticleBody } from '@/lib/content/body'
import type { Locale } from '@/lib/i18n/locales'

import {
  inlineProfile,
  SHORT_WORDS,
  type InlineTest,
  type InlinePlan,
} from './inline'
import { isEarlierInlineGuide } from './mobile-inline-pilot'

export const ARM_COOKIE = '__Host-bea-inline'

export function configuredTest(
  value: string | undefined,
): InlineTest | undefined {
  return value === 'short' || value === 'sections' || value === 'cap'
    ? value
    : undefined
}

// Only the consent-aware assignment tag writes the session cookie. A missing,
// stale or malformed arm stays outside the comparison, even on an eligible page.
export function articlePlan(
  body: ArticleBody,
  locale: Locale,
  slug: string,
  test?: InlineTest,
  cookie?: string,
) {
  const pilot = isEarlierInlineGuide(locale, slug)
  const reading = !test && !pilot
  const { words, eligible, controlCount, variantCount } = inlineProfile(
    body,
    reading ? 'reading' : test,
  )
  const enrolled =
    test &&
    !pilot &&
    eligible &&
    (cookie === test + '.control' || cookie === test + '.variant')
  const plan: InlinePlan =
    reading && eligible
      ? 'reading'
      : enrolled && test && cookie === test + '.variant'
        ? test
        : 'control'
  const variant = plan !== 'control'
  return {
    plan,
    metrics: {
      edition: locale,
      length_band:
        words < SHORT_WORDS
          ? 'under_600'
          : words < 2000
            ? '600_1999'
            : '2000_plus',
      inline_test: enrolled && test ? test : pilot ? 'sculpture' : 'none',
      test_arm: enrolled ? (variant ? 'variant' : 'control') : 'baseline',
      inline_count: variant ? variantCount : controlCount,
    },
  } as const
}

export type ArticleMetrics = ReturnType<typeof articlePlan>['metrics']
