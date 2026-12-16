import type { Artwork } from './artwork'

type Storage = {
  getItem: (key: string) => Promise<string | null>
  setItem: (key: string, value: string) => Promise<void>
}

export type Access = 'hidden' | 'locked' | 'earned' | 'unavailable'
export type TestOutcome = 'complete' | 'skip' | 'error'
type Result = 'earned' | 'skipped' | 'error' | 'ignored' | 'writeFailed'

// Test-only storage. Never treat a local mock receipt as a store purchase.
const testKey = 'dapple.reward-test.moonrise-cove.v1'

export function availablePages(
  free: readonly Artwork[],
  bonus: Artwork,
  access: Access,
) {
  return access === 'earned' ? [...free, bonus] : free
}

// The test controls supply provider events. A session accepts only its first
// terminal event. Dismissal, hardware Back and backgrounding all send skip.
export function createBonusTest(storage: Storage, enabled: boolean) {
  let access: Access = 'hidden'
  let active = false
  return {
    async load(): Promise<Access> {
      try {
        const saved = await storage.getItem(testKey)
        access = saved === 'earned' ? 'earned' : enabled ? 'locked' : 'hidden'
      } catch {
        // Optional content must not prevent opening a free page or a save.
        access = enabled ? 'unavailable' : 'hidden'
      }
      return access
    },

    start() {
      if (!enabled || access !== 'locked' || active) return null
      active = true
      let settled = false
      return async (event: TestOutcome): Promise<Result> => {
        if (settled) return 'ignored'
        settled = true
        try {
          if (event === 'skip') return 'skipped'
          if (event !== 'complete') return 'error'
          await storage.setItem(testKey, 'earned')
          access = 'earned'
          return 'earned'
        } catch {
          return 'writeFailed'
        } finally {
          active = false
        }
      }
    },
  }
}

export type BonusTest = ReturnType<typeof createBonusTest>
