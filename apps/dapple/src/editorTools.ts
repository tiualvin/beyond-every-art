import type { Pose } from './paper'

export type Tray = 'brushes' | 'adjust' | 'move'
export type Tool = 'draw' | 'move' | 'erase'
export type DockItem = Tool | 'color'
export type Activation = 'tap' | 'hold' | 'options'

export const toolOptions = {
  draw: 'brushes',
  move: 'move',
  erase: null,
  color: null,
} as const

// The chevron shares the active tool's entire hit area. A named assistive
// action can also open options directly, without requiring a hold.
export function activateTool(active: Tool, item: DockItem, via: Activation) {
  if (item === 'color')
    return { tool: active, panel: 'color' as const, haptic: false }

  const panel = via === 'tap' && item !== active ? null : toolOptions[item]
  return { tool: item, panel, haptic: via === 'hold' && panel !== null }
}

type Insets = { top: number; bottom: number; left: number; right: number }
type Frame = { width: number; height: number }

export type EditorLayout = ReturnType<typeof editorLayout>

// Touch rectangles are independent of the inset 40 pt glass. At 320 pt:
// 8 | 4 × 51 | 8 | 2 × 46 | 8. History never moves when the tray expands.
export function editorLayout({ width, height }: Frame, safe: Insets) {
  const available = width - safe.left - safe.right
  const landscape = width > height && available >= 480
  const column = Math.min(available, landscape ? 320 : 368)
  const gutter = Math.min(8, Math.max(0, (column - 296) / 2))
  const dock = column - 2 * gutter
  const history = dock >= 304 ? 92 : 88
  const tools = dock - history - 8
  const left =
    safe.left + (landscape ? available - column : (available - column) / 2)
  const top = safe.top + 1
  const bottom = safe.bottom + 2

  // Fit once against the largest tray, even while the dock is closed. A
  // landscape phone has room for the same controls beside the entire sheet.
  const controls = landscape
    ? {
        ...safe,
        left:
          safe.left +
          Math.min(column, Math.max(0, available - column - height)),
        right: safe.right + column,
      }
    : { ...safe, top: safe.top + 52, bottom: safe.bottom + 132 }

  return {
    safeRight: safe.right,
    safeBottom: safe.bottom,
    landscape,
    column,
    dock,
    gutter,
    tools,
    history,
    left,
    top,
    bottom,
    controls,
  }
}

// A translation alone needs Fit too. Ignore subpixel drift and whole turns.
export function needsFit(pose: Pose, fitted: Pose) {
  const angle = pose.angle - fitted.angle
  return (
    Math.hypot(pose.x - fitted.x, pose.y - fitted.y) > 0.5 ||
    Math.abs(pose.scale - fitted.scale) > 0.001 ||
    Math.abs(Math.atan2(Math.sin(angle), Math.cos(angle))) > 0.001
  )
}
