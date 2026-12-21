export type Point = { x: number; y: number; pressure?: number }
export type Pose = { x: number; y: number; scale: number; angle: number }

export const PAPER_WIDTH = 360
export const PAPER_HEIGHT = 440

const MIN_SCALE = 0.4
const MAX_SCALE = 4

function zoomScale(initial: number, factor: number) {
  // Fit can be smaller than the usual zoom limit on a short landscape screen.
  // Starting a pinch there should never cause a jump.
  const lower = Math.min(MIN_SCALE, initial)
  return Math.max(lower, Math.min(MAX_SCALE, initial * factor))
}

export function paperPoint({ x, y }: Point, pose: Pose): Point {
  const dx = x - pose.x
  const dy = y - pose.y
  const cos = Math.cos(pose.angle)
  const sin = Math.sin(pose.angle)

  return {
    x: (dx * cos + dy * sin) / pose.scale,
    y: (-dx * sin + dy * cos) / pose.scale,
  }
}

// Fit the rotated bounds as well as the paper, even in a short preview.
export function fitPaper(
  { width, height }: { width: number; height: number },
  paperHeight = PAPER_HEIGHT,
  angle = 0,
  padding = angle ? 6 : 16,
  maxScale = 1.65,
): Pose {
  const cos = Math.abs(Math.cos(angle))
  const sin = Math.abs(Math.sin(angle))
  const rotatedWidth = PAPER_WIDTH * cos + paperHeight * sin
  const rotatedHeight = PAPER_WIDTH * sin + paperHeight * cos
  const scale = Math.min(
    Math.max(1, width - padding * 2) / rotatedWidth,
    Math.max(1, height - Math.min(padding * 2, height * 0.14)) / rotatedHeight,
    maxScale,
  )
  return placePaperPoint(
    { x: PAPER_WIDTH / 2, y: paperHeight / 2 },
    { x: width / 2, y: height / 2 },
    scale,
    angle,
  )
}

// Only fitting uses the insets. Gestures always operate in the full canvas
// coordinates, including the area beneath the floating glass.
export function fitDesk(
  frame: { width: number; height: number },
  insets: { left: number; top: number; right: number; bottom: number },
  paperHeight: number,
  angle: number,
  padding = 8,
) {
  const pose = fitPaper(
    {
      width: frame.width - insets.left - insets.right,
      height: frame.height - insets.top - insets.bottom,
    },
    paperHeight,
    angle,
    padding,
    MAX_SCALE,
  )
  return { ...pose, x: pose.x + insets.left, y: pose.y + insets.top }
}

// A short, stationary pair of contacts is different from a pinch. Track
// maximum displacement, so a pinch that returns to its origin stays a pinch.
export function makeExitTap<Id>(started: number) {
  const starts = new Map<Id, Point>()
  let valid = true
  return {
    track(contacts: Map<Id, Point>) {
      for (const [id, point] of contacts) {
        const initial = starts.get(id)
        if (!initial) starts.set(id, point)
        else if (Math.hypot(initial.x - point.x, initial.y - point.y) > 9)
          valid = false
      }
    },
    isTap(now: number) {
      return valid && starts.size === 2 && now - started <= 330
    },
  }
}

function midpoint(a: Point, b: Point): Point {
  return { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }
}

function placePaperPoint(
  anchor: Point,
  target: Point,
  scale: number,
  angle: number,
): Pose {
  const cos = Math.cos(angle)
  const sin = Math.sin(angle)

  return {
    x: target.x - scale * (anchor.x * cos - anchor.y * sin),
    y: target.y - scale * (anchor.x * sin + anchor.y * cos),
    scale,
    angle,
  }
}

export function transformAround(
  pose: Pose,
  center: Point,
  scaleFactor: number,
  turn: number,
): Pose {
  return placePaperPoint(
    paperPoint(center, pose),
    center,
    zoomScale(pose.scale, scaleFactor),
    pose.angle + turn,
  )
}

export function pinchPose(
  startPose: Pose,
  startA: Point,
  startB: Point,
  nowA: Point,
  nowB: Point,
): Pose {
  const anchor = paperPoint(midpoint(startA, startB), startPose)
  const target = midpoint(nowA, nowB)
  const startX = startB.x - startA.x
  const startY = startB.y - startA.y
  const nowX = nowB.x - nowA.x
  const nowY = nowB.y - nowA.y
  const startDistance = Math.hypot(startX, startY)
  const nowDistance = Math.hypot(nowX, nowY)
  const scaleFactor = startDistance ? nowDistance / startDistance : 1
  // The cross and dot products give the signed turn from the initial gesture.
  const turn =
    startDistance && nowDistance
      ? Math.atan2(startX * nowY - startY * nowX, startX * nowX + startY * nowY)
      : 0

  return placePaperPoint(
    anchor,
    target,
    zoomScale(startPose.scale, scaleFactor),
    startPose.angle + turn,
  )
}
