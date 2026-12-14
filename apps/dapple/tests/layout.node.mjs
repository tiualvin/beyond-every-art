import assert from 'node:assert/strict'
import test from 'node:test'
import { galleryLayout } from '../src/galleryLayout.ts'

function library(width, height, android = false) {
  return galleryLayout({
    width: width - 32,
    height,
    fontScale: 1,
    android,
    tab: 'Library',
    hasHero: true,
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
