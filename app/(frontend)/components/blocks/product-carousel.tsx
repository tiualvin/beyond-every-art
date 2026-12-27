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

/**
 * A single, server-rendered list. Native scrolling handles touch and clips
 * off-screen rows for the same IntersectionObserver the other variants use.
 * Never duplicate a product to loop the carousel.
 */
export function ProductCarousel({
  children,
  heading,
  slides,
  previous,
  next,
}: {
  children: ReactNode
  heading: string
  slides: Slide[]
  previous: string
  next: string
}) {
  const id = useId()
  const track = useRef<HTMLUListElement>(null)
  const [current, setCurrent] = useState(0)

  useEffect(() => {
    const list = track.current
    if (!list) return
    // Without JS every link remains reachable. Once enhanced, tabbing should
    // never carry the reader to a different slide unexpectedly.
    for (const [i, child] of Array.from(list.children).entries()) {
      if (child instanceof HTMLElement) child.inert = i !== current
    }
  }, [current, slides])

  function show(index: number) {
    const list = track.current
    if (!list) return
    const slide = (index + slides.length) % slides.length
    // Only scroll the track. scrollIntoView can scroll the article as well.
    list.scrollLeft = slide * list.clientWidth
    setCurrent(slide)
  }

  function handleKey(event: KeyboardEvent<HTMLDivElement>) {
    if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return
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
    <div role="group" aria-label={heading} onKeyDown={handleKey}>
      <ul
        ref={track}
        role="list"
        id={id}
        tabIndex={0}
        aria-label={heading}
        className="recommendation__track"
        onScroll={({ currentTarget: list }) => {
          if (!list.clientWidth) return
          const index = Math.round(list.scrollLeft / list.clientWidth)
          setCurrent(Math.max(0, Math.min(slides.length - 1, index)))
        }}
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
