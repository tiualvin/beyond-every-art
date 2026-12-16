import { useRef, useState } from 'react'
import {
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
  useWindowDimensions,
} from 'react-native'
import type { GestureResponderEvent } from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import MaterialCommunityIcons from '@expo/vector-icons/MaterialCommunityIcons'
import {
  Canvas,
  Circle,
  LinearGradient,
  RoundedRect,
  Shader,
  Skia,
  vec,
} from '@shopify/react-native-skia'

import { colorHex, hexColor, normalizeHue, unit } from './colors'
import type { Color } from './colors'
import { ColorDots, PaletteMenu } from './PaletteMenu'
import { palettes, startingPalette } from './preferences'
import { android, display, headline } from './theme'
import { Material, rim, useDapple } from './ui'

function compileShader(source: string) {
  const effect = Skia.RuntimeEffect.Make(source)
  if (!effect) throw new Error('Unable to compile the Dapple color picker')
  return effect
}

// Match the sRGB values selected in JS directly instead of compositing color gradients.
const spectrum = compileShader(`
  uniform float2 center;
  uniform float radius;
  uniform float brightness;

  half4 main(float2 point) {
    float2 delta = point - center;
    float saturation = clamp(length(delta) / radius, 0.0, 1.0);
    float hue = saturation > 0.0 ? atan(delta.y, delta.x) / 6.28318530718 : 0.0;
    float3 sector = abs(fract(hue + float3(0.0, 0.666666667, 0.333333333)) * 6.0 - 3.0);
    float3 full = clamp(sector - 1.0, 0.0, 1.0);
    return half4(mix(float3(1.0), full, saturation) * brightness, 1.0);
  }
`)

function useDrag(onPoint: (x: number, y: number) => void) {
  const origin = useRef({ x: 0, y: 0 })

  function move({ nativeEvent }: GestureResponderEvent) {
    if (nativeEvent.touches.length > 1) return
    onPoint(
      nativeEvent.pageX - origin.current.x,
      nativeEvent.pageY - origin.current.y,
    )
  }

  return {
    onStartShouldSetResponder: () => true,
    onResponderTerminationRequest: () => false,
    onResponderGrant: ({ nativeEvent }: GestureResponderEvent) => {
      origin.current = {
        x: nativeEvent.pageX - nativeEvent.locationX,
        y: nativeEvent.pageY - nativeEvent.locationY,
      }
      onPoint(nativeEvent.locationX, nativeEvent.locationY)
    },
    onResponderMove: move,
  }
}

type ColorControl = {
  color: Color
  onChange: (color: Color) => void
}

function Wheel({
  color,
  onChange,
  diameter,
}: ColorControl & { diameter: number }) {
  const radius = diameter / 2
  const center = vec(radius, radius)
  const angle = (color.hue * Math.PI) / 180
  const distance = radius * color.saturation
  const selected = colorHex(color)
  const select = useDrag((x, y) => {
    const dx = x - radius
    const dy = y - radius
    const radiusFromCenter = Math.hypot(dx, dy)
    onChange({
      ...color,
      hue:
        radiusFromCenter < 1.5
          ? color.hue
          : normalizeHue((Math.atan2(dy, dx) * 180) / Math.PI),
      saturation: unit(radiusFromCenter / radius),
    })
  })

  return (
    <View
      accessibilityLabel="Hue and saturation"
      accessibilityRole="adjustable"
      accessible
      accessibilityValue={{
        text:
          Math.round(color.hue) +
          ' degrees, ' +
          Math.round(color.saturation * 100) +
          ' percent saturation',
      }}
      accessibilityActions={[
        { name: 'increment', label: 'Next hue' },
        { name: 'decrement', label: 'Previous hue' },
        { name: 'saturate', label: 'Increase saturation' },
        { name: 'desaturate', label: 'Decrease saturation' },
      ]}
      onAccessibilityAction={({ nativeEvent: { actionName } }) => {
        if (actionName === 'increment' || actionName === 'decrement') {
          onChange({
            ...color,
            hue: normalizeHue(
              color.hue + (actionName === 'increment' ? 10 : -10),
            ),
          })
        } else {
          onChange({
            ...color,
            saturation: unit(
              color.saturation + (actionName === 'saturate' ? 0.05 : -0.05),
            ),
          })
        }
      }}
      style={{ width: diameter, height: diameter }}
      {...select}
    >
      <View pointerEvents="none" style={StyleSheet.absoluteFill}>
        <Canvas
          style={StyleSheet.absoluteFill}
          accessible={false}
          colorSpace="srgb"
        >
          <Circle c={center} r={radius}>
            <Shader
              source={spectrum}
              uniforms={{ center, radius, brightness: color.brightness }}
            />
          </Circle>
        </Canvas>
        <View
          style={[
            styles.selector,
            {
              left: radius + distance * Math.cos(angle) - 12,
              top: radius + distance * Math.sin(angle) - 12,
              backgroundColor: selected,
            },
          ]}
        />
      </View>
    </View>
  )
}

const channels = {
  hue: 'Hue',
  saturation: 'Saturation',
  brightness: 'Brightness',
}
const hueColors = [
  '#FF0000',
  '#FFFF00',
  '#00FF00',
  '#00FFFF',
  '#0000FF',
  '#FF00FF',
  '#FF0000',
]

function Slider({
  color,
  channel,
  width,
  onChange,
}: ColorControl & { channel: keyof Color; width: number }) {
  const { theme } = useDapple()
  const isHue = channel === 'hue'
  const value = isHue ? color.hue / 360 : color[channel]
  const max = isHue ? 360 : 100
  const now = Math.round(value * max)
  const colors = isHue
    ? hueColors
    : [
        colorHex({ ...color, [channel]: 0 }),
        colorHex({ ...color, [channel]: 1 }),
      ]
  const drag = useDrag((x) =>
    onChange({ ...color, [channel]: unit(x / width) * (isHue ? 360 : 1) }),
  )
  const thumbColor = isHue
    ? colorHex({ ...color, saturation: 1, brightness: 1 })
    : colorHex(color)
  const thumbWidth = android ? 7 : 21
  return (
    <View
      accessible
      accessibilityRole="adjustable"
      accessibilityLabel={channels[channel]}
      accessibilityValue={{ min: 0, max, now }}
      accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
      onAccessibilityAction={({ nativeEvent: { actionName } }) => {
        const step = (actionName === 'increment' ? 1 : -1) * (isHue ? 5 : 0.02)
        onChange({
          ...color,
          [channel]: isHue
            ? normalizeHue(color.hue + step)
            : unit(value + step),
        })
      }}
      {...drag}
      style={{ width, minHeight: 44, justifyContent: 'center' }}
    >
      <View pointerEvents="none">
        <View style={styles.readout}>
          <Text
            maxFontSizeMultiplier={width < 110 ? 1.05 : 1.25}
            style={[
              styles.label,
              { color: theme.ink },
              width < 110 && { fontSize: 11 },
            ]}
          >
            {channels[channel]}
          </Text>
          <Text
            maxFontSizeMultiplier={width < 110 ? 1.05 : 1.25}
            style={[
              styles.number,
              { color: theme.muted },
              width < 110 && { fontSize: 11 },
            ]}
          >
            {now}
            {isHue ? '°' : '%'}
          </Text>
        </View>
        <View style={{ height: 24 }}>
          <Canvas
            style={StyleSheet.absoluteFill}
            accessible={false}
            colorSpace="srgb"
          >
            <RoundedRect x={0} y={7} width={width} height={10} r={5}>
              <LinearGradient
                start={vec(0, 0)}
                end={vec(width, 0)}
                colors={colors}
              />
            </RoundedRect>
          </Canvas>
          <View
            style={[
              styles.sliderThumb,
              {
                width: thumbWidth,
                left: value * width - thumbWidth / 2,
                backgroundColor: android ? theme.accent : thumbColor,
                borderColor: android ? theme.surface : '#FFFFFF',
              },
            ]}
          />
        </View>
      </View>
    </View>
  )
}

type PickerProps = ColorControl & {
  onHeight: (height: number) => void
  width: number
  beside: boolean
  pocket: boolean
  maxHeight: number
  bottom: number
  paletteTitle: string
  onPalette: (title: string) => void
  onDone: () => void
}

export function ColorPicker({
  onHeight,
  width,
  beside,
  pocket,
  maxHeight,
  bottom,
  color,
  paletteTitle,
  onPalette,
  onChange,
  onDone,
}: PickerProps) {
  const { theme, preferences, feedback } = useDapple()
  const [open, setOpen] = useState(false)
  const [recent, setRecent] = useState(false)
  const { height } = useWindowDimensions()
  const small = height < 710
  const padding = beside ? 10 : width < 360 ? 14 : android ? 21 : 16
  const inner = width - 2 * padding - (android ? 0 : 2)
  const diameter = beside
    ? pocket
      ? 100
      : 174
    : Math.min(small ? 146 : 216, Math.floor(inner * 0.485))
  const gap = beside ? 12 : inner < 320 ? 16 : 24
  const palette = startingPalette(paletteTitle)
  const selected = colorHex(color)
  const swatches = recent ? preferences.recent : palette.colors
  const size = beside ? 29 : Math.min(38, Math.floor(inner / 7) - 7)
  const closeY = useRef(0)

  return (
    <View
      style={[
        styles.sheet,
        rim(theme),
        { width, marginBottom: android || beside ? 0 : bottom },
        beside && [
          styles.side,
          { maxHeight, backgroundColor: theme.panel, borderColor: theme.edge },
        ],
      ]}
      accessibilityLabel="Color picker"
      onLayout={(event) => onHeight(event.nativeEvent.layout.height)}
    >
      {!beside && <Material radius={35} />}
      {!beside && (
        <View
          onStartShouldSetResponder={() => true}
          onResponderGrant={(e) => {
            closeY.current = e.nativeEvent.pageY
          }}
          onResponderRelease={(e) => {
            if (e.nativeEvent.pageY - closeY.current > 30) onDone()
          }}
          style={styles.gripArea}
        >
          <View style={[styles.grip, { backgroundColor: theme.muted }]} />
        </View>
      )}
      <View style={[styles.top, { paddingHorizontal: padding }]}>
        <View style={[styles.sample, { backgroundColor: selected }]} />
        {!beside && (
          <Text
            maxFontSizeMultiplier={1.2}
            accessibilityRole="header"
            style={[display, styles.name, { color: theme.heading }]}
          >
            Color
          </Text>
        )}
        <Text
          maxFontSizeMultiplier={1.2}
          style={[styles.hex, { color: theme.muted }]}
        >
          {selected}
        </Text>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Done"
          onPress={onDone}
          style={({ pressed }) => [
            styles.done,
            { backgroundColor: theme.accent, opacity: pressed ? 0.7 : 1 },
            !android && { boxShadow: '0px 3px 8px ' + theme.shadow },
          ]}
        >
          <Text
            maxFontSizeMultiplier={1.25}
            style={[styles.doneLabel, { color: theme.onAccent }]}
          >
            Done
          </Text>
        </Pressable>
      </View>
      {beside && open ? (
        <ScrollView bounces={false}>
          {palettes.map(({ title, colors }) => (
            <Pressable
              key={title}
              accessibilityRole="button"
              accessibilityLabel={title}
              accessibilityState={{ selected: paletteTitle === title }}
              onPress={() => {
                feedback()
                onPalette(title)
                setRecent(false)
                setOpen(false)
              }}
              style={styles.sideChoice}
            >
              <ColorDots colors={colors} />
              <Text style={{ color: theme.heading, flexShrink: 1 }}>
                {title}
              </Text>
            </Pressable>
          ))}
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Back to color"
            onPress={() => setOpen(false)}
            style={styles.sideChoice}
          >
            <Feather name="chevron-left" size={16} color={theme.accent} />
            <Text style={{ color: theme.accent }}>Back to color</Text>
          </Pressable>
        </ScrollView>
      ) : (
        <ScrollView
          bounces={false}
          showsVerticalScrollIndicator={false}
          contentContainerStyle={{
            paddingHorizontal: padding,
            paddingBottom: beside
              ? 8
              : (android ? bottom : 0) + (small ? 12 : android ? 29 : 30),
          }}
        >
          <View
            style={[
              styles.mix,
              beside &&
                !pocket && { flexDirection: 'column', paddingHorizontal: 8 },
              {
                gap,
                paddingTop: beside ? 5 : small || android ? 10 : 11,
                paddingBottom: beside ? 5 : small ? 10 : android ? 16 : 17,
                borderColor: theme.edge,
              },
            ]}
          >
            <Wheel diameter={diameter} color={color} onChange={onChange} />
            <View style={styles.sliders}>
              {(['hue', 'saturation', 'brightness'] as const).map((channel) => (
                <Slider
                  key={channel}
                  channel={channel}
                  color={color}
                  onChange={onChange}
                  width={
                    beside && !pocket ? inner - 16 : inner - gap - diameter - 3
                  }
                />
              ))}
            </View>
          </View>
          <View
            style={[
              styles.paletteRow,
              { marginTop: beside ? 0 : small ? 6 : 13 },
            ]}
          >
            <Pressable
              accessibilityRole="button"
              accessibilityLabel={'Choose palette, ' + palette.title}
              onPress={() => setOpen(true)}
              style={styles.paletteTitle}
            >
              {!beside && (
                <Text
                  style={[styles.eyebrow, { color: theme.accent }]}
                  maxFontSizeMultiplier={1.4}
                >
                  BEYOND EVERY ART
                </Text>
              )}
              <View style={styles.inline}>
                <Text
                  numberOfLines={1}
                  adjustsFontSizeToFit
                  maxFontSizeMultiplier={1.25}
                  style={[
                    headline,
                    styles.paletteName,
                    { color: theme.heading },
                    beside && { fontSize: 15 },
                  ]}
                >
                  {palette.title}
                </Text>
                <Feather name="chevron-down" size={17} color={theme.heading} />
              </View>
            </Pressable>
            <Pressable
              accessibilityLabel="Recent"
              accessibilityRole="button"
              accessibilityState={{ selected: recent }}
              onPress={() => {
                feedback()
                setRecent(!recent)
              }}
              style={[
                styles.inline,
                styles.recent,
                beside && { minWidth: 44 },
                recent && { backgroundColor: theme.selected },
              ]}
            >
              <MaterialCommunityIcons
                name="history"
                size={18}
                color={theme.accent}
              />
              {!beside && (
                <Text
                  style={[styles.recentText, { color: theme.accent }]}
                  maxFontSizeMultiplier={1.3}
                >
                  Recent
                </Text>
              )}
            </Pressable>
          </View>
          <View
            style={[
              styles.swatches,
              beside && { flexWrap: 'wrap' },
              {
                marginTop: beside ? 0 : small ? 4 : 11,
                justifyContent:
                  recent || beside ? 'flex-start' : 'space-between',
              },
            ]}
          >
            {swatches.length === 0 && (
              <Text style={{ color: theme.muted, fontSize: 14 }}>
                Colors you use will appear here.
              </Text>
            )}
            {swatches.map((hex) => (
              <Pressable
                key={hex}
                accessibilityRole="button"
                accessibilityLabel={hex}
                accessibilityState={{ selected: selected === hex }}
                onPress={() => {
                  feedback()
                  onChange(hexColor(hex)!)
                }}
                style={[
                  styles.swatch,
                  {
                    width: beside ? 52 : (inner + 10) / 7,
                    height: Math.max(44, size + 8),
                  },
                ]}
              >
                <View
                  style={[
                    styles.ring,
                    {
                      borderColor:
                        selected === hex ? theme.accent : 'transparent',
                    },
                  ]}
                >
                  <View
                    style={{
                      width: size,
                      height: size,
                      borderRadius: size / 2,
                      backgroundColor: hex,
                    }}
                  />
                </View>
              </Pressable>
            ))}
          </View>
        </ScrollView>
      )}
      {open && !beside && (
        <PaletteMenu
          current={palette.title}
          onSelect={(title) => {
            setRecent(false)
            onPalette(title)
          }}
          onClose={() => setOpen(false)}
        />
      )}
    </View>
  )
}

const styles = StyleSheet.create({
  sheet: {
    maxHeight: '87%',
    flexShrink: 1,
    overflow: 'hidden',
    borderTopLeftRadius: 35,
    borderTopRightRadius: 35,
    borderBottomLeftRadius: android ? 0 : 35,
    borderBottomRightRadius: android ? 0 : 35,
  },
  sideChoice: {
    flexDirection: 'row',
    alignItems: 'center',
    minHeight: 46,
    gap: 8,
    paddingHorizontal: 10,
  },
  side: {
    alignSelf: 'flex-end',
    maxHeight: '100%',
    paddingTop: 8,
    borderTopLeftRadius: 26,
    borderTopRightRadius: 26,
    borderBottomLeftRadius: 26,
    borderBottomRightRadius: 26,
  },
  gripArea: { height: 20, alignItems: 'center', justifyContent: 'center' },
  grip: { width: 39, height: 4, borderRadius: 2, opacity: 0.3 },
  top: { flexDirection: 'row', gap: 9, alignItems: 'center', minHeight: 44 },
  sample: { width: 33, height: 33, borderRadius: 17 },
  name: { fontSize: 25, lineHeight: 32 },
  hex: { flex: 1, fontSize: 13 },
  done: {
    minHeight: 44,
    minWidth: 73,
    paddingHorizontal: 14,
    borderRadius: 24,
    alignItems: 'center',
    justifyContent: 'center',
  },
  doneLabel: { fontWeight: '600', fontSize: 14 },
  mix: {
    flexDirection: 'row',
    alignItems: 'center',
    borderBottomWidth: StyleSheet.hairlineWidth,
  },
  sliders: { justifyContent: 'space-around', alignSelf: 'stretch' },
  readout: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
  },
  label: { fontSize: 13, lineHeight: 19 },
  number: { fontSize: 12, lineHeight: 19, fontVariant: ['tabular-nums'] },
  selector: {
    position: 'absolute',
    height: 24,
    width: 24,
    borderRadius: 12,
    borderWidth: 2.5,
    borderColor: '#FFFFFF',
    boxShadow: '0px 1px 5px rgba(40,2,24,0.6)',
  },
  sliderThumb: {
    top: 1,
    position: 'absolute',
    height: 22,
    borderRadius: 12,
    borderWidth: 2,
    boxShadow: android ? undefined : '0px 1px 4px rgba(41,21,32,0.4)',
  },
  paletteRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    justifyContent: 'space-between',
  },
  paletteTitle: { flex: 1, minHeight: 44, justifyContent: 'center', gap: 2 },
  inline: { flexDirection: 'row', alignItems: 'center', gap: 5 },
  eyebrow: { fontSize: 10, fontWeight: '700', letterSpacing: 1.5 },
  paletteName: { fontSize: 20, lineHeight: 25, flexShrink: 1 },
  recent: {
    height: 44,
    justifyContent: 'center',
    borderRadius: 24,
    paddingHorizontal: 5,
  },
  recentText: { fontSize: 13, fontWeight: '600' },
  swatches: {
    flexDirection: 'row',
    alignItems: 'center',
    minHeight: 44,
    marginHorizontal: -5,
  },
  swatch: { alignItems: 'center', justifyContent: 'center' },
  ring: { padding: 2, borderWidth: 2, borderRadius: 36 },
})
