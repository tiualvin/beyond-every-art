import { isDeepStrictEqual } from 'node:util'

import { parseFragment, type DefaultTreeAdapterTypes } from 'parse5'

import { COMPARISON_TABLE_BLOCK, EMBED_BLOCK } from '../../blocks/schema'
import {
  parseInlineMarkdown,
  type InlineNode,
} from '../content/inline-markdown'
import { isEmptyRichText } from '../content/richtext'
import { isBlockNode } from '../mcp/blocks'
import { DEFAULT_LOCALE } from './locales'
import { inLocale } from './publishing'

export const LOCALE_WORK_FIELD_LABELS = {
  title: 'Title',
  body: 'Body',
  excerpt: 'Excerpt',
  structuredBlocks: 'Structured blocks',
  links: 'Links',
  seoTitle: 'SEO title',
  metaDescription: 'Meta description',
  sharedMedia: 'Body media',
} as const

export type LocaleWorkField = keyof typeof LOCALE_WORK_FIELD_LABELS

type Row = Record<string, unknown>
type Signals = {
  structuredBlocks: unknown[]
  links: unknown[]
  sharedMedia: unknown[]
}
type Body =
  | { kind: 'lexical'; value: unknown }
  | { kind: 'html'; value: string }
  | { kind: 'empty' }
type HtmlNode = DefaultTreeAdapterTypes.ChildNode

const LINK_NODES = new Set(['link', 'autolink'])
const MEDIA_ELEMENTS = new Set([
  'audio',
  'embed',
  'iframe',
  'img',
  'object',
  'source',
  'video',
])

function bodyOf(row: Row): Body {
  const content = inLocale(row.content, DEFAULT_LOCALE)
  if (!isEmptyRichText(content)) return { kind: 'lexical', value: content }
  const html = inLocale(row.legacyHTML, DEFAULT_LOCALE)
  if (typeof html === 'string' && html.trim())
    return { kind: 'html', value: html }
  return { kind: 'empty' }
}

function relationId(value: unknown): unknown {
  if (value && typeof value === 'object' && 'id' in value) {
    return value.id
  }
  return value
}

function tableLinks(nodes: InlineNode[], signals: Signals): void {
  for (const node of nodes) {
    if (node.type === 'link') signals.links.push(node.href)
    if ('children' in node) tableLinks(node.children, signals)
  }
}

/** Keep prose, links, module contents and media references comparable independently. */
function lexicalProjection(
  value: unknown,
  signals: Signals,
  blockType?: string,
  path = 'content',
): unknown {
  if (Array.isArray(value)) {
    return value.flatMap((item, index) => {
      if (!item || typeof item !== 'object') return [item]
      const node = item as Row
      const position = `${path}.${index}`
      if (isBlockNode(node)) {
        const fields = { ...node.fields }
        delete fields.blockName
        delete fields.id
        const { blockType } = fields
        signals.structuredBlocks.push({
          index,
          blockType,
          fields: lexicalProjection(fields, signals, blockType, position),
        })
        return []
      }
      if (typeof node.type === 'string' && LINK_NODES.has(node.type)) {
        const children = lexicalProjection(
          node.children,
          signals,
          blockType,
          position,
        )
        signals.links.push({
          target: node.fields ?? node.url,
          anchor: children,
          position,
        })
        return Array.isArray(children) ? children : []
      }
      if (node.type === 'upload' && node.relationTo === 'media') {
        signals.sharedMedia.push({ media: relationId(node.value), position })
        return []
      }
      return [lexicalProjection(item, signals, blockType, position)]
    })
  }
  if (!value || typeof value !== 'object') return value
  const projected: Row = {}
  for (const [key, item] of Object.entries(value)) {
    const position = `${path}.${key}`
    if (blockType && key === 'image') {
      if (item != null) {
        signals.sharedMedia.push({ media: relationId(item), position })
      }
      continue
    }
    if (blockType === EMBED_BLOCK && key === 'url') {
      if (item) signals.sharedMedia.push({ media: item, position })
      continue
    }
    if (blockType && typeof item === 'string') {
      if (['href', 'sourceURL', 'url'].includes(key)) signals.links.push(item)
      if (
        blockType === COMPARISON_TABLE_BLOCK &&
        ['label', 'value'].includes(key)
      ) {
        tableLinks(parseInlineMarkdown(item), signals)
      }
    }
    projected[key] = lexicalProjection(item, signals, blockType, position)
  }
  return projected
}

function htmlProjection(
  nodes: HtmlNode[],
  signals: Signals,
  path = 'html',
): unknown[] {
  return nodes.flatMap<unknown>((node, index) => {
    if ('value' in node) return [node.value]
    if (!('tagName' in node)) return []
    const attributes = Object.fromEntries(
      node.attrs.map(({ name, value }) => [name, value]),
    )
    const position = `${path}.${index}`
    const children = htmlProjection(node.childNodes, signals, position)
    if (node.tagName === 'a' && attributes.href) {
      signals.links.push({ target: attributes, anchor: children, position })
      return children
    }
    const isMedia = MEDIA_ELEMENTS.has(node.tagName)
    if (isMedia) {
      signals.sharedMedia.push({ tag: node.tagName, attributes, position })
      return children
    }
    return [{ tag: node.tagName, attributes, children }]
  })
}

function projectBody(body: Body) {
  const signals: Signals = { structuredBlocks: [], links: [], sharedMedia: [] }
  switch (body.kind) {
    case 'lexical':
      return { body: lexicalProjection(body.value, signals), ...signals }
    case 'html':
      return {
        body: htmlProjection(parseFragment(body.value).childNodes, signals),
        ...signals,
      }
    case 'empty':
      return { body: null, ...signals }
  }
}

/** Compare the English fields of two stored, all-locales post snapshots. */
export function diffEnglishFields(before: Row, after: Row): LocaleWorkField[] {
  const changed = new Set<LocaleWorkField>()
  const localizedFields = [
    ['title', 'title'],
    ['excerpt', 'excerpt'],
    ['seoTitle', 'metaTitle'],
    ['metaDescription', 'metaDescription'],
  ] as const
  for (const [key, name] of localizedFields) {
    if (
      (inLocale(before[name], DEFAULT_LOCALE) ?? null) !==
      (inLocale(after[name], DEFAULT_LOCALE) ?? null)
    ) {
      changed.add(key)
    }
  }

  const previous = bodyOf(before)
  const current = bodyOf(after)
  if (!isDeepStrictEqual(previous, current)) {
    const left = projectBody(previous)
    const right = projectBody(current)
    for (const key of [
      'body',
      'structuredBlocks',
      'links',
      'sharedMedia',
    ] as const) {
      if (!isDeepStrictEqual(left[key], right[key])) changed.add(key)
    }
  }
  // featuredImage belongs to the article-level cover report.
  return (Object.keys(LOCALE_WORK_FIELD_LABELS) as LocaleWorkField[]).filter(
    (field) => changed.has(field),
  )
}
