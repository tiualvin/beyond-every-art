import type { Point, Stroke } from './model'

export type Contact = {
  pressure?: number
  /** Contact diameter in screen points, where the OS exposes it. */
  diameter?: number
}

export function force(value?: number) {
  return value !== undefined && value > 0 && Number.isFinite(value)
    ? Math.min(value, 1)
    : undefined
}

// Pressure is recorded at each sample, so replay does not depend on the
// current preferences, screen scale, hardware or frame rate.
export function makeResponse() {
  let baseline = 0
  let previous: number | undefined
  let heavy = false
  return {
    sample({ pressure, diameter }: Contact, heldMs: number, speed: number) {
      let target = force(pressure)
      if (target === undefined) {
        // Most phones have no force sensor. A widening touch is useful where
        // available. Otherwise a pause deposits more pigment than a quick flick.
        if (diameter && diameter > 2 && Number.isFinite(diameter)) {
          if (!baseline) baseline = diameter
          const spread = diameter / baseline - 1
          if (Math.abs(spread) > 0.04) target = 0.5 + spread * 1.15
        }
        target ??=
          0.5 +
          Math.min(0.48, Math.max(0, heldMs - 120) / 900) -
          Math.min(0.24, speed * 0.18)
      }
      target = Math.min(1, Math.max(0.02, target))
      const pressureNow =
        previous === undefined ? target : previous + (target - previous) * 0.56
      previous = pressureNow
      const pulse = !heavy && pressureNow >= 0.78
      if (pulse) heavy = true
      else if (pressureNow < 0.58) heavy = false
      return { pressure: Math.round(pressureNow * 100) / 100, pulse }
    },
  }
}

export function diameterAt(size: number, pressure = 0.5) {
  return size * (0.32 + 1.36 * pressure)
}

// Keep movement in paper coordinates. A change of force can widen a single
// stationary dab. Releasing a pen should not shrink the paint already laid.
export function addSample(stroke: Stroke, next: Point) {
  const last = stroke.points.at(-1)
  if (last && Math.hypot(last.x - next.x, last.y - next.y) < 0.45) {
    if ((next.pressure ?? 0) <= (last.pressure ?? 0) + 0.01) return false
    stroke.points[stroke.points.length - 1] = {
      ...last,
      pressure: next.pressure,
    }
  } else {
    stroke.points.push(next)
  }
  return true
}

// A compressed round nib in a rotated coordinate system makes a marker's
// horizontal, vertical and diagonal passes different widths.
export const markerAngle = -Math.PI / 5
export const markerRatio = 0.42
const sin = Math.sin(markerAngle)
const cos = Math.cos(markerAngle)
export function nibPoint(point: Point, marker: boolean) {
  if (!marker) return point
  return {
    x: point.x * cos + point.y * sin,
    y: (point.y * cos - point.x * sin) / markerRatio,
    pressure: point.pressure,
  }
}
