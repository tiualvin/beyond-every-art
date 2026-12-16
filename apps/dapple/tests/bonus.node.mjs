import test from 'node:test'
import assert from 'node:assert/strict'
import { artworks } from '../src/artwork.ts'
import { bonusArtwork } from '../src/bonusArtwork.ts'
import { availablePages, createBonusTest } from '../src/bonus.ts'
import { continuePage, galleryPages } from '../src/catalog.ts'
import { dailyPages } from '../src/daily.ts'

function disk() {
  const saved = new Map()
  return {
    saved,
    async getItem(key) {
      return saved.get(key) ?? null
    },
    async setItem(key, value) {
      saved.set(key, value)
    },
  }
}

test('disabled by default, with no way through search, Studio, Continue, favorites or daily', async () => {
  const test = createBonusTest(disk(), false)
  const id = bonusArtwork.id
  const projects = Object.fromEntries(
    artworks.map((p) => [p.id, { strokes: [] }]),
  )
  projects[id] = { strokes: [{}], updatedAt: 12345 }
  assert.equal(await test.load(), 'hidden')
  assert.equal(test.start(), null)
  assert.ok(!dailyPages.includes(id))
  for (const access of ['locked', 'unavailable', 'hidden']) {
    const pages = availablePages(artworks, bonusArtwork, access)
    assert.equal(pages.length, 12)
    assert.equal(continuePage(pages, projects), undefined)
    for (const [tab, filter] of [
      ['Library', 'All'],
      ['Favorites', 'All pages'],
      ['Studio', 'In progress'],
    ]) {
      assert.deepEqual(
        galleryPages(pages, projects, [id], tab, filter, 'Recent', 'moonrise'),
        [],
      )
    }
  }
  const unlocked = availablePages(artworks, bonusArtwork, 'earned')
  assert.equal(continuePage(unlocked, projects), bonusArtwork)
})

test('skip, error, unknown events, duplicate completion and late callbacks cannot award access', async () => {
  const storage = disk()
  const test = createBonusTest(storage, true)
  assert.equal(test.start(), null)
  assert.equal(await test.load(), 'locked')
  for (const [event, result] of [
    ['skip', 'skipped'],
    ['error', 'error'],
    ['other', 'error'],
  ]) {
    const finish = test.start()
    assert.equal(test.start(), null)
    assert.equal(await finish(event), result)
    const next = test.start()
    assert.equal(await finish('complete'), 'ignored')
    assert.equal(await next('skip'), 'skipped')
    assert.equal(await test.load(), 'locked')
    assert.equal(storage.saved.size, 0)
  }
})

test('only a completed, persisted test unlocks, including on a new launch with the flag off', async () => {
  const storage = disk()
  const test = createBonusTest(storage, true)
  await test.load()
  const finish = test.start()
  const award = finish('complete')
  assert.equal(test.start(), null)
  assert.equal(await finish('complete'), 'ignored')
  assert.equal(await award, 'earned')
  assert.equal(test.start(), null)
  assert.equal(storage.saved.size, 1)
  for (const enabled of [true, false]) {
    const restart = createBonusTest(storage, enabled)
    assert.equal(await restart.load(), 'earned')
    assert.equal(restart.start(), null)
  }
})

test('a storage failure grants nothing and a subsequent attempt can succeed', async () => {
  const storage = disk()
  const read = storage.getItem,
    write = storage.setItem
  storage.getItem = async () => {
    throw new Error('read')
  }
  const test = createBonusTest(storage, true)
  assert.equal(await test.load(), 'unavailable')
  assert.equal(test.start(), null)
  storage.getItem = read
  storage.setItem = async () => {
    throw new Error('write')
  }
  assert.equal(await test.load(), 'locked')
  assert.equal(await test.start()('complete'), 'writeFailed')
  assert.equal(await createBonusTest(storage, true).load(), 'locked')
  storage.setItem = write
  assert.equal(await test.start()('complete'), 'earned')
})
