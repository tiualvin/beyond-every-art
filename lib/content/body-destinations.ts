import { parseFragment, type DefaultTreeAdapterTypes } from 'parse5'

import { mapLinks } from '@/lib/i18n/links'

import type { ArticleBody } from './body'

// Use the resolved body, after translation/withholding. Compare local paths,
// keeping the language prefix and ignoring tracking codes and fragments.
export function bodyDestinations(
  body: ArticleBody,
  site: string,
  current: string,
) {
  const paths = new Set([current])
  const base = new URL(current, site)
  const host = (url: URL) => url.hostname.replace(/^www\./, '')
  function add(href: string) {
    try {
      const url = new URL(href, base)
      if (/^https?:$/.test(url.protocol) && host(url) === host(base)) {
        paths.add(decodeURI(url.pathname).replace(/\/*$/, '/'))
      }
    } catch {
      // A malformed legacy link must not prevent the article from rendering.
    }
  }
  if (body.kind === 'lexical') {
    mapLinks(body.content, (href) => {
      add(href)
      return 'keep'
    })
  } else if (body.kind === 'html' && /<a\b/i.test(body.html)) {
    function visit(node: DefaultTreeAdapterTypes.ChildNode) {
      if ('tagName' in node && node.tagName === 'a') {
        const href = node.attrs.find((a) => a.name === 'href')?.value
        if (href) add(href)
      }
      if ('childNodes' in node) node.childNodes.forEach(visit)
    }
    parseFragment(body.html).childNodes.forEach(visit)
  }
  return paths
}
