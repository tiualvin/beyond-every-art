'use server'

import { redirect } from 'next/navigation'
import { headers } from 'next/headers'
import { getPayloadClient } from '@/lib/payload'
import { readRequest, pathFor } from '@/lib/app-pages/content'
import { gleam } from '@/lib/app-pages/gleam'
import { clientKey, FixedWindowRateLimiter } from '@/lib/security/rate-limit'

const limiter = new FixedWindowRateLimiter(6, 60 * 60_000)
type Result = 'sent' | 'invalid' | 'limited' | 'error'
async function save(app: string, form: FormData): Promise<Result> {
  if (!limiter.check(clientKey(await headers())).allowed) return 'limited'
  const request = readRequest(form)
  if (app !== gleam.slug || !request) return 'invalid'
  try {
    const payload = await getPayloadClient()
    await payload.create({
      collection: 'app-requests',
      overrideAccess: true,
      data: { app, ...request },
    })
    return 'sent'
  } catch {
    return 'error'
  }
}

export async function sendRequest(app: string, form: FormData): Promise<void> {
  const result = await save(app, form)
  return redirect(pathFor(gleam, 'support') + '?request=' + result + '#contact')
}
