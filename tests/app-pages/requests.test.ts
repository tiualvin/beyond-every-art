import { expect, it, vi } from 'vitest'
import { sendRequest } from '../../app/(products)/actions'

const create = vi.fn()
vi.mock('@/lib/payload', () => ({ getPayloadClient: async () => ({ create }) }))
vi.mock('next/navigation', () => ({ redirect: (target: string) => target }))
vi.mock('next/headers', () => ({ headers: async () => new Headers() }))

it('bounds attempts, reports storage failure and acknowledges only a successful write', async () => {
  const form = new FormData()
  form.set('topic', 'Privacy or deletion')
  form.set('email', 'test@example.org')
  form.set('message', 'Remove my earlier request.')
  const send = () => sendRequest('gleam', form)
  expect(await sendRequest('unknown', form)).toBe(
    '/gleam/support/?request=invalid#contact',
  )
  form.set('website', 'bot')
  expect(await send()).toBe('/gleam/support/?request=invalid#contact')
  expect(create).not.toHaveBeenCalled()
  form.delete('website')
  create.mockRejectedValueOnce(new Error('database unavailable'))
  expect(await send()).toBe('/gleam/support/?request=error#contact')
  for (let i = 0; i < 3; i++)
    expect(await send()).toBe('/gleam/support/?request=sent#contact')
  expect(await send()).toBe('/gleam/support/?request=limited#contact')
  expect(create).toHaveBeenCalledTimes(4)
  expect(create).toHaveBeenLastCalledWith({
    collection: 'app-requests',
    overrideAccess: true,
    data: { app: 'gleam', ...Object.fromEntries(form) },
  })
})
