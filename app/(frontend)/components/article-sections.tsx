'use client'

import { useEffect, useRef, useState } from 'react'

import type { TocEntry } from '@/lib/content/toc'

import { useDisclosure } from './use-disclosure'

/**
 * The server knows the safe anchors up to the first Lexical block. Once
 * hydrated, use the actual rendered IDs, including suffixes allocated after
 * a block. A selector built from an imported Ghost ID is not necessarily valid.
 */
export function ArticleSections({
  initial,
  reserve,
  label,
}: {
  initial: TocEntry[]
  reserve: boolean
  label: string
}) {
  const host = useRef<HTMLElement>(null)
  const disclosure = useDisclosure()
  const [rendered, setEntries] = useState<TocEntry[] | null>(null)
  const entries = rendered ?? initial
  const [current, setCurrent] = useState(-1)
  const [pastStart, setPastStart] = useState(false)

  useEffect(() => {
    const nav = host.current
    const body = nav?.parentElement
    if (!nav || !body) return
    const headings = Array.from(
      body.querySelectorAll<HTMLElement>('.prose h2[id]'),
    ).filter(
      (h) =>
        h.id &&
        h.textContent?.trim() &&
        document.getElementById(h.id) === h &&
        !h.closest('aside, details, .ad-slot'),
    )
    setEntries(headings.map((h) => ({ id: h.id, text: h.textContent!.trim() })))
    if (headings.length < 3) return

    // Use the same clearance as an anchor jump. Re-evaluate after a figure
    // loads or a disclosure changes the height, even without a scroll.
    let frame = 0
    const update = () => {
      frame = 0
      const line = parseFloat(getComputedStyle(headings[0]).scrollMarginTop) + 2
      let active = -1
      for (const [index, heading] of headings.entries()) {
        if (heading.getBoundingClientRect().top > line) break
        active = index
      }
      // On wide screens the rail already introduces the contents. Wait
      // until its heading is off screen before showing a second control.
      setPastStart(body.getBoundingClientRect().top < -nav.offsetHeight)
      setCurrent(active)
    }
    const schedule = () => {
      if (!frame) frame = requestAnimationFrame(update)
    }
    const observer = new ResizeObserver(schedule)
    observer.observe(body)
    const header = document.querySelector('.site-header')
    if (header) observer.observe(header)
    schedule()
    window.addEventListener('scroll', schedule, { passive: true })
    window.addEventListener('resize', schedule)
    return () => {
      window.removeEventListener('scroll', schedule)
      window.removeEventListener('resize', schedule)
      observer.disconnect()
      cancelAnimationFrame(frame)
    }
  }, [initial])

  return (
    <nav
      ref={host}
      className="sections"
      aria-label={label}
      hidden={entries.length < 3}
      data-past-start={pastStart ? '' : undefined}
      data-reserve={reserve && !rendered ? '' : undefined}
    >
      <details
        ref={disclosure}
        onToggle={(event) => {
          const details = event.currentTarget
          if (!details.open) return
          const list = details.querySelector('ol')
          if (!list) return
          // The first tap may be near the bottom of a small viewport.
          if (list.getBoundingClientRect().bottom > window.innerHeight) {
            details.scrollIntoView({ block: 'start' })
          }
          const active = list.querySelector<HTMLElement>('a[aria-current]')
          list.scrollTop = active
            ? active.offsetTop - (list.clientHeight - active.offsetHeight) / 2
            : 0
        }}
      >
        <summary>
          <svg
            width="18"
            height="18"
            viewBox="0 0 18 18"
            fill="none"
            stroke="currentColor"
            strokeWidth="1.5"
            aria-hidden="true"
          >
            <path d="M1 4h2m2 0h12M1 9h2m2 0h12M1 14h2m2 0h12" />
          </svg>
          <span className="sections__title">
            {entries[current] && (
              <span className="visually-hidden">{label} · </span>
            )}
            {entries[current]?.text ?? label}
          </span>
          <span className="sections__count">
            {current >= 0 && `${current + 1} / `}
            {entries.length}
          </span>
        </summary>
        <ol>
          {entries.map(({ id, text }, index) => (
            <li key={id}>
              <a
                href={`#${encodeURIComponent(id)}`}
                aria-current={index === current ? 'location' : undefined}
                onClick={(event) => {
                  if (
                    event.metaKey ||
                    event.ctrlKey ||
                    event.shiftKey ||
                    event.altKey
                  )
                    return
                  // Keep native fragment navigation and history. Move keyboard
                  // focus out of the closing list without adding a tab stop.
                  const target = document.getElementById(id)
                  if (!target) return
                  if (disclosure.current) disclosure.current.open = false
                  if (!target.hasAttribute('tabindex')) {
                    target.tabIndex = -1
                    target.addEventListener(
                      'blur',
                      () => target.removeAttribute('tabindex'),
                      { once: true },
                    )
                  }
                  target.focus({ preventScroll: true })
                }}
              >
                <span aria-hidden="true">{index + 1}</span>
                {text}
              </a>
            </li>
          ))}
        </ol>
      </details>
    </nav>
  )
}
