import { Image, Pressable, StyleSheet, Text, View } from 'react-native'
import type { ReactNode } from 'react'
import Feather from '@expo/vector-icons/Feather'
import MaterialCommunityIcons from '@expo/vector-icons/MaterialCommunityIcons'

import { android } from './theme'
import { Material, rim, useDapple } from './ui'

export type Tool = 'draw' | 'move' | 'erase'

export function LineSwitch({
  placement,
  width,
}: {
  placement: 'dock' | 'rail' | 'row'
  width?: number
}) {
  const { theme, preferences, update, feedback } = useDapple()
  const on = preferences.insideLines
  const floating = placement !== 'dock'
  const row = placement === 'row'
  const ink = on ? theme.onAccent : theme.heading
  return (
    <Pressable
      accessibilityRole="switch"
      accessibilityLabel="Stay inside the lines"
      accessibilityState={{ checked: on }}
      onPress={() => {
        feedback()
        update({ insideLines: !on })
      }}
      style={({ pressed }) => [
        styles.lines,
        floating && [styles.floating, rim(theme)],
        placement === 'rail' && { width: '100%' },
        row && styles.lineRow,
        width !== undefined && { width },
        pressed && styles.pressed,
      ]}
    >
      {floating && <Material />}
      <View
        style={[
          styles.state,
          {
            backgroundColor: on ? theme.accent : theme.field,
            borderColor: on ? theme.accent : theme.muted,
          },
          on && { flexDirection: 'row-reverse' },
        ]}
      >
        <View style={[styles.dot, { backgroundColor: ink }]} />
        <Text
          maxFontSizeMultiplier={1.6}
          style={[styles.stateName, { color: ink }]}
        >
          {on ? 'On' : 'Off'}
        </Text>
      </View>
      <Text
        maxFontSizeMultiplier={1.6}
        style={[
          styles.lineName,
          { color: theme.heading },
          row && styles.rowName,
        ]}
      >
        Stay in lines
      </Text>
    </Pressable>
  )
}

export function FitButton({
  onFit,
  shortcut,
}: {
  onFit: () => void
  shortcut?: 'full' | 'short'
}) {
  const { theme } = useDapple()
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={shortcut ? 'Fit zoomed paper' : 'Fit paper'}
      accessibilityHint="Fit the page and hide all tools. Tap with two fingers to bring them back."
      style={({ pressed }) => [
        styles.button,
        styles.fit,
        rim(theme),
        pressed && styles.pressed,
      ]}
      onPress={onFit}
    >
      <Material />
      <Feather name="maximize" size={18} color={theme.heading} />
      <Text
        style={[styles.modeLabel, { color: theme.heading }]}
        maxFontSizeMultiplier={1.3}
      >
        {shortcut === 'full' ? 'Fit paper' : 'Fit'}
      </Text>
    </Pressable>
  )
}

export function EditorHeader({
  paper,
  compact,
  rail,
  onBack,
  onMode,
  onFit,
}: {
  paper: boolean
  compact: boolean
  rail: boolean
  onBack: () => void
  onMode: (paper: boolean) => void
  onFit: () => void
}) {
  const { theme } = useDapple()
  return (
    <View
      pointerEvents="box-none"
      style={[
        styles.header,
        compact && { paddingHorizontal: 4, gap: 3 },
        rail && styles.headerRail,
      ]}
    >
      <Pressable
        accessibilityLabel="Back"
        accessibilityRole="button"
        onPress={onBack}
        style={({ pressed }) => [
          styles.button,
          styles.back,
          rim(theme),
          pressed && styles.pressed,
        ]}
      >
        <Material />
        <Feather
          name={android ? 'arrow-left' : 'chevron-left'}
          size={24}
          color={theme.heading}
        />
      </Pressable>
      <View
        style={[
          styles.button,
          styles.modes,
          rail && styles.modesRail,
          rim(theme),
        ]}
      >
        <Material />
        {(['Paper', 'Fixed'] as const).map((label) => {
          const movable = label === 'Paper'
          const selected = paper === movable
          const color = selected
            ? android
              ? theme.accent
              : theme.onAccent
            : theme.muted
          return (
            <Pressable
              key={label}
              accessibilityRole="button"
              accessibilityLabel={label + ' mode'}
              accessibilityState={{ selected }}
              onPress={() => onMode(movable)}
              style={[
                styles.mode,
                rail && styles.modeRail,
                selected && {
                  backgroundColor: android ? theme.selected : theme.accent,
                },
              ]}
            >
              {movable ? (
                <MaterialCommunityIcons
                  name="note-outline"
                  size={18}
                  color={color}
                  style={styles.sheetIcon}
                />
              ) : (
                <Feather name="lock" size={15} color={color} />
              )}
              {(!compact || rail) && (
                <Text
                  numberOfLines={1}
                  adjustsFontSizeToFit
                  maxFontSizeMultiplier={1.3}
                  style={[
                    styles.modeLabel,
                    { color, fontWeight: selected ? '600' : '500' },
                  ]}
                >
                  {label}
                </Text>
              )}
            </Pressable>
          )
        })}
      </View>
      <FitButton onFit={onFit} />
      {rail && <LineSwitch placement="rail" />}
    </View>
  )
}

function Action({
  title,
  rail,
  disabled,
  selected,
  onPress,
  onLongPress,
  children,
}: {
  title: string
  rail: boolean
  disabled?: boolean
  selected?: boolean
  onPress: () => void
  onLongPress?: () => void
  children: ReactNode
}) {
  const { theme, feedback } = useDapple()
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={title}
      accessibilityHint={
        onLongPress ? 'Hold for zoom and rotation controls.' : undefined
      }
      accessibilityState={{ selected, disabled }}
      disabled={disabled}
      onPress={() => {
        feedback()
        onPress()
      }}
      onLongPress={onLongPress}
      style={({ pressed }) => [
        styles.action,
        rail && { minHeight: 0, borderRadius: 22, gap: 0 },
        selected && !android && { backgroundColor: theme.tool },
        disabled && styles.disabled,
        pressed && styles.pressed,
      ]}
    >
      <View
        style={[
          styles.icon,
          rail && { height: 26 },
          android && selected && { backgroundColor: theme.tool },
        ]}
      >
        {children}
      </View>
      <Text
        numberOfLines={1}
        adjustsFontSizeToFit
        maxFontSizeMultiplier={1.3}
        style={[
          styles.actionLabel,
          { color: selected && android ? theme.accent : theme.heading },
        ]}
      >
        {title}
      </Text>
    </Pressable>
  )
}

const tools = [
  { tool: 'draw', title: 'Brush', image: require('../assets/icons/draw.png') },
  { tool: 'move', title: 'Move', image: require('../assets/icons/move.png') },
  {
    tool: 'erase',
    title: 'Erase',
    image: require('../assets/icons/erase.png'),
  },
] as const

export function Toolbar({
  tool,
  rail,
  lineWidth,
  paper,
  color,
  canUndo,
  canRedo,
  onUndo,
  onRedo,
  onTool,
  onAdjust,
  onColor,
}: {
  tool: Tool
  rail: boolean
  lineWidth?: number
  paper: boolean
  color: string
  canUndo: boolean
  canRedo: boolean
  onUndo: () => void
  onRedo: () => void
  onTool: (tool: Tool) => void
  onAdjust: () => void
  onColor: () => void
}) {
  const { theme } = useDapple()
  return (
    <View
      style={[
        styles.toolbar,
        rail && styles.toolbarRail,
        rim(theme),
        { boxShadow: '0px 6px 18px ' + theme.shadow },
      ]}
    >
      <Material radius={rail || android ? 28 : 40} />
      <Action rail={rail} title="Undo" disabled={!canUndo} onPress={onUndo}>
        <Feather name="corner-up-left" size={24} color={theme.heading} />
      </Action>
      <Action rail={rail} title="Redo" disabled={!canRedo} onPress={onRedo}>
        <Feather name="corner-up-right" size={24} color={theme.heading} />
      </Action>
      {tools.map((item) => (
        <Action
          key={item.tool}
          rail={rail}
          title={item.title}
          selected={tool === item.tool}
          disabled={item.tool === 'move' && !paper}
          onPress={() => onTool(item.tool)}
          onLongPress={item.tool === 'move' ? onAdjust : undefined}
        >
          <Image
            accessible={false}
            source={item.image}
            style={styles.sticker}
          />
        </Action>
      ))}
      {lineWidth !== undefined && (
        <LineSwitch placement="dock" width={lineWidth} />
      )}
      <Action rail={rail} title="Color" onPress={onColor}>
        <View
          style={[
            styles.swatch,
            {
              backgroundColor: color,
              borderColor: theme.dark ? '#FFD4C9' : '#8F313E',
            },
          ]}
        />
      </Action>
    </View>
  )
}

const styles = StyleSheet.create({
  header: {
    width: '100%',
    maxWidth: 600,
    alignSelf: 'center',
    paddingHorizontal: 14,
    gap: 7,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
  },
  button: {
    height: android ? 48 : 46,
    borderRadius: 26,
    overflow: 'hidden',
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
  },
  headerRail: {
    flexDirection: 'column',
    paddingHorizontal: 0,
    gap: 6,
  },
  back: { width: android ? 48 : 45 },
  fit: { minWidth: 68, paddingHorizontal: 11, gap: 6 },
  modes: { width: 190, maxWidth: '55%', flexShrink: 1, padding: 3 },
  modesRail: {
    flexDirection: 'column',
    height: 100,
    width: '100%',
    maxWidth: '100%',
  },
  modeRail: { width: '100%', height: undefined },
  mode: {
    flex: 1,
    height: '100%',
    borderRadius: 24,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 5,
    paddingHorizontal: 3,
  },
  modeLabel: { fontSize: 14, fontWeight: '600', flexShrink: 1 },
  sheetIcon: { transform: [{ rotate: '-15deg' }] },
  toolbar: {
    minHeight: 66,
    width: '100%',
    maxWidth: 580,
    alignSelf: 'center',
    borderRadius: android ? 28 : 44,
    padding: 5,
    flexDirection: 'row',
    alignItems: 'stretch',
    overflow: 'hidden',
  },
  action: {
    flex: 1,
    minHeight: 54,
    borderRadius: 34,
    alignItems: 'center',
    justifyContent: 'center',
    gap: android ? 2 : 1,
  },
  toolbarRail: {
    flexDirection: 'column',
    height: '100%',
    maxHeight: 414,
    borderRadius: 29,
    padding: 4,
  },
  icon: {
    width: '100%',
    height: 29,
    borderRadius: 18,
    justifyContent: 'center',
    alignItems: 'center',
  },
  sticker: { width: 28, height: 28 },
  swatch: { width: 26, height: 26, borderRadius: 13, borderWidth: 1 },
  actionLabel: {
    fontSize: android ? 12 : 11.5,
    lineHeight: 15,
    fontWeight: '500',
  },
  lines: {
    justifyContent: 'center',
    alignItems: 'center',
    minHeight: 44,
    gap: 3,
  },
  floating: {
    paddingVertical: 6,
    borderRadius: 24,
    overflow: 'hidden',
  },
  lineRow: {
    flexDirection: 'row-reverse',
    paddingHorizontal: 12,
    gap: 9,
    flexShrink: 1,
  },
  state: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    minWidth: 50,
    gap: 5,
    paddingHorizontal: 5,
    paddingVertical: 3,
    borderWidth: 1,
    borderRadius: 22,
  },
  dot: { width: 13, height: 13, borderRadius: 7 },
  stateName: { fontSize: 12, fontWeight: '700' },
  lineName: {
    fontSize: 13,
    fontWeight: '600',
    textAlign: 'center',
    flexShrink: 1,
  },
  rowName: { fontSize: 14 },
  disabled: { opacity: 0.45 },
  pressed: { opacity: 0.7 },
})
