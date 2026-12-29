'use client'

import { RefreshRouteOnSave } from '@payloadcms/live-preview-react'
import { useRouter } from 'next/navigation'

/**
 * Re-renders the page when the admin saves the document being previewed.
 *
 * Payload posts a message from the edit view to this iframe on every save;
 * `router.refresh()` re-runs the server components, so the preview reflects the
 * same data the published page would render — relationships resolved, images
 * sized — rather than a second client-side approximation of it.
 *
 * The iframe URL is relative to the CMS. Use that exact origin for both the
 * readiness handshake and incoming save messages. The public canonical host
 * can be different and cannot tell an editor's preview to refresh.
 */
export function LivePreviewListener() {
  const router = useRouter()
  if (typeof window === 'undefined') return null
  return (
    <RefreshRouteOnSave
      refresh={() => router.refresh()}
      serverURL={window.location.origin}
    />
  )
}
