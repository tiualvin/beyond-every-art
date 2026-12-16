type Insets = { top: number; bottom: number; left: number; right: number }

export type EditorLayout = ReturnType<typeof editorLayout>

export function editorLayout(
  { width, height }: { width: number; height: number },
  insets: Insets,
  fontScale: number,
  android: boolean,
) {
  const available = width - insets.left - insets.right
  const landscape = width > height && available >= 440
  const compact = height < 550
  const pocket = landscape && (compact || available < 740)
  const top = Math.max(insets.top + 6, compact ? 6 : 12)
  const bottom = Math.max(compact ? 6 : 12, insets.bottom + 2)
  const scale = Math.max(1, Math.min(fontScale, 1.6))
  const lineWidth = Math.ceil(82 * scale)
  const gutter = available < 376 ? 2 : 8
  const dockWidth = Math.min(580, available - 2 * gutter)
  const separate = !landscape && dockWidth - 12 - lineWidth < 6 * 44

  // Reserve the largest tool footprint once. Neither the open panel nor the
  // current tool participates in fitting, including on the first measured frame.
  const edge = insets.right + (pocket ? Math.max(8, 22 - insets.right) : 12)
  // The four adjustment rows and footer need five full 44 pt targets.
  // Spend spare space on margins only after accounting for system bars.
  const tight = pocket && height - insets.top - insets.bottom < 300
  const backTop = tight ? insets.top + 2 : Math.max(10, insets.top + 4)
  const dockBottom = tight ? insets.bottom + 2 : Math.max(24, insets.bottom + 6)
  const railWidth = 54
  const panelWidth = 232 // Five 44 pt controls, plus the rim and both margins.
  const panelRight = pocket ? edge : edge + railWidth + 10
  const panelHeight = pocket
    ? height - dockBottom - backTop - 48
    : height - top - bottom
  const reserve = panelRight + panelWidth + (pocket ? 4 : 0)
  const panelPadding = Math.min(
    5,
    Math.max(0, Math.floor((panelHeight - 5 * 44 - 3) / 2)),
  )
  const controls = landscape
    ? {
        left:
          insets.left +
          (pocket
            ? 0
            : Math.max(
                110,
                Math.min(
                  330,
                  available -
                    (reserve - insets.right) -
                    (height - insets.top - insets.bottom) * 0.7,
                ),
              )),
        right: reserve,
        top: Math.max(insets.top, pocket ? 11.5 : 0),
        bottom: Math.max(insets.bottom, pocket ? 11.5 : 0),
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
    pocket,
    top,
    bottom,
    gutter,
    lineWidth,
    separate,
    controls,
    edge,
    backTop,
    dockBottom,
    railWidth,
    panelWidth,
    panelHeight,
    panelPadding,
    panelRight,
    left: insets.left + 12,
  }
}
