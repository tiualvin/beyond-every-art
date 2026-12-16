// Offline asset tool only. Pin the identical path sampler used by #270.
// node Scripts/bake-regions.mjs /path/to/tools/node_modules [--check]
import { createHash } from 'node:crypto'
import { readFileSync, writeFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { resolve } from 'node:path'
import assert from 'node:assert/strict'

const local = createRequire(resolve(process.argv[2], 'generator.cjs'))
const init = local('canvaskit-wasm')
const sk = await init()
const source = new URL('../App/Resources/bakery-nap.json', import.meta.url)
const target = new URL('../App/Resources/bakery-nap.regions', import.meta.url)
const raw = readFileSync(source)
const paths = JSON.parse(raw)
assert.equal(paths.length, 214)

const scale = 3
const width = 360 * scale,
  height = 535 * scale
const labels = Buffer.alloc(width * height)
// #270 renders the inset illustration with a ten-point corner radius.
for (let y = 0; y < height; ++y) {
  for (let x = 0; x < width; ++x) {
    const u = Math.max(0, Math.abs(180 - (x + 0.5) / scale) - 159)
    const v = Math.max(0, Math.abs(267.5 - (y + 0.5) / scale) - 244.5)
    if (u * u + v * v <= 100) labels[y * width + x] = 255
  }
}
for (const [i, [left, top, right, bottom, svg]] of paths.entries()) {
  const path = sk.Path.MakeFromSVGString(svg)
  assert(path)
  for (let y = Math.floor(top * scale); y < Math.ceil(bottom * scale); y++) {
    for (let x = Math.floor(left * scale); x < Math.ceil(right * scale); x++) {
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
      ) {
        labels[p] = i + 1
      }
    }
  }
  path.delete()
}

const header = Buffer.alloc(42)
header.write('DPR1')
header.writeUInt16LE(width, 4)
header.writeUInt16LE(height, 6)
header[8] = scale
header[9] = paths.length
createHash('sha256').update(raw).digest().copy(header, 10)
const runs = []
for (let i = 0; i < labels.length;) {
  const start = i
  while (i < labels.length && labels[i] === labels[start] && i - start < 65535)
    i++
  const count = i - start
  runs.push(count & 255, count >> 8, labels[start])
}
const file = Buffer.concat([header, Buffer.from(runs)])
if (process.argv.includes('--check'))
  assert.deepEqual(file, readFileSync(target))
else writeFileSync(target, file)
console.log(labels.length, 'guide pixels,', file.length, 'encoded bytes')
console.log('Guide SHA-256', createHash('sha256').update(file).digest('hex'))
