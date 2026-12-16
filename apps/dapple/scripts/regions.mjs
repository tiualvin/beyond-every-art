// Run with npm run regions after changing the printed artwork. Building these
// clips once avoids GPU readback and a flood fill on a phone during a stroke.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import CanvasKitInit from 'canvaskit-wasm'
import { artworks } from '../src/artwork.ts'
import { bonusArtwork } from '../src/bonusArtwork.ts'
import { inkMatrix, inset, widths } from '../src/ink.ts'
import { PAPER_WIDTH, PAPER_HEIGHT } from '../src/paper.ts'

const sk = await CanvasKitInit()
const scale = 3
const assets = new URL('../assets/', import.meta.url)
mkdirSync(new URL('regions/', assets), { recursive: true })

// Some landscapes deliberately break at a margin or stop a few points short
// of another contour. Complete those edges in the guide only, leaving
// decorative lines such as blades of grass open within their own region.
const bridges = {
  'coastal-walk': [
    'M0 230 L18 225 M83 219 L85 219 M141 203 H145 M218 203 H266 M342 205 H360 M342 150 L360 148',
    'M0 280 L17 272 M18 425 L0 431 M0 299 L18 294 M0 313 L18 307 M37 404 L32 422 M20 392 L0 420',
    'M342 282 L360 278 M342 301 L360 298 M342 323 L360 318 M342 348 L360 344 M342 366 L360 361',
    'M181 300 L184 300 M169 318 H173 M137 349 H142 M111 378 H114 M94 401 H100',
  ],
  'hillside-cottages': [
    'M0 138 L24 120 M338 106 L360 113 M0 180 L26 163 M120 125 L123 125 M200 129 L222 127 M338 137 L360 145',
    'M99 424 L66 440 M171 425 L149 440 M87 271 V268 M105 270 V267',
    'M0 307 L24 298 M84 286 H96 M110 287 H116 M231 275 Q269 280 306 276 M342 281 L360 286',
    'M0 352 L21 345 M127 332 L182 332 M231 343 H239 M344 330 H360',
    'M0 410 L22 399 M106 389 L163 389 M220 391 H234 M342 383 L360 390',
  ],
  'olive-grove': [
    'M0 207 L19 195 M54 178 H55 M341 187 L360 200 M0 232 L20 223 M76 205 L80 202 M340 219 L360 229',
    'M0 286 L23 273 M152 242 H158 M199 242 H209 M337 259 L360 271',
    'M0 337 L23 318 M47 306 L75 299 M142 286 H155 M210 281 L208 284 M258 274 V269 M309 289 L307 281 M336 303 L360 318',
    'M0 399 L23 382 M138 344 H151 M191 339 H209 M338 355 L360 368',
    'M0 436 L25 422 M104 395 L133 388 M210 385 L216 391 M336 402 L360 418',
  ],
  'tea-for-two': [
    'M245 193 L241 190 M250 247 H241 M252 205 L249 206 M253 234 H248 M220 155 L222 158',
    'M0 295 L27 292 M331 292 L360 295',
  ],
}

function render(page) {
  const width = PAPER_WIDTH * scale
  const height = (page.paperHeight ?? PAPER_HEIGHT) * scale
  const surface = sk.MakeSurface(width, height)
  const canvas = surface.getCanvas()
  const paint = new sk.Paint()
  paint.setAntiAlias(true)
  canvas.scale(scale, scale)
  canvas.clear(page.image ? sk.BLACK : sk.WHITE)
  if (page.image) {
    const image = sk.MakeImageFromEncoded(
      readFileSync(new URL('pages/' + page.id + '.jpg', assets)),
    )
    const bounds = sk.XYWHRect(
      inset.x,
      inset.y,
      PAPER_WIDTH - 2 * inset.x,
      page.paperHeight - 2 * inset.y,
    )
    canvas.drawImageRectOptions(
      image,
      sk.XYWHRect(0, 0, image.width(), image.height()),
      bounds,
      sk.FilterMode.Linear,
      sk.MipmapMode.None,
      paint,
    )
    image.delete()
  } else {
    paint.setColor(sk.BLACK)
    paint.setStyle(sk.PaintStyle.Stroke)
    paint.setStrokeCap(sk.StrokeCap.Round)
    paint.setStrokeJoin(sk.StrokeJoin.Round)
    const layers = [
      [page.outlines, widths.outline],
      [page.details, widths.detail],
    ]
    if (bridges[page.id]) layers.push([bridges[page.id], 0.36])
    for (const [paths, weight] of layers) {
      const path = sk.Path.MakeFromSVGString(paths.join(' '))
      paint.setStrokeWidth(weight)
      canvas.drawPath(path, paint)
      path.delete()
    }
  }
  const rgba = canvas.readPixels(0, 0, {
    width,
    height,
    colorType: sk.ColorType.RGBA_8888,
    alphaType: sk.AlphaType.Unpremul,
    colorSpace: sk.ColorSpace.SRGB,
  })
  paint.delete()
  surface.delete()

  const open = new Uint8Array(width * height)
  const [r, g, b, , bias] = inkMatrix.slice(-5)
  for (let p = 0; p < open.length; p++) {
    const i = 4 * p
    const alpha = page.image
      ? bias + (rgba[i] * r + rgba[i + 1] * g + rgba[i + 2] * b) / 255
      : 1 - rgba[i] / 255
    open[p] = Number(alpha < 0.23)
  }
  // Close hairline gaps in JPEG outlines without shrinking the interiors.
  // The two separable square passes bridge at most 1.33 paper points.
  if (page.image) {
    const temp = new Uint8Array(open.length)
    for (const combine of [Math.min, Math.max]) {
      for (let i = 0; i < open.length; i++) {
        temp[i] = combine(
          open[i - 2] ?? 0,
          open[i - 1] ?? 0,
          open[i],
          open[i + 1] ?? 0,
          open[i + 2] ?? 0,
        )
      }
      for (let i = 0; i < open.length; i++) {
        open[i] = combine(
          temp[i - 2 * width] ?? 0,
          temp[i - width] ?? 0,
          temp[i],
          temp[i + width] ?? 0,
          temp[i + 2 * width] ?? 0,
        )
      }
    }
  }
  return { open, width, height }
}

// Reduce staircase vertices while staying within a third of a paper point.
function simplify(points, start, end, result) {
  const [x, y] = points[start]
  const dx = points[end][0] - x,
    dy = points[end][1] - y
  let worst = 0.85 ** 2,
    split
  for (let i = start + 1; i < end; i++) {
    const u = points[i][0] - x,
      v = points[i][1] - y
    const t = Math.max(
      0,
      Math.min(1, (u * dx + v * dy) / (dx * dx + dy * dy || 1)),
    )
    const distance = (u - dx * t) ** 2 + (v - dy * t) ** 2
    if (distance > worst) {
      worst = distance
      split = i
    }
  }
  if (split) {
    simplify(points, start, split, result)
    simplify(points, split, end, result)
  } else result.push(points[start])
}

// A contour has open paper on its right. Holes therefore wind the opposite
// way to the outer ring and protect enclosed details from the same brush.
function trace(edges, stride) {
  const steps = [1, stride, -1, -stride]
  let path = ''
  while (edges.size) {
    const origin = edges.keys().next().value
    let vertex = origin,
      direction = 0
    const points = []
    do {
      const mask = edges.get(vertex)
      const next = [1, 0, 3, 2]
        .map((n) => (direction + n) % 4)
        .find((d) => mask & (1 << d))
      if (next === undefined) throw new Error('Unclosed ink contour')
      if (direction !== next || !points.length)
        points.push([vertex % stride, Math.floor(vertex / stride)])
      const remaining = mask ^ (1 << next)
      if (remaining) edges.set(vertex, remaining)
      else edges.delete(vertex)
      direction = next
      vertex += steps[direction]
    } while (vertex !== origin)
    points.push(points[0])
    const reduced = []
    simplify(points, 0, points.length - 1, reduced)
    if (reduced.length >= 3)
      path +=
        'M' + reduced.map(([x, y]) => units(x) + ' ' + units(y)).join(' ') + 'Z'
  }
  return path
}
const units = (n) => Math.round((n * 10) / scale) / 10

function regionsFor(page) {
  const { open, width, height } = render(page)
  const stride = width + 1
  const queue = new Int32Array(open.length)
  const regions = []
  const edges = new Map()
  function edge(vertex, dir) {
    edges.set(vertex, (edges.get(vertex) ?? 0) | (1 << dir))
  }
  for (let seed = 0; seed < open.length; seed++) {
    if (open[seed] !== 1) continue
    let count = 1
    queue[0] = seed
    open[seed] = 2
    let minX = width,
      minY = height,
      maxX = 0,
      maxY = 0
    function visit(index, vertex, dir) {
      if (index < 0 || index >= open.length || open[index] === 0)
        edge(vertex, dir)
      else if (open[index] === 1) {
        open[index] = 2
        queue[count++] = index
      }
    }
    for (let n = 0; n < count; n++) {
      const i = queue[n],
        x = i % width,
        y = Math.floor(i / width),
        v = i + y
      minX = Math.min(minX, x)
      minY = Math.min(minY, y)
      maxX = Math.max(maxX, x + 1)
      maxY = Math.max(maxY, y + 1)
      visit(i - width, v, 0)
      visit(x + 1 === width ? -1 : i + 1, v + 1, 1)
      visit(i + width, v + stride + 1, 2)
      visit(x === 0 ? -1 : i - 1, v + stride, 3)
    }
    if (count >= scale ** 2 * 1.5) {
      const path = trace(edges, stride)
      if (path)
        regions.push([units(minX), units(minY), units(maxX), units(maxY), path])
    }
    edges.clear()
  }
  // Test small regions before the more complex surrounding background.
  const size = ([x, y, r, b]) => (r - x) * (b - y)
  return regions.sort((a, b) => size(a) - size(b))
}

// Keep the generated JSON compatible with the repository's print width.
function formatRegion(row, index, rows) {
  const fields = row.map((value) => JSON.stringify(value))
  const single = '  [' + fields.join(', ') + ']'
  const comma = index === rows.length - 1 ? 0 : 1
  return single.length + comma <= 80
    ? single
    : '  [\n    ' + fields.join(',\n    ') + '\n  ]'
}

for (const page of [...artworks, bonusArtwork]) {
  const rows = regionsFor(page)
  const json = '[\n' + rows.map(formatRegion).join(',\n') + '\n]\n'
  const path = new URL('regions/' + page.id + '.json', assets)
  if (process.argv.includes('--check')) {
    if (json !== readFileSync(path, 'utf8'))
      throw new Error(
        'Rebuild line guides for ' + page.id + ' with npm run regions',
      )
  } else writeFileSync(path, json)
  console.log(page.id, rows.length, 'regions')
}
