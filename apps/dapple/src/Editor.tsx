import { useEffect, useEffectEvent, useMemo, useRef, useState } from 'react'
import type { ComponentProps } from 'react'
import {
  BackHandler,
  Platform,
  Pressable,
  StyleSheet,
  Text,
  View,
} from 'react-native'
import type {
  GestureResponderEvent,
  LayoutChangeEvent,
  NativeTouchEvent,
  StyleProp,
  ViewStyle,
} from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import { SafeAreaView, useSafeAreaInsets } from 'react-native-safe-area-context'

import type { Artwork } from './artwork'
import { ColorPicker, colorHex, hexColor } from './ColorPicker'
import type { Color } from './ColorPicker'
import { CanvasDrawing } from './Drawing'
import type { Stroke } from './model'
import {
  fitPaper,
  PAPER_HEIGHT,
  PAPER_WIDTH,
  paperPoint,
  pinchPose,
  transformAround,
} from './paper'
import type { Point, Pose } from './paper'
import type { Theme } from './theme'

type EditorProps = {
  artwork: Artwork
  initial: Stroke[]
  theme: Theme
  onBack: () => void
  onChange: (strokes: Stroke[]) => void
  status: 'saving' | 'saved' | 'error'
  onRetry: () => void
}

type Size = { width: number; height: number }
type Tool = 'draw' | 'move'
type History = { strokes: Stroke[]; redo: Stroke[] }
type TouchId = NativeTouchEvent['identifier']
type TouchPoints = Map<TouchId, Point>
type Gesture =
  | { mode: 'draw'; id: TouchId; stroke: Stroke }
  | { mode: 'pan'; id: TouchId; start: Point; pose: Pose }
  | {
      mode: 'pinch'
      first: TouchId
      second: TouchId
      startA: Point
      startB: Point
      pose: Pose
    }
  | { mode: 'ignore' }

const EMPTY_FRAME = { width: 0, height: 0 }
const INITIAL_POSE = { x: 0, y: 0, scale: 1, angle: 0 }
const INITIAL_COLOR = { hue: 336, saturation: 0.53, brightness: 0.75 }
const TURN = Math.PI / 12
const ZOOM_STEP = 1.2
const saveLabel = {
  saving: 'Saving drawing',
  saved: 'Saved on device',
  error: 'Could not save drawing. Retry',
}

type Icon = ComponentProps<typeof Feather>['name']

function ToolButton({
  label,
  title,
  icon,
  theme,
  selected,
  expanded,
  disabled,
  style,
  onPress,
}: {
  label: string
  title?: string
  icon?: Icon
  theme: Theme
  selected?: boolean
  expanded?: boolean
  disabled?: boolean
  style?: StyleProp<ViewStyle>
  onPress: () => void
}) {
  const color = selected || !title ? theme.ink : theme.muted

  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityState={{ selected, expanded, disabled }}
      disabled={disabled}
      onPress={onPress}
      style={({ pressed }) => [
        controls.button,
        style,
        (selected || expanded || pressed) && { backgroundColor: theme.raised },
        disabled && controls.disabled,
      ]}
    >
      {icon && <Feather name={icon} size={17} color={color} />}
      {title && <Text style={[controls.buttonText, { color }]}>{title}</Text>}
    </Pressable>
  )
}

export function Editor({
  artwork,
  initial,
  theme,
  onBack,
  onChange,
  status,
  onRetry,
}: EditorProps) {
  const insets = useSafeAreaInsets()
  const styles = useMemo(() => makeStyles(theme), [theme])
  const [frame, setFrame] = useState<Size>(EMPTY_FRAME)
  const [pose, setPose] = useState<Pose>(INITIAL_POSE)
  const [paper, setPaper] = useState(true)
  const [tool, setTool] = useState<Tool>('draw')
  const [colorOpen, setColorOpen] = useState(false)
  const [color, setColor] = useState<Color>(() => {
    const savedColor = initial.at(-1)?.color
    return (savedColor && hexColor(savedColor)) || INITIAL_COLOR
  })
  const [history, setHistory] = useState<History>({
    strokes: initial,
    redo: [],
  })
  const [draft, setDraft] = useState<Stroke | null>(null)

  const frameRef = useRef<Size>(EMPTY_FRAME)
  const poseRef = useRef<Pose>(INITIAL_POSE)
  const paperRef = useRef(true)
  const toolRef = useRef<Tool>('draw')
  const historyRef = useRef(history)
  const previousPaperPose = useRef<Pose | null>(null)
  const origin = useRef<Point>({ x: 0, y: 0 })
  const gesture = useRef<Gesture | null>(null)
  const pendingFrame = useRef<number | null>(null)

  const handleHardwareBack = useEffectEvent(() => {
    if (colorOpen) {
      setColorOpen(false)
    } else {
      cancelGesture()
      onBack()
    }
    return true
  })

  useEffect(() => {
    if (Platform.OS !== 'android') return
    const listener = BackHandler.addEventListener('hardwareBackPress', () =>
      handleHardwareBack(),
    )
    return () => listener.remove()
  }, [])

  useEffect(() => {
    return () => {
      if (pendingFrame.current !== null)
        cancelAnimationFrame(pendingFrame.current)
    }
  }, [])

  function updatePose(next: Pose) {
    poseRef.current = next
    setPose(next)
  }

  function resize({ nativeEvent: { layout } }: LayoutChangeEvent) {
    const next = { width: layout.width, height: layout.height }
    const before = frameRef.current
    if (
      next.width <= 0 ||
      next.height <= 0 ||
      (next.width === before.width && next.height === before.height)
    ) {
      return
    }

    frameRef.current = next
    setFrame(next)
    if (before.width === 0 || before.height === 0) {
      updatePose(fitPaper(next))
      return
    }

    if (gesture.current) cancelGesture()

    const dx = (next.width - before.width) / 2
    const dy = (next.height - before.height) / 2
    const previous = previousPaperPose.current
    if (previous) {
      previousPaperPose.current = {
        ...previous,
        x: previous.x + dx,
        y: previous.y + dy,
      }
    }

    const current = poseRef.current
    updatePose(
      paperRef.current
        ? { ...current, x: current.x + dx, y: current.y + dy }
        : fitPaper(next),
    )
  }

  function publish(next: History) {
    historyRef.current = next
    setHistory(next)
    onChange(next.strokes)
  }

  function undo() {
    const { strokes, redo } = historyRef.current
    const last = strokes.at(-1)
    if (last) publish({ strokes: strokes.slice(0, -1), redo: [...redo, last] })
  }

  function redo() {
    const { strokes, redo: remaining } = historyRef.current
    const last = remaining.at(-1)
    if (last)
      publish({ strokes: [...strokes, last], redo: remaining.slice(0, -1) })
  }

  function chooseTool(next: Tool) {
    if (gesture.current) cancelGesture()
    toolRef.current = next
    setTool(next)
    setColorOpen(false)
  }

  function clearDraft() {
    if (pendingFrame.current !== null) {
      cancelAnimationFrame(pendingFrame.current)
      pendingFrame.current = null
    }
    setDraft(null)
  }

  function cancelGesture() {
    gesture.current = null
    clearDraft()
  }

  function choosePaper(next: boolean) {
    if (next === paperRef.current || frameRef.current.width === 0) return

    cancelGesture()
    setColorOpen(false)
    paperRef.current = next
    setPaper(next)

    if (next) {
      updatePose(previousPaperPose.current ?? fitPaper(frameRef.current))
      previousPaperPose.current = null
    } else {
      previousPaperPose.current = poseRef.current
      chooseTool('draw')
      updatePose(fitPaper(frameRef.current))
    }
  }

  function fit() {
    if (frameRef.current.width === 0) return
    cancelGesture()
    setColorOpen(false)
    updatePose(fitPaper(frameRef.current))
  }

  function adjustPaper(factor: number, turn: number) {
    const { width, height } = frameRef.current
    if (!paperRef.current || width === 0) return
    cancelGesture()
    updatePose(
      transformAround(
        poseRef.current,
        { x: width / 2, y: height / 2 },
        factor,
        turn,
      ),
    )
  }

  function localPoint(touch: NativeTouchEvent): Point {
    return {
      x: touch.pageX - origin.current.x,
      y: touch.pageY - origin.current.y,
    }
  }

  function touchPoints(touches: readonly NativeTouchEvent[]): TouchPoints {
    return new Map(
      Array.from(touches, (touch) => [touch.identifier, localPoint(touch)]),
    )
  }

  function showDraft() {
    if (pendingFrame.current !== null) return
    pendingFrame.current = requestAnimationFrame(() => {
      pendingFrame.current = null
      const active = gesture.current
      if (active?.mode === 'draw') {
        setDraft({ ...active.stroke, points: [...active.stroke.points] })
      }
    })
  }

  function append(point: Point, stroke: Stroke) {
    const next = paperPoint(point, poseRef.current)
    const last = stroke.points.at(-1)
    if (last && Math.hypot(last.x - next.x, last.y - next.y) < 0.55) return
    stroke.points.push(next)
  }

  function beginPan(id: TouchId, start: Point) {
    gesture.current = { mode: 'pan', id, start, pose: poseRef.current }
  }

  function beginPinch(points: TouchPoints) {
    if (gesture.current?.mode === 'draw') clearDraft()

    if (!paperRef.current) {
      gesture.current = { mode: 'ignore' }
      return
    }

    const [a, b] = [...points]
    if (a && b) {
      gesture.current = {
        mode: 'pinch',
        first: a[0],
        second: b[0],
        startA: a[1],
        startB: b[1],
        pose: poseRef.current,
      }
    }
  }

  function begin({ nativeEvent }: GestureResponderEvent) {
    origin.current = {
      x: nativeEvent.pageX - nativeEvent.locationX,
      y: nativeEvent.pageY - nativeEvent.locationY,
    }
    setColorOpen(false)

    const points = touchPoints(nativeEvent.touches)
    if (points.size >= 2) {
      beginPinch(points)
      return
    }

    const [id, point] = points.entries().next().value ?? [
      nativeEvent.identifier,
      localPoint(nativeEvent),
    ]
    const start = paperPoint(point, poseRef.current)
    const onPaper =
      start.x >= 0 &&
      start.x <= PAPER_WIDTH &&
      start.y >= 0 &&
      start.y <= PAPER_HEIGHT

    if (toolRef.current === 'draw' && onPaper) {
      gesture.current = {
        mode: 'draw',
        id,
        stroke: {
          color: colorHex(color),
          size: 15,
          opacity: 0.63,
          points: [start],
        },
      }
      showDraft()
    } else if (paperRef.current) {
      beginPan(id, point)
    } else {
      gesture.current = { mode: 'ignore' }
    }
  }

  function extraTouch({ nativeEvent }: GestureResponderEvent) {
    const active = gesture.current
    if (!active || active.mode === 'pinch' || active.mode === 'ignore') return
    const points = touchPoints(nativeEvent.touches)
    if (points.size >= 2) beginPinch(points)
  }

  function updateMotion(active: Gesture, points: TouchPoints) {
    if (!paperRef.current) return
    if (active.mode === 'pan') {
      const position = points.get(active.id)
      if (position) {
        updatePose({
          ...active.pose,
          x: active.pose.x + position.x - active.start.x,
          y: active.pose.y + position.y - active.start.y,
        })
      }
    } else if (active.mode === 'pinch') {
      const a = points.get(active.first)
      const b = points.get(active.second)
      if (a && b)
        updatePose(pinchPose(active.pose, active.startA, active.startB, a, b))
    }
  }

  function move(event: GestureResponderEvent) {
    const active = gesture.current
    if (!active || active.mode === 'ignore') return

    const points = touchPoints(event.nativeEvent.touches)
    if (points.size >= 2 && active.mode !== 'pinch') {
      beginPinch(points)
    } else if (active.mode === 'draw') {
      const point = points.get(active.id)
      if (point) {
        append(point, active.stroke)
        showDraft()
      }
    } else {
      updateMotion(active, points)
    }
  }

  function lift({ nativeEvent }: GestureResponderEvent) {
    const active = gesture.current
    if (active?.mode !== 'pan' && active?.mode !== 'pinch') return

    const remaining = touchPoints(nativeEvent.touches)
    const stillMoving =
      active.mode === 'pan'
        ? remaining.has(active.id)
        : remaining.has(active.first) && remaining.has(active.second)
    if (stillMoving) return

    const final = new Map([
      ...remaining,
      ...touchPoints(nativeEvent.changedTouches),
    ])
    updateMotion(active, final)
    if (remaining.size >= 2) {
      beginPinch(remaining)
    } else {
      const contact = remaining.entries().next().value
      if (contact) beginPan(contact[0], contact[1])
      else gesture.current = null
    }
  }

  function release({ nativeEvent }: GestureResponderEvent) {
    const active = gesture.current
    cancelGesture()
    if (!active) return
    const final = touchPoints(nativeEvent.changedTouches)
    if (active.mode !== 'draw') {
      updateMotion(active, final)
      return
    }

    const point = final.get(active.id)
    if (point) append(point, active.stroke)
    publish({
      strokes: [...historyRef.current.strokes, active.stroke],
      redo: [],
    })
  }

  const moveControls = paper && tool === 'move' && !colorOpen
  const pickerDiameter = Math.min(
    164,
    Math.max(108, frame.width - 78),
    Math.max(108, frame.height - 175),
  )

  return (
    <SafeAreaView edges={['top', 'left', 'right']} style={styles.screen}>
      <View style={styles.header}>
        <View style={styles.heading}>
          <ToolButton
            label="Back"
            icon="chevron-left"
            theme={theme}
            onPress={() => {
              cancelGesture()
              onBack()
            }}
          />
          <Text
            accessibilityRole="header"
            numberOfLines={1}
            style={styles.title}
          >
            {artwork.title}
          </Text>
          {status === 'error' ? (
            <ToolButton
              label={saveLabel.error}
              icon="alert-circle"
              theme={theme}
              onPress={onRetry}
            />
          ) : (
            <View
              accessible
              accessibilityLabel={saveLabel[status]}
              accessibilityLiveRegion="polite"
            >
              <Feather
                name={status === 'saved' ? 'check' : 'clock'}
                color={theme.muted}
                size={13}
              />
            </View>
          )}
        </View>
        <View style={styles.history}>
          <ToolButton
            label="Undo"
            icon="rotate-ccw"
            disabled={history.strokes.length === 0}
            theme={theme}
            onPress={undo}
          />
          <ToolButton
            label="Redo"
            icon="rotate-cw"
            disabled={history.redo.length === 0}
            theme={theme}
            onPress={redo}
          />
        </View>
      </View>

      <View style={styles.workspace} onLayout={resize}>
        {frame.width > 0 && (
          <CanvasDrawing
            artwork={artwork}
            strokes={history.strokes}
            draft={draft}
            pose={pose}
          />
        )}
        <View
          accessible
          accessibilityLabel="Coloring canvas"
          accessibilityHint={
            paper
              ? 'Draw with one finger. Use two fingers to move, turn, or zoom.'
              : 'Draw with one finger.'
          }
          style={StyleSheet.absoluteFill}
          onStartShouldSetResponder={() => frame.width > 0}
          onResponderGrant={begin}
          onResponderMove={move}
          onResponderRelease={release}
          onResponderTerminate={cancelGesture}
          onResponderTerminationRequest={() => false}
          onTouchStart={extraTouch}
          onTouchEnd={lift}
          onTouchCancel={cancelGesture}
        />

        <View pointerEvents="box-none" style={styles.deskActions}>
          <View style={styles.segment}>
            <ToolButton
              label="Paper mode"
              title="Paper"
              theme={theme}
              selected={paper}
              onPress={() => choosePaper(true)}
            />
            <ToolButton
              label="Fixed mode"
              title="Fixed"
              theme={theme}
              selected={!paper}
              onPress={() => choosePaper(false)}
            />
          </View>
          <ToolButton
            label="Fit paper"
            title="Fit"
            icon="maximize"
            theme={theme}
            style={styles.fit}
            onPress={fit}
          />
        </View>

        <View
          pointerEvents="box-none"
          style={[styles.bottom, { bottom: Math.max(11, insets.bottom) }]}
        >
          {moveControls && (
            <View style={styles.moveControls}>
              <ToolButton
                label="Rotate left"
                icon="rotate-ccw"
                theme={theme}
                onPress={() => adjustPaper(1, -TURN)}
              />
              <ToolButton
                label="Rotate right"
                icon="rotate-cw"
                theme={theme}
                onPress={() => adjustPaper(1, TURN)}
              />
              <ToolButton
                label="Zoom out"
                icon="minus"
                theme={theme}
                onPress={() => adjustPaper(1 / ZOOM_STEP, 0)}
              />
              <ToolButton
                label="Zoom in"
                icon="plus"
                theme={theme}
                onPress={() => adjustPaper(ZOOM_STEP, 0)}
              />
            </View>
          )}
          {colorOpen && (
            <View style={styles.picker}>
              <View style={styles.pickerHeader}>
                <Text accessibilityRole="header" style={styles.pickerTitle}>
                  Color
                </Text>
                <ToolButton
                  label="Close color picker"
                  icon="x"
                  theme={theme}
                  onPress={() => setColorOpen(false)}
                />
              </View>
              <ColorPicker
                color={color}
                onChange={setColor}
                diameter={pickerDiameter}
                theme={theme}
              />
            </View>
          )}
          <View style={styles.toolbar}>
            <ToolButton
              label="Draw"
              title="Draw"
              icon="edit-2"
              theme={theme}
              selected={tool === 'draw'}
              onPress={() => chooseTool('draw')}
            />
            <ToolButton
              label="Move"
              title="Move"
              icon="move"
              theme={theme}
              selected={tool === 'move'}
              disabled={!paper}
              onPress={() => chooseTool('move')}
            />
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Color wheel"
              accessibilityState={{ expanded: colorOpen }}
              onPress={() => setColorOpen((open) => !open)}
              style={({ pressed }) => [
                controls.button,
                (pressed || colorOpen) && { backgroundColor: theme.raised },
              ]}
            >
              <View
                style={[styles.swatch, { backgroundColor: colorHex(color) }]}
              />
              <Text style={styles.toolText}>Color</Text>
            </Pressable>
          </View>
          <Text style={styles.hint}>
            {!paper
              ? 'Choose Paper to move the page.'
              : tool === 'move'
                ? 'Drag the paper to position it.'
                : 'Use two fingers to move, turn, or zoom.'}
          </Text>
        </View>
      </View>
    </SafeAreaView>
  )
}

const controls = StyleSheet.create({
  button: {
    minWidth: 44,
    minHeight: 44,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 7,
    paddingHorizontal: 11,
    borderRadius: 22,
  },
  buttonText: { fontSize: 13, fontWeight: '600' },
  disabled: { opacity: 0.33 },
})

function makeStyles(theme: Theme) {
  return StyleSheet.create({
    screen: { flex: 1, backgroundColor: theme.base },
    header: {
      minHeight: 58,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'space-between',
      gap: 8,
      paddingHorizontal: 8,
      paddingRight: 13,
    },
    heading: { flex: 1, flexDirection: 'row', alignItems: 'center', gap: 5 },
    title: {
      flexShrink: 1,
      color: theme.ink,
      fontSize: 16,
      fontWeight: '600',
      letterSpacing: -0.25,
    },
    history: {
      flexDirection: 'row',
      borderRadius: 24,
      backgroundColor: theme.surface,
    },
    workspace: {
      flex: 1,
      position: 'relative',
      overflow: 'hidden',
      backgroundColor: theme.desk,
    },
    deskActions: {
      position: 'absolute',
      top: 13,
      left: 17,
      right: 17,
      flexDirection: 'row',
      justifyContent: 'space-between',
      alignItems: 'center',
    },
    segment: {
      flexDirection: 'row',
      gap: 3,
      padding: 3,
      borderWidth: StyleSheet.hairlineWidth,
      borderColor: theme.edge,
      borderRadius: 26,
      backgroundColor: theme.surface,
    },
    fit: {
      borderWidth: StyleSheet.hairlineWidth,
      borderColor: theme.edge,
      backgroundColor: theme.surface,
    },
    bottom: {
      position: 'absolute',
      left: 15,
      right: 15,
      gap: 8,
      alignItems: 'center',
    },
    toolbar: {
      flexDirection: 'row',
      alignItems: 'center',
      gap: 4,
      padding: 5,
      borderWidth: StyleSheet.hairlineWidth,
      borderColor: theme.edge,
      borderRadius: 27,
      backgroundColor: theme.panel,
      boxShadow: `0px 7px 18px ${theme.shadow}`,
    },
    moveControls: {
      flexDirection: 'row',
      gap: 2,
      padding: 2,
      borderWidth: StyleSheet.hairlineWidth,
      borderColor: theme.edge,
      borderRadius: 24,
      backgroundColor: theme.surface,
    },
    picker: {
      width: '100%',
      maxWidth: 272,
      borderRadius: 23,
      borderWidth: StyleSheet.hairlineWidth,
      borderColor: theme.edge,
      backgroundColor: theme.panel,
      paddingHorizontal: 16,
      paddingBottom: 10,
      boxShadow: `0px 7px 25px ${theme.shadow}`,
    },
    pickerHeader: {
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'space-between',
    },
    pickerTitle: { color: theme.ink, fontSize: 16, fontWeight: '600' },
    swatch: {
      width: 21,
      height: 21,
      borderWidth: 1,
      borderColor: theme.ink,
      borderRadius: 11,
    },
    toolText: { color: theme.ink, fontSize: 13, fontWeight: '600' },
    hint: { color: theme.muted, fontSize: 12, textAlign: 'center' },
  })
}
