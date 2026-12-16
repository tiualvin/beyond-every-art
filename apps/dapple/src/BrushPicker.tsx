import { useRef, useState } from 'react'
import type { ComponentRef, RefObject } from 'react'
import {
  Pressable,
  StyleSheet,
  Text,
  View,
  type GestureResponderEvent,
} from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import {
  Canvas,
  Group,
  LinearGradient,
  Path,
  RoundedRect,
  vec,
} from '@shopify/react-native-skia'
import { BrushStroke } from './BrushStroke'
import { brushPreview, stepSize } from './brushPreview'
import type { EditorLayout, Tray } from './editorTools'
import { brushDefaults, brushNames } from './preferences'
import { useDapple } from './ui'

type Props = {
  panel: Tray
  layout: EditorLayout
  color: string
  focus: RefObject<ComponentRef<typeof View> | null>
  onPanel: (panel: Tray | null) => void
  onMove: (factor: number, turn: number) => void
}

const moves = [
  ['Center and straighten', 'maximize', 'Center', 0, 0],
  ['Rotate left', 'rotate-ccw', 'Left', 1, -1],
  ['Rotate right', 'rotate-cw', 'Right', 1, 1],
  ['Zoom out', 'zoom-out', 'Out', 1 / 1.2, 0],
  ['Zoom in', 'zoom-in', 'In', 1.2, 0],
] as const

// A single continuous surface bends around the history pill. Coordinates
// are relative to the 136 pt anchor, including the 6 pt bottom inset.
function trayOutline(width: number, tools: number, top: number) {
  return [
    'M22',
    top,
    'H',
    width - 22,
    'q22 0 22 22 V61 q0 21 -21 21 H',
    tools + 25,
    'q-25 0 -25 25 V108 q0 22 -22 22 H22 Q0 130 0 108 V',
    top + 22,
    'q0 -22 22 -22 Z',
  ].join(' ')
}

function Opacity({
  width,
  value,
  onChange,
  ink,
  edge,
  accent,
}: {
  width: number
  value: number
  onChange: (v: number) => void
  ink: string
  edge: string
  accent: string
}) {
  const left = useRef(0)
  const pending = useRef(value)
  const [dragging, setDragging] = useState<number | null>(null)
  const percent = dragging ?? value
  const span = Math.max(width - 38, 1)
  const x = ((percent - 5) * span) / 95

  function slide({ nativeEvent }: GestureResponderEvent) {
    pending.current = Math.round(
      Math.max(
        5,
        Math.min(
          100,
          5 + (95 * (nativeEvent.pageX - left.current - 19)) / span,
        ),
      ),
    )
    setDragging(pending.current)
  }
  return (
    <View
      accessible
      accessibilityRole="adjustable"
      accessibilityLabel="Opacity"
      accessibilityValue={{
        min: 5,
        max: 100,
        now: percent,
        text: percent + '%',
      }}
      accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
      onAccessibilityAction={({ nativeEvent }) =>
        onChange(
          Math.max(
            5,
            Math.min(
              100,
              value + (nativeEvent.actionName === 'increment' ? 5 : -5),
            ),
          ),
        )
      }
      style={[styles.opacity, { width }]}
      onStartShouldSetResponder={() => true}
      onResponderTerminationRequest={() => false}
      onResponderGrant={(event) => {
        left.current = event.nativeEvent.pageX - event.nativeEvent.locationX
        slide(event)
      }}
      onResponderMove={slide}
      onResponderRelease={() => {
        setDragging(null)
        onChange(pending.current)
      }}
      onResponderTerminate={() => setDragging(null)}
    >
      <View pointerEvents="none" style={styles.opacityLabel}>
        <Text
          maxFontSizeMultiplier={1.2}
          style={[styles.small, { color: ink }]}
        >
          Opacity
        </Text>
        <Text
          maxFontSizeMultiplier={1.2}
          style={[styles.value, { color: ink }]}
        >
          {percent}%
        </Text>
      </View>
      <View
        pointerEvents="none"
        style={[styles.track, { backgroundColor: edge }]}
      >
        <View style={[styles.progress, { backgroundColor: ink, width: x }]} />
        <View
          style={[
            styles.thumb,
            { left: x - 7.5, backgroundColor: accent, borderColor: ink },
          ]}
        />
      </View>
    </View>
  )
}

function Toggle({
  label,
  on,
  change,
  width,
  ink,
  face,
}: {
  label: string
  on: boolean
  change: () => void
  width: number
  ink: string
  face: string
}) {
  const fg = on ? face : 'white'
  return (
    <Pressable
      accessibilityRole="switch"
      accessibilityLabel={label}
      aria-checked={on}
      onPress={change}
      style={[styles.toggle, { width }]}
    >
      <Text
        numberOfLines={2}
        maxFontSizeMultiplier={1.15}
        adjustsFontSizeToFit
        style={[styles.toggleTitle, { color: ink }]}
      >
        {label}
      </Text>
      <View
        style={[
          styles.switch,
          {
            backgroundColor: on ? ink : '#706974',
            flexDirection: on ? 'row' : 'row-reverse',
          },
        ]}
      >
        <Text allowFontScaling={false} style={[styles.onOff, { color: fg }]}>
          {on ? 'On' : 'Off'}
        </Text>
        <View style={[styles.knob, { backgroundColor: fg }]} />
      </View>
    </Pressable>
  )
}

export function BrushPicker({
  panel,
  layout,
  color,
  focus,
  onPanel,
  onMove,
}: Props) {
  const { theme, preferences, update, reduceTransparency } = useDapple()
  const { pressure, brush, brushes, insideLines } = preferences
  const settings = brushes[brush]
  const { tools, dock } = layout
  const adjust = panel === 'adjust'
  const dark = theme.dark
  const ink = dark ? '#F6F6F7' : '#29242C'
  const face = dark ? '#19191C' : '#FFFFFF'
  const edge = dark ? '#56565C' : '#DED2DC'
  const tint = dark ? '#4B4B50' : '#EEE5EA'
  const outline = trayOutline(dock, tools, adjust ? 2 : 20)
  const position = (i: number) => dock / 2 + ((i - 2) * (dock - 6)) / 5
  function save(next: typeof settings) {
    update({ brushes: { ...brushes, [brush]: next } })
  }

  return (
    <View
      pointerEvents="box-none"
      style={StyleSheet.absoluteFill}
      accessibilityLabel={
        adjust ? 'Adjust ' + brush : panel === 'move' ? 'Move paper' : 'Brushes'
      }
    >
      <Canvas
        pointerEvents="none"
        accessible={false}
        colorSpace="srgb"
        style={StyleSheet.absoluteFill}
      >
        <Path path={outline} opacity={reduceTransparency ? 1 : 0.96}>
          <LinearGradient
            start={vec(0, 0)}
            end={vec(0, 130)}
            colors={dark ? ['#36363B', '#242428'] : ['#FFFCFB', '#FBF4F9']}
          />
        </Path>
        <Path
          path={outline}
          color={dark ? '#55555B' : '#FFFDFF'}
          style="stroke"
          strokeWidth={1}
        />
        <Path
          path={'M14 82 H' + (tools - 11)}
          color={edge}
          style="stroke"
          strokeWidth={0.8}
        />
        {panel === 'brushes' &&
          brushNames.map((name, i) => {
            const x = position(i)
            return (
              <Group key={name}>
                {brush === name && (
                  <RoundedRect
                    x={x - 26}
                    y={26}
                    width={52}
                    height={49}
                    r={12}
                    color={tint}
                  />
                )}
                {brush === name && (
                  <RoundedRect
                    x={x - 26}
                    y={26}
                    width={52}
                    height={49}
                    r={12}
                    color={ink}
                    style="stroke"
                    strokeWidth={1.1}
                  />
                )}
                <Group
                  transform={[
                    { translateX: x - 23.5 },
                    { translateY: 31 },
                    { scaleX: 47 / 88 },
                    { scaleY: 21 / 64 },
                  ]}
                >
                  <BrushStroke
                    stroke={brushPreview(
                      name,
                      color,
                      brushes[name],
                      pressure,
                      88,
                      64,
                    )}
                  />
                </Group>
              </Group>
            )
          })}
      </Canvas>
      {panel === 'brushes' && (
        <View
          style={styles.samples}
          accessibilityRole="radiogroup"
          accessibilityLabel="Brush type"
        >
          {brushNames.map((name) => (
            <Pressable
              key={name}
              ref={brush === name ? focus : undefined}
              accessibilityRole="radio"
              accessibilityLabel={name}
              aria-checked={brush === name}
              style={styles.choice}
              onPress={() => update({ brush: name })}
            >
              <Text
                numberOfLines={1}
                adjustsFontSizeToFit
                maxFontSizeMultiplier={1.2}
                style={[
                  styles.name,
                  { color: ink, fontWeight: name === brush ? '600' : '500' },
                ]}
              >
                {name}
              </Text>
            </Pressable>
          ))}
        </View>
      )}
      {panel === 'move' && (
        <View style={styles.samples}>
          {moves.map(([label, icon, title, factor, turn], i) => (
            <Pressable
              key={label}
              ref={i === 0 ? focus : undefined}
              accessibilityRole="button"
              accessibilityLabel={label}
              style={styles.move}
              onPress={() => onMove(factor, turn)}
            >
              <Feather name={icon} size={18} color={ink} />
              <Text
                numberOfLines={1}
                adjustsFontSizeToFit
                maxFontSizeMultiplier={1.2}
                style={[styles.small, { color: ink }]}
              >
                {title}
              </Text>
            </Pressable>
          ))}
        </View>
      )}
      {adjust && (
        <>
          <View style={[styles.row, { paddingRight: 2 }]}>
            <View style={styles.size}>
              <Pressable
                ref={focus}
                accessibilityRole="button"
                accessibilityLabel="Decrease brush size"
                accessibilityValue={{ text: settings.size + ' pt' }}
                disabled={settings.size <= 1}
                onPress={() =>
                  save({ ...settings, size: stepSize(settings.size, -1) })
                }
                style={styles.step}
              >
                <View style={[styles.stepIcon, { backgroundColor: tint }]}>
                  <Feather name="minus" size={16} color={ink} />
                </View>
              </Pressable>
              <View style={styles.sizeValue}>
                <Text
                  maxFontSizeMultiplier={1.2}
                  style={[styles.small, { color: ink }]}
                >
                  Size
                </Text>
                <Text
                  maxFontSizeMultiplier={1.2}
                  style={[styles.value, { color: ink }]}
                >
                  {settings.size} pt
                </Text>
              </View>
              <Pressable
                accessibilityRole="button"
                accessibilityLabel="Increase brush size"
                accessibilityValue={{ text: settings.size + ' pt' }}
                disabled={settings.size >= 56}
                onPress={() =>
                  save({ ...settings, size: stepSize(settings.size, 1) })
                }
                style={styles.step}
              >
                <View style={[styles.stepIcon, { backgroundColor: tint }]}>
                  <Feather name="plus" size={16} color={ink} />
                </View>
              </Pressable>
            </View>
            <Opacity
              key={brush}
              width={dock / 2 - 2}
              value={Math.round(settings.opacity * 100)}
              onChange={(value) => save({ ...settings, opacity: value / 100 })}
              ink={ink}
              edge={edge}
              accent={face}
            />
          </View>
          <View
            pointerEvents="none"
            style={[styles.divider, { backgroundColor: edge }]}
          />
          <View
            pointerEvents="none"
            style={[styles.vertical, { top: 8, backgroundColor: edge }]}
          />
          <View
            pointerEvents="none"
            style={[styles.vertical, { top: 49, backgroundColor: edge }]}
          />
          <View style={[styles.row, { paddingHorizontal: 1 }]}>
            <Toggle
              label="Pressure"
              width={dock / 2 - 5}
              on={pressure}
              change={() => update({ pressure: !pressure })}
              ink={ink}
              face={face}
            />
            <Toggle
              label="Stay inside the lines"
              width={dock / 2 + 3}
              on={insideLines}
              change={() => update({ insideLines: !insideLines })}
              ink={ink}
              face={face}
            />
          </View>
        </>
      )}
      <View style={[styles.footer, { width: tools }]}>
        {panel === 'brushes' && (
          <>
            <View style={styles.readout}>
              <Text
                maxFontSizeMultiplier={1.1}
                style={[styles.small, { color: ink }]}
              >
                {settings.size} pt
              </Text>
              <Text
                maxFontSizeMultiplier={1.1}
                style={[styles.small, { color: ink }]}
              >
                {Math.round(settings.opacity * 100)}%
              </Text>
            </View>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Adjust"
              accessibilityValue={{ text: brush }}
              onPress={() => onPanel('adjust')}
              style={styles.footerButton}
            >
              <Feather name="sliders" size={14} color={ink} />
              <Text
                maxFontSizeMultiplier={1.15}
                style={[styles.cta, { color: ink }]}
              >
                Adjust
              </Text>
            </Pressable>
          </>
        )}
        {adjust && (
          <>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Brushes"
              onPress={() => onPanel('brushes')}
              style={styles.footerButton}
            >
              <Feather name="chevron-left" size={16} color={ink} />
              <Text
                maxFontSizeMultiplier={1.12}
                numberOfLines={1}
                adjustsFontSizeToFit
                style={[styles.cta, { color: ink }]}
              >
                Brushes
              </Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel={'Reset ' + brush}
              onPress={() => save(brushDefaults[brush])}
              style={styles.reset}
            >
              <Text
                maxFontSizeMultiplier={1.16}
                style={[styles.small, { color: ink }]}
              >
                Reset
              </Text>
            </Pressable>
          </>
        )}
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Close"
          onPress={() => onPanel(null)}
          style={styles.close}
        >
          <View style={[styles.closeFace, { backgroundColor: ink }]}>
            <Text
              maxFontSizeMultiplier={1.16}
              style={[styles.cta, { color: face }]}
            >
              Close
            </Text>
          </View>
        </Pressable>
      </View>
    </View>
  )
}

const styles = StyleSheet.create({
  samples: {
    position: 'absolute',
    top: 19,
    left: 0,
    right: 0,
    height: 62,
    flexDirection: 'row',
  },
  choice: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'flex-end',
    paddingBottom: 11,
  },
  name: { fontSize: 12.4, lineHeight: 15 },
  move: { flex: 1, alignItems: 'center', justifyContent: 'center', gap: 4 },
  row: { height: 44, flexDirection: 'row' },
  divider: { position: 'absolute', top: 42, height: 1, left: 12, right: 12 },
  vertical: {
    position: 'absolute',
    height: 27,
    left: '49%',
    width: StyleSheet.hairlineWidth,
  },
  size: {
    flex: 1,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingLeft: 3,
    paddingRight: 8,
  },
  sizeValue: { alignItems: 'center' },
  step: {
    alignItems: 'center',
    justifyContent: 'center',
    width: 44,
    height: 44,
  },
  stepIcon: {
    width: 26,
    height: 26,
    borderRadius: 13,
    alignItems: 'center',
    justifyContent: 'center',
  },
  small: { fontSize: 12, lineHeight: 15, fontWeight: '500' },
  value: {
    fontSize: 13.5,
    fontWeight: '700',
    lineHeight: 16,
    fontVariant: ['tabular-nums'],
  },
  opacity: { height: 44, paddingTop: 6 },
  opacityLabel: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingHorizontal: 11,
  },
  track: {
    position: 'absolute',
    left: 19,
    right: 19,
    top: 29,
    height: 4,
    borderRadius: 2,
  },
  progress: { height: 4, borderRadius: 2 },
  thumb: {
    position: 'absolute',
    top: -5.5,
    borderRadius: 8,
    width: 15,
    height: 15,
    borderWidth: 1.5,
  },
  toggle: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
    paddingHorizontal: 10,
    paddingBottom: 6,
  },
  toggleTitle: { fontWeight: '500', fontSize: 12.9, lineHeight: 15, flex: 1 },
  switch: {
    alignItems: 'center',
    height: 22,
    width: 48,
    borderRadius: 11,
    paddingHorizontal: 3,
  },
  onOff: { flex: 1, fontWeight: '600', fontSize: 11, textAlign: 'center' },
  knob: { height: 16, width: 16, borderRadius: 8 },
  footer: {
    position: 'absolute',
    left: 0,
    bottom: 0,
    height: 48,
    flexDirection: 'row',
    justifyContent: 'flex-end',
  },
  readout: {
    width: 51,
    alignItems: 'center',
    justifyContent: 'center',
    paddingBottom: 8,
  },
  footerButton: {
    flex: 1,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 3,
    paddingBottom: 8,
  },
  cta: { fontSize: 13, fontWeight: '600', flexShrink: 1 },
  reset: {
    width: 52,
    alignItems: 'center',
    justifyContent: 'center',
    paddingBottom: 8,
  },
  close: {
    width: 74,
    alignItems: 'center',
    justifyContent: 'center',
    paddingBottom: 8,
  },
  closeFace: {
    width: 62,
    height: 31,
    borderRadius: 16,
    alignItems: 'center',
    justifyContent: 'center',
  },
})
