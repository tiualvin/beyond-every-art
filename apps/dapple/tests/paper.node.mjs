import assert from 'node:assert/strict'
import test from 'node:test'

import {
  fitPaper,
  fitDesk,
  makeExitTap,
  paperPoint,
  pinchPose,
  transformAround,
} from '../src/paper.ts'

const pose = { x: 103, y: 76, scale: 1.1, angle: 0.3 }

function close(actual, expected) {
  assert.ok(
    Math.abs(actual - expected) < 1e-9,
    `${actual} differs from ${expected}`,
  )
}

function sameAnchor(before, after) {
  close(after.x, before.x)
  close(after.y, before.y)
}

test('fit centers the original page in the available workspace', () => {
  const phone = fitPaper({ width: 390, height: 600 })
  assert.equal(phone.angle, 0)
  close(phone.x, 16)
  close(phone.y + (440 * phone.scale) / 2, 300)
  close(phone.scale, 358 / 360)
  close(fitPaper({ width: 600, height: 440 }).scale, 408 / 440)
  assert.equal(fitPaper({ width: 1200, height: 1200 }).scale, 1.65)
})

test('a rotated tall drawing fits fully above the color sheet at any angle', () => {
  for (const height of [604, 340, 170, 88]) {
    for (const angle of [-0.05, Math.PI / 2, -2.8, 0.45]) {
      const frame = { width: 402, height }
      const sheet = fitPaper(frame, 535, angle)
      sameAnchor(paperPoint({ x: 201, y: height / 2 }, sheet), {
        x: 180,
        y: 267.5,
      })
      for (const x of [0, 360]) {
        for (const y of [0, 535]) {
          const px =
            sheet.x + sheet.scale * (x * Math.cos(angle) - y * Math.sin(angle))
          const py =
            sheet.y + sheet.scale * (x * Math.sin(angle) + y * Math.cos(angle))
          assert.ok(px >= 0 && px <= 402 && py >= 0 && py <= height)
        }
      }
    }
  }
})

test('a pinch moves, turns and scales around the local point under its midpoint', () => {
  const pinched = pinchPose(
    pose,
    { x: 140, y: 40 },
    { x: 180, y: 40 },
    { x: -20, y: 110 },
    { x: -20, y: 190 },
  )
  close(pinched.angle, 0.3 + Math.PI / 2)
  close(pinched.scale, 2.2)
  sameAnchor(
    paperPoint({ x: 160, y: 40 }, pose),
    paperPoint({ x: -20, y: 150 }, pinched),
  )
})

test('clamps control zoom without moving the centered anchor', () => {
  const center = { x: 140, y: 280 }
  const rotated = transformAround(pose, center, 10, -Math.PI / 4)
  assert.equal(rotated.scale, 4)
  close(rotated.angle, pose.angle - Math.PI / 4)
  sameAnchor(paperPoint(center, pose), paperPoint(center, rotated))

  const smaller = transformAround(rotated, center, 0.01, 0)
  assert.equal(smaller.scale, 0.4)
  sameAnchor(paperPoint(center, pose), paperPoint(center, smaller))
})

test('coincident pinch contacts translate without invalid rotation', () => {
  const start = { x: 140, y: 40 }
  const target = { x: 190, y: 80 }
  const translated = pinchPose(pose, start, start, target, target)
  assert.equal(translated.scale, pose.scale)
  assert.equal(translated.angle, pose.angle)
  sameAnchor(paperPoint(start, pose), paperPoint(target, translated))
})

test('short landscape screens can start a pinch without jumping to the normal zoom limit', () => {
  const start = fitPaper({ width: 568, height: 160 }, 535)
  assert.ok(start.scale < 0.4)
  const left = { x: 230, y: 100 }
  const right = { x: 330, y: 100 }
  const pinched = pinchPose(start, left, right, left, right)
  close(pinched.scale, start.scale)
  sameAnchor(start, pinched)
  close(transformAround(start, left, 1, Math.PI / 6).scale, start.scale)
})

test('full page Fit reclaims space without covering the sheet with controls or cutouts', () => {
  for (const [width, height] of [
    [320, 568],
    [402, 874],
    [844, 390],
    [1024, 1366],
  ]) {
    const safe = {
      left: width > height ? 40 : 0,
      top: 36,
      right: 0,
      bottom: 20,
    }
    const normal = fitDesk(
      { width, height },
      { ...safe, top: 92, bottom: 90 },
      535,
      0,
    )
    const fit = fitDesk({ width, height }, safe, 535, 0, 4)
    assert.ok(fit.scale > normal.scale)
    assert.ok(fit.x >= safe.left && fit.y >= safe.top)
    assert.ok(fit.x + 360 * fit.scale <= width)
    assert.ok(fit.y + 535 * fit.scale <= height - safe.bottom)
    sameAnchor(paperPoint({ x: fit.x, y: fit.y }, fit), { x: 0, y: 0 })
  }
})

test('only a quick, stationary two-finger tap brings tools back in Fit', () => {
  const tap = makeExitTap(100)
  tap.track(new Map([[1, { x: 20, y: 20 }]]))
  assert.equal(tap.isTap(200), false)
  tap.track(
    new Map([
      [1, { x: 22, y: 20 }],
      [2, { x: 51, y: 65 }],
    ]),
  )
  assert.equal(tap.isTap(300), true)
  assert.equal(tap.isTap(500), false)
  tap.track(new Map([[1, { x: 37, y: 20 }]]))
  tap.track(new Map([[1, { x: 20, y: 20 }]]))
  assert.equal(tap.isTap(325), false)
})
