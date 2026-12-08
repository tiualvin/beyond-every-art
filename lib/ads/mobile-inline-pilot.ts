import type { Locale } from '../i18n/locales'

const LIFE_SIZE_GUIDES: Partial<Record<Locale, string>> = {
  en: 'what-is-a-life-size-sculpture',
  es: 'que-es-una-escultura-a-tamano-natural-tamano-natural-heroico-y-colosal-explicados',
  de: 'was-ist-eine-lebensgrosse-skulptur-lebensgross-vs-heroisch-vs-kolossal-erklaert',
}

/** The same comparison block is retained across these editions. */
export const LIFE_SIZE_COMPARISON_ID = '3b0ecaccbbd122b9fb3d4420'

export function isEarlierInlineGuide(locale: Locale, slug: string): boolean {
  return LIFE_SIZE_GUIDES[locale] === slug
}
