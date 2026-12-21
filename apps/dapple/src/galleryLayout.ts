import type { Gallery } from './catalog'

export const columnGap = 12
export const coverCaption = { lineHeight: 21, marginTop: 6 }
export const androidSearchHeight = 50
export const androidHeroGap = 12

type Viewport = {
  width: number
  height: number
  fontScale: number
  android: boolean
  tab: Gallery
  hasHero: boolean
}

// The references show two rows above the tabs. Keep text and controls at their
// natural sizes and share small changes in safe height across the illustrations.
// Limit the crop and let shorter screens scroll.
export function galleryLayout({
  width,
  height,
  fontScale,
  android,
  tab,
  hasHero,
}: Viewport) {
  const columns =
    fontScale > 1.55 && width < 420
      ? 1
      : width >= 700
        ? 4
        : width >= 540
          ? 3
          : 2
  const tileWidth = (width - (columns - 1) * columnGap) / columns
  const library = tab === 'Library'
  const filterHeight = hasHero ? (android ? 53 : 50) : android ? 61 : 55
  const gridTop = library ? 13 : 17
  const rowGap = library ? 17 : 21
  const hero = hasHero ? Math.min(330, width * (android ? 0.535 : 0.684)) : 0
  const tile = tileWidth * (library ? 0.91 : tab === 'Favorites' ? 1.22 : 1.17)
  const search = android ? androidSearchHeight + androidHeroGap : 0
  let scale = 1
  if (hasHero && columns === 2) {
    const caption = coverCaption.lineHeight * fontScale + coverCaption.marginTop
    const clearance = android ? 11 : 17
    const reserved =
      search + filterHeight + gridTop + rowGap + caption * 2 + clearance
    const available = height - reserved
    const preferred = hero + 2 * tile
    if (Math.abs(available - preferred) > 1) {
      scale = Math.min(1.06, Math.max(0.84, available / preferred))
    }
  }
  // In landscape the width-based cover can put Continue under the tab bar.
  // Reserve the filters first, keeping enough room for the iOS search overlay.
  const coverSpace = height - search - filterHeight - gridTop
  const heroLimit = Math.max(android ? 88 : 116, coverSpace)
  return {
    tileWidth,
    tileHeight: tile * scale,
    heroHeight: Math.min(hero * scale, heroLimit),
    filterHeight,
    gridTop,
    rowGap,
  }
}
