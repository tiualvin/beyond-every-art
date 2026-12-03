import { createInterface } from 'node:readline'
import { Writable } from 'node:stream'
import { pathToFileURL } from 'node:url'
import type {
  AuthOperationsFromCollectionSlug,
  Config,
  Payload,
  PayloadRequest,
  SanitizedConfig,
} from 'payload'

class RecoveryError extends Error {}

type Ask = (message: string, options?: { hidden: boolean }) => Promise<string>

export function createRecoveryPrompt(
  input: NodeJS.ReadableStream & { isTTY?: boolean },
  output: NodeJS.WritableStream & { isTTY?: boolean },
) {
  if (!input.isTTY || !output.isTTY) {
    throw new RecoveryError(
      'Administrator recovery requires an interactive terminal.',
    )
  }

  let echo = false
  const display = new Writable({
    write(chunk, _encoding, callback) {
      if (echo) output.write(chunk)
      callback()
    },
  })
  const reader = createInterface({
    input,
    output: display,
    terminal: true,
    historySize: 0,
  })
  let closed = false
  reader.on('SIGINT', () => reader.close())
  reader.on('close', () => {
    closed = true
  })

  const ask: Ask = (message, options) =>
    new Promise((resolve, reject) => {
      if (closed) {
        reject(new RecoveryError('Recovery cancelled.'))
        return
      }
      const hidden = options?.hidden ?? false
      echo = !hidden
      if (hidden) output.write(message)

      const finish = () => {
        echo = false
        reader.off('close', cancel)
        if (hidden) output.write('\n')
      }
      const cancel = () => {
        finish()
        reject(new RecoveryError('Recovery cancelled.'))
      }
      reader.once('close', cancel)
      reader.question(hidden ? '' : message, (answer) => {
        // Mute synchronously so input pasted after this line cannot echo.
        finish()
        resolve(answer)
      })
    })

  return { ask, close: () => reader.close() }
}

type RecoveryPayload = Pick<Payload, 'find' | 'update' | 'unlock'> & {
  db: Pick<
    Payload['db'],
    'beginTransaction' | 'commitTransaction' | 'rollbackTransaction'
  >
}

export async function recoverAdmin(
  payload: RecoveryPayload,
  ask: Ask,
): Promise<void> {
  const email = (await ask('Existing administrator email: '))
    .trim()
    .toLowerCase()
  if (!email) throw new RecoveryError('Enter an existing administrator email.')

  const lookup = {
    collection: 'users',
    where: { email: { equals: email } },
    select: { role: true },
    limit: 1,
    depth: 0,
    overrideAccess: true,
  } as const
  const {
    docs: [admin],
  } = await payload.find(lookup)
  if (!admin) throw new RecoveryError('No Payload user matches that email.')
  if (admin.role !== 'admin')
    throw new RecoveryError('That user is not an administrator.')

  const confirmed = await ask(
    `Reset the password and unlock ${email}? Type yes to continue: `,
  )
  if (confirmed.trim().toLowerCase() !== 'yes')
    throw new RecoveryError('Recovery cancelled.')

  const password = await ask('New password (hidden): ', { hidden: true })
  const repeated = await ask('Repeat new password (hidden): ', { hidden: true })
  if (!password.trim())
    throw new RecoveryError('The new password must not be blank.')
  if (password !== repeated) throw new RecoveryError('Passwords did not match.')

  // Recheck after the prompts. PostgreSQL rejects the write if the selected
  // row changes concurrently after this transaction takes its snapshot.
  const transactionID = await payload.db.beginTransaction({
    isolationLevel: 'repeatable read',
  })
  if (!transactionID)
    throw new RecoveryError('Could not start a recovery transaction.')
  const req: Partial<PayloadRequest> = { transactionID }
  try {
    const {
      docs: [current],
    } = await payload.find({ ...lookup, req })
    if (!current || current.id !== admin.id || current.role !== 'admin') {
      throw new RecoveryError(
        'The selected administrator changed. Start recovery again.',
      )
    }
    await payload.update({
      collection: 'users',
      id: current.id,
      data: { password },
      overrideAccess: true,
      req,
    })
    const unlocked = await payload.unlock({
      collection: 'users',
      // Payload's generated unlock type requires a password, but the
      // Local API reads only the login identifier.
      data: { email } as AuthOperationsFromCollectionSlug<'users'>['unlock'],
      overrideAccess: true,
      req,
    })
    if (!unlocked)
      throw new RecoveryError(
        'Payload did not confirm the unlock. Recovery was rolled back.',
      )
    await payload.db.commitTransaction(transactionID)
  } catch (error) {
    await payload.db.rollbackTransaction(transactionID)
    throw error
  }
}

async function main() {
  const prompt = createRecoveryPrompt(process.stdin, process.stdout)
  try {
    if (!process.env.DATABASE_URI) {
      throw new RecoveryError(
        'DATABASE_URI is required for administrator recovery.',
      )
    }

    const { BasePayload } = await import('payload')
    const { default: config } = await import('@payload-config')
    // Backend errors can include query parameters. Keep this instance silent
    // and report only messages supplied by the command. Payload forwards these
    // partial logger options to Pino even though SanitizedConfig requires them all.
    const logger = { options: { level: 'silent' } } satisfies Config['logger']
    const payload = new BasePayload()
    try {
      await payload.init({
        config: {
          ...(await config),
          logger: logger as SanitizedConfig['logger'],
          telemetry: false,
        },
        disableOnInit: true,
      })
      await recoverAdmin(payload, prompt.ask)
    } finally {
      await payload.destroy()
    }
    console.log('Administrator password reset and account unlocked.')
  } finally {
    prompt.close()
  }
}

if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(process.argv[1]).href
) {
  try {
    await main()
    // The Postgres adapter leaves a client open even after destroy().
    process.exit(0)
  } catch (error) {
    console.error(
      error instanceof RecoveryError
        ? error.message
        : 'Administrator recovery failed.',
    )
    process.exit(1)
  }
}
