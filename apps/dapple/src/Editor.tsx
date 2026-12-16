import {
  useEffect,
  useEffectEvent,
  useLayoutEffect,
  useRef,
  useState,
} from 'react'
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
import { GestureDetector } from 'react-native-gesture-handler'
import Feather from '@expo/vector-icons/Feather'
import { addSample, makeResponse } from './brush'
import { BrushPicker } from './BrushPicker'
import { useBrushInput } from './useBrushInput'
import type { Artwork } from './artwork'
import { ColorPicker } from './ColorPicker'
import { colorHex, hexColor } from './colors'
import type { Color } from './colors'
import { CanvasDrawing, lineClip, type DraftDisplay } from './Drawing'
import { EditorHeader, FitButton, LineSwitch, Toolbar } from './EditorControls'
import type { Tool } from './EditorControls'
import { Reveal } from './Motion'
import { editorLayout } from './editorLayout'
import { LandscapeControls } from './LandscapeControls'
import type { MoveAction, Panel } from './LandscapeControls'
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
type DrawingGesture = {
  mode: 'draw'
  id: TouchId
  stroke: Stroke
  response: ReturnType<typeof makeResponse> | null
  last: Point
  movedAt: number
  started: boolean
}
type Gesture =
  | DrawingGesture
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
  const window = useWindowDimensions()
  const paperHeight = 'image' in artwork ? artwork.paperHeight : PAPER_HEIGHT
  const [frame, setFrame] = useState<Size>(EMPTY_FRAME)
  const { width, height } = frame.width > 0 ? frame : window
  const [pose, setPose] = useState<Pose>(INITIAL_POSE)
  const [paper, setPaper] = useState(preferences.paper)
  const [tool, setTool] = useState<Tool>('draw')
  const [panel, setPanel] = useState<Panel | null>(null)
  const colorOpen = panel === 'color'
  const input = useBrushInput(preferences.pressure)
  const holdTimer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const [focused, setFocused] = useState(false)
  const [showTips, setShowTips] = useState(preferences.tips)
  const [slowWrite, setSlowWrite] = useState(false)
  const [showSave, setShowSave] = useState(status !== 'saved')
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
  const draft = useRef<DraftDisplay>(null)

  const poseRef = useRef<Pose>(INITIAL_POSE)
  const paperRef = useRef(paper)
  const toolRef = useRef<Tool>(tool)
  const historyRef = useRef(history)
  const previousPaperPose = useRef<Pose | null>(null)
  const origin = useRef<Point>({ x: 0, y: 0 })
  const gesture = useRef<Gesture | null>(null)
  const pendingFrame = useRef<number | null>(null)
  const layout = editorLayout(
    { width, height },
    insets,
    window.fontScale,
    android,
  )
  const {
    available,
    landscape,
    compact,
    top,
    bottom,
    controls,
    gutter,
    separate,
    lineWidth,
  } = layout

  useEffect(() => {
    if (!showTips) return
    const timer = setTimeout(() => setShowTips(false), focused ? 3200 : 4500)
    return () => clearTimeout(timer)
  }, [showTips, focused])

  // Avoid flashing a busy state for each short local write.
  useEffect(() => {
    if (status !== 'saving') {
      setSlowWrite(false)
      return
    }
    const timer = setTimeout(() => setSlowWrite(true), 300)
    return () => clearTimeout(timer)
  }, [status])

  // An unopened project also has status 'saved'. Confirm only a real edit,
  // after its latest write succeeds. Defer the notice in full screen.
  useEffect(() => {
    if (!showSave || focused || status !== 'saved') return
    const timer = setTimeout(() => setShowSave(false), 1600)
    return () => clearTimeout(timer)
  }, [history, showSave, focused, status])

  const handleHardwareBack = useEffectEvent(() => {
    if (panel) {
      open(null)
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
      if (holdTimer.current !== null) clearTimeout(holdTimer.current)
      if (pendingFrame.current !== null)
        cancelAnimationFrame(pendingFrame.current)
    }
  }, [])

  function updatePose(next: Pose) {
    poseRef.current = next
    setPose(next)
  }

  function resize({ nativeEvent: { layout } }: LayoutChangeEvent) {
    if (layout.width <= 0 || layout.height <= 0) return
    setFrame({ width: layout.width, height: layout.height })
  }

  // Rotation can deliver the layout, window size and cutout insets in
  // separate updates. Fit using the same measured frame as the controls.
  const refit = useEffectEvent(() => {
    if (gesture.current) cancelGesture()
    previousPaperPose.current = null
    updatePose(
      focused
        ? fitDesk(frame, insets, paperHeight, 0, 4)
        : fitDesk(frame, controls, paperHeight, paperRef.current ? TILT : 0),
    )
  })
  useLayoutEffect(() => {
    if (frame.width && frame.height) refit()
  }, [
    frame.width,
    frame.height,
    insets.left,
    insets.top,
    insets.right,
    insets.bottom,
    controls.left,
    controls.right,
    controls.bottom,
    controls.top,
  ])

  useLayoutEffect(() => {
    // An edge-only submenu cannot survive a rotation into a portrait sheet.
    setPanel(null)
  }, [landscape, layout.pocket])

  function publish(next: History) {
    historyRef.current = next
    setHistory(next)
    setShowSave(true)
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

  function open(next: Panel | null) {
    cancelGesture()
    setShowTips(false)
    if (colorOpen && next !== 'color') {
      remember(colorHex(color))
      toolRef.current = 'draw'
      setTool('draw')
    }
    setPanel(next)
  }

  function selectTool(next: Tool) {
    if (next === 'move' && tool === next) {
      open('move')
      return
    }
    chooseTool(next)
    if (next === 'draw') open('brushes')
  }

  function chooseTool(next: Tool) {
    open(null)
    toolRef.current = next
    setTool(next)
  }

  function clearDraft() {
    if (holdTimer.current !== null) {
      clearTimeout(holdTimer.current)
      holdTimer.current = null
    }
    input.reset()
    if (pendingFrame.current !== null) {
      cancelAnimationFrame(pendingFrame.current)
      pendingFrame.current = null
    }
    draft.current?.show(null)
  }

  function cancelGesture() {
    gesture.current = null
    exitTap.current = null
    clearDraft()
  }

  function choosePaper(next: boolean) {
    if (next === paperRef.current || frame.width === 0) return

    open(null)
    feedback()
    paperRef.current = next
    setPaper(next)

    if (next) {
      updatePose(
        previousPaperPose.current ??
          fitDesk(frame, controls, paperHeight, TILT),
      )
      previousPaperPose.current = null
    } else {
      previousPaperPose.current = poseRef.current
      chooseTool('draw')
      updatePose(fitDesk(frame, controls, paperHeight, 0))
    }
  }

  function fit() {
    if (frame.width === 0) return
    open(null)
    if (toolRef.current === 'move') chooseTool('draw')
    setShowTips(preferences.tips)
    setFocused(true)
    feedback()
    updatePose(fitDesk(frame, insets, paperHeight, 0, 4))
    AccessibilityInfo.announceForAccessibility(
      'Tools hidden. Tap with two fingers to show tools.',
    )
  }

  function leaveFocus() {
    cancelGesture()
    setShowTips(false)
    setFocused(false)
    feedback()
    updatePose(fitDesk(frame, controls, paperHeight, 0))
  }

  function adjustPaper(factor: number, turn: number) {
    const { width, height } = frame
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
      pressure: touch.force,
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
        draft.current?.show({
          ...active.stroke,
          points: [...active.stroke.points],
        })
      }
    })
  }

  function sample(active: DrawingGesture, point: Point) {
    const now = performance.now()
    const elapsed = now - active.movedAt
    const distance = Math.hypot(
      point.x - active.last.x,
      point.y - active.last.y,
    )
    const speed = distance / Math.max(elapsed, 8)
    if (distance >= 0.45) {
      active.last = point
      active.movedAt = now
    }
    const response = active.response?.sample(
      input.read(point.pressure),
      now - active.movedAt,
      speed,
    )
    const next = paperPoint(point, poseRef.current)
    if (response) next.pressure = response.pressure
    if (addSample(active.stroke, next)) showDraft()
    // Wait for an intentional mark before buzzing. A pinch begins as a
    // single contact and should never leave a dot or a false impact.
    if (!active.started && (distance >= 0.45 || elapsed >= 100)) {
      feedback('stroke')
      active.started = true
    } else if (active.started && response?.pulse) feedback('pressure')
  }

  function monitorHold(active: DrawingGesture) {
    if (!active.response) return
    holdTimer.current = setTimeout(() => {
      holdTimer.current = null
      if (gesture.current !== active) return
      const idle = performance.now() - active.movedAt
      if (idle > 100) sample(active, active.last)
      if (idle < 720) monitorHold(active)
    }, 60)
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
    if (panel) return
    setShowTips(false)
    if (!focused && status === 'saved') setShowSave(false)
    origin.current = {
      x: nativeEvent.pageX - nativeEvent.locationX,
      y: nativeEvent.pageY - nativeEvent.locationY,
    }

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
      if (preferences.insideLines && !lineClip(artwork, start)) {
        gesture.current = { mode: 'ignore' }
        return
      }
      const erase = toolRef.current === 'erase'
      if (
        erase &&
        !project.starterColors &&
        !historyRef.current.strokes.length
      ) {
        gesture.current = { mode: 'ignore' }
        return
      }
      const settings = preferences.brushes[preferences.brush]
      const active: DrawingGesture = {
        mode: 'draw',
        id,
        response: preferences.pressure ? makeResponse() : null,
        last: point,
        movedAt: performance.now(),
        started: false,
        stroke: {
          color: colorHex(color),
          brush: erase ? 'Ink' : preferences.brush,
          insideLines: preferences.insideLines,
          size: erase ? 24 : settings.size,
          opacity: erase ? 1 : settings.opacity,
          erase,
          points: [],
        },
      }
      gesture.current = active
      sample(active, point)
      monitorHold(active)
    } else if (paperRef.current) {
      beginPan(id, point)
    } else {
      gesture.current = { mode: 'ignore' }
    }
  }

  function extraTouch({ nativeEvent }: GestureResponderEvent) {
    const active = gesture.current
    if (!active || nativeEvent.touches.length < 2) return
    const points = touchPoints(nativeEvent.touches)
    exitTap.current?.track(points)
    if (active.mode !== 'pinch') beginPinch(points)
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

  function move({ nativeEvent }: GestureResponderEvent) {
    const active = gesture.current
    if (!active) return
    const touches = nativeEvent.touches
    // The common single-pointer path needs no Map or touch array copy.
    // Focus mode still tracks the full two-finger exit gesture.
    if (active.mode === 'draw' && touches.length === 1) {
      const touch = touches[0]
      const point = localPoint(touch)
      exitTap.current?.track(new Map([[touch.identifier, point]]))
      if (touch.identifier === active.id) {
        sample(active, point)
        if (holdTimer.current === null) monitorHold(active)
      }
      return
    }
    const points = touchPoints(touches)
    exitTap.current?.track(points)
    if (points.size >= 2 && active.mode !== 'pinch') beginPinch(points)
    else updateMotion(active, points)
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
    if (point) {
      const last = active.stroke.points.at(-1)!
      addSample(active.stroke, {
        ...paperPoint(point, poseRef.current),
        pressure: last.pressure,
      })
    }
    if (!active.started) feedback('stroke')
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

  function back() {
    cancelGesture()
    onBack()
  }

  function adjust(factor: number, turn: number) {
    open(null)
    adjustPaper(factor, turn)
  }

  const moves: MoveAction[] = [
    {
      label: 'Center and straighten',
      icon: 'maximize',
      run: () => {
        open(null)
        updatePose(fitDesk(frame, controls, paperHeight, 0))
      },
    },
    { label: 'Rotate left', icon: 'rotate-ccw', run: () => adjust(1, -TURN) },
    { label: 'Rotate right', icon: 'rotate-cw', run: () => adjust(1, TURN) },
    {
      label: 'Zoom out',
      icon: 'zoom-out',
      run: () => adjust(1 / ZOOM_STEP, 0),
    },
    { label: 'Zoom in', icon: 'zoom-in', run: () => adjust(ZOOM_STEP, 0) },
  ]

  const zoomed =
    paper &&
    frame.width > 0 &&
    pose.scale > fitDesk(frame, controls, paperHeight, pose.angle).scale * 1.04
  const beside = colorOpen && landscape
  const pickerWidth = landscape
    ? layout.panelWidth
    : Math.min(500, available - (android ? 0 : 16))
  const preview =
    colorOpen && !landscape
      ? fitDesk(
          frame,
          {
            ...insets,
            top: insets.top + 4,
            bottom: pickerHeight + (android ? 0 : bottom),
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
      pocket={layout.pocket}
      maxHeight={layout.panelHeight}
      bottom={android ? insets.bottom : bottom}
      color={color}
      onChange={setColor}
      onDone={() => open(null)}
      paletteTitle={palette}
      onPalette={setPalette}
    />
  )
  const hint = showSave
    ? status === 'saving'
      ? slowWrite
        ? 'Saving…'
        : null
      : 'Saved on this device'
    : showTips && !compact && !landscape
      ? 'Fit hides tools  ·  Tap with two fingers to return'
      : null

  return (
    <View
      style={[styles.screen, { backgroundColor: theme.desk }]}
      onLayout={resize}
    >
      {focused && <StatusBar hidden />}
      {android && (
        <NavigationBar hidden={focused} style={theme.dark ? 'light' : 'dark'} />
      )}
      {/* Android glass samples the stationary desk. New ink never invalidates
          a blur target or animates a blur radius. */}
      <BlurTargetView
        ref={backdrop}
        style={[StyleSheet.absoluteFill, { backgroundColor: theme.desk }]}
        pointerEvents="none"
      >
        {theme.textured && (
          <Image
            accessible={false}
            style={styles.desk}
            resizeMode="cover"
            source={require('../assets/desk/light.jpg')}
          />
        )}
      </BlurTargetView>
      {frame.width > 0 && (
        <Reveal
          kind="paper"
          style={StyleSheet.absoluteFill}
          pointerEvents="none"
        >
          <CanvasDrawing
            artwork={artwork}
            project={project}
            ref={draft}
            pose={preview}
          />
        </Reveal>
      )}
      {/* Controls are siblings of the gesture surface. While a panel is
          open, even its outside dismissal starts and ends off the canvas. */}
      {panel ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Return to drawing"
          onPress={() => open(null)}
          style={StyleSheet.absoluteFill}
        />
      ) : (
        <GestureDetector gesture={input.stylus} touchAction="none">
          <View
            accessible
            accessibilityLabel="Coloring canvas"
            onPointerDown={input.pointer}
            onPointerMove={input.pointer}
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
        </GestureDetector>
      )}
      <Backdrop.Provider value={backdrop}>
        {focused && showTips && (
          <View
            pointerEvents="none"
            style={[
              styles.message,
              { bottom, left: insets.left, right: insets.right },
            ]}
          >
            <View style={[styles.tip, rim(theme)]}>
              <Material radius={18} />
              <Text
                maxFontSizeMultiplier={1.4}
                style={[styles.hint, { color: theme.heading }]}
              >
                Tap with two fingers to show tools
              </Text>
            </View>
          </View>
        )}
        {colorOpen && !landscape && (
          <View
            pointerEvents="box-none"
            style={[
              styles.picker,
              {
                left: insets.left,
                right: insets.right,
                top: insets.top,
                bottom: 0,
              },
            ]}
          >
            {picker}
          </View>
        )}
        {!focused && landscape && (
          <LandscapeControls
            layout={layout}
            panel={panel}
            open={open}
            moves={moves}
            picker={picker}
            onBack={back}
            onMode={choosePaper}
            onFit={fit}
            tool={tool}
            paper={paper}
            color={colorHex(color)}
            canUndo={history.strokes.length > 0}
            canRedo={history.redo.length > 0}
            onUndo={undo}
            onRedo={redo}
            onTool={selectTool}
          />
        )}
        {!focused && !panel && (
          <>
            {!landscape && (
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
            )}
            <View
              pointerEvents="box-none"
              style={[
                styles.message,
                layout.pocket
                  ? {
                      right: layout.edge,
                      bottom: layout.dockBottom + 66,
                      width: layout.panelWidth,
                    }
                  : {
                      left: controls.left,
                      right: controls.right,
                      ...(landscape ? { bottom } : { top: controls.top + 8 }),
                    },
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
                hint && (
                  <Reveal
                    key={hint}
                    kind="saved"
                    style={[
                      styles.tip,
                      rim(theme),
                      { backgroundColor: theme.panel },
                    ]}
                    pointerEvents="none"
                  >
                    {showSave && status === 'saved' && (
                      <Feather name="check" size={16} color={theme.heading} />
                    )}
                    <Text
                      accessibilityLiveRegion={showSave ? 'polite' : 'none'}
                      maxFontSizeMultiplier={1.25}
                      style={[styles.hint, { color: theme.heading }]}
                    >
                      {hint}
                    </Text>
                  </Reveal>
                )
              )}
            </View>
            {!landscape && (separate || zoomed) && (
              <View
                pointerEvents="box-none"
                style={[
                  styles.shortcuts,
                  {
                    bottom: bottom + 74,
                    left: insets.left + 8,
                    right: insets.right + 8,
                  },
                ]}
              >
                {separate && <LineSwitch placement="row" />}
                {zoomed && (
                  <FitButton
                    shortcut={separate ? 'short' : 'full'}
                    onFit={fit}
                  />
                )}
              </View>
            )}
            {!landscape && (
              <View
                pointerEvents="box-none"
                style={[
                  styles.controls,
                  {
                    bottom,
                    left: insets.left,
                    right: insets.right,
                    paddingHorizontal: gutter,
                  },
                ]}
              >
                <Toolbar
                  lineWidth={separate ? undefined : lineWidth}
                  tool={tool}
                  paper={paper}
                  color={colorHex(color)}
                  canUndo={history.strokes.length > 0}
                  canRedo={history.redo.length > 0}
                  onUndo={undo}
                  onRedo={redo}
                  onTool={selectTool}
                  onAdjust={() => open('move')}
                  onColor={() => open('color')}
                />
              </View>
            )}
          </>
        )}
      </Backdrop.Provider>
      {!landscape && panel === 'brushes' && (
        <BrushPicker color={colorHex(color)} onClose={() => open(null)} />
      )}
      {!landscape && panel === 'move' && (
        <Sheet title="Move paper" onClose={() => open(null)}>
          {moves.map(({ label, icon, run }) => (
            <Option key={label} title={label} icon={icon} onPress={run} />
          ))}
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
  controls: { position: 'absolute', justifyContent: 'center' },
  shortcuts: {
    position: 'absolute',
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 8,
  },
  message: {
    position: 'absolute',
    alignItems: 'center',
    paddingHorizontal: 10,
  },
  tip: {
    maxWidth: '100%',
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    borderRadius: 18,
    overflow: 'hidden',
    paddingHorizontal: 14,
    paddingVertical: 7,
  },
  hint: { flexShrink: 1, fontSize: 12.5, lineHeight: 18, textAlign: 'center' },
  error: {
    minHeight: 44,
    paddingHorizontal: 16,
    borderRadius: 22,
    justifyContent: 'center',
  },
})
