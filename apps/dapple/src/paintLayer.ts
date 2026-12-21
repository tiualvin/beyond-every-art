import type { SkImage } from '@shopify/react-native-skia'
import type { Stroke } from './model'

export type PaintLayer = {
  source: SkImage | null
  bitmap: SkImage
  count: number
  last: Stroke
}

// An editor appends immutable strokes. Undo can truncate an old layer and a
// new branch can reach exactly the same length. Compare object identity at
// the boundary, as well as the underlying starter colors, before reusing it.
export function paintPlan(
  strokes: Stroke[],
  source: SkImage | null,
  previous: PaintLayer | null,
) {
  const layer =
    previous &&
    previous.source === source &&
    strokes[previous.count - 1] === previous.last
      ? previous
      : null
  // Keep the last two strokes live for quick undo. Build older paint in
  // batches only on longer drawings and at the same boundaries on reload.
  const target = Math.floor((strokes.length - 2) / 6) * 6
  const next = target >= 18 && target > (layer?.count ?? 0) ? target : 0
  return { layer, next }
}
