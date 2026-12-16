import assert from 'node:assert/strict'
import test from 'node:test'

import { brushPreview, stepSize } from '../src/brushPreview.ts'
import { activateTool, editorLayout, needsFit } from '../src/editorTools.ts'
import { fitDesk, PAPER_WIDTH, transformAround } from '../src/paper.ts'
import { brushDefaults, brushNames } from '../src/preferences.ts'

const portrait = { width: 320, height: 568 }
const safe = { top: 20, bottom: 0, left: 0, right: 0 }
const tilt = -Math.PI / 63
const bakeryHeight = 535

test('only a hold that opens options asks for a haptic', () => {
  for (const [item, panel] of [
    ['draw', 'brushes'],
    ['move', 'move'],
  ]) {
    assert.deepEqual(activateTool('erase', item, 'tap'), {
      tool: item,
      panel: null,
      haptic: false,
    })
    assert.deepEqual(activateTool(item, item, 'tap'), {
      tool: item,
      panel,
      haptic: false,
    })
    assert.deepEqual(activateTool('erase', item, 'options'), {
      tool: item,
      panel,
      haptic: false,
    })
    for (const active of [item, 'erase'])
      assert.deepEqual(activateTool(active, item, 'hold'), {
        tool: item,
        panel,
        haptic: true,
      })
  }
  assert.deepEqual(activateTool('draw', 'color', 'tap'), {
    tool: 'draw',
    panel: 'color',
    haptic: false,
  })
  assert.deepEqual(activateTool('draw', 'erase', 'tap'), {
    tool: 'erase',
    panel: null,
    haptic: false,
  })
})

test('the 320 pt tool and history hit areas fill two separate islands', () => {
  const layout = editorLayout(portrait, safe)
  const { left, gutter, bottom, tools, dock, history } = layout
  assert.equal(left + gutter, 8)
  assert.equal(tools / 4, 51)
  assert.equal(dock - tools - history, 8)
  assert.equal(history / 2, 46)
  assert.equal(left + gutter + dock - history, 220)
  assert.equal(dock / brushNames.length, 60.8)
  assert.equal(portrait.height - bottom - 48, 518)
  assert.deepEqual(layout.controls, { ...safe, top: 72, bottom: 132 })
})

test('the fitted drawing clears the expanded tray and the safe edges', () => {
  for (const [width, height, top, bottom, left, right] of [
    [320, 568, 20, 0, 0, 0],
    [360, 800, 28, 48, 0, 0],
    [390, 844, 47, 34, 0, 0],
    [568, 320, 0, 0, 0, 0],
    [640, 360, 24, 0, 0, 48],
    [812, 375, 0, 21, 44, 44],
    [834, 1194, 24, 20, 0, 0],
    [1194, 834, 24, 20, 0, 0],
  ]) {
    const frame = { width, height }
    const layout = editorLayout(frame, { top, bottom, left, right })
    const dockStart = layout.left + layout.gutter
    assert.ok(dockStart >= left && dockStart + layout.dock <= width - right)
    assert.ok(layout.history / 2 >= 44 && layout.tools / 4 >= 44)
    assert.ok(layout.top >= top && layout.bottom >= bottom)
    assert.ok(layout.top + 48 <= height - layout.bottom - 136)
    for (const angle of [0, tilt]) {
      const pose = fitDesk(frame, layout.controls, bakeryHeight, angle)
      const xs = []
      const ys = []
      for (const dx of [0, PAPER_WIDTH * pose.scale]) {
        for (const dy of [0, bakeryHeight * pose.scale]) {
          xs.push(pose.x + dx * Math.cos(angle) - dy * Math.sin(angle))
          ys.push(pose.y + dx * Math.sin(angle) + dy * Math.cos(angle))
        }
      }
      assert.ok(Math.min(...xs) >= left && Math.max(...xs) <= width - right)
      assert.ok(Math.min(...ys) >= top && Math.max(...ys) <= height - bottom)
      if (layout.landscape) assert.ok(Math.max(...xs) < dockStart)
      else {
        assert.ok(Math.min(...ys) >= layout.top + 48)
        assert.ok(Math.max(...ys) <= height - layout.bottom - 136)
      }
    }
  }
})

test('Fit appears after translation alone, zoom or rotation and clears at the original pose', () => {
  const { controls } = editorLayout(portrait, safe)
  const fitted = fitDesk(portrait, controls, bakeryHeight, tilt)
  const center = { x: 160, y: 254 }
  assert.equal(needsFit(fitted, fitted), false)
  assert.ok(needsFit({ ...fitted, x: fitted.x + 2 }, fitted))
  assert.ok(needsFit({ ...fitted, y: fitted.y - 5 }, fitted))
  assert.ok(needsFit(transformAround(fitted, center, 1.5, 0), fitted))
  assert.ok(needsFit(transformAround(fitted, center, 1, 0.4), fitted))
  assert.equal(
    needsFit(transformAround(fitted, center, 1, 2 * Math.PI), fitted),
    false,
  )
})

test('five distinct previews use the current color and brush settings without mutating them', () => {
  assert.deepEqual(brushNames, ['Pencil', 'Ink', 'Marker', 'Pastel', 'Wash'])
  const previews = new Set()
  for (const name of brushNames) {
    const settings = Object.freeze({ ...brushDefaults[name] })
    const stroke = brushPreview(name, '#ED8178', settings, false, 88, 64)
    assert.equal(stroke.brush, name)
    assert.equal(stroke.color, '#ED8178')
    assert.equal(stroke.opacity, settings.opacity)
    assert.ok(
      stroke.points.every(
        ({ x, y, pressure }) =>
          x >= 0 && x <= 88 && y >= 0 && y <= 64 && pressure === undefined,
      ),
    )
    previews.add(JSON.stringify(stroke.points.map(({ y }) => y)))
    const withPressure = brushPreview(name, '#29242C', settings, true, 88, 64)
    assert.ok(withPressure.points.some(({ pressure }) => pressure > 0))
  }
  assert.equal(previews.size, 5)
  assert.equal(stepSize(stepSize(brushDefaults.Ink.size, 1), 1), 14)
  assert.equal(stepSize(1, -1), 1)
  assert.equal(stepSize(56, 1), 56)
})
