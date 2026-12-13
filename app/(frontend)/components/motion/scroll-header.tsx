'use client'

import { useEffect, useRef, useState } from 'react'

export function ScrollHeader({ children }: { children: React.ReactNode }) {
  const [mode, setMode] = useState<'static' | 'hidden' | 'visible'>('static')
  const headerRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    const header = headerRef.current
    if (!header) return
    const root = document.documentElement
    // The mobile menu and search drawer are portalled outside the header.
    const measure = () => {
      root.style.setProperty('--masthead-h', header.offsetHeight + 'px')
    }
    measure()
    const observer = new ResizeObserver(measure)
    observer.observe(header)
    // A small correction while reading should not bring the masthead back.
    // Measure from the last turning point so gentle swipes still count.
    let lastY = window.scrollY
    let travel = 0
    const onScroll = () => {
      const y = Math.max(0, window.scrollY)
      const delta = y - lastY
      lastY = y
      if (y < Math.max(80, header.offsetHeight)) {
        travel = 0
        setMode('static')
        return
      }
      travel = travel * delta < 0 ? delta : travel + delta
      if (travel >= 12) setMode('hidden')
      if (travel <= -32) setMode('visible')
    }

    window.addEventListener('scroll', onScroll, { passive: true })
    return () => {
      observer.disconnect()
      root.style.removeProperty('--masthead-h')
      window.removeEventListener('scroll', onScroll)
    }
  }, [])

  const isFixed = mode !== 'static'
  const isHidden = mode === 'hidden'

  return (
    <>
      <div
        ref={headerRef}
        className={[
          isFixed ? 'site-header--fixed' : '',
          isHidden ? 'site-header--hidden' : '',
        ]
          .filter(Boolean)
          .join(' ')}
      >
        {children}
      </div>
      {/* Reserves the height the bar gave up when it went fixed. It holds
          nothing: a second copy of the header would mount a second copy of
          every control in it, and the overlays those controls open portal to
          `document.body`, where `visibility: hidden` on this box cannot reach
          them — one click would open two subscribe modals. The height is read
          from the bar itself on the render that fixes it, while it is still in
          flow. */}
      {isFixed && (
        <div
          className="site-header__spacer"
          aria-hidden="true"
          style={{ height: 'var(--masthead-h)' }}
        />
      )}
    </>
  )
}
