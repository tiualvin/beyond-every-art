import { useEffect, useEffectEvent, useRef, useState } from 'react'
import type { ComponentRef } from 'react'
import { BlurTargetView } from 'expo-blur'
import { NavigationBar } from 'expo-navigation-bar'
import { StatusBar } from 'expo-status-bar'
import {
  AccessibilityInfo,
  BackHandler,
  Image,
  Platform,
  Pressable,
  StyleSheet,
  Text,
  View,
  useWindowDimensions,
} from 'react-native'
import type {
  GestureResponderEvent,
  LayoutChangeEvent,
  NativeTouchEvent,
} from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import type { Artwork } from './artwork'
import { ColorPicker } from './ColorPicker'
import { colorHex, hexColor } from './colors'
import type { Color } from './colors'
import { CanvasDrawing } from './Drawing'
import { EditorHeader, Toolbar } from './EditorControls'
import type { Tool } from './EditorControls'
import type { Project, SaveStatus, Stroke } from './model'
import {
  fitDesk,
  makeExitTap,
  PAPER_HEIGHT,
  PAPER_WIDTH,
  paperPoint,
  pinchPose,
  transformAround,
} from './paper'
import type { Point, Pose } from './paper'
import { startingPalette, withRecent } from './preferences'
import { android } from './theme'
import { Backdrop, Material, Option, Sheet, rim, useDapple } from './ui'

type EditorProps = {
  artwork: Artwork
  project: Project
  onBack: () => void
  onChange: (strokes: Stroke[]) => void
  status: SaveStatus
  onRetry: () => void
}

type Size = { width: number; height: number }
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
const TILT = -Math.PI / 63
const TURN = Math.PI / 12
const ZOOM_STEP = 1.2

export function Editor({
  artwork,
  project,
  onBack,
  onChange,
  status,
  onRetry,
}: EditorProps) {
  const { theme, preferences, feedback, update } = useDapple()
  const insets = useSafeAreaInsets()
  const { width, height } = useWindowDimensions()
  const paperHeight = 'image' in artwork ? artwork.paperHeight : PAPER_HEIGHT
  const [frame, setFrame] = useState<Size>(EMPTY_FRAME)
  const [pose, setPose] = useState<Pose>(INITIAL_POSE)
  const [paper, setPaper] = useState(preferences.paper)
  const [tool, setTool] = useState<Tool>(
    paper && project.starterColors && !project.strokes.length ? 'move' : 'draw',
  )
  const [adjustOpen, setAdjustOpen] = useState(false)
  const [colorOpen, setColorOpen] = useState(false)
  const [focused, setFocused] = useState(false)
  const [showTips, setShowTips] = useState(preferences.tips)
  const [pickerHeight, setPickerHeight] = useState(0)
  const backdrop = useRef<ComponentRef<typeof View>>(null)
  const exitTap = useRef<ReturnType<typeof makeExitTap<TouchId>> | null>(null)
  const [palette, setPalette] = useState(preferences.palette)
  const [color, setColor] = useState<Color>(() => {
    const last = project.strokes.findLast((stroke) => !stroke.erase)
    return (
      (last && hexColor(last.color)) ||
      hexColor(startingPalette(palette).colors[1])!
    )
  })

  const [history, setHistory] = useState<History>({
    strokes: project.strokes,
    redo: [],
  })
  const [draft, setDraft] = useState<Stroke | null>(null)

  const frameRef = useRef<Size>(EMPTY_FRAME)
  const poseRef = useRef<Pose>(INITIAL_POSE)
  const paperRef = useRef(paper)
  const toolRef = useRef<Tool>(tool)
  const historyRef = useRef(history)
  const previousPaperPose = useRef<Pose | null>(null)
  const origin = useRef<Point>({ x: 0, y: 0 })
  const gesture = useRef<Gesture | null>(null)
  const pendingFrame = useRef<number | null>(null)
  const compact = height < 550
  const top = Math.max(insets.top + 6, compact ? 6 : 12)
  const bottom = Math.max(compact ? 6 : 12, insets.bottom + 2)
  const controls = {
    ...insets,
    top: top + (android ? 48 : 46),
    bottom: bottom + 68,
  }

  useEffect(() => {
    if (!showTips) return
    const timer = setTimeout(() => setShowTips(false), 4500)
    return () => clearTimeout(timer)
  }, [showTips])

  const handleHardwareBack = useEffectEvent(() => {
    if (colorOpen) {
      finishColor()
    } else if (focused) {
      leaveFocus()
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
    if (next.width <= 0 || next.height <= 0) return
    setFrame(next)
    const before = frameRef.current
    if (next.width === before.width && next.height === before.height) return
    frameRef.current = next
    if (gesture.current) cancelGesture()
    previousPaperPose.current = null
    updatePose(
      focused
        ? fitDesk(next, insets, paperHeight, 0, 4)
        : fitDesk(next, controls, paperHeight, paperRef.current ? TILT : 0),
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
    exitTap.current = null
    clearDraft()
  }

  function choosePaper(next: boolean) {
    if (next === paperRef.current || frameRef.current.width === 0) return

    cancelGesture()
    setColorOpen(false)
    feedback()
    paperRef.current = next
    setPaper(next)

    if (next) {
      updatePose(
        previousPaperPose.current ??
          fitDesk(frameRef.current, controls, paperHeight, TILT),
      )
      previousPaperPose.current = null
    } else {
      previousPaperPose.current = poseRef.current
      chooseTool('draw')
      updatePose(fitDesk(frameRef.current, controls, paperHeight, 0))
    }
  }

  function fit() {
    if (frameRef.current.width === 0) return
    cancelGesture()
    if (toolRef.current === 'move') chooseTool('draw')
    setShowTips(false)
    setFocused(true)
    feedback()
    updatePose(fitDesk(frameRef.current, insets, paperHeight, 0, 4))
    AccessibilityInfo.announceForAccessibility(
      'Tools hidden. Tap with two fingers to show tools.',
    )
  }

  function leaveFocus() {
    cancelGesture()
    setFocused(false)
    feedback()
    updatePose(fitDesk(frameRef.current, controls, paperHeight, 0))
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
    setShowTips(false)
    origin.current = {
      x: nativeEvent.pageX - nativeEvent.locationX,
      y: nativeEvent.pageY - nativeEvent.locationY,
    }
    setColorOpen(false)

    const points = touchPoints(nativeEvent.touches)
    if (focused) {
      exitTap.current = makeExitTap(Date.now())
      exitTap.current.track(points)
    }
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
      start.y <= paperHeight

    if (toolRef.current !== 'move' && onPaper) {
      const erase = toolRef.current === 'erase'
      if (
        erase &&
        !project.starterColors &&
        !historyRef.current.strokes.length
      ) {
        gesture.current = { mode: 'ignore' }
        return
      }
      gesture.current = {
        mode: 'draw',
        id,
        stroke: {
          color: colorHex(color),
          size: erase ? 24 : 15,
          opacity: erase ? 1 : 0.72,
          erase,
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
    exitTap.current?.track(touchPoints(nativeEvent.touches))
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
    const points = touchPoints(event.nativeEvent.touches)
    exitTap.current?.track(points)
    if (!active || active.mode === 'ignore') return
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
    exitTap.current?.track(touchPoints(nativeEvent.changedTouches))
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
    const final = touchPoints(nativeEvent.changedTouches)
    exitTap.current?.track(final)
    if (exitTap.current?.isTap(Date.now())) {
      leaveFocus()
      return
    }
    cancelGesture()
    if (!active) return
    if (active.mode !== 'draw') {
      updateMotion(active, final)
      return
    }

    const point = final.get(active.id)
    if (point) append(point, active.stroke)
    if (!active.stroke.erase) remember(active.stroke.color)
    publish({
      strokes: [...historyRef.current.strokes, active.stroke],
      redo: [],
    })
  }

  function remember(selected: string) {
    if (preferences.recent[0] !== selected)
      update({ recent: withRecent(preferences.recent, selected) })
  }

  function finishColor() {
    remember(colorHex(color))
    chooseTool('draw')
  }

  function back() {
    cancelGesture()
    onBack()
  }

  function adjust(factor: number, turn: number) {
    setAdjustOpen(false)
    adjustPaper(factor, turn)
  }

  const available = width - insets.left - insets.right
  const landscape = width > height && available >= 515
  const beside = colorOpen && landscape
  const pickerWidth = landscape
    ? Math.max(286, Math.min(440, Math.round(available / 2)))
    : Math.min(500, available - (android ? 0 : 16))
  const preview = colorOpen
    ? fitDesk(
        frame,
        {
          ...insets,
          top: insets.top + 4,
          right: insets.right + (beside ? pickerWidth + 8 : 0),
          bottom: beside ? bottom : pickerHeight + (android ? 0 : bottom),
        },
        paperHeight,
        pose.angle,
      )
    : pose
  const picker = colorOpen && (
    <ColorPicker
      onHeight={setPickerHeight}
      width={pickerWidth}
      beside={beside}
      bottom={android ? insets.bottom : bottom}
      color={color}
      onChange={setColor}
      onDone={finishColor}
      paletteTitle={palette}
      onPalette={setPalette}
    />
  )
  const hint = 'Fit hides tools  ·  Tap with two fingers to return'

  return (
    <View
      style={[styles.screen, { backgroundColor: theme.desk }]}
      onLayout={resize}
    >
      {focused && <StatusBar hidden />}
      {android && (
        <NavigationBar hidden={focused} style={theme.dark ? 'light' : 'dark'} />
      )}
      <BlurTargetView
        ref={backdrop}
        style={StyleSheet.absoluteFill}
        pointerEvents="none"
      >
        <Image
          accessible={false}
          style={styles.desk}
          resizeMode="cover"
          source={
            theme.dark
              ? require('../assets/desk/dark.jpg')
              : require('../assets/desk/light.jpg')
          }
        />
        {frame.width > 0 && (
          <CanvasDrawing
            artwork={artwork}
            project={project}
            draft={draft}
            pose={preview}
          />
        )}
      </BlurTargetView>
      {colorOpen ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Return to drawing"
          onPress={finishColor}
          style={StyleSheet.absoluteFill}
        />
      ) : (
        <View
          accessible
          accessibilityLabel="Coloring canvas"
          accessibilityHint={
            focused
              ? 'Tap with two fingers to show the tools.'
              : paper
                ? 'Draw with one finger. Use two fingers to move, turn, or zoom.'
                : 'Draw with one finger.'
          }
          accessibilityActions={
            focused ? [{ name: 'showTools', label: 'Show tools' }] : undefined
          }
          onAccessibilityAction={(event) => {
            if (focused && event.nativeEvent.actionName === 'showTools')
              leaveFocus()
          }}
          onAccessibilityEscape={focused ? leaveFocus : back}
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
      )}
      <Backdrop.Provider value={backdrop}>
        {colorOpen && (
          <View
            pointerEvents="box-none"
            style={[
              styles.picker,
              {
                left: insets.left,
                right: insets.right,
                top: insets.top,
                bottom: beside ? bottom : 0,
              },
              beside && styles.beside,
            ]}
          >
            {picker}
          </View>
        )}
        {!focused && !colorOpen && (
          <>
            <View
              pointerEvents="box-none"
              style={[
                styles.header,
                { top, left: insets.left, right: insets.right },
              ]}
            >
              <EditorHeader
                compact={available < 345}
                paper={paper}
                onBack={back}
                onMode={choosePaper}
                onFit={fit}
              />
            </View>
            <View
              pointerEvents="box-none"
              style={[
                styles.bottom,
                { bottom, left: insets.left, right: insets.right },
              ]}
            >
              {status === 'error' ? (
                <Pressable
                  accessibilityRole="button"
                  onPress={onRetry}
                  style={[styles.error, { backgroundColor: theme.panel }]}
                >
                  <Text
                    accessibilityLiveRegion="assertive"
                    style={{ color: theme.accent }}
                  >
                    Couldn’t save. Tap to retry.
                  </Text>
                </Pressable>
              ) : (
                showTips &&
                !compact && (
                  <View style={[styles.tip, rim(theme)]} pointerEvents="none">
                    <Material radius={18} />
                    <Text
                      maxFontSizeMultiplier={1.25}
                      style={[styles.hint, { color: theme.heading }]}
                    >
                      {hint}
                    </Text>
                  </View>
                )
              )}
              <Toolbar
                tool={tool}
                paper={paper}
                color={colorHex(color)}
                canUndo={history.strokes.length > 0}
                canRedo={history.redo.length > 0}
                onUndo={undo}
                onRedo={redo}
                onTool={(next) => {
                  if (next === 'move' && tool === next) setAdjustOpen(true)
                  else chooseTool(next)
                }}
                onAdjust={() => setAdjustOpen(true)}
                onColor={() => {
                  cancelGesture()
                  setColorOpen(true)
                }}
              />
            </View>
          </>
        )}
      </Backdrop.Provider>
      {adjustOpen && (
        <Sheet title="Move paper" onClose={() => setAdjustOpen(false)}>
          <Option
            title="Center and straighten"
            icon="maximize"
            onPress={() => {
              setAdjustOpen(false)
              updatePose(fitDesk(frameRef.current, controls, paperHeight, 0))
            }}
          />
          <Option
            title="Rotate left"
            icon="rotate-ccw"
            onPress={() => adjust(1, -TURN)}
          />
          <Option
            title="Rotate right"
            icon="rotate-cw"
            onPress={() => adjust(1, TURN)}
          />
          <Option
            title="Zoom out"
            icon="zoom-out"
            onPress={() => adjust(1 / ZOOM_STEP, 0)}
          />
          <Option
            title="Zoom in"
            icon="zoom-in"
            onPress={() => adjust(ZOOM_STEP, 0)}
          />
        </Sheet>
      )}
    </View>
  )
}

const styles = StyleSheet.create({
  screen: { flex: 1, overflow: 'hidden' },
  desk: {
    position: 'absolute',
    top: 0,
    left: 0,
    width: '100%',
    height: '100%',
  },
  header: { position: 'absolute' },
  picker: {
    position: 'absolute',
    alignItems: 'center',
    justifyContent: 'flex-end',
  },
  beside: { alignItems: 'flex-end', justifyContent: 'center', paddingRight: 8 },
  bottom: {
    position: 'absolute',
    alignItems: 'center',
    paddingHorizontal: 10,
    gap: 10,
  },
  tip: {
    maxWidth: '100%',
    borderRadius: 18,
    overflow: 'hidden',
    paddingHorizontal: 14,
    paddingVertical: 7,
  },
  hint: { fontSize: 12.5, lineHeight: 18, textAlign: 'center' },
  error: {
    minHeight: 44,
    paddingHorizontal: 16,
    borderRadius: 22,
    justifyContent: 'center',
  },
})
