import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import CanvasKitInit from 'canvaskit-wasm'
import { artworks } from '../src/artwork.ts'
import { bonusArtwork } from '../src/bonusArtwork.ts'
import { difficulties, galleryPages } from '../src/catalog.ts'
import { regionAt } from '../src/regions.ts'
import { decodePreferences } from '../src/preferences.ts'
import { createProjectStore } from '../src/project.ts'
import { paperPoint } from '../src/paper.ts'

const sk = await CanvasKitInit()
const load = (id) =>
  JSON.parse(
    readFileSync(new URL('../assets/regions/' + id + '.json', import.meta.url)),
  )

test('all drawings belong to a difficulty collection with consistent ordering', () => {
  const all = galleryPages(
    artworks,
    {},
    [],
    'Library',
    'All levels',
    'Recent',
    '',
    true,
  )
  assert.equal(all.length, artworks.length)
  assert.ok(all.every((page) => difficulties.includes(page.difficulty)))
  assert.deepEqual(
    all,
    difficulties.flatMap((level) => {
      const pages = galleryPages(
        artworks,
        {},
        [],
        'Library',
        level,
        'Recent',
        '',
        true,
      )
      assert.ok(pages.length > 0)
      return pages
    }),
  )
})

test('all line art and illustrated guides consist of valid Skia paths with bounds in paper space', () => {
  for (const page of [...artworks, bonusArtwork]) {
    const regions = load(page.id)
    assert.ok(regions.length > 0, page.id)
    for (const [x, y, r, b, contour] of regions) {
      assert.ok(
        0 <= x &&
          x < r &&
          r <= 360 &&
          0 <= y &&
          y < b &&
          b <= (page.paperHeight ?? 440),
        page.id,
      )
      const path = sk.Path.MakeFromSVGString(contour)
      assert.ok(path, page.id)
      assert.deepEqual(
        Array.from(path.getBounds()),
        Array.from(new Float32Array([x, y, r, b])),
        page.id,
      )
      path.delete()
    }
  }
})

function onPage(id, check) {
  const rows = load(id)
  const paths = new Map(
    rows.map((row) => [row, sk.Path.MakeFromSVGString(row[4])]),
  )
  const contains = (row, x, y) => paths.get(row).contains(x, y)
  const find = (x, y) => paths.get(regionAt(rows, { x, y }, contains))
  try {
    check(find)
  } finally {
    for (const path of paths.values()) path.delete()
  }
}

test('clip follows the start point across zoom and rotation, protects holes and ignores printed ink', () => {
  onPage('garden-anemones', (find) => {
    const center = find(153, 111)
    const petal = find(132, 59)
    const outside = find(24, 40)
    assert.ok(center && petal && outside)
    assert.equal(center.contains(206, 111), false)
    assert.equal(petal.contains(153, 111), false)
    assert.equal(outside.contains(132, 59), false)
    assert.equal(find(151, 93), undefined)
    const pose = { x: 340, y: -40, scale: 1.7, angle: Math.PI / 2 }
    const p = paperPoint({ x: 340 - 1.7 * 111, y: 1.7 * 153 - 40 }, pose)
    assert.equal(find(p.x, p.y), center)
  })
})

test('a wide stroke cannot jump between awning stripes or between landscape layers', () => {
  onPage('bakery-nap', (find) => {
    const stripe = find(63, 36)
    assert.ok(stripe && find(106, 36))
    assert.ok(!stripe.contains(106, 36))
    assert.equal(find(0, 0), undefined)
  })
  onPage('coastal-walk', (find) => {
    assert.ok(!find(32, 120).contains(32, 245))
    assert.ok(!find(205, 241).contains(240, 345))
  })
})

test('a line lock applies to the original stroke and eraser after toggling or reloading the page', async () => {
  assert.equal(decodePreferences(null, null).insideLines, false)
  assert.equal(
    decodePreferences('{"insideLines":true}', null).insideLines,
    true,
  )
  assert.equal(
    decodePreferences('{"insideLines":"true"}', null).insideLines,
    false,
  )
  let raw
  const store = createProjectStore({
    async getItem() {
      return raw
    },
    async setItem(k, v) {
      raw = v
    },
  })
  const base = {
    brush: 'Wash',
    color: '#ABC123',
    size: 32,
    opacity: 0.64,
    points: [
      { x: 153, y: 111 },
      { x: 220, y: 111 },
    ],
  }
  const strokes = [
    { ...base, insideLines: true },
    { ...base, insideLines: false },
    { ...base, erase: true, brush: 'Ink', insideLines: true },
  ]
  await store.save('flower', {
    strokes: [...strokes, { ...base, insideLines: 1 }],
  })
  assert.deepEqual((await store.load(['flower'])).flower.strokes, strokes)
})

test('the bonus artwork separates sky, moon, sail, water and the frame', () => {
  onPage(bonusArtwork.id, (find) => {
    const samples = [
      [115, 170],
      [200, 106],
      [204, 245],
      [289, 285],
      [25, 285],
    ]
    const regions = samples.map(([x, y]) => find(x, y))
    assert.ok(regions.every(Boolean))
    assert.equal(new Set(regions).size, samples.length)
  })
})
