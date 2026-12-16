import assert from 'node:assert/strict'
import test from 'node:test'
import { createProjectStore } from '../src/project.ts'
import {
  decodePreferences,
  defaultPreferences,
  resolveAppearance,
} from '../src/preferences.ts'

test('System follows the OS and a cosmetic preview cannot become an appearance', () => {
  for (const scheme of ['dark', 'light', null, undefined, 'unknown']) {
    assert.equal(
      resolveAppearance('system', scheme),
      scheme === 'dark' ? 'dark' : 'light',
    )
    for (const appearance of ['light', 'dark', 'pastel']) {
      assert.equal(resolveAppearance(appearance, scheme), appearance)
    }
  }
  assert.equal(
    decodePreferences('{"appearance":"dusk"}', null).appearance,
    'system',
  )
  assert.equal(decodePreferences(null, 'dark').appearance, 'dark')
})

test('appearance and brush choices survive reopening without changing any project bytes', async () => {
  const old = JSON.stringify({
    version: 1,
    strokes: [
      { color: '#D05176', size: 7, opacity: 0.37, points: [{ x: 34, y: 180 }] },
    ],
    starterColors: true,
    updatedAt: 123,
  })
  const disk = new Map([['dapple.project.bakery-nap', old]])
  const storage = {
    async getItem(key) {
      return disk.get(key) ?? null
    },
    async setItem(key, value) {
      disk.set(key, value)
    },
  }
  for (const appearance of ['pastel', 'dark', 'light', 'system']) {
    const settings = {
      ...defaultPreferences,
      appearance,
      brush: 'Pastel',
      insideLines: true,
      pressure: false,
      recent: ['#D05176'],
      brushes: {
        ...defaultPreferences.brushes,
        Pastel: { size: 33, opacity: 0.44 },
      },
    }
    await createProjectStore(storage).savePreferences(settings)
    const restart = createProjectStore(storage)
    const { raw, legacy } = await restart.loadPreferences()
    assert.deepEqual(decodePreferences(raw, legacy), settings)
    const page = (await restart.load(['bakery-nap']))['bakery-nap']
    assert.deepEqual(page.strokes, JSON.parse(old).strokes)
    assert.equal(disk.get('dapple.project.bakery-nap'), old)
  }
})
