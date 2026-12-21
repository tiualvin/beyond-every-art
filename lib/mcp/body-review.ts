import { toArticleBody } from '../content/body'
import { htmlToPlainText, richTextToPlainText } from '../content/plain-text'
import { compareAnchors } from './anchors'
import type { EditorState } from './markdown'

/**
 * Whether the page renders this article from its migrated Ghost HTML.
 *
 * Asked of the renderer rather than decided here. `legacyHTML` being set is not
 * the question: the rich-text body wins whenever it holds anything, so a
 * migrated article that has since been rewritten in the editor renders from
 * `content` — and a check on `legacyHTML` alone told the agent its edits would
 * not reach the page when they were the only thing that would.
 */
export function rendersFromLegacyHTML(doc: Record<string, unknown>): boolean {
  return (
    toArticleBody(
      {
        content: doc.content,
        legacyHTML: doc.legacyHTML as string | null | undefined,
        title: doc.title as string | null | undefined,
      },
      { preview: true },
    ).kind === 'html'
  )
}

/** Every media id an article shows: its cover, body images, module images. */
export function imagesIn(
  content: unknown,
  featuredImage: unknown,
): Array<number | string> {
  const found = new Set<number | string>()
  const add = (value: unknown) => {
    const id =
      value && typeof value === 'object' && 'id' in value
        ? (value as { id: unknown }).id
        : value
    if (typeof id === 'number' || (typeof id === 'string' && id)) found.add(id)
  }
  add(featuredImage)
  const walk = (value: unknown, key?: string) => {
    if (Array.isArray(value)) return value.forEach((item) => walk(item))
    if (!value || typeof value !== 'object') return
    const node = value as Record<string, unknown>
    if (node.type === 'upload' && node.relationTo === 'media') add(node.value)
    for (const [k, v] of Object.entries(node)) {
      if (k === 'image' && key !== 'image') add(v)
      walk(v, k)
    }
  }
  walk(content)
  return [...found]
}

// Compare body references only. A shared cover can also appear inline.
export function reviewBody(
  current: Record<string, unknown>,
  next: EditorState,
) {
  const before = new Set(imagesIn(current.content, null).map(String))
  const after = new Set(imagesIn(next, null).map(String))
  const legacy = rendersFromLegacyHTML(current)
  const oldText = legacy
    ? htmlToPlainText(String(current.legacyHTML))
    : richTextToPlainText(current.content)
  const newText = richTextToPlainText(next)
  return {
    rendersFromLegacyHTML: legacy,
    plainText: {
      changed: oldText !== newText,
      beforeLength: oldText.length,
      afterLength: newText.length,
    },
    anchors: compareAnchors(current.content as EditorState | null, next),
    bodyMediaIds: {
      added: [...after].filter((id) => !before.has(id)),
      removed: [...before].filter((id) => !after.has(id)),
    },
  }
}
