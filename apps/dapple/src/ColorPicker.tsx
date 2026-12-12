import { useRef } from 'react'
import type { GestureResponderEvent } from 'react-native'
import { Platform, StyleSheet, Text, View } from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import {
  Canvas,
  Circle,
  RoundedRect,
  Shader,
  Skia,
  vec,
} from '@shopify/react-native-skia'

import type { Theme } from './theme'

export type Color = {
  hue: number
  saturation: number
  brightness: number
}

function normalizeHue(hue: number) {
  return ((hue % 360) + 360) % 360
}

function unit(value: number) {
  return Math.max(0, Math.min(1, value))
}

export function colorHex({ hue, saturation, brightness }: Color): string {
  const sector = normalizeHue(hue) / 60
  const value = unit(brightness)
  const chroma = value * unit(saturation)

  function channel(offset: number) {
    const position = (sector + offset) % 6
    const amount =
      value - chroma * Math.max(0, Math.min(position, 4 - position, 1))
    return Math.round(amount * 255)
      .toString(16)
      .padStart(2, '0')
  }

  return `#${channel(5)}${channel(3)}${channel(1)}`.toUpperCase()
}

export function hexColor(hex: string): Color | null {
  const match = /^#?([a-f\d]{3}|[a-f\d]{6})$/i.exec(hex.trim())
  if (!match) return null

  const digits = match[1]
  const expanded = digits.length === 3 ? digits.replace(/./g, '$&$&') : digits
  const rgb = Number.parseInt(expanded, 16)
  const red = ((rgb >> 16) & 255) / 255
  const green = ((rgb >> 8) & 255) / 255
  const blue = (rgb & 255) / 255
  const brightness = Math.max(red, green, blue)
  const chroma = brightness - Math.min(red, green, blue)

  if (chroma === 0) return { hue: 0, saturation: 0, brightness }

  let sector: number
  if (brightness === red) sector = (green - blue) / chroma
  else if (brightness === green) sector = 2 + (blue - red) / chroma
  else sector = 4 + (red - green) / chroma

  return {
    hue: normalizeHue(sector * 60),
    saturation: chroma / brightness,
    brightness,
  }
}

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

const brightnessRamp = compileShader(`
  uniform float inset;
  uniform float travel;
  uniform float3 maximum;

  half4 main(float2 point) {
    float level = clamp((point.x - inset) / travel, 0.0, 1.0);
    return half4(maximum * level, 1.0);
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

export function ColorPicker({
  color,
  onChange,
  diameter,
  theme,
}: {
  color: Color
  onChange: (color: Color) => void
  diameter: number
  theme: Theme
}) {
  const radius = diameter / 2
  const center = vec(radius, radius)
  const angle = (color.hue * Math.PI) / 180
  const distance = radius * color.saturation
  const selected = colorHex(color)
  const maximum = Skia.Color(colorHex({ ...color, brightness: 1 })).slice(0, 3)
  const trackWidth = diameter + 16
  const trackInset = 9
  const trackRange = trackWidth - 2 * trackInset
  const sliderPosition = trackInset + color.brightness * trackRange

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
  const shade = useDrag((x) => {
    onChange({ ...color, brightness: unit((x - trackInset) / trackRange) })
  })

  return (
    <View style={styles.content}>
      <View style={[styles.disc, { width: diameter, height: diameter }]}>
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
          {theme.dark && (
            <View
              style={[
                StyleSheet.absoluteFill,
                styles.edge,
                { borderRadius: radius, borderColor: theme.outline },
              ]}
            />
          )}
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
        <View
          accessible
          accessibilityRole="adjustable"
          accessibilityLabel="Hue and saturation"
          accessibilityValue={{
            text: `${Math.round(color.hue) % 360} degrees, ${Math.round(color.saturation * 100)} percent saturation, ${selected}`,
          }}
          accessibilityActions={[
            { name: 'increment', label: 'Next hue' },
            { name: 'decrement', label: 'Previous hue' },
            { name: 'saturate', label: 'Increase saturation' },
            { name: 'desaturate', label: 'Decrease saturation' },
          ]}
          onAccessibilityAction={({ nativeEvent: { actionName } }) => {
            if (actionName === 'increment' || actionName === 'decrement') {
              const change = actionName === 'increment' ? 10 : -10
              onChange({ ...color, hue: normalizeHue(color.hue + change) })
            } else if (
              actionName === 'saturate' ||
              actionName === 'desaturate'
            ) {
              const change = actionName === 'saturate' ? 0.05 : -0.05
              onChange({
                ...color,
                saturation: unit(color.saturation + change),
              })
            }
          }}
          style={StyleSheet.absoluteFill}
          {...select}
        />
      </View>

      <View style={styles.readout}>
        <Text style={[styles.label, { color: theme.ink }]}>Brightness</Text>
        <Text style={[styles.hex, { color: theme.muted }]}>{selected}</Text>
      </View>
      <View
        accessible
        accessibilityRole="adjustable"
        accessibilityLabel="Brightness"
        accessibilityValue={{
          min: 0,
          max: 100,
          now: Math.round(color.brightness * 100),
        }}
        accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
        onAccessibilityAction={({ nativeEvent: { actionName } }) => {
          if (actionName !== 'increment' && actionName !== 'decrement') return
          const change = actionName === 'increment' ? 0.05 : -0.05
          onChange({ ...color, brightness: unit(color.brightness + change) })
        }}
        style={{ width: trackWidth, height: 44 }}
        {...shade}
      >
        <View style={StyleSheet.absoluteFill} pointerEvents="none">
          <Canvas
            style={StyleSheet.absoluteFill}
            accessible={false}
            colorSpace="srgb"
          >
            <RoundedRect
              x={trackInset}
              y={16}
              width={trackRange}
              height={12}
              r={6}
            >
              <Shader
                source={brightnessRamp}
                uniforms={{ inset: trackInset, travel: trackRange, maximum }}
              />
            </RoundedRect>
          </Canvas>
          {theme.dark && (
            <View
              style={[
                styles.railEdge,
                styles.edge,
                {
                  left: trackInset,
                  width: trackRange,
                  borderColor: theme.outline,
                },
              ]}
            />
          )}
          <View style={[styles.sliderThumb, { left: sliderPosition - 10 }]}>
            <Feather name="sun" size={11} color="#55555E" />
          </View>
        </View>
      </View>
    </View>
  )
}

const styles = StyleSheet.create({
  content: { alignItems: 'center' },
  disc: { marginVertical: 6 },
  selector: {
    position: 'absolute',
    width: 24,
    height: 24,
    borderRadius: 12,
    borderWidth: 2.5,
    borderColor: '#FFFFFF',
    boxShadow: '0px 1px 5px rgba(0,0,0,0.55)',
  },
  edge: { borderWidth: StyleSheet.hairlineWidth },
  readout: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    alignSelf: 'stretch',
    paddingHorizontal: 6,
    paddingTop: 8,
    gap: 8,
  },
  label: { fontSize: 13, fontWeight: '600' },
  hex: {
    fontFamily: Platform.OS === 'ios' ? 'Menlo' : 'monospace',
    letterSpacing: 0.5,
    fontSize: 12,
  },
  railEdge: { position: 'absolute', top: 16, height: 12, borderRadius: 6 },
  sliderThumb: {
    position: 'absolute',
    top: 12,
    width: 20,
    height: 20,
    borderRadius: 10,
    alignItems: 'center',
    justifyContent: 'center',
    backgroundColor: '#FFFFFF',
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: '#C0C0C7',
    boxShadow: '0px 1px 3px rgba(0,0,0,0.24)',
  },
})
