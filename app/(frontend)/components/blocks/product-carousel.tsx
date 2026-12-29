'use client'

import Image from 'next/image'
import {
  useEffect,
  useId,
  useRef,
  useState,
  type KeyboardEvent,
  type ReactNode,
} from 'react'

type Slide = {
  id: number
  image?: string
  label: string
  announcement: string
}

// The stride includes the gap between cards. The final snap stops at the
// right edge of the list, a little short of a full stride.
function stride(list: HTMLUListElement) {
  const [first, second] = list.children
  return (
    second.getBoundingClientRect().left - first.getBoundingClientRect().left
  )
}

function activeSlide(list: HTMLUListElement) {
  if (list.scrollWidth <= list.clientWidth) return null
  const step = stride(list)
  if (step <= 0) return null
  const index = Math.round(list.scrollLeft / step)
  return Math.max(0, Math.min(list.children.length - 1, index))
}

/**
 * A single, server-rendered list. Native scrolling handles touch and clips
 * off-screen rows for the same IntersectionObserver the other variants use.
 * Never duplicate a product to loop the carousel.
 */
export function ProductCarousel({
  children,
  heading,
  carouselRole,
  slides,
  previous,
  next,
}: {
  children: ReactNode
  heading: string
  carouselRole: string
  slides: Slide[]
  previous: string
  next: string
}) {
  const id = useId()
  const track = useRef<HTMLUListElement>(null)
  // null means every product fits. The server and no-script view start with
  // all links reachable, independent of any viewport or device detection.
  const [active, setActive] = useState<number | null>(null)
  const current = active ?? 0

  useEffect(() => {
    const list = track.current
    if (!list) return
    const sync = () => setActive(activeSlide(list))
    sync()
    const observer = new ResizeObserver(sync)
    observer.observe(list)
    return () => observer.disconnect()
  }, [])

  useEffect(() => {
    const list = track.current
    if (!list) return
    for (const [i, child] of Array.from(list.children).entries()) {
      if (child instanceof HTMLElement)
        child.inert = active !== null && i !== active
    }
  }, [active, slides])

  function show(index: number) {
    const list = track.current
    if (!list) return
    const slide = (index + slides.length) % slides.length
    // Only scroll the track. scrollIntoView can scroll the article as well.
    list.scrollLeft = slide * stride(list)
    setActive(slide)
  }

  function handleKey(event: KeyboardEvent<HTMLDivElement>) {
    if (
      active === null ||
      event.altKey ||
      event.ctrlKey ||
      event.metaKey ||
      event.shiftKey
    )
      return
    const target = {
      ArrowLeft: current - 1,
      ArrowRight: current + 1,
      Home: 0,
      End: slides.length - 1,
    }[event.key]
    if (target === undefined) return
    event.preventDefault()
    const list = track.current
    if (list?.contains(document.activeElement))
      list.focus({ preventScroll: true })
    show(target)
  }

  return (
    <div
      role={active === null ? undefined : 'group'}
      aria-label={active === null ? undefined : heading}
      aria-roledescription={active === null ? undefined : carouselRole}
      onKeyDown={handleKey}
    >
      <ul
        ref={track}
        role="list"
        id={id}
        tabIndex={active === null ? undefined : 0}
        aria-label={heading}
        className="recommendation__track"
        onScroll={({ currentTarget: list }) => setActive(activeSlide(list))}
      >
        {children}
      </ul>
      <div className="recommendation__controls">
        <div className="recommendation__thumbs">
          {slides.map((slide, index) => (
            <button
              key={slide.id}
              type="button"
              aria-controls={id}
              aria-label={slide.label}
              aria-current={current === index || undefined}
              onClick={() => show(index)}
            >
              {slide.image ? (
                <Image src={slide.image} width={48} height={48} alt="" />
              ) : (
                index + 1
              )}
            </button>
          ))}
        </div>
        <div className="recommendation__steps">
          <button
            type="button"
            aria-controls={id}
            aria-label={previous}
            onClick={() => show(current - 1)}
          >
            <Chevron back />
          </button>
          <span role="status" aria-atomic="true">
            <span className="visually-hidden">
              {slides[current].announcement}
            </span>
            <span aria-hidden="true">
              {current + 1} / {slides.length}
            </span>
          </span>
          <button
            type="button"
            aria-controls={id}
            aria-label={next}
            onClick={() => show(current + 1)}
          >
            <Chevron />
          </button>
        </div>
      </div>
    </div>
  )
}

function Chevron({ back = false }: { back?: boolean }) {
  return (
    <svg
      aria-hidden="true"
      width="20"
      height="20"
      viewBox="0 0 20 20"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.5"
    >
      <path d={back ? 'M12.5 4 6.5 10l6 6' : 'M7.5 4l6 6-6 6'} />
    </svg>
  )
}
