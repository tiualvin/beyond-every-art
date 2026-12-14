import type { Region } from './artwork'
import type { Point } from './paper'

// A saved stroke is anchored by its first point in paper coordinates. Never
// follow the pointer across a contour or select a neighbouring shape on a miss.
export function regionAt(
  regions: readonly Region[],
  { x, y }: Point,
  contains: (region: Region, x: number, y: number) => boolean,
) {
  return regions.find(
    (region) =>
      x >= region[0] &&
      y >= region[1] &&
      x <= region[2] &&
      y <= region[3] &&
      contains(region, x, y),
  )
}
