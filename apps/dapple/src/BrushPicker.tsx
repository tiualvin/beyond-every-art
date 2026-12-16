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

import { BrushStroke } from './BrushStroke'
import { brushPreview, stepSize } from './brushPreview'
import type { Brush, BrushSettings } from './model'
import { brushDefaults, brushNames } from './preferences'
import { paperColor } from './theme'
import { Sheet, useDapple } from './ui'

export function BrushChoices({
  strip = false,
  narrow = false,
  color,
  preview,
  rowHeight,
  onSelect,
}: {
  strip?: boolean
  narrow?: boolean
  color: string
  preview: BrushSettings
  rowHeight: number
  onSelect: (name: Brush) => void
}) {
  const { preferences, theme } = useDapple()
  const { brush, brushes, pressure } = preferences
  const [width, setWidth] = useState(0)
  const { fontScale } = useWindowDimensions()
  const labelWidth = narrow ? 77 : 19 + 62 * Math.min(1.65, fontScale)
  const sampleWidth = strip ? width / brushNames.length : width
  const sampleHeight = strip ? 32 : rowHeight
  // Very pale colors disappear on cream, and dark paint on a dark sheet.
  const rgb = Number.parseInt(color.slice(1), 16)
  const luma =
    0.21 * (rgb >> 16) + 0.72 * ((rgb >> 8) & 255) + 0.07 * (rgb & 255)
  const contrastPaper = theme.dark ? luma < 105 : luma > 192
  return (
    <View
      accessibilityRole="radiogroup"
      accessibilityLabel="Brush type"
      style={strip && styles.strip}
    >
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
              strip ? styles.tile : narrow && styles.slim,
              active && {
                backgroundColor: theme.selected,
                borderColor: theme.accent,
              },
              pressed && { opacity: 0.7 },
            ]}
            onPress={() => onSelect(name)}
          >
            <Text
              numberOfLines={1}
              adjustsFontSizeToFit
              maxFontSizeMultiplier={strip ? 1.05 : narrow ? 1.2 : 1.65}
              style={{
                color: active ? theme.accent : theme.heading,
                fontSize: strip ? 11 : narrow ? 14 : 16,
                fontWeight: active ? '700' : '500',
              }}
            >
              {name}
            </Text>
            {active && !strip && (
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
        style={[
          styles.samples,
          strip
            ? styles.stripSamples
            : { left: labelWidth, right: narrow ? 37 : 43 },
        ]}
        onLayout={(e) => setWidth(e.nativeEvent.layout.width)}
      >
        {contrastPaper &&
          brushNames.map((name) => (
            <View
              key={name}
              style={[
                styles.contrast,
                {
                  height: sampleHeight - 8,
                  ...(strip ? { flex: 1, marginHorizontal: 2 } : {}),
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
                transform={[
                  strip
                    ? { translateX: i * sampleWidth }
                    : { translateY: i * rowHeight },
                ]}
                clip={rect(0, 2, sampleWidth, sampleHeight - 4)}
              >
                <BrushStroke
                  sample
                  stroke={brushPreview(
                    name,
                    color,
                    strip
                      ? brushDefaults[name]
                      : brush === name
                        ? preview
                        : brushes[name],
                    pressure,
                    sampleWidth,
                    sampleHeight,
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

export function Setting({
  narrow,
  label,
  enabled,
  onChange,
}: {
  narrow?: boolean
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
    <Pressable
      accessibilityRole="switch"
      accessibilityLabel={label}
      accessibilityState={{ checked: enabled }}
      onPress={() => toggle(!enabled)}
      style={[
        styles.setting,
        { borderColor: theme.edge },
        narrow && { minHeight: 44, gap: 4 },
      ]}
    >
      <Text
        maxFontSizeMultiplier={narrow ? 1.25 : undefined}
        style={[
          styles.heading,
          { flex: 1, color: theme.heading },
          narrow && { fontSize: 13 },
        ]}
      >
        {label}
      </Text>
      <View
        pointerEvents="none"
        accessibilityElementsHidden
        importantForAccessibility="no-hide-descendants"
      >
        {narrow ? (
          <View
            style={[
              styles.switchTrack,
              {
                alignItems: enabled ? 'flex-end' : 'flex-start',
                backgroundColor: enabled ? theme.accent : theme.muted,
              },
            ]}
          >
            <View style={styles.switchThumb} />
          </View>
        ) : (
          <Switch
            accessible={false}
            thumbColor="#FFFCF8"
            trackColor={{ true: theme.accent, false: theme.edge }}
            value={enabled}
          />
        )}
      </View>
    </Pressable>
  )
}

type RangeProps = {
  narrow?: boolean
  label: string
  value: number
  unit: string
  minimum: number
  maximum: number
  onChange: (value: number) => void
  onCommit: (value: number) => void
}

function Range({
  narrow,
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
  const thumb = narrow ? 18 : 26
  const span = Math.max(1, width - thumb)
  const position = ((value - minimum) / (maximum - minimum)) * span
  const left = useRef(0)
  const last = useRef(value)
  function clamp(v: number) {
    return Math.round(Math.max(minimum, Math.min(maximum, v)))
  }
  function drag({ nativeEvent }: GestureResponderEvent) {
    const next = clamp(
      minimum +
        ((nativeEvent.pageX - left.current - thumb / 2) / span) *
          (maximum - minimum),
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
        <View
          style={[
            styles.stepCircle,
            { backgroundColor: theme.field },
            narrow && { width: 26, height: 26 },
          ]}
        >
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
    <View style={[styles.range, narrow && { gap: 0 }]}>
      <Text
        maxFontSizeMultiplier={narrow ? 1.15 : 1.45}
        style={[
          styles.label,
          { color: theme.ink },
          narrow && { minWidth: 0, fontSize: 13, paddingRight: 4 },
        ]}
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
        style={[styles.drag, narrow && { height: 44, minWidth: 44 }]}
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
              { backgroundColor: theme.accent, width: position + thumb / 2 },
            ]}
          />
        </View>
        <View
          pointerEvents="none"
          style={[
            styles.thumb,
            narrow && { top: 13, width: thumb, height: thumb, borderWidth: 1 },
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
        maxFontSizeMultiplier={narrow ? 1.05 : 1.3}
        style={[
          styles.value,
          { color: theme.accent },
          narrow && { fontSize: 12, minWidth: 35 },
        ]}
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
  const rowHeight = height < 660 ? 45 : 54

  function save(next: BrushSettings) {
    setPreview(next)
    update({ brushes: { ...brushes, [brush]: next } })
  }
  return (
    <Sheet
      title="Brushes"
      onClose={onClose}
      done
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
      <View style={styles.sliders}>
        <BrushAdjust preview={preview} setPreview={setPreview} save={save} />
      </View>
    </Sheet>
  )
}

export function BrushAdjust({
  preview,
  setPreview,
  save,
  narrow,
}: {
  preview: BrushSettings
  setPreview: (value: BrushSettings) => void
  save: (value: BrushSettings) => void
  narrow?: boolean
}) {
  const { preferences, update } = useDapple()
  return (
    <>
      <Range
        narrow={narrow}
        label="Size"
        value={preview.size}
        unit=" pt"
        minimum={1}
        maximum={56}
        onChange={(size) => setPreview({ ...preview, size })}
        onCommit={(size) => save({ ...preview, size })}
      />
      <Range
        narrow={narrow}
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
        narrow={narrow}
        label="Pressure"
        enabled={preferences.pressure}
        onChange={(pressure) => update({ pressure })}
      />
      <Setting
        narrow={narrow}
        label="Stay inside the lines"
        enabled={preferences.insideLines}
        onChange={(insideLines) => update({ insideLines })}
      />
    </>
  )
}

const styles = StyleSheet.create({
  strip: { flexDirection: 'row' },
  tile: {
    flex: 1,
    minWidth: 44,
    paddingHorizontal: 0,
    justifyContent: 'flex-end',
    flexDirection: 'column',
    paddingBottom: 5,
    borderRadius: 13,
    borderWidth: 1,
  },
  slim: { paddingHorizontal: 8, borderRadius: 13 },
  stripSamples: { left: 0, right: 0, top: 1, height: 32, flexDirection: 'row' },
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
  switchTrack: { width: 38, height: 23, borderRadius: 12, padding: 2 },
  switchThumb: {
    width: 19,
    height: 19,
    borderRadius: 10,
    backgroundColor: '#FFFFFF',
    boxShadow: '0px 1px 3px #0003',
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
