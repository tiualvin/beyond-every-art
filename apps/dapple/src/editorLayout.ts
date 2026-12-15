type Insets = { top: number; bottom: number; left: number; right: number }

// Six independent tools need comfortable targets even with large text.
// Keep the line switch in the dock when it fits, and give it a row of
// its own before making any of the targets smaller.
export function editorLayout(
  { width, height }: { width: number; height: number },
  insets: Insets,
  fontScale: number,
  android: boolean,
) {
  const available = width - insets.left - insets.right
  const landscape = width > height && available >= 515
  const compact = height < 550
  const top = Math.max(insets.top + 6, compact ? 6 : 12)
  const bottom = Math.max(compact ? 6 : 12, insets.bottom + 2)
  const scale = Math.max(1, Math.min(fontScale, 1.6))
  const lineWidth = Math.ceil(82 * scale)
  const gutter = available < 376 ? 2 : 8
  const dockWidth = Math.min(580, available - 2 * gutter)
  const separate = !landscape && dockWidth - 12 - lineWidth < 6 * 44
  const railWidth = Math.ceil(72 * Math.min(scale, 1.3))
  const leftWidth = Math.max(94, lineWidth + 10)
  const controls = landscape
    ? {
        left: insets.left + leftWidth + 12,
        right: insets.right + railWidth + 12,
        top: insets.top,
        bottom: insets.bottom,
      }
    : {
        ...insets,
        top: top + (android ? 48 : 46),
        bottom: bottom + 68 + (separate ? 52 : 0),
      }
  return {
    available,
    landscape,
    compact,
    top,
    bottom,
    gutter,
    lineWidth,
    separate,
    railWidth,
    leftWidth,
    controls,
  }
}
