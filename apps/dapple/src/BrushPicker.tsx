import { useRef, useState } from 'react'
import { Pressable, StyleSheet, Switch, Text, View } from 'react-native'
import type { GestureResponderEvent } from 'react-native'
import { Canvas } from '@shopify/react-native-skia'
import MaterialCommunityIcons from '@expo/vector-icons/MaterialCommunityIcons'

import { BrushStroke } from './BrushStroke'
import type { Brush, BrushSettings } from './model'
import { brushDefaults, brushNames } from './preferences'
import { paperColor } from './theme'
import { Sheet, useDapple } from './ui'

const icons = {
  Pencil: 'pencil-outline',
  Ink: 'fountain-pen-tip',
  Marker: 'marker',
  Pastel: 'draw',
  Wash: 'water-outline',
} as const

function Sample({
  brush,
  color,
  settings,
}: {
  brush: Brush
  color: string
  settings: BrushSettings
}) {
  const { preferences, theme } = useDapple()
  const [width, setWidth] = useState(0)
  const points = Array.from({ length: 65 }, (_, i) => {
    const t = i / 64
    return {
      x: 28 + t * (width - 56),
      y: 42 + 12 * Math.cos(3 * Math.PI * t),
      pressure: preferences.pressure
        ? 0.06 + 0.74 * Math.sin(Math.PI * t)
        : undefined,
    }
  })
  return (
    <View
      style={[styles.paper, { borderColor: theme.edge }]}
      onLayout={(e) => setWidth(e.nativeEvent.layout.width)}
    >
      {width > 0 && (
        <Canvas
          accessible={false}
          style={StyleSheet.absoluteFill}
          colorSpace="srgb"
        >
          <BrushStroke stroke={{ brush, color, ...settings, points }} />
        </Canvas>
      )}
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
      <Text
        maxFontSizeMultiplier={1.3}
        style={[styles.value, { color: theme.accent }]}
      >
        {value}
        {unit}
      </Text>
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
  const { brush, brushes, pressure } = preferences
  const [preview, setPreview] = useState(brushes[brush])
  function save(next: BrushSettings) {
    setPreview(next)
    update({ brushes: { ...brushes, [brush]: next } })
  }
  return (
    <Sheet title="Brushes" onClose={onClose} done>
      <Sample brush={brush} color={color} settings={preview} />
      <View
        accessibilityRole="radiogroup"
        accessibilityLabel="Brush type"
        style={styles.brushes}
      >
        {brushNames.map((name) => {
          const active = brush === name
          const tint = active ? theme.accent : theme.muted
          return (
            <Pressable
              key={name}
              accessibilityRole="radio"
              accessibilityState={{ checked: active }}
              accessibilityLabel={name}
              style={[
                styles.choice,
                active && { backgroundColor: theme.selected },
              ]}
              onPress={() => {
                feedback()
                setPreview(brushes[name])
                update({ brush: name })
              }}
            >
              <MaterialCommunityIcons
                name={icons[name]}
                color={tint}
                size={24}
              />
              <Text
                numberOfLines={1}
                adjustsFontSizeToFit
                maxFontSizeMultiplier={1.35}
                style={{
                  color: tint,
                  fontSize: 12,
                  fontWeight: active ? '700' : '500',
                }}
              >
                {name}
              </Text>
            </Pressable>
          )
        })}
      </View>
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
      <View style={[styles.setting, { borderColor: theme.edge }]}>
        <View style={{ flex: 1 }}>
          <Text style={[styles.heading, { color: theme.heading }]}>
            Pressure
          </Text>
          <Text style={[styles.detail, { color: theme.muted }]}>
            {pressure
              ? 'Press harder with a sensitive pen. With a finger, spread your touch or pause to widen the stroke.'
              : 'Keep a steady width as you draw.'}
          </Text>
        </View>
        <Switch
          accessibilityLabel="Pressure"
          thumbColor="#FFFCF8"
          value={pressure}
          trackColor={{ true: theme.accent, false: theme.edge }}
          onValueChange={(value) => {
            feedback()
            update({ pressure: value })
          }}
        />
      </View>
      <View style={[styles.setting, { borderColor: theme.edge }]}>
        <View style={{ flex: 1 }}>
          <Text style={[styles.heading, { color: theme.heading }]}>
            Stay inside the lines
          </Text>
          <Text style={[styles.detail, { color: theme.muted }]}>
            Each stroke stays in the shape where it starts. Lift to color a
            different shape.
          </Text>
        </View>
        <Switch
          accessibilityLabel="Stay inside the lines"
          thumbColor="#FFFCF8"
          value={preferences.insideLines}
          trackColor={{ true: theme.accent, false: theme.edge }}
          onValueChange={(insideLines) => {
            feedback()
            update({ insideLines })
          }}
        />
      </View>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={'Reset ' + brush}
        style={styles.reset}
        onPress={() => {
          feedback()
          save(brushDefaults[brush])
        }}
      >
        <Text style={{ color: theme.accent, fontWeight: '600' }}>
          Reset {brush.toLowerCase()}
        </Text>
      </Pressable>
    </Sheet>
  )
}

const styles = StyleSheet.create({
  paper: {
    height: 84,
    backgroundColor: paperColor,
    borderRadius: 18,
    borderWidth: StyleSheet.hairlineWidth,
    overflow: 'hidden',
  },
  brushes: { flexDirection: 'row', marginVertical: 12, gap: 2 },
  choice: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'center',
    gap: 5,
    minHeight: 63,
    paddingHorizontal: 2,
    borderRadius: 17,
  },
  range: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  label: { minWidth: 64, fontSize: 15, fontWeight: '500' },
  value: {
    minWidth: 49,
    textAlign: 'right',
    fontVariant: ['tabular-nums'],
    fontSize: 14,
    fontWeight: '600',
  },
  drag: { height: 49, flex: 1, justifyContent: 'center' },
  track: { height: 6, borderRadius: 3 },
  thumb: {
    width: 26,
    height: 26,
    borderRadius: 13,
    position: 'absolute',
    top: 11.5,
    borderWidth: 2,
    backgroundColor: '#FFFCF8',
  },
  setting: {
    flexDirection: 'row',
    alignItems: 'center',
    minHeight: 56,
    gap: 14,
    borderTopWidth: StyleSheet.hairlineWidth,
    paddingVertical: 11,
  },
  heading: { fontWeight: '600', fontSize: 16 },
  detail: { fontSize: 13, lineHeight: 18, marginTop: 3 },
  reset: {
    alignSelf: 'center',
    justifyContent: 'center',
    minHeight: 44,
    paddingHorizontal: 12,
  },
})
