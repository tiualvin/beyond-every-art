import { memo } from 'react'
import { BlurMask, Group, Path, Shader, Skia } from '@shopify/react-native-skia'
import type { Stroke } from './model'
import { diameterAt, markerAngle, markerRatio, nibPoint } from './brush'

// Grain stays anchored to paper units as the page is rotated and magnified.
// Use a fine directional tooth for graphite and coarser specks for chalk.
const grain = Skia.RuntimeEffect.Make(`
  uniform float3 pigment;
  uniform float2 frequency;
  uniform float contrast;
  half4 main(float2 pos) {
    float2 p = floor(pos * frequency);
    float3 h = fract(float3(p.xyx) * float3(0.1031, 0.1030, 0.0973));
    h += dot(h, h.yzx + 33.33);
    float fleck = fract((h.x + h.y) * h.z);
    float coverage = clamp(1.0 - fleck * fleck * contrast, 0.0, 1.0);
    return half4(pigment * coverage, coverage);
  }
`)

function legacyPath({ points, size }: Stroke) {
  const path = Skia.PathBuilder.Make()
  if (points.length === 1) path.addCircle(points[0].x, points[0].y, size / 2)
  else {
    path.moveTo(points[0].x, points[0].y)
    for (let i = 1; i < points.length - 1; i++) {
      const p = points[i]
      const next = points[i + 1]
      path.quadTo(p.x, p.y, (p.x + next.x) / 2, (p.y + next.y) / 2)
    }
    const end = points[points.length - 1]
    path.lineTo(end.x, end.y)
  }
  return path.detach()
}

// Join successive impressions by their two external tangents. All contours
// wind clockwise, so a translucent stroke paints only once, even at a turn.
function brushPath({ points, size, brush }: Stroke) {
  const path = Skia.PathBuilder.Make()
  let a = nibPoint(points[0], brush === 'Marker')
  let r = diameterAt(size, a.pressure) / 2
  path.addCircle(a.x, a.y, r)
  for (let i = 1; i < points.length; i++) {
    const b = nibPoint(points[i], brush === 'Marker')
    const s = diameterAt(size, b.pressure) / 2
    const dx = b.x - a.x
    const dy = b.y - a.y
    const distance = Math.hypot(dx, dy)
    // No tangent is needed when one impression contains the other.
    if (distance > Math.abs(r - s)) {
      const along = (r - s) / distance
      const across = Math.sqrt(1 - along * along)
      const ux = (along * dx + across * dy) / distance
      const uy = (along * dy - across * dx) / distance
      const vx = (along * dx - across * dy) / distance
      const vy = (along * dy + across * dx) / distance
      path.moveTo(a.x + r * ux, a.y + r * uy)
      path.lineTo(b.x + s * ux, b.y + s * uy)
      path.lineTo(b.x + s * vx, b.y + s * vy)
      path.lineTo(a.x + r * vx, a.y + r * vy)
      path.close()
    }
    path.addCircle(b.x, b.y, s)
    a = b
    r = s
  }
  return path.detach()
}

export const BrushStroke = memo(function BrushStroke({
  stroke,
  sample = false,
}: {
  stroke: Stroke
  sample?: boolean
}) {
  if (!stroke.points.length) return null
  const { brush, erase, opacity, size, color } = stroke
  const graphite = brush === 'Pencil'
  const pigment =
    grain && (graphite || brush === 'Pastel') && !erase
      ? Array.from(Skia.Color(color)).slice(0, 3)
      : null
  const mark = (
    <Path
      path={brush ? brushPath(stroke) : legacyPath(stroke)}
      color={color}
      opacity={opacity}
      blendMode={erase ? 'clear' : 'srcOver'}
      style={brush || stroke.points.length === 1 ? 'fill' : 'stroke'}
      strokeCap="round"
      strokeJoin="round"
      strokeWidth={size}
    >
      {pigment && grain && (
        <Shader
          source={grain}
          uniforms={{
            pigment,
            frequency: graphite ? [1.5, 3.8] : [1.7, 1.7],
            contrast: graphite ? 1.6 : 1.18,
          }}
        />
      )}
      {brush === 'Wash' && !erase && <BlurMask blur={size * 0.13} respectCTM />}
      {/* A subpixel mask can drop the entire Skia thumbnail. Keep the grain
          but omit the feather in small samples only, never in the drawing. */}
      {brush === 'Pastel' && !erase && (!sample || size * 0.035 >= 0.5) && (
        <BlurMask blur={size * 0.035} respectCTM />
      )}
    </Path>
  )
  return brush === 'Marker' && !erase ? (
    <Group transform={[{ rotate: markerAngle }, { scaleY: markerRatio }]}>
      {mark}
    </Group>
  ) : (
    mark
  )
})
