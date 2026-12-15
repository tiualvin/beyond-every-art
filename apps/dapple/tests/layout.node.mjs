import assert from 'node:assert/strict'
import test from 'node:test'
import { easyRowHeight, galleryLayout } from '../src/galleryLayout.ts'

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
