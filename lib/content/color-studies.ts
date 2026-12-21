import type { BodyNode, BodyRoot } from './body'
import { keptAnchor } from './headings'

// The guide's translations retain these Ghost anchors. Match the complete
// set, never translated heading text, guessed section numbers or database IDs.
const lessons = [
  {
    name: 'mixing',
    anchor: 'the-traditional-color-wheel-and-its-limitations',
    filename: 'rgb-additive-cmy-subtractive-color-diagram.png',
    after: 4,
  },
  {
    name: 'dimensions',
    anchor: 'color-dimensions-hue-value-and-saturation',
    filename: 'hue-lightness-chroma-controlled-swatches.png',
    after: 1,
  },
  {
    name: 'contrast',
    anchor: 'simultaneous-contrast-and-context-effects',
    filename: 'identical-gray-contrasting-surrounds.png',
    after: 1,
  },
] as const

export type Study = (typeof lessons)[number]['name']
type Placement = { study: Study; original: boolean }

export function studyPlacements(body: BodyRoot) {
  const placements = new Map<BodyNode, Placement>()
  const nodes = body.root.children ?? []
  const sections = nodes.flatMap((node, index) =>
    node.type === 'heading' && node.tag === 'h2'
      ? [{ index, anchor: keptAnchor(node) }]
      : [],
  )
  const matches = lessons.map((lesson) =>
    sections.findIndex((s) => s.anchor === lesson.anchor),
  )
  if (matches.some((index) => index < 0)) return placements

  for (const [i, lesson] of lessons.entries()) {
    const at = matches[i]
    const section = nodes.slice(sections[at].index + 1, sections[at + 1]?.index)
    const images = section.filter((node) => node.type === 'upload')
    const original = images.find(
      (node) =>
        (node.value as { filename?: unknown } | null)?.filename ===
        lesson.filename,
    )
    if (original) {
      placements.set(original, { study: lesson.name, original: true })
      continue
    }
    // Respect an editor's replacement illustration, including galleries.
    if (
      images.length ||
      section.some(
        (node) =>
          node.type === 'block' &&
          ['gallery', 'media-text'].includes(node.fields?.blockType ?? ''),
      )
    )
      continue
    const paragraphs = section.filter(
      (node) => node.type === 'paragraph' && node.children?.length,
    )
    const target = paragraphs[lesson.after - 1] ?? paragraphs[0]
    if (target) placements.set(target, { study: lesson.name, original: false })
  }
  return placements
}

type Segment =
  { body: BodyRoot; study?: undefined } | { study: Study; original?: BodyNode }

// Run after ad planning. Every original node stays in the same ad chunk.
// The normal RichText path still allocates every heading and FAQ anchor.
export function studySegments(
  part: BodyRoot,
  placements: Map<BodyNode, Placement>,
): Segment[] {
  if (!placements.size) return [{ body: part }]
  const nodes = part.root.children ?? []
  const segments: Segment[] = []
  let start = 0
  function flush(end: number) {
    if (end > start)
      segments.push({
        body: { root: { ...part.root, children: nodes.slice(start, end) } },
      })
  }
  for (const [index, node] of nodes.entries()) {
    const match = placements.get(node)
    if (!match) continue
    flush(match.original ? index : index + 1)
    segments.push({
      study: match.study,
      original: match.original ? node : undefined,
    })
    start = index + 1
  }
  flush(nodes.length)
  return segments
}
