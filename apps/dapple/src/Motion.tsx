import { useEffect, useState } from 'react'
import {
  AccessibilityInfo,
  Animated,
  Easing,
  Platform,
  type ViewProps,
} from 'react-native'
import { useDapple } from './ui'

// Opt into movement only once the OS setting is known. A late query must
// never override a preference change delivered while it was outstanding.
export function useReducedMotion() {
  const [reduced, setReduced] = useState(true)
  useEffect(() => {
    let waiting = true
    const listener = AccessibilityInfo.addEventListener(
      'reduceMotionChanged',
      (value) => {
        waiting = false
        setReduced(value)
      },
    )
    void AccessibilityInfo.isReduceMotionEnabled().then(
      (value) => {
        if (waiting) setReduced(value)
      },
      () => {},
    )
    return () => {
      waiting = false
      listener.remove()
    }
  }, [])
  return reduced
}

const duration = { paper: 180, dock: 140, rail: 140, saved: 120 }
type Entrance = keyof typeof duration

// Entry only. Never interpolate the canvas pose, a filter or a blur radius.
// The page is drawable as soon as it mounts, even mid-fade.
export function Reveal({
  kind,
  style,
  ...props
}: ViewProps & { kind: Entrance }) {
  const { reduceMotion } = useDapple()
  const [progress] = useState(() => new Animated.Value(reduceMotion ? 1 : 0))
  useEffect(() => {
    if (reduceMotion) {
      progress.setValue(1)
      return
    }
    const animation = Animated.timing(progress, {
      toValue: 1,
      duration: duration[kind],
      easing: Easing.out(Easing.cubic),
      useNativeDriver: Platform.OS !== 'web',
      isInteraction: false,
    })
    animation.start()
    return () => animation.stop()
  }, [kind, progress, reduceMotion])
  const offset = progress.interpolate({
    inputRange: [0, 1],
    outputRange: [6, 0],
  })
  return (
    <Animated.View
      {...props}
      style={[
        style,
        !reduceMotion && {
          opacity:
            kind === 'paper'
              ? progress.interpolate({
                  inputRange: [0, 1],
                  outputRange: [0.5, 1],
                })
              : progress,
          transform:
            kind === 'dock'
              ? [{ translateY: offset }]
              : kind === 'rail'
                ? [{ translateX: offset }]
                : undefined,
        },
      ]}
    />
  )
}
