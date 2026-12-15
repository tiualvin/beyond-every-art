import assert from 'node:assert/strict'
import test from 'node:test'
import { continuePage, galleryPages, isStarted } from '../src/catalog.ts'
import { createProjectStore } from '../src/project.ts'
import { colorHex, hexColor } from '../src/colors.ts'
import {
  decodePreferences,
  defaultPreferences,
  palettes,
  withRecent,
} from '../src/preferences.ts'

const pages = [
  {
    id: 'flowers',
    title: 'Anemones',
    category: 'Botanicals',
    keywords: ['pink'],
    description: 'A striped vase.',
  },
  {
    id: 'cat',
    title: 'Bakery Nap',
    category: 'Animals',
    collection: 'Little Companions',
    keywords: ['cozy'],
    description: 'A sleeping cat.',
  },
  {
    id: 'window',
    title: 'Window Seat',
    category: 'Cozy',
    collection: 'The Artist’s Table',
    keywords: ['books'],
    description: 'An arched window.',
  },
]

test('Continue and the Studio filters follow edits and completion, including an older drawing', () => {
  const projects = {
    flowers: { strokes: [{}], updatedAt: 10, finished: false },
    cat: { strokes: [{}], starterColors: true, updatedAt: 4, finished: false },
    window: { strokes: [], updatedAt: 20, finished: false },
  }
  function ids(tab, filter, sort = 'Recent', query = '') {
    return galleryPages(
      pages,
      projects,
      ['window', 'cat', 'flowers'],
      tab,
      filter,
      sort,
      query,
    ).map((page) => page.id)
  }
  assert.equal(continuePage(pages, projects).id, 'flowers')
  assert.deepEqual(ids('Studio', 'In progress'), ['flowers', 'cat'])
  projects.flowers.finished = true
  assert.equal(continuePage(pages, projects).id, 'cat')
  assert.deepEqual(ids('Studio', 'In progress'), ['cat'])
  assert.deepEqual(ids('Studio', 'Finished'), ['flowers'])
  assert.deepEqual(ids('Studio', 'Collections', 'Oldest'), ['cat', 'flowers'])
  assert.deepEqual(ids('Favorites', 'Unstarted'), ['window'])
  assert.deepEqual(ids('Favorites', 'In progress'), ['cat'])
  assert.deepEqual(ids('Favorites', 'All pages'), ['window', 'cat', 'flowers'])
  assert.deepEqual(ids('Favorites', 'All pages', 'A–Z'), [
    'flowers',
    'cat',
    'window',
  ])
  assert.deepEqual(ids('Library', 'All', 'Recent', "artist's book"), ['window'])
  assert.deepEqual(ids('Library', 'Cozy', 'Recent', 'cat bakery'), ['cat'])
  assert.deepEqual(ids('Library', 'Animals', 'Recent', 'striped'), [])
  projects.cat.finished = true
  assert.equal(continuePage(pages, projects), undefined)
})

test('starter colors alone never produce a false Continue or a saved drawing', async () => {
  const catalog = [
    { ...pages[1], id: 'bakery-nap' },
    { ...pages[0], id: 'pond-pals' },
    pages[2],
  ]
  const store = createProjectStore({
    async getItem() {
      return null
    },
  })
  const projects = await store.load(catalog.map((p) => p.id))
  const bakery = projects['bakery-nap']
  assert.equal(bakery.starterColors, true)
  assert.equal(isStarted(bakery), false)
  assert.equal(continuePage(catalog, projects), undefined)
  assert.deepEqual(
    galleryPages(catalog, projects, [], 'Studio', 'In progress', 'Recent', ''),
    [],
  )
  bakery.strokes = [{}]
  assert.equal(continuePage(catalog, projects)?.title, 'Bakery Nap')
  projects['pond-pals'].strokes = [{}]
  projects['pond-pals'].updatedAt = 100
  assert.equal(continuePage(catalog, projects)?.id, 'pond-pals')
  projects['pond-pals'].finished = true
  assert.equal(continuePage(catalog, projects)?.id, 'bakery-nap')
  bakery.strokes = []
  assert.equal(continuePage(catalog, projects), undefined)
  // A previously finished starter remains in Studio, even without extra ink.
  bakery.finished = true
  assert.equal(isStarted(bakery), true)
})

test('system appearance, empty favorites and a disabled setting survive preference loading', () => {
  assert.equal(decodePreferences(null, 'dark').appearance, 'dark')
  assert.deepEqual(decodePreferences('{', null), defaultPreferences)
  const saved = decodePreferences(
    JSON.stringify({
      appearance: 'system',
      haptics: false,
      favorites: [],
      recent: [null, '#ABCDEF', 'I'],
      palette: 'missing',
    }),
    'dark',
  )
  assert.equal(saved.appearance, 'system')
  assert.equal(saved.haptics, false)
  assert.equal(saved.palette, 'Sunday Morning')
  assert.deepEqual(saved.favorites, [])
  assert.deepEqual(saved.recent, ['#ABCDEF'])
})

test('palette hex codes match the wheel and recent colors are unique and bounded', () => {
  let recent = []
  for (const palette of palettes) {
    for (const hex of palette.colors) {
      assert.equal(colorHex(hexColor(hex)), hex)
      recent = withRecent(recent, hex)
    }
  }
  assert.equal(recent.length, 7)
  const next = withRecent(recent, recent[3])
  assert.equal(next[0], recent[3])
  assert.equal(new Set(next).size, 7)
  assert.equal(colorHex({ hue: 360, saturation: 1, brightness: 1 }), '#FF0000')
  assert.equal(colorHex({ hue: 240, saturation: 1, brightness: 0 }), '#000000')
})

test('Levels groups collections from easy to hard and respects search within a level', () => {
  const drawings = pages.map((page, i) => ({
    ...page,
    difficulty: ['Medium', 'Hard', 'Easy'][i],
  }))
  const library = (level, query = '') =>
    galleryPages(drawings, {}, [], 'Library', level, 'Recent', query, true).map(
      (page) => page.id,
    )
  assert.deepEqual(library('All levels'), ['window', 'flowers', 'cat'])
  assert.deepEqual(library('Easy', "artist's"), ['window'])
  assert.deepEqual(library('Hard', 'little companions'), ['cat'])
  assert.deepEqual(library('Easy', 'bakery'), [])
  assert.deepEqual(library('All levels', 'Medium'), ['flowers'])
})
