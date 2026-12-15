import test from 'node:test'
import assert from 'node:assert/strict'
import {
  addSample,
  diameterAt,
  force,
  makeResponse,
  markerAngle,
  markerRatio,
  nibPoint,
} from '../src/brush.ts'
import {
  brushNames,
  decodePreferences,
  defaultPreferences,
} from '../src/preferences.ts'
import { createProjectStore } from '../src/project.ts'
import { paintPlan } from '../src/paintLayer.ts'
import { brushPreview, stepSize } from '../src/brushPreview.ts'

test('all five brush samples follow their own settings, color and pressure', () => {
  assert.deepEqual(brushNames, ['Pencil', 'Ink', 'Marker', 'Pastel', 'Wash'])
  for (const [width, height] of [
    [96, 44],
    [220, 54],
    [384, 56],
  ]) {
    const traces = new Set()
    for (const brush of brushNames) {
      const settings = defaultPreferences.brushes[brush]
      const sample = (size, pressure) =>
        brushPreview(
          brush,
          '#ED8178',
          { ...settings, size },
          pressure,
          width,
          height,
        )
      const flat = sample(12, false)
      traces.add(JSON.stringify(flat.points))
      assert.equal(flat.brush, brush)
      assert.equal(flat.color, '#ED8178')
      assert.equal(flat.opacity, settings.opacity)
      assert.ok(flat.points.every((p) => p.pressure === undefined))
      const wide = sample(56, true)
      assert.ok(wide.size > flat.size)
      assert.ok(new Set(wide.points.map((p) => p.pressure)).size > 10)
      for (const p of wide.points) {
        assert.ok(p.x >= 0 && p.x < width)
        assert.ok(p.y >= 0 && p.y < height)
        assert.ok(p.pressure > 0 && p.pressure <= 1)
      }
    }
    assert.equal(traces.size, 5)
  }
})

test('brush sizes can be repeated in one-point steps and stop at both ends', () => {
  assert.equal(stepSize(1, -1), 1)
  assert.equal(stepSize(56, 1), 56)
  for (let size = 1; size < 56; size++) {
    assert.equal(stepSize(size, 1), size + 1)
    assert.equal(stepSize(size + 1, -1), size)
  }
})

test('paint layers only match the same drawing history and starter colors', () => {
  const source = {}
  const strokes = Array.from({ length: 20 }, (_, i) => ({
    color: '#772233',
    brush: 'Ink',
    opacity: 1,
    size: 12,
    points: [{ x: i, y: 12 }],
    erase: i === 5,
  }))
  assert.equal(paintPlan(strokes.slice(0, 8), source, null).next, 0)
  const { next } = paintPlan(strokes, source, null)
  assert.equal(next, 18)
  const cached = { source, count: next, last: strokes[next - 1], bitmap: {} }
  const plan = (marks) => paintPlan(marks, source, cached)
  assert.deepEqual(plan(strokes), { layer: cached, next: 0 })
  assert.equal(plan(strokes.slice(0, next)).layer, cached)
  assert.equal(plan(strokes.slice(0, next - 1)).layer, null)
  assert.equal(paintPlan(strokes, null, cached).layer, null)
  assert.equal(paintPlan(strokes, {}, cached).layer, null)

  const branched = strokes.slice()
  branched[next - 1] = { ...cached.last, color: '#CC8844' }
  assert.deepEqual(plan(branched), { layer: null, next })
  const longer = [...strokes, ...strokes.slice(0, 6)]
  assert.deepEqual(plan(longer), { layer: cached, next: 24 })
})

test('pressure, contact spread and a pause each widen a mark, with one pulse per firm press', () => {
  for (const value of [0, -1, null, undefined, Infinity, NaN])
    assert.equal(force(value), undefined)
  assert.equal(force(1.4), 1)
  const sensor = makeResponse()
  const light = sensor.sample({ pressure: 0.1 }, 0, 1).pressure
  const strong = Array.from({ length: 10 }, () =>
    sensor.sample({ pressure: 1 }, 0, 1),
  )
  assert.equal(strong.filter((s) => s.pulse).length, 1)
  assert.ok(diameterAt(15, light) < diameterAt(15))
  assert.ok(diameterAt(15, strong.at(-1).pressure) > diameterAt(15))
  sensor.sample({ pressure: 0.01 }, 0, 1)
  assert.ok(
    Array.from({ length: 5 }, () => sensor.sample({ pressure: 1 }, 0, 1)).some(
      (s) => s.pulse,
    ),
  )
  const finger = makeResponse()
  assert.equal(finger.sample({ diameter: 12 }, 0, 0).pressure, 0.5)
  assert.ok(finger.sample({ diameter: 17 }, 0, 0).pressure > 0.7)
  assert.ok(makeResponse().sample({}, 680, 0).pressure > 0.9)
  assert.ok(makeResponse().sample({}, 0, 1.5).pressure < 0.4)
})

test('a stationary dab grows in place, retaining its footprint when the pen lifts', () => {
  const stroke = { points: [] }
  const point = { x: 33, y: 42, pressure: 0.2 }
  assert.ok(addSample(stroke, point))
  assert.ok(addSample(stroke, { ...point, x: 33.1, pressure: 0.81 }))
  assert.ok(!addSample(stroke, point))
  assert.deepEqual(stroke.points, [{ ...point, pressure: 0.81 }])
  assert.ok(addSample(stroke, { ...point, x: 45 }))
})

test('the marker nib changes shape without displacing its center', () => {
  const p = { x: 133.2, y: 411.3, pressure: 0.64 }
  const { x, y, pressure } = nibPoint(p, true)
  assert.ok(
    Math.abs(
      x * Math.cos(markerAngle) - y * markerRatio * Math.sin(markerAngle) - p.x,
    ) < 1e-6,
  )
  assert.ok(
    Math.abs(
      x * Math.sin(markerAngle) + y * markerRatio * Math.cos(markerAngle) - p.y,
    ) < 1e-6,
  )
  assert.equal(pressure, p.pressure)
})

test('each brush keeps its own settings and bad sizes have a safe fallback', () => {
  const saved = decodePreferences(
    JSON.stringify({
      brush: 'Pencil',
      pressure: false,
      brushes: {
        Pencil: { size: 8, opacity: 0.35 },
        Marker: { size: -2, opacity: 1 },
        Wash: { size: 9, opacity: 20 },
      },
    }),
    null,
  )
  assert.deepEqual(saved.brushes.Pencil, { size: 8, opacity: 0.35 })
  assert.deepEqual(saved.brushes.Wash, defaultPreferences.brushes.Wash)
  assert.deepEqual(saved.brushes.Marker, defaultPreferences.brushes.Marker)
  assert.equal(saved.brush, 'Pencil')
  assert.equal(saved.pressure, false)
  assert.equal(
    decodePreferences('{"brush":"missing"}', null).brush,
    defaultPreferences.brush,
  )
})

test('every brush and past untagged strokes survive a round trip, independent of the next brush', async () => {
  const stroke = {
    color: '#785634',
    opacity: 0.7,
    size: 14,
    points: [
      { x: 1, y: 2, pressure: 0.1 },
      { x: 3, y: 9, pressure: 0.9 },
    ],
  }
  const strokes = [stroke, ...brushNames.map((brush) => ({ ...stroke, brush }))]
  let raw
  const store = createProjectStore({
    async getItem() {
      return raw
    },
    async setItem(k, s) {
      raw = s
    },
  })
  await store.save('test', {
    strokes: [
      ...strokes,
      { ...stroke, brush: {} },
      { ...stroke, brush: 'Unknown' },
    ],
  })
  assert.deepEqual((await store.load(['test'])).test.strokes, strokes)
})
