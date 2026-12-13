'use client'

import { dictionaryFor } from '@/lib/i18n/dictionaries'

import { useEffect, useState } from 'react'

import { useDisclosure } from './use-disclosure'

/**
 * Copy link, email, and — where the browser has it — the native share sheet.
 *
 * The sheet is the whole social story: `navigator.share` hands off to whatever
 * the reader actually uses, so there is no list of networks to pick, maintain,
 * or load a third-party script for. It is absent on most desktop browsers, so
 * the button only appears once the client has confirmed support; rendering it
 * server-side would flash a control that then vanishes.
 */
export function ShareRow({
  title,
  locale,
}: {
  title: string
  /** The page's language, for the button labels. English when absent. */
  locale?: string
}) {
  const t = dictionaryFor(locale).share
  const disclosure = useDisclosure()
  const [canShare, setCanShare] = useState(false)
  const [said, setSaid] = useState<string | null>(null)
  // Read after mount rather than during render: the server has no location,
  // and a URL baked at build time would be wrong for a dynamic route.
  const [url, setUrl] = useState('')

  useEffect(() => {
    setCanShare(typeof navigator !== 'undefined' && 'share' in navigator)
    const updateUrl = () => setUrl(window.location.href)
    updateUrl()
    window.addEventListener('hashchange', updateUrl)
    return () => window.removeEventListener('hashchange', updateUrl)
  }, [])

  useEffect(() => {
    if (!said) return
    const timer = setTimeout(() => setSaid(null), 1800)
    return () => clearTimeout(timer)
  }, [said])

  async function copy() {
    try {
      await navigator.clipboard.writeText(window.location.href)
      setSaid(t.copied)
    } catch {
      // Clipboard access is refused on insecure origins and by some settings.
      setSaid(t.pressToCopy)
    }
  }

  async function share() {
    try {
      await navigator.share({ title, url: window.location.href })
    } catch {
      // Dismissing the sheet rejects; that is not a failure worth reporting.
    }
  }

  const mailto = `mailto:?subject=${encodeURIComponent(
    title,
  )}&body=${encodeURIComponent(`${title}\n\n${url}`)}`

  return (
    <details className="share" ref={disclosure}>
      <summary>
        <svg
          width="16"
          height="16"
          viewBox="0 0 20 20"
          fill="none"
          stroke="currentColor"
          strokeWidth="1.6"
          strokeLinecap="round"
          strokeLinejoin="round"
          aria-hidden="true"
        >
          <path d="M10 12V2m-4 4 4-4 4 4M4 9H3v9h14V9h-1" />
        </svg>
        {t.share}
      </summary>
      <div className="share__panel">
        <button type="button" onClick={copy}>
          {t.copyLink}
        </button>
        <a className="share__link" href={mailto}>
          {t.email}
        </a>
        {canShare && (
          <button type="button" onClick={share}>
            {t.share}
          </button>
        )}
        {/* Announced rather than only shown: the confirmation is the entire
          feedback for an action with no visible result. */}
        <p className="share__said" role="status" aria-live="polite">
          {said}
        </p>
      </div>
    </details>
  )
}
