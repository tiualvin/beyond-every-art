import assert from 'node:assert/strict'
import test from 'node:test'

import { createProjectStore } from '../src/project.ts'

const stroke = {
  color: '#C07956',
  size: 9,
  opacity: 0.6,
  points: [{ x: 21, y: 42, pressure: 0.8 }],
}
const empty = {
  strokes: [],
  updatedAt: 0,
  finished: false,
  starterColors: false,
}
const project = { ...empty, updatedAt: 123456, strokes: [stroke] }

test('loads each project independently and retains valid strokes in a damaged document', async () => {
  const store = createProjectStore({
    async getItem(key) {
      if (key.endsWith('.damaged')) return '{'
      if (key.endsWith('.unknown')) {
        return JSON.stringify({ version: 4, strokes: [stroke] })
      }
      if (key.endsWith('.flowers')) {
        return JSON.stringify({
          version: 1,
          strokes: [null, stroke, { ...stroke, points: [] }],
        })
      }
      return null
    },
    async setItem() {},
  })

  assert.deepEqual(
    await store.load(['flowers', 'damaged', 'unknown', 'missing']),
    {
      flowers: { ...empty, updatedAt: 5, strokes: [stroke] },
      damaged: empty,
      unknown: empty,
      missing: empty,
    },
  )
})

test('queues snapshots for the same artwork and reads between consecutive writes', async () => {
  const data = new Map()
  const firstGate = Promise.withResolvers()
  let writeCount = 0
  const store = createProjectStore({
    async getItem(key) {
      return data.get(key) ?? null
    },
    async setItem(key, value) {
      if (key.endsWith('.flowers') && ++writeCount === 1)
        await firstGate.promise
      data.set(key, value)
    },
  })
  const working = [{ ...stroke, points: [{ ...stroke.points[0] }] }]
  const firstWrite = store.save('flowers', { ...project, strokes: working })
  const reading = store.load(['flowers'])
  working[0].points[0].x = 55
  const secondWrite = store.save('flowers', { ...project, strokes: working })
  await store.save('birds', project)
  assert.equal(writeCount, 1)

  firstGate.resolve()
  await Promise.all([firstWrite, secondWrite])
  assert.deepEqual(await reading, { flowers: project })
  assert.deepEqual(await store.load(['flowers', 'birds']), {
    flowers: { ...project, strokes: working },
    birds: project,
  })
})

test('propagates read and write failures without blocking subsequent operations', async () => {
  let data = null
  let readFailed = false
  let writeFailed = false
  const store = createProjectStore({
    async getItem() {
      if (!readFailed) {
        readFailed = true
        throw new Error('Unable to read storage')
      }
      return data
    },
    async setItem(_key, value) {
      if (!writeFailed) {
        writeFailed = true
        throw new Error('Storage is full')
      }
      data = value
    },
  })

  await assert.rejects(store.load(['flowers']), /Unable to read storage/)
  const failed = store.save('flowers', empty)
  const recovered = store.save('flowers', project)
  await assert.rejects(failed, /Storage is full/)
  await recovered
  assert.deepEqual(await store.load(['flowers']), { flowers: project })
})

test('hiding starter colors persists even without strokes, and eraser marks and completion survive reopening', async () => {
  const data = new Map()
  const store = createProjectStore({
    async getItem(key) {
      return data.get(key) ?? null
    },
    async setItem(key, value) {
      data.set(key, value)
    },
  })
  const id = 'bakery-nap'
  assert.equal((await store.load([id]))[id].starterColors, true)
  await store.save(id, empty)
  assert.deepEqual((await store.load([id]))[id], empty)
  const edited = {
    ...project,
    starterColors: true,
    finished: true,
    strokes: [stroke, { ...stroke, erase: true }],
  }
  await store.save(id, edited)
  assert.deepEqual((await store.load([id]))[id], edited)
})
