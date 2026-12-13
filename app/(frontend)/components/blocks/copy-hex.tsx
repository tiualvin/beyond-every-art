'use client'

import { useEffect, useRef, useState } from 'react'

import type { Dictionary } from '@/lib/i18n/dictionaries'

/** Keep the original value selectable, including before hydration and on paper. */
export function CopyHex({
  value,
  labels,
}: {
  value: string
  labels: Dictionary['blocks']['hex']
}) {
  const code = useRef<HTMLElement>(null)
  const [ready, setReady] = useState(false)
  const [status, setStatus] = useState<'copied' | 'manual' | null>(null)
  useEffect(() => {
    setReady(true)
  }, [])
  useEffect(() => {
    if (!status) return
    const timeout = window.setTimeout(
      () => setStatus(null),
      status === 'copied' ? 1800 : 5000,
    )
    return () => window.clearTimeout(timeout)
  }, [status])

  async function copy() {
    try {
      await navigator.clipboard.writeText(value)
      setStatus('copied')
    } catch {
      if (!code.current) return
      const range = document.createRange()
      range.selectNodeContents(code.current)
      const selection = window.getSelection()
      selection?.removeAllRanges()
      selection?.addRange(range)
      setStatus('manual')
    }
  }

  return (
    <span className="palette-code">
      <code ref={code}>{value}</code>
      <button
        type="button"
        className="palette-code__copy"
        onClick={copy}
        disabled={!ready}
        aria-label={labels.copy + ' ' + value}
      >
        <svg
          viewBox="0 0 20 20"
          width="16"
          height="16"
          fill="none"
          stroke="currentColor"
          strokeWidth="1.6"
          aria-hidden="true"
        >
          {status === 'copied' ? (
            <path d="M3 10l4 4L17 4" />
          ) : (
            <>
              <rect x="7" y="7" width="10" height="11" rx="2" />
              <path d="M4 13H3a1 1 0 0 1-1-1V3a1 1 0 0 1 1-1h9a1 1 0 0 1 1 1v1" />
            </>
          )}
        </svg>
        <span aria-hidden="true">
          {status === 'copied' ? labels.copied : labels.copy}
        </span>
      </button>
      <span
        role="status"
        className={
          status === 'manual' ? 'palette-code__manual' : 'visually-hidden'
        }
      >
        {status ? labels[status] : ''}
      </span>
    </span>
  )
}
