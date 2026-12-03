import { PassThrough } from 'node:stream'
import { describe, expect, it, vi } from 'vitest'

import { createRecoveryPrompt, recoverAdmin } from '../../scripts/recover-admin'

const admin = { id: 17, email: 'admin@example.test', role: 'admin' }
const password = ' synthetic-password '

function setup() {
  const payload = {
    find: vi.fn().mockResolvedValue({ docs: [admin] }),
    update: vi.fn().mockResolvedValue(admin),
    unlock: vi.fn().mockResolvedValue(true),
    db: {
      beginTransaction: vi.fn().mockResolvedValue('recovery-transaction'),
      commitTransaction: vi.fn(),
      rollbackTransaction: vi.fn(),
    },
  }
  const ask = vi
    .fn()
    .mockResolvedValueOnce(' ADMIN@example.test ')
    .mockResolvedValueOnce('yes')
    .mockResolvedValue(password)
  return {
    payload,
    ask,
    run: () => recoverAdmin(payload, ask),
  }
}

describe('administrator recovery', () => {
  it('confirms the exact account and updates only its password before unlocking it', async () => {
    const { ask, payload, run } = setup()
    await run()

    expect(payload.find).toHaveBeenNthCalledWith(
      1,
      expect.objectContaining({ where: { email: { equals: admin.email } } }),
    )
    expect(ask).toHaveBeenCalledTimes(4)
    expect(ask).toHaveBeenNthCalledWith(2, expect.stringContaining(admin.email))
    expect(ask).toHaveBeenNthCalledWith(3, expect.any(String), { hidden: true })
    expect(ask).toHaveBeenNthCalledWith(4, expect.any(String), { hidden: true })
    expect(payload.update).toHaveBeenCalledExactlyOnceWith({
      collection: 'users',
      id: admin.id,
      data: { password },
      overrideAccess: true,
      req: { transactionID: 'recovery-transaction' },
    })
    expect(payload.unlock).toHaveBeenCalledExactlyOnceWith({
      collection: 'users',
      data: { email: admin.email },
      overrideAccess: true,
      req: { transactionID: 'recovery-transaction' },
    })
    expect(payload.update).toHaveBeenCalledBefore(payload.unlock)
    expect(payload.unlock).toHaveBeenCalledBefore(payload.db.commitTransaction)
    expect(payload.db.rollbackTransaction).not.toHaveBeenCalled()
  })

  it.each([
    { docs: [], error: 'No Payload user' },
    { docs: [{ ...admin, role: 'editor' }], error: 'not an administrator' },
    { docs: [{ ...admin, role: 'author' }], error: 'not an administrator' },
  ])(
    'refuses an ineligible user before confirmation ($error)',
    async ({ docs, error }) => {
      const { ask, payload, run } = setup()
      payload.find.mockResolvedValueOnce({ docs })

      await expect(run()).rejects.toThrow(error)
      expect(ask).toHaveBeenCalledTimes(1)
      expect(payload.db.beginTransaction).not.toHaveBeenCalled()
      expect(payload.update).not.toHaveBeenCalled()
      expect(payload.unlock).not.toHaveBeenCalled()
    },
  )

  it.each([
    { answers: ['no'], error: 'cancelled', prompts: 2 },
    { answers: ['yes', ' ', ' '], error: 'blank', prompts: 4 },
    {
      answers: ['yes', password, 'different'],
      error: 'did not match',
      prompts: 4,
    },
  ])(
    'makes no writes when input is rejected ($error)',
    async ({ answers, error, prompts }) => {
      const { ask, payload, run } = setup()
      ask.mockReset().mockResolvedValueOnce(admin.email)
      for (const answer of answers) ask.mockResolvedValueOnce(answer)

      await expect(run()).rejects.toThrow(error)
      expect(ask).toHaveBeenCalledTimes(prompts)
      expect(payload.db.beginTransaction).not.toHaveBeenCalled()
      expect(payload.update).not.toHaveBeenCalled()
      expect(payload.unlock).not.toHaveBeenCalled()
    },
  )

  it.each([
    { change: 'deleted', docs: [] },
    { change: 'demoted', docs: [{ ...admin, role: 'editor' }] },
    { change: 'replaced', docs: [{ ...admin, id: 18 }] },
  ])('refuses an account $change during the prompts', async ({ docs }) => {
    const { payload, run } = setup()
    payload.find
      .mockResolvedValueOnce({ docs: [admin] })
      .mockResolvedValueOnce({ docs })

    await expect(run()).rejects.toThrow('selected administrator changed')
    expect(payload.update).not.toHaveBeenCalled()
    expect(payload.unlock).not.toHaveBeenCalled()
    expect(payload.db.rollbackTransaction).toHaveBeenCalledWith(
      'recovery-transaction',
    )
    expect(payload.db.commitTransaction).not.toHaveBeenCalled()
  })

  it('skips unlock if the password update fails', async () => {
    const { payload, run } = setup()
    payload.update.mockRejectedValueOnce(new Error('update failed'))

    await expect(run()).rejects.toThrow('update failed')
    expect(payload.unlock).not.toHaveBeenCalled()
    expect(payload.db.rollbackTransaction).toHaveBeenCalledWith(
      'recovery-transaction',
    )
    expect(payload.db.commitTransaction).not.toHaveBeenCalled()
  })

  it('rolls back the password update when unlock fails', async () => {
    const { payload, run } = setup()
    payload.unlock.mockResolvedValueOnce(false)

    await expect(run()).rejects.toThrow('did not confirm the unlock')
    expect(payload.db.rollbackTransaction).toHaveBeenCalledWith(
      'recovery-transaction',
    )
    expect(payload.db.commitTransaction).not.toHaveBeenCalled()
  })
})

function terminal() {
  const input = Object.assign(new PassThrough(), {
    isTTY: true,
    setRawMode: vi.fn(),
  })
  const output = Object.assign(new PassThrough(), { isTTY: true })
  let transcript = ''
  output.on('data', (chunk) => {
    transcript += chunk.toString()
  })
  return { input, output, transcript: () => transcript }
}

describe('recovery terminal', () => {
  it('refuses piped input or output', () => {
    const { input, output } = terminal()
    expect(() => createRecoveryPrompt(new PassThrough(), output)).toThrow(
      'interactive terminal',
    )
    expect(() => createRecoveryPrompt(input, new PassThrough())).toThrow(
      'interactive terminal',
    )
  })

  it('hides passwords while accepting exact input, and does not put it in readline history', async () => {
    const { input, output, transcript } = terminal()
    const prompt = createRecoveryPrompt(input, output)
    try {
      for (const label of ['New password: ', 'Repeat password: ']) {
        const pending = prompt.ask(label, { hidden: true })
        input.write(password + '\r')
        await expect(pending).resolves.toBe(password)
        expect(transcript()).toContain(label)
      }
      const visible = prompt.ask('Visible prompt: ')
      input.write('\x1b[A\r')
      await expect(visible).resolves.toBe('')
      expect(transcript()).not.toContain(password.trim())
    } finally {
      prompt.close()
    }
    expect(input.setRawMode).toHaveBeenLastCalledWith(false)
  })

  it.each(['\x03', '\x04'])(
    'restores terminal mode on interrupt or EOF',
    async (key) => {
      const { input, output } = terminal()
      const prompt = createRecoveryPrompt(input, output)
      const pending = prompt.ask('Password: ', { hidden: true })
      input.write(key)
      await expect(pending).rejects.toThrow('Recovery cancelled')
      expect(input.setRawMode).toHaveBeenLastCalledWith(false)
    },
  )

  it('also hides input pasted after the confirmation line', async () => {
    const { input, output, transcript } = terminal()
    const prompt = createRecoveryPrompt(input, output)
    try {
      const pending = prompt.ask('Confirm recovery: ')
      input.write('yes\r' + password + '\r')
      await expect(pending).resolves.toBe('yes')
      expect(transcript()).not.toContain(password.trim())
    } finally {
      prompt.close()
    }
  })
})
