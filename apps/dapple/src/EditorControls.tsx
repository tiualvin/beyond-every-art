import { memo, useEffect, useRef } from 'react'
import type { ComponentRef } from 'react'
import {
  AccessibilityInfo,
  Platform,
  Pressable,
  StyleSheet,
  View,
} from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import FontAwesome from '@expo/vector-icons/FontAwesome'
import MaterialCommunityIcons from '@expo/vector-icons/MaterialCommunityIcons'
import {
  Canvas,
  Circle,
  Group,
  Path,
  RoundedRect,
} from '@shopify/react-native-skia'

import { BrushPicker } from './BrushPicker'
import { toolOptions } from './editorTools'
import type {
  Activation,
  DockItem,
  EditorLayout,
  Tool,
  Tray,
} from './editorTools'
import { glyphs } from './toolGlyphs'
import { Material, rim, useDapple } from './ui'

function Glass({ width, height }: { width: number; height: number }) {
  const { theme } = useDapple()
  return (
    <View
      pointerEvents="none"
      style={[
        styles.glass,
        rim(theme),
        { width, height, borderRadius: height / 2 },
        height === 40 && { top: 2 },
      ]}
    >
      <Material radius={height / 2} />
    </View>
  )
}

type ButtonRef = ComponentRef<typeof View>

// Wait for the replacement surface to mount. Use the native focus event,
// rather than an announcement that leaves focus on a removed control.
function useControlFocus(target: string) {
  const button = useRef<ButtonRef>(null)
  const previous = useRef(target)
  useEffect(() => {
    if (previous.current === target) return
    previous.current = target
    const frame = requestAnimationFrame(() => {
      const node = button.current
      if (!node) return
      if (Platform.OS === 'web') node.focus()
      else AccessibilityInfo.sendAccessibilityEvent(node, 'focus')
    })
    return () => cancelAnimationFrame(frame)
  }, [target])
  return button
}

type HeaderProps = {
  layout: EditorLayout
  paper: boolean
  onBack: () => void
  onMode: (paper: boolean) => void
  onHide: () => void
  onShow: () => void
  onFit: () => void
  showFit: boolean
  hidden: boolean
}

export function EditorHeader({
  layout,
  paper,
  onBack,
  onMode,
  onHide,
  onShow,
  onFit,
  showFit,
  hidden,
}: HeaderProps) {
  const { theme } = useDapple()
  const focus = useControlFocus(hidden ? 'show' : 'hide')
  const { column, left, top, bottom } = layout
  if (hidden)
    return (
      <Pressable
        ref={focus}
        accessibilityLabel="Show tools"
        accessibilityRole="button"
        onPress={onShow}
        style={[
          styles.circleButton,
          {
            position: 'absolute',
            right: layout.safeRight + 12,
            bottom: layout.safeBottom + 17,
          },
        ]}
      >
        <Glass width={36} height={36} />
        <FontAwesome name="paint-brush" size={18} color={theme.heading} />
      </Pressable>
    )
  return (
    <>
      <View
        pointerEvents="box-none"
        style={[styles.header, { left, top, width: column }]}
      >
        <Pressable
          accessibilityLabel="Back"
          accessibilityRole="button"
          onPress={onBack}
          style={styles.circleButton}
        >
          <Glass width={36} height={36} />
          <Feather name="chevron-left" size={20} color={theme.heading} />
        </Pressable>
        <View style={styles.modes}>
          <Glass width={104} height={34} />
          {(['Paper', 'Fixed'] as const).map((label) => {
            const movable = label === 'Paper'
            const selected = paper === movable
            const color = selected ? theme.onAccent : theme.muted
            return (
              <Pressable
                key={label}
                accessibilityRole="button"
                accessibilityLabel={label + ' mode'}
                aria-selected={selected}
                onPress={() => onMode(movable)}
                style={[
                  styles.mode,
                  { alignItems: movable ? 'flex-end' : 'flex-start' },
                ]}
              >
                <View
                  style={[
                    styles.modeFace,
                    selected && { backgroundColor: theme.accent },
                  ]}
                >
                  {movable ? (
                    <MaterialCommunityIcons
                      name="note-outline"
                      size={17}
                      color={color}
                      style={styles.sheetIcon}
                    />
                  ) : (
                    <Feather name="lock" size={15.5} color={color} />
                  )}
                </View>
              </Pressable>
            )
          })}
        </View>
        <Pressable
          ref={focus}
          accessibilityLabel="Hide tools"
          accessibilityHint="Enter full screen without moving the paper."
          accessibilityRole="button"
          onPress={onHide}
          style={styles.circleButton}
        >
          <Glass width={36} height={36} />
          <Feather name="maximize-2" size={18} color={theme.heading} />
        </Pressable>
      </View>
      {showFit && (
        <Pressable
          accessibilityLabel="Fit paper"
          accessibilityHint="Restore the whole page and keep tools visible."
          accessibilityRole="button"
          onPress={onFit}
          style={[
            styles.circleButton,
            {
              position: 'absolute',
              width: 68,
              left: left + column - 72,
              bottom: bottom + 81,
            },
          ]}
        >
          <Glass width={36} height={36} />
          <Feather name="maximize" size={19} color={theme.heading} />
        </Pressable>
      )}
    </>
  )
}

function Glyph({
  name,
  x,
  color,
  size = 19.5,
}: {
  name: keyof typeof glyphs
  x: number
  color: string
  size?: number
}) {
  return (
    <Group
      transform={[
        { translateX: x - size / 2 },
        { translateY: 22 - size / 2 },
        { scale: size / 24 },
      ]}
    >
      <Path
        path={glyphs[name]}
        color={color}
        style="stroke"
        strokeWidth={(1.72 * 24) / size}
        strokeCap="round"
        strokeJoin="round"
      />
    </Group>
  )
}

// React Native Web waits 50 ms before tracking movement by default.
// Match native so even an immediate drag away cancels a pending hold.
const pressTiming =
  Platform.OS === 'web' ? { delayPressIn: 0, delayLongPress: 500 } : undefined

const tools = {
  draw: 'Brush',
  move: 'Move',
  erase: 'Erase',
  color: 'Color',
} as const
const order = Object.keys(tools) as (keyof typeof tools)[]

type ToolbarProps = {
  layout: EditorLayout
  tool: Tool
  tray: Tray | null
  paper: boolean
  color: string
  canUndo: boolean
  canRedo: boolean
  onUndo: () => void
  onRedo: () => void
  onTool: (item: DockItem, via: Activation) => void
  onTray: (tray: Tray | null) => void
  onMove: (factor: number, turn: number) => void
}

// Draft samples update the editor on every frame. Keep static Skia
// pictures intact until the tool, color, history or geometry changes.
const ToolIcons = memo(function ToolIcons({
  width,
  tool,
  paper,
  color,
  ink,
  inverse,
}: {
  width: number
  tool: Tool
  paper: boolean
  color: string
  ink: string
  inverse: string
}) {
  const cell = width / 4
  return (
    <Canvas
      pointerEvents="none"
      accessible={false}
      style={StyleSheet.absoluteFill}
      colorSpace="srgb"
    >
      {order.map((key, i) => {
        const x = cell * (i + 0.5)
        if (key === 'color')
          return (
            <Group key={key}>
              <Circle
                cx={x}
                cy={22}
                r={10.8}
                style="stroke"
                strokeWidth={1.05}
                color={ink}
              />
              <Circle cx={x} cy={22} r={8.55} color={color} />
            </Group>
          )
        const selected = tool === key
        const expand = selected && key === 'draw'
        const tint = selected ? inverse : ink
        const span = Math.min(45, cell - 4)
        return (
          <Group key={key} opacity={!paper && key === 'move' ? 0.4 : 1}>
            {selected && (
              <RoundedRect
                x={x - span / 2}
                y={5.5}
                width={span}
                height={33}
                r={16.5}
                color={ink}
              />
            )}
            <Glyph name={key} x={expand ? x - 6 : x} color={tint} />
            {expand && (
              <Path
                path={'M' + (x + 8) + ' 24 l4 -4 4 4'}
                style="stroke"
                color={tint}
                strokeWidth={1.65}
                strokeCap="round"
                strokeJoin="round"
              />
            )}
          </Group>
        )
      })}
    </Canvas>
  )
})

const HistoryIcons = memo(function HistoryIcons({
  history,
  ink,
  canUndo,
  canRedo,
}: {
  history: number
  ink: string
  canUndo: boolean
  canRedo: boolean
}) {
  return (
    <Canvas
      pointerEvents="none"
      accessible={false}
      style={StyleSheet.absoluteFill}
      colorSpace="srgb"
    >
      <Group opacity={canUndo ? 1 : 0.42}>
        <Glyph name="undo" x={history / 4} color={ink} size={21.6} />
      </Group>
      <Group opacity={canRedo ? 1 : 0.42}>
        <Glyph name="redo" x={(3 * history) / 4} color={ink} size={21.6} />
      </Group>
    </Canvas>
  )
})

export function Toolbar({
  layout,
  tool,
  tray,
  paper,
  color,
  canUndo,
  canRedo,
  onUndo,
  onRedo,
  onTool,
  onTray,
  onMove,
}: ToolbarProps) {
  const { theme, preferences } = useDapple()
  const { tools: width, history, dock, left, gutter, bottom } = layout
  const ink = theme.dark ? '#F6F6F7' : '#29242C'
  const inverse = theme.dark ? '#19191C' : '#FFFFFF'
  const button = useControlFocus(tray ?? 'tools')
  return (
    <View
      pointerEvents="box-none"
      style={[styles.anchor, { left: left + gutter, width: dock, bottom }]}
      onAccessibilityEscape={tray ? () => onTray(null) : undefined}
    >
      {tray ? (
        <BrushPicker
          panel={tray}
          layout={layout}
          color={color}
          focus={button}
          onPanel={onTray}
          onMove={onMove}
        />
      ) : (
        <View style={[styles.pill, { width }]}>
          <Glass width={width} height={40} />
          <ToolIcons
            width={width}
            tool={tool}
            color={color}
            ink={ink}
            inverse={inverse}
            paper={paper}
          />
          {order.map((key) => {
            const selected = tool === key
            const disabled = !paper && key === 'move'
            const options = toolOptions[key] && !disabled
            const label =
              key === 'draw' ? 'Show brush options' : 'Show move options'
            return (
              <Pressable
                key={key}
                ref={selected ? button : undefined}
                accessibilityRole="button"
                accessibilityLabel={tools[key]}
                aria-valuetext={
                  key === 'draw'
                    ? preferences.brush
                    : key === 'color'
                      ? color
                      : undefined
                }
                aria-selected={key === 'color' ? undefined : selected}
                accessibilityHint={
                  options
                    ? selected
                      ? 'Tap for options.'
                      : 'Tap to select or hold for options.'
                    : undefined
                }
                accessibilityActions={
                  options && !disabled
                    ? [{ name: 'showOptions', label }]
                    : undefined
                }
                onAccessibilityAction={
                  options
                    ? (e) => {
                        if (e.nativeEvent.actionName === 'showOptions')
                          onTool(key, 'options')
                      }
                    : undefined
                }
                disabled={disabled}
                {...pressTiming}
                pressRetentionOffset={0}
                onPress={() => onTool(key, 'tap')}
                onLongPress={options ? () => onTool(key, 'hold') : undefined}
                style={pressStyle}
              />
            )
          })}
        </View>
      )}
      <View style={[styles.pill, { width: history, right: 0 }]}>
        <Glass width={history} height={40} />
        <HistoryIcons
          history={history}
          ink={ink}
          canUndo={canUndo}
          canRedo={canRedo}
        />
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Undo"
          accessibilityState={{ disabled: !canUndo }}
          disabled={!canUndo}
          onPress={onUndo}
          style={pressStyle}
        />
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Redo"
          accessibilityState={{ disabled: !canRedo }}
          disabled={!canRedo}
          onPress={onRedo}
          style={pressStyle}
        />
      </View>
    </View>
  )
}

function pressStyle({ pressed }: { pressed: boolean }) {
  return [styles.action, pressed && styles.pressed]
}

const styles = StyleSheet.create({
  glass: { position: 'absolute', overflow: 'hidden' },
  header: {
    position: 'absolute',
    paddingHorizontal: 6,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
  },
  circleButton: {
    width: 48,
    height: 48,
    alignItems: 'center',
    justifyContent: 'center',
  },
  modes: {
    width: 164,
    flexDirection: 'row',
    justifyContent: 'center',
    alignItems: 'center',
  },
  mode: { width: 82, height: 48, justifyContent: 'center' },
  modeFace: {
    width: 49,
    height: 28,
    borderRadius: 14,
    justifyContent: 'center',
    alignItems: 'center',
  },
  sheetIcon: { transform: [{ rotate: '-15deg' }] },
  anchor: { position: 'absolute', height: 136 },
  pill: {
    position: 'absolute',
    bottom: 0,
    height: 48,
    flexDirection: 'row',
    alignItems: 'center',
  },
  action: {
    flex: 1,
    height: 48,
    borderRadius: 24,
  },
  pressed: { backgroundColor: 'rgba(127,127,127,0.2)' },
})
