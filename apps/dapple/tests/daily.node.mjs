import assert from 'node:assert/strict'
import test from 'node:test'

import { artworks } from '../src/artwork.ts'
import { dailyPages, pageForDay, untilTomorrow } from '../src/daily.ts'
import { createProjectStore } from '../src/project.ts'

test('a full cycle selects only the six bundled original pages', () => {
  const days = new Set()
  for (let offset = 0; offset < dailyPages.length; offset++) {
    const date = new Date(2028, 1, 27 + offset)
    const id = pageForDay(date)
    assert.ok(artworks.find((page) => page.id === id)?.outlines)
    assert.equal(
      pageForDay(new Date(2028, 1, 27 + offset, 23, 59, 59, 999)),
      id,
    )
    days.add(id)
  }
  assert.equal(days.size, 6)
  assert.equal(
    pageForDay(new Date(2028, 1, 27 + days.size)),
    pageForDay(new Date(2028, 1, 27)),
  )
})

test('local midnight rotates once during short and long days and across a year boundary', () => {
  const previous = process.env.TZ
  try {
    process.env.TZ = 'America/Los_Angeles'
    for (const [start, hours] of [
      [new Date(2026, 2, 8), 23],
      [new Date(2026, 10, 1), 25],
      [new Date(2026, 11, 31), 24],
    ]) {
      const atMidnight = untilTomorrow(start)
      assert.equal(atMidnight, hours * 3600000)
      const before = new Date(+start + atMidnight - 1)
      const next = new Date(+start + atMidnight)
      assert.equal(untilTomorrow(before), 1)
      assert.equal(pageForDay(start), pageForDay(before))
      assert.equal(
        pageForDay(next),
        dailyPages[
          (dailyPages.indexOf(pageForDay(start)) + 1) % dailyPages.length
        ],
      )
    }
    const instant = new Date('2026-12-31T19:00:00Z')
    const west = pageForDay(instant)
    process.env.TZ = 'Asia/Manila'
    assert.equal(pageForDay(instant), pageForDay(new Date(2027, 0, 1)))
    assert.notEqual(pageForDay(instant), west)
  } finally {
    if (previous === undefined) delete process.env.TZ
    else process.env.TZ = previous
  }
})

test('a daily mark resumes by the original project ID even after missing days', async () => {
  const storage = new Map()
  const adapter = {
    async getItem(key) {
      return storage.get(key) ?? null
    },
    async setItem(key, value) {
      storage.set(key, value)
    },
  }
  const id = pageForDay(new Date(2026, 11, 16))
  const project = {
    strokes: [
      { color: '#B38174', size: 9, opacity: 0.5, points: [{ x: 10, y: 11 }] },
    ],
    updatedAt: 900,
    finished: false,
    starterColors: false,
  }
  await createProjectStore(adapter).save(id, project)
  const later = pageForDay(new Date(2026, 11, 16 + dailyPages.length * 3))
  assert.equal(id, later)
  const pages = await createProjectStore(adapter).load(dailyPages)
  assert.deepEqual(pages[later], project)
  assert.equal(storage.size, 1)
})
