// @vitest-environment happy-dom
import { act } from 'react'
import { createRoot } from 'react-dom/client'
import { afterEach, expect, it, vi } from 'vitest'
import { LivePreviewListener } from '@/app/(frontend)/components/live-preview-listener'

const refresh = vi.hoisted(() => vi.fn())
vi.mock('next/navigation', () => ({ useRouter: () => ({ refresh }) }))

afterEach(() => {
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
  vi.unstubAllEnvs()
})

it('sends readiness to the editor origin and accepts save events only there', async () => {
  const publicOrigin = 'https://publication.example.test'
  vi.stubEnv('NEXT_PUBLIC_SITE_URL', publicOrigin)
  vi.stubGlobal('IS_REACT_ACT_ENVIRONMENT', true)
  const send = vi.spyOn(window, 'postMessage').mockImplementation(() => {})
  const root = createRoot(document.createElement('div'))
  const saved = (origin: string) =>
    window.dispatchEvent(
      new MessageEvent('message', {
        origin,
        data: { type: 'payload-document-event' },
      }),
    )
  try {
    await act(async () => root.render(<LivePreviewListener />))
    expect(send).toHaveBeenCalledWith(
      { type: 'payload-live-preview', ready: true },
      window.location.origin,
    )
    // The listener refreshes once on mount.
    refresh.mockClear()
    saved(publicOrigin)
    saved('https://other.example.test')
    expect(refresh).not.toHaveBeenCalled()
    saved(window.location.origin)
    expect(refresh).toHaveBeenCalledTimes(1)
  } finally {
    await act(async () => root.unmount())
  }
})
