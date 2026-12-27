// Offline asset compiler. The Xcode targets need neither JS nor Skia.
// Use CanvasKit 0.41.0 to keep the path containment rules of Dapple #270.
// node Scripts/bake-regions.mjs /path/to/tools/node_modules [--check]
import { createHash } from 'node:crypto'
import { readFileSync, writeFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { resolve } from 'node:path'
import assert from 'node:assert/strict'

const local = createRequire(resolve(process.argv[2], 'generator.cjs'))
const sk = await local('canvaskit-wasm')()
const pages = JSON.parse(readFileSync(new URL('artwork.json', import.meta.url)))
const scale = 3
const width = 360 * scale
const resource = (name) => new URL('../App/Resources/' + name, import.meta.url)
function output(target, value) {
  const bytes = Buffer.from(value)
  if (process.argv.includes('--check')) {
    assert(
      bytes.equals(readFileSync(target)),
      'Asset differs: ' + target.pathname,
    )
  } else writeFileSync(target, bytes)
}

// Preserve the two original weights and colors. The transparent printed
// layer never becomes editable pigment. Region-only gap bridges stay invisible.
function lineArtwork(page, height) {
  const surface = sk.MakeSurface(width, height)
  const canvas = surface.getCanvas()
  canvas.clear(sk.TRANSPARENT)
  canvas.scale(scale, scale)
  const paint = new sk.Paint()
  paint.setAntiAlias(true)
  paint.setStyle(sk.PaintStyle.Stroke)
  paint.setStrokeCap(sk.StrokeCap.Round)
  paint.setStrokeJoin(sk.StrokeJoin.Round)
  // For layered drawings the frontmost closed path wins, just as in
  // regions(). Erase covered lines before stroking each new silhouette.
  const guides = []
  if (page.layers) {
    for (const svg of [...page.layers].reverse()) {
      const path = sk.Path.MakeFromSVGString(svg)
      assert(path && svg.endsWith('Z'))
      guides.unshift([...path.getBounds(), svg])
      paint.setStyle(sk.PaintStyle.Fill)
      paint.setBlendMode(sk.BlendMode.Clear)
      canvas.drawPath(path, paint)
      paint.setBlendMode(sk.BlendMode.SrcOver)
      paint.setStyle(sk.PaintStyle.Stroke)
      paint.setColor(sk.Color(57, 54, 60, 1))
      paint.setStrokeWidth(1.7)
      canvas.drawPath(path, paint)
      path.delete()
    }
  }
  for (const [paths, weight, rgb] of [
    [page.outlines, 1.7, [57, 54, 60]],
    [page.details, 0.95, [87, 83, 91]],
  ]) {
    if (!paths) continue
    const path = sk.Path.MakeFromSVGString(paths.join(' '))
    assert(path)
    paint.setColor(sk.Color(...rgb, 1))
    paint.setStrokeWidth(weight)
    canvas.drawPath(path, paint)
    path.delete()
  }
  surface.flush()
  const image = surface.makeImageSnapshot()
  const bytes = image.encodeToBytes(sk.ImageFormat.PNG, 100)
  assert(bytes)
  output(resource(page.id + '.png'), bytes)
  image.delete()
  paint.delete()
  surface.delete()
  return guides
}

function regions(page, height, guides) {
  // A layered print is its own guide source. Hash the same canonical
  // bytes at every bake without storing a second copy of its paths.
  const raw = page.layers
    ? Buffer.from(JSON.stringify(guides) + '\n')
    : readFileSync(resource(page.id + '.json'))
  const paths = JSON.parse(raw)
  assert(paths.length > 0 && paths.length < 255)
  const labels = Buffer.alloc(width * height, 255)
  if (!page.outlines && !page.layers) {
    const radius = page.paperHeight === 420 ? 32 : 10
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        const u = Math.max(
          0,
          Math.abs(180 - (x + 0.5) / scale) - (169 - radius),
        )
        const v = Math.max(
          0,
          Math.abs(page.paperHeight / 2 - (y + 0.5) / scale) -
            (page.paperHeight / 2 - 13 - radius),
        )
        if (u * u + v * v > radius * radius) labels[y * width + x] = 0
      }
    }
  }
  for (const [i, [left, top, right, bottom, svg]] of paths.entries()) {
    const path = sk.Path.MakeFromSVGString(svg)
    assert(path)
    for (
      let y = Math.max(0, Math.floor(top * scale));
      y < Math.min(height, Math.ceil(bottom * scale));
      y++
    ) {
      for (
        let x = Math.max(0, Math.floor(left * scale));
        x < Math.min(width, Math.ceil(right * scale));
        x++
      ) {
        const p = y * width + x
        if (labels[p] !== 255) continue
        const u = (x + 0.5) / scale,
          v = (y + 0.5) / scale
        if (
          u >= left &&
          u <= right &&
          v >= top &&
          v <= bottom &&
          path.contains(u, v)
        )
          labels[p] = i + 1
      }
    }
    path.delete()
  }
  if (page.layers) {
    for (const i of paths.keys()) {
      assert(labels.includes(i + 1), `${page.id}: hidden layer ${i + 1}`)
    }
  }
  const header = Buffer.alloc(42)
  header.write('DPR1')
  header.writeUInt16LE(width, 4)
  header.writeUInt16LE(height, 6)
  header[8] = scale
  header[9] = paths.length
  const sha = createHash('sha256').update(raw).digest()
  sha.copy(header, 10)
  const runs = []
  for (let i = 0; i < labels.length;) {
    const start = i
    while (
      i < labels.length &&
      labels[i] === labels[start] &&
      i - start < 65535
    )
      i++
    const count = i - start
    runs.push(count & 255, count >> 8, labels[start])
  }
  const file = Buffer.concat([header, Buffer.from(runs)])
  assert.equal(file[9], paths.length)
  output(resource(page.id + '.regions'), file)
  let checksum = 14695981039346656037n
  for (const b of file)
    checksum = BigInt.asUintN(64, (checksum ^ BigInt(b)) * 1099511628211n)
  console.log(
    page.id,
    paths.length,
    'paths',
    labels.length,
    'pixels',
    file.length,
    'bytes',
  )
  return {
    sha: sha.toString('hex'),
    checksum: checksum.toString(16),
    count: paths.length,
  }
}

const keys = []
let swift =
  '// Generated by Scripts/bake-regions.mjs from the bundled Dapple artwork.\n'
swift += 'extension Artwork {\n'
const text = JSON.stringify
for (const page of pages) {
  const points = page.paperHeight ?? 440
  const height = points * scale
  const guides = page.outlines || page.layers ? lineArtwork(page, height) : []
  const guide = regions(page, height, guides)
  const key = page.id.replace(/-([a-z])/g, (_, c) => c.toUpperCase())
  keys.push(key)
  const kind =
    page.outlines || page.layers
      ? 'drawing'
      : page.lineArt
        ? 'lineIllustration'
        : 'illustration'
  swift += '    static let ' + key + ' = Artwork(\n'
  swift +=
    '        id: ' + text(page.id) + ', title: ' + text(page.title) + ',\n'
  swift += '        description: ' + text(page.description) + ',\n'
  swift +=
    '        collection: ' +
    (page.collection ? text(page.collection) : 'nil') +
    ', category: ' +
    text(page.category) +
    ', difficulty: .' +
    page.difficulty.toLowerCase() +
    ',\n'
  swift +=
    '        keywords: [' +
    page.keywords.map((x) => text(x)).join(', ') +
    '],\n'
  swift +=
    '        kind: .' +
    kind +
    ', heightPoints: ' +
    points +
    ', sourceRegions: ' +
    guide.count +
    ',\n'
  swift += '        guideHash: "' + guide.sha + '",\n'
  swift += '        rasterChecksum: 0x' + guide.checksum + ')\n\n'
}
swift += '    static let all: [Artwork] = [\n'
for (let i = 0; i < keys.length; i += 4)
  swift +=
    '        ' +
    keys
      .slice(i, i + 4)
      .map((k) => '.' + k)
      .join(', ') +
    ',\n'
swift += '    ]\n}\n'
output(
  new URL('../Sources/DappleCore/Artwork+Pages.swift', import.meta.url),
  swift,
)
