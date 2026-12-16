import assert from 'node:assert/strict'
import test from 'node:test'
import { fitDesk, PAPER_WIDTH } from '../src/paper.ts'
import { editorLayout } from '../src/editorLayout.ts'
import {
  dailyRowHeight,
  easyRowHeight,
  galleryLayout,
} from '../src/galleryLayout.ts'

function library(width, height, android = false, firstDrawing = false) {
  return galleryLayout({
    width: width - 32,
    height,
    fontScale: 1,
    android,
    tab: 'Library',
    hasHero: true,
    firstDrawing,
  })
}

test('both reference Library layouts retain their original crops', () => {
  const ios = library(402, 874 - 51 - 93)
  const android = library(402, 874 - 45 - 95, true)
  assert.equal(ios.heroHeight, 370 * 0.684)
  assert.equal(android.heroHeight, 370 * 0.535)
  assert.equal(ios.tileWidth, 179)
  assert.equal(ios.tileHeight, 179 * 0.91)
  assert.equal(android.tileHeight, ios.tileHeight)
})

test('the featured page and filters clear the floating tabs on short, wide phones', () => {
  for (const [width, height, android] of [
    [874 - 2 * 62, 402 - 12 - 85, false],
    [667, 375 - 12 - 74, false],
    [568, 320 - 12 - 74, false],
    [800 - 2 * 16, 360 - 32 - 92, true],
  ]) {
    const { heroHeight, filterHeight } = library(width, height, android)
    const search = android ? 62 : 0
    assert.ok(heroHeight >= (android ? 88 : 116))
    assert.ok(search + heroHeight + filterHeight <= height)
    const fresh = library(width, height, android, true)
    assert.equal(fresh.easyOnCover, true)
    assert.equal(fresh.heroHeight, heroHeight)
  }
  // With room to spare, leave the original iPad cover crop intact.
  assert.equal(library(820, 834 - 51 - 84).heroHeight, 330)
})

test('the first Library view reserves a row for the easy start on a phone', () => {
  const height = 874 - 66 - 103
  const fresh = library(402, height, false, true)
  assert.equal(fresh.easyOnCover, false)
  assert.equal(
    fresh.heroHeight,
    library(402, height - easyRowHeight).heroHeight,
  )
  assert.equal(
    fresh.tileHeight,
    library(402, height - easyRowHeight).tileHeight,
  )
})

test('cutouts and three-button navigation leave both rows of titles above the dock', () => {
  for (const [width, height, android] of [
    [402, 874 - 66 - 103, false],
    [393, 852 - 63 - 103, false],
    [402, 874 - 45 - 125, true],
    [360, 800 - 45 - 125, true],
  ]) {
    const { heroHeight, tileHeight, filterHeight, gridTop, rowGap } = library(
      width,
      height,
      android,
    )
    const search = android ? 62 : 0
    const secondRowBottom =
      search +
      heroHeight +
      filterHeight +
      gridTop +
      rowGap +
      2 * (tileHeight + 27)
    assert.ok(height - secondRowBottom >= (android ? 10 : 16))
  }
  const short = library(320, 568 - 51 - 93)
  assert.ok(short.tileHeight > 100)
  assert.ok(short.heroHeight > 150)
})

test('the line switch grows with text and moves out before it crowds the drawing tools', () => {
  const insets = { top: 40, bottom: 20, left: 0, right: 0 }
  for (const width of [320, 360, 375, 390, 402, 430, 768, 834]) {
    const layout = (scale) =>
      editorLayout({ width, height: 1000 }, insets, scale, false)
    assert.ok(layout(1.6).lineWidth >= layout(1).lineWidth * 1.5)
    for (const scale of [1, 1.15, 1.4, 1.6, 2]) {
      const { landscape, separate, gutter, lineWidth, controls } = layout(scale)
      const space = Math.min(580, width - 2 * gutter) - 12
      assert.equal(landscape, false)
      assert.ok(space - (separate ? 0 : lineWidth) >= 6 * 44)
      if (separate) assert.ok(controls.bottom >= insets.bottom + 66 + 44)
    }
  }
  assert.equal(
    editorLayout({ width: 320, height: 568 }, insets, 1, false).separate,
    true,
  )
  assert.equal(
    editorLayout({ width: 402, height: 874 }, insets, 1, false).separate,
    false,
  )
})

test('landscape reserves the full tool footprint from first fit, including safe areas', () => {
  for (const [width, height, left, right, top, bottom, pocket, android] of [
    [568, 320, 0, 0, 0, 0, true, false],
    [568, 320, 0, 42, 24, 20, true, true],
    [667, 375, 0, 0, 0, 0, true, false],
    [874, 402, 62, 62, 0, 21, true, false],
    [800, 360, 16, 16, 28, 48, true, true],
    [1024, 768, 0, 0, 24, 20, false, false],
    [1194, 834, 0, 0, 24, 20, false, false],
    [1366, 1024, 0, 0, 24, 20, false, false],
  ]) {
    const insets = { top, bottom, left, right }
    const frame = { width, height }
    for (const scale of [1, 1.6, 2]) {
      const layout = editorLayout(frame, insets, scale, android)
      assert.equal(layout.landscape, true)
      assert.equal(layout.pocket, pocket)
      assert.equal(layout.separate, false)
      assert.ok(layout.panelWidth >= 5 * 44 + 12)
      assert.ok(layout.panelRight >= right + (pocket ? 8 : 54 + 8))
      assert.ok(layout.panelHeight >= 2 * 44 + 24)
      if (pocket) {
        assert.ok(
          layout.panelHeight - 2 * layout.panelPadding - 3 >= 5 * 44,
          'all Adjust rows clear the footer',
        )
        assert.ok(layout.backTop >= top && layout.dockBottom >= bottom)
        assert.ok(
          layout.backTop + 44 + layout.panelHeight + layout.dockBottom <=
            height,
        )
      }
      const panelX = width - layout.panelRight - layout.panelWidth
      for (const pageHeight of [440, 535]) {
        for (const angle of [-Math.PI / 63, 0]) {
          const pose = fitDesk(frame, layout.controls, pageHeight, angle)
          for (const x of [0, PAPER_WIDTH])
            for (const y of [0, pageHeight]) {
              const screenX =
                pose.x +
                pose.scale * (x * Math.cos(angle) - y * Math.sin(angle))
              const screenY =
                pose.y +
                pose.scale * (x * Math.sin(angle) + y * Math.cos(angle))
              assert.ok(screenX >= left && screenX < panelX)
              assert.ok(screenY > top && screenY < height - bottom)
            }
        }
      }
    }
  }
})

test('the 568 × 320 reference keeps the tilted bakery page centered at 155,160', () => {
  const frame = { width: 568, height: 320 }
  const { controls } = editorLayout(
    frame,
    { top: 0, bottom: 0, left: 0, right: 0 },
    1,
    false,
  )
  assert.equal((frame.width + controls.left - controls.right) / 2, 155)
  assert.equal((frame.height + controls.top - controls.bottom) / 2, 160)
  const { scale } = fitDesk(frame, controls, 535, -Math.PI / 63)
  assert.equal(Math.round(535 * scale), 272)
})

test('a free daily row leaves complete captions above the floating tabs', () => {
  for (const [width, height, android, rows] of [
    [402, 874 - 66 - 103, false, 2],
    [393, 852 - 63 - 103, false, 2],
    [412, 915 - 45 - 125, true, 2],
    [360, 800 - 45 - 125, true, 1],
  ]) {
    const layout = galleryLayout({
      width: width - 32,
      height,
      android,
      fontScale: 1,
      tab: 'Library',
      hasHero: true,
      firstDrawing: true,
      daily: true,
    })
    const bottom =
      (android ? 62 : 0) +
      easyRowHeight +
      dailyRowHeight +
      layout.heroHeight +
      layout.filterHeight +
      layout.gridTop +
      (rows - 1) * layout.rowGap +
      rows * (layout.tileHeight + 27)
    assert.ok(bottom <= height - 10, width + ' ' + bottom + ' / ' + height)
  }
})
