import Link from 'next/link'

import { ordered, type Alternates } from '@/lib/i18n/alternates'
import { dictionaryFor } from '@/lib/i18n/dictionaries'
import { localeConfig, type Locale } from '@/lib/i18n/locales'

import { LanguageDropdown } from './language-dropdown'

/**
 * The languages this page is published in, each linked straight to its
 * equivalent — never to a home page, and never to a language it is not in.
 *
 * Renders nothing when there is nothing to switch to: `alternates` is null for
 * a page in one language (see `atLeastTwo`), which is every English page with
 * no translation, so those pages carry no trace of it. No language is chosen
 * for the reader by IP or Accept-Language; this is the only way to change one.
 *
 * Each link names its language in that language and says so in markup —
 * `lang` for screen readers, `hreflang` for anything reading the link — and
 * the current one is a marked span rather than a link to itself.
 */
export function LanguageSwitcher({
  alternates,
  current,
  className = 'lang-switch',
  dropdown = false,
}: {
  alternates: Alternates | null | undefined
  current: Locale
  className?: string
  dropdown?: boolean
}) {
  if (!alternates) return null
  const t = dictionaryFor(current)

  const options = (
    <ul>
      {ordered(alternates).map(([code, href]) => {
        const label = localeConfig(code).label
        return (
          <li key={code}>
            {code === current ? (
              <span lang={code} aria-current="true">
                {label}
              </span>
            ) : dropdown ? (
              // Re-request the layout so its language and alternates update together.
              <a href={href} hrefLang={code} lang={code}>
                {label}
              </a>
            ) : (
              <Link href={href} hrefLang={code} lang={code}>
                {label}
              </Link>
            )}
          </li>
        )
      })}
    </ul>
  )

  return (
    <nav className={className} aria-label={t.switcher.label}>
      {dropdown ? (
        <LanguageDropdown
          label={
            <>
              <span className="visually-hidden">
                {t.switcher.label}{' '}
                <span lang={current}>{localeConfig(current).label}</span>{' '}
              </span>
              <span>{current.toUpperCase()}</span>
            </>
          }
        >
          {options}
        </LanguageDropdown>
      ) : (
        options
      )}
    </nav>
  )
}
