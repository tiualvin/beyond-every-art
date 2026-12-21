// Isolate dark printed contours from the supplied flat illustrations. Skia
// clamps the luma-derived alpha, leaving light paper and pigments transparent.
// The ink sits above the editable color layer so even an eraser can't cut it.
export const inkMatrix = [
  0, 0, 0, 0, 0.2, 0, 0, 0, 0, 0.1, 0, 0, 0, 0, 0.09, -1.9, -1.15, -1.15, 0,
  1.69,
]

// The renderer and the precomputed line guides share paper coordinates.
export const inset = { x: 11, y: 13 }
export const widths = { outline: 1.7, detail: 0.95 }
