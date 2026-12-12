import assert from 'node:assert/strict'
import test from 'node:test'

import {
  fitPaper,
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

test('fit centers the approved page with bottom controls and a bounded scale', () => {
  const phone = fitPaper({ width: 390, height: 600 })
  assert.equal(phone.angle, 0)
  assert.equal(phone.x, 26)
  close(phone.y + (440 * phone.scale) / 2, 295)
  close(phone.scale, 338 / 360)

  close(fitPaper({ width: 600, height: 440 }).scale, 275 / 440)
  assert.equal(fitPaper({ width: 1200, height: 1200 }).scale, 1.45)
  assert.equal(fitPaper({ width: 120, height: 165 }).scale, 0.4)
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
