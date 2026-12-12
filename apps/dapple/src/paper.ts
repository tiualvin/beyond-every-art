export type Point = { x: number; y: number; pressure?: number }
export type Pose = { x: number; y: number; scale: number; angle: number }

export const PAPER_WIDTH = 360
export const PAPER_HEIGHT = 440

const MIN_SCALE = 0.4
const MAX_SCALE = 4

function clampScale(scale: number) {
  return Math.max(MIN_SCALE, Math.min(MAX_SCALE, scale))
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

export function fitPaper({
  width,
  height,
}: {
  width: number
  height: number
}): Pose {
  const scale = Math.max(
    MIN_SCALE,
    Math.min((width - 52) / PAPER_WIDTH, (height - 165) / PAPER_HEIGHT, 1.45),
  )

  return {
    x: (width - PAPER_WIDTH * scale) / 2,
    y: (height - PAPER_HEIGHT * scale) / 2 - 5,
    scale,
    angle: 0,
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
    clampScale(pose.scale * scaleFactor),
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
    clampScale(startPose.scale * scaleFactor),
    startPose.angle + turn,
  )
}
