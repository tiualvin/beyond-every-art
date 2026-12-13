'use client'

import { useEffect, useRef, type ReactNode } from 'react'

export function LanguageDropdown({
  label,
  children,
}: {
  label: ReactNode
  children: ReactNode
}) {
  const disclosure = useRef<HTMLDetailsElement>(null)
  const trigger = useRef<HTMLElement>(null)

  useEffect(() => {
    function closeOutside(event: PointerEvent) {
      const picker = disclosure.current
      if (picker?.open && !picker.contains(event.target as Node)) {
        picker.open = false
      }
    }

    document.addEventListener('pointerdown', closeOutside)
    return () => document.removeEventListener('pointerdown', closeOutside)
  }, [])

  return (
    <details
      ref={disclosure}
      onBlur={(event) => {
        if (
          event.relatedTarget &&
          !event.currentTarget.contains(event.relatedTarget)
        ) {
          event.currentTarget.open = false
        }
      }}
      onKeyDown={(event) => {
        if (event.key === 'Escape' && event.currentTarget.open) {
          event.stopPropagation()
          event.currentTarget.open = false
          trigger.current?.focus()
        }
      }}
    >
      <summary ref={trigger}>{label}</summary>
      {children}
    </details>
  )
}
