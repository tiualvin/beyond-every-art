import { useRef, useState } from 'react'
import {
  Pressable,
  StyleSheet,
  Switch,
  Text,
  View,
  useWindowDimensions,
} from 'react-native'
import type { GestureResponderEvent } from 'react-native'
import { Canvas, Group, rect } from '@shopify/react-native-skia'
import Feather from '@expo/vector-icons/Feather'
import { useSafeAreaInsets } from 'react-native-safe-area-context'

import { BrushStroke } from './BrushStroke'
import { brushPreview, stepSize } from './brushPreview'
import type { Brush, BrushSettings } from './model'
import { brushDefaults, brushNames } from './preferences'
import { paperColor } from './theme'
import { Sheet, useDapple } from './ui'

function BrushChoices({
  color,
  preview,
  rowHeight,
  onSelect,
}: {
  color: string
  preview: BrushSettings
  rowHeight: number
  onSelect: (name: Brush) => void
}) {
  const { preferences, theme } = useDapple()
  const { brush, brushes, pressure } = preferences
  const [width, setWidth] = useState(0)
  const { fontScale } = useWindowDimensions()
  const labelWidth = 19 + 62 * Math.min(1.65, fontScale)
  // Very pale colors disappear on cream, and dark paint on a dark sheet.
  const rgb = Number.parseInt(color.slice(1), 16)
  const luma =
    0.21 * (rgb >> 16) + 0.72 * ((rgb >> 8) & 255) + 0.07 * (rgb & 255)
  const contrastPaper = theme.dark ? luma < 105 : luma > 192
  return (
    <View accessibilityRole="radiogroup" accessibilityLabel="Brush type">
      {brushNames.map((name) => {
        const active = brush === name
        return (
          <Pressable
            key={name}
            accessibilityRole="radio"
            accessibilityState={{ checked: active }}
            accessibilityLabel={name}
            style={({ pressed }) => [
              styles.choice,
              { height: rowHeight },
              active && {
                backgroundColor: theme.selected,
                borderColor: theme.accent,
              },
              pressed && { opacity: 0.7 },
            ]}
            onPress={() => onSelect(name)}
          >
            <Text
              maxFontSizeMultiplier={1.65}
              style={{
                color: active ? theme.accent : theme.heading,
                fontSize: 16,
                fontWeight: active ? '700' : '500',
              }}
            >
              {name}
            </Text>
            {active && (
              <View style={[styles.check, { backgroundColor: theme.accent }]}>
                <Feather name="check" size={15} color={theme.onAccent} />
              </View>
            )}
          </Pressable>
        )
      })}
      {/* Share one drawing surface. The whole row remains a native radio button. */}
      <View
        pointerEvents="none"
        style={[styles.samples, { left: labelWidth }]}
        onLayout={(e) => setWidth(e.nativeEvent.layout.width)}
      >
        {contrastPaper &&
          brushNames.map((name) => (
            <View
              key={name}
              style={[
                styles.contrast,
                {
                  height: rowHeight - 8,
                  backgroundColor: theme.dark ? paperColor : '#332438',
                },
              ]}
            />
          ))}
        {width > 0 && (
          <Canvas
            accessible={false}
            style={StyleSheet.absoluteFill}
            colorSpace="srgb"
          >
            {brushNames.map((name, i) => (
              <Group
                key={name}
                transform={[{ translateY: i * rowHeight }]}
                clip={rect(0, 2, width, rowHeight - 4)}
              >
                <BrushStroke
                  stroke={brushPreview(
                    name,
                    color,
                    brush === name ? preview : brushes[name],
                    pressure,
                    width,
                    rowHeight,
                  )}
                />
              </Group>
            ))}
          </Canvas>
        )}
      </View>
    </View>
  )
}

function Setting({
  label,
  enabled,
  onChange,
}: {
  label: string
  enabled: boolean
  onChange: (next: boolean) => void
}) {
  const { theme, feedback } = useDapple()
  function toggle(next: boolean) {
    feedback()
    onChange(next)
  }
  return (
    <View style={[styles.setting, { borderColor: theme.edge }]}>
      <Pressable
        accessible={false}
        accessibilityElementsHidden
        importantForAccessibility="no-hide-descendants"
        onPress={() => toggle(!enabled)}
        style={styles.toggleLabel}
      >
        <Text style={[styles.heading, { color: theme.heading }]}>{label}</Text>
      </Pressable>
      <Switch
        accessibilityLabel={label}
        thumbColor="#FFFCF8"
        trackColor={{ true: theme.accent, false: theme.edge }}
        value={enabled}
        onValueChange={toggle}
      />
    </View>
  )
}

type RangeProps = {
  label: string
  value: number
  unit: string
  minimum: number
  maximum: number
  onChange: (value: number) => void
  onCommit: (value: number) => void
}

function Range({
  label,
  value,
  unit,
  minimum,
  maximum,
  onChange,
  onCommit,
}: RangeProps) {
  const { theme, feedback } = useDapple()
  const [width, setWidth] = useState(0)
  const span = Math.max(1, width - 26)
  const position = ((value - minimum) / (maximum - minimum)) * span
  const left = useRef(0)
  const last = useRef(value)
  function clamp(v: number) {
    return Math.round(Math.max(minimum, Math.min(maximum, v)))
  }
  function drag({ nativeEvent }: GestureResponderEvent) {
    const next = clamp(
      minimum +
        ((nativeEvent.pageX - left.current - 13) / span) * (maximum - minimum),
    )
    if (next === last.current) return
    if (Math.floor(next / 10) !== Math.floor(last.current / 10))
      feedback('stroke')
    last.current = next
    onChange(next)
  }

  function step(delta: -1 | 1) {
    const next = stepSize(value, delta)
    const disabled = value === next
    return (
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={
          (delta < 0 ? 'Decrease' : 'Increase') + ' brush size'
        }
        accessibilityHint="Adjusts by one point."
        accessibilityValue={{ text: value + ' points' }}
        accessibilityState={{ disabled }}
        disabled={disabled}
        onPress={() => {
          onCommit(next)
          feedback()
        }}
        style={({ pressed }) => [
          styles.step,
          { opacity: disabled ? 0.35 : pressed ? 0.65 : 1 },
        ]}
      >
        <View style={[styles.stepCircle, { backgroundColor: theme.field }]}>
          <Feather
            name={delta < 0 ? 'minus' : 'plus'}
            size={18}
            color={theme.accent}
          />
        </View>
      </Pressable>
    )
  }
  return (
    <View style={styles.range}>
      <Text
        maxFontSizeMultiplier={1.45}
        style={[styles.label, { color: theme.ink }]}
      >
        {label}
      </Text>
      <View
        accessible
        accessibilityRole="adjustable"
        accessibilityLabel={label}
        accessibilityValue={{
          min: minimum,
          max: maximum,
          now: value,
          text: value + unit,
        }}
        accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
        onAccessibilityAction={({ nativeEvent }) => {
          const next = clamp(
            value +
              (nativeEvent.actionName === 'increment' ? 1 : -1) *
                (unit === '%' ? 5 : 1),
          )
          onChange(next)
          onCommit(next)
          feedback()
        }}
        style={styles.drag}
        onLayout={(e) => setWidth(e.nativeEvent.layout.width)}
        onStartShouldSetResponder={() => true}
        onResponderTerminationRequest={() => false}
        onResponderGrant={(e) => {
          last.current = value
          left.current = e.nativeEvent.pageX - e.nativeEvent.locationX
          drag(e)
        }}
        onResponderMove={drag}
        onResponderRelease={() => onCommit(last.current)}
        onResponderTerminate={() => onCommit(last.current)}
      >
        <View
          pointerEvents="none"
          style={[styles.track, { backgroundColor: theme.edge }]}
        >
          <View
            style={[
              styles.track,
              { backgroundColor: theme.accent, width: position + 13 },
            ]}
          />
        </View>
        <View
          pointerEvents="none"
          style={[
            styles.thumb,
            {
              left: position,
              borderColor: theme.accent,
              boxShadow: '0px 2px 5px ' + theme.shadow,
            },
          ]}
        />
      </View>
      {unit !== '%' && step(-1)}
      <Text
        maxFontSizeMultiplier={1.3}
        style={[styles.value, { color: theme.accent }]}
      >
        {value}
        {unit}
      </Text>
      {unit !== '%' && step(1)}
    </View>
  )
}

export function BrushPicker({
  color,
  onClose,
}: {
  color: string
  onClose: () => void
}) {
  const { theme, preferences, feedback, update } = useDapple()
  const { brush, brushes } = preferences
  const [preview, setPreview] = useState(brushes[brush])
  const { width, height, fontScale } = useWindowDimensions()
  const insets = useSafeAreaInsets()
  const wide = width > height && width - insets.left - insets.right >= 550
  const rowHeight = wide
    ? Math.min(
        56,
        Math.max(
          44,
          Math.floor((height - insets.top - insets.bottom - 71) / 5),
        ),
      )
    : height < 660
      ? 45
      : 54

  function save(next: BrushSettings) {
    setPreview(next)
    update({ brushes: { ...brushes, [brush]: next } })
  }
  return (
    <Sheet
      title="Brushes"
      onClose={onClose}
      done
      wide={wide}
      action={
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={'Reset ' + brush}
          accessibilityHint="Restore the selected brush’s size and opacity."
          style={styles.reset}
          onPress={() => {
            feedback()
            save(brushDefaults[brush])
          }}
        >
          <Feather name="rotate-ccw" size={17} color={theme.accent} />
          {width / fontScale >= 360 && (
            <Text style={{ color: theme.accent, fontWeight: '600' }}>
              Reset
            </Text>
          )}
        </Pressable>
      }
    >
      <View style={wide && styles.columns}>
        <View style={wide && styles.column}>
          <BrushChoices
            color={color}
            preview={preview}
            rowHeight={rowHeight}
            onSelect={(name) => {
              if (name === brush) return
              feedback()
              setPreview(brushes[name])
              update({ brush: name })
            }}
          />
        </View>
        <View style={wide ? styles.column : styles.sliders}>
          <Range
            label="Size"
            value={preview.size}
            unit=" pt"
            minimum={1}
            maximum={56}
            onChange={(size) => setPreview({ ...preview, size })}
            onCommit={(size) => save({ ...preview, size })}
          />
          <Range
            label="Opacity"
            value={Math.round(preview.opacity * 100)}
            unit="%"
            minimum={5}
            maximum={100}
            onChange={(percent) =>
              setPreview({ ...preview, opacity: percent / 100 })
            }
            onCommit={(percent) => save({ ...preview, opacity: percent / 100 })}
          />
          <Setting
            label="Pressure"
            enabled={preferences.pressure}
            onChange={(pressure) => update({ pressure })}
          />
          <Setting
            label="Stay inside the lines"
            enabled={preferences.insideLines}
            onChange={(insideLines) => update({ insideLines })}
          />
        </View>
      </View>
    </Sheet>
  )
}

const styles = StyleSheet.create({
  columns: { flexDirection: 'row', gap: 18, alignItems: 'center' },
  column: { flex: 1, minWidth: 0 },
  sliders: { marginTop: 8 },
  choice: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingHorizontal: 12,
    borderWidth: 1.5,
    borderColor: 'transparent',
    borderRadius: 16,
  },
  samples: { position: 'absolute', top: 0, bottom: 0, right: 43 },
  contrast: { marginVertical: 4, borderRadius: 12 },
  check: {
    width: 22,
    height: 22,
    borderRadius: 11,
    alignItems: 'center',
    justifyContent: 'center',
  },
  range: { flexDirection: 'row', alignItems: 'center', gap: 4 },
  label: { minWidth: 58, fontSize: 15, fontWeight: '500' },
  value: {
    minWidth: 42,
    textAlign: 'center',
    fontVariant: ['tabular-nums'],
    fontSize: 14,
    fontWeight: '600',
  },
  step: {
    width: 44,
    height: 44,
    alignItems: 'center',
    justifyContent: 'center',
  },
  stepCircle: {
    width: 30,
    height: 30,
    borderRadius: 15,
    alignItems: 'center',
    justifyContent: 'center',
  },
  drag: { height: 46, flex: 1, justifyContent: 'center' },
  track: { height: 6, borderRadius: 3 },
  thumb: {
    width: 26,
    height: 26,
    borderRadius: 13,
    position: 'absolute',
    top: 10,
    borderWidth: 2,
    backgroundColor: '#FFFCF8',
  },
  setting: {
    flexDirection: 'row',
    alignItems: 'center',
    minHeight: 48,
    gap: 10,
    borderTopWidth: StyleSheet.hairlineWidth,
  },
  toggleLabel: {
    flex: 1,
    minHeight: 46,
    paddingVertical: 5,
    justifyContent: 'center',
  },
  heading: { fontWeight: '500', fontSize: 16 },
  reset: {
    flexDirection: 'row',
    gap: 7,
    alignSelf: 'center',
    alignItems: 'center',
    justifyContent: 'center',
    minHeight: 44,
    minWidth: 44,
    paddingHorizontal: 6,
  },
})
