import type { Point } from './paper'

export type { Point } from './paper'

export type Stroke = {
  color: string
  size: number
  opacity: number
  points: Point[]
}
