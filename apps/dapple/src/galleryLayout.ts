import type { Gallery } from './catalog'

export const columnGap = 12
export const coverCaption = { lineHeight: 21, marginTop: 6 }
export const androidSearchHeight = 50
export const androidHeroGap = 12
export const easyRowHeight = 54
export const dailyRow = { marginTop: 13, padding: 10, thumbnail: 58 }
export const dailyRowHeight =
  dailyRow.marginTop + 2 * dailyRow.padding + dailyRow.thumbnail

type Viewport = {
  width: number
  height: number
  fontScale: number
  android: boolean
  tab: Gallery
  hasHero: boolean
  firstDrawing?: boolean
  daily?: boolean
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
  firstDrawing = false,
  daily = false,
}: Viewport) {
  // In a short landscape window the easy-start button can share the cover
  // with its title. A second row would place the filters under the tabs.
  const easyOnCover =
    firstDrawing && height < 400 && width >= 420 * Math.min(fontScale, 1.5)
  const contentHeight =
    height - (firstDrawing && !easyOnCover ? easyRowHeight : 0)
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
    const available = contentHeight - reserved - (daily ? dailyRowHeight : 0)
    const preferred = hero + 2 * tile
    if (Math.abs(available - preferred) > 1) {
      const ratio = available / preferred
      // With the daily feature, reserve two rows on regular phones and a
      // single full row on shorter screens rather than shaving off captions.
      const single = (available + rowGap + caption) / (hero + tile)
      scale =
        daily && height >= 480
          ? Math.min(1.06, ratio >= 0.66 ? ratio : Math.max(0.74, single))
          : Math.min(1.06, Math.max(0.84, ratio))
    }
  }
  // In landscape the width-based cover can put Continue under the tab bar.
  // Reserve the filters first, keeping enough room for the iOS search overlay.
  const coverSpace = contentHeight - search - filterHeight - gridTop
  const heroLimit = Math.max(android ? 88 : 116, coverSpace)
  return {
    easyOnCover,
    tileWidth,
    tileHeight: tile * scale,
    heroHeight: Math.min(hero * scale, heroLimit),
    filterHeight,
    gridTop,
    rowGap,
  }
}
