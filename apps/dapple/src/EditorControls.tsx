import { Image, Pressable, StyleSheet, Text, View } from 'react-native'
import type { ReactNode } from 'react'
import Feather from '@expo/vector-icons/Feather'
import MaterialCommunityIcons from '@expo/vector-icons/MaterialCommunityIcons'

import { android } from './theme'
import { Material, rim, useDapple } from './ui'

export type Tool = 'draw' | 'move' | 'erase'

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
              {!compact && (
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
      <Pressable
        accessibilityRole="button"
        accessibilityLabel="Fit paper"
        accessibilityHint="Fit the page and hide all tools. Tap with two fingers to bring them back."
        style={({ pressed }) => [
          styles.button,
          compact ? styles.back : styles.fit,
          rim(theme),
          pressed && styles.pressed,
        ]}
        onPress={onFit}
      >
        <Material />
        <Feather name="maximize" size={18} color={theme.heading} />
        {!compact && (
          <Text
            style={[styles.modeLabel, { color: theme.heading }]}
            maxFontSizeMultiplier={1.25}
          >
            Fit
          </Text>
        )}
      </Pressable>
    </View>
  )
}

function Action({
  title,
  checked,
  rail,
  disabled,
  selected,
  onPress,
  onLongPress,
  children,
}: {
  title: string
  rail: boolean
  checked?: boolean
  disabled?: boolean
  selected?: boolean
  onPress: () => void
  onLongPress?: () => void
  children: ReactNode
}) {
  const { theme, feedback } = useDapple()
  return (
    <Pressable
      accessibilityRole={checked === undefined ? 'button' : 'switch'}
      accessibilityLabel={
        checked === undefined ? title : 'Stay inside the lines'
      }
      accessibilityHint={
        onLongPress ? 'Hold for zoom and rotation controls.' : undefined
      }
      accessibilityState={{ selected, disabled, checked }}
      disabled={disabled}
      onPress={() => {
        feedback()
        onPress()
      }}
      onLongPress={onLongPress}
      style={({ pressed }) => [
        styles.action,
        rail && { minHeight: 0, marginHorizontal: 0 },
        selected && !android && { backgroundColor: theme.tool },
        disabled && styles.disabled,
        pressed && styles.pressed,
      ]}
    >
      <View
        style={[
          styles.icon,
          android && selected && { backgroundColor: theme.tool },
        ]}
      >
        {children}
      </View>
      {!rail && (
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
      )}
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
  const { theme, preferences, update } = useDapple()
  const locked = preferences.insideLines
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
      <Action
        title="Lines"
        rail={rail}
        checked={locked}
        selected={locked}
        onPress={() => update({ insideLines: !locked })}
      >
        <MaterialCommunityIcons
          name={locked ? 'selection-ellipse-arrow-inside' : 'selection-ellipse'}
          size={25}
          color={locked ? theme.accent : theme.heading}
        />
      </Action>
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
    width: 52,
    paddingHorizontal: 0,
    gap: 10,
  },
  back: { width: android ? 48 : 45 },
  fit: { width: 68, gap: 6 },
  modes: { width: 190, maxWidth: '55%', flexShrink: 1, padding: 3 },
  modesRail: { flexDirection: 'column', height: 100, width: 48, maxWidth: 48 },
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
    width: 58,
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
  disabled: { opacity: 0.45 },
  pressed: { opacity: 0.7 },
})
