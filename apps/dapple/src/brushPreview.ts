import type { Brush, BrushSettings, Stroke } from './model'

// The five sample gestures are replayed by BrushStroke, just like a drawing.
// Keep the trajectories recognizable even with pressure disabled.
function profile(brush: Brush, t: number) {
  const a = t * Math.PI
  switch (brush) {
    case 'Pencil':
      return 0.65 * Math.sin(5 * a) + 0.22 * Math.sin(13 * a) - 0.16
    case 'Ink':
      return Math.cos(3 * a) * (0.7 + 0.3 * Math.sin(a))
    case 'Marker':
      return 0.7 - t * 1.4
    case 'Pastel':
      return 0.62 * Math.cos(2 * a) + 0.13 * Math.sin(6 * a)
    case 'Wash':
      return -0.62 * Math.sin(2 * a)
  }
}

export function brushPreview(
  brush: Brush,
  color: string,
  settings: BrushSettings,
  pressure: boolean,
  width: number,
  height: number,
): Stroke {
  const size = settings.size * Math.min(0.7, height / 88)
  const pad = Math.min(width / 4, 5 + size * 0.62)
  const amplitude = Math.min(height * 0.24, (height - size * 1.35) / 2.4)
  const points = Array.from({ length: 81 }, (_, i) => {
    const t = i / 80
    const swell = Math.sin(Math.PI * t)
    return {
      x: pad + t * (width - 2 * pad),
      y: height / 2 + amplitude * profile(brush, t),
      pressure: pressure
        ? brush === 'Ink'
          ? 0.03 + 0.68 * Math.sin(2 * Math.PI * t) ** 2
          : 0.12 + 0.6 * swell
        : undefined,
    }
  })
  return { brush, color, size, opacity: settings.opacity, points }
}

export function stepSize(size: number, delta: -1 | 1) {
  return Math.max(1, Math.min(56, Math.round(size) + delta))
}
