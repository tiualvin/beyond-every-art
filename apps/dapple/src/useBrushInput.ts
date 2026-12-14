import { useRef } from 'react'
import { Platform, type PointerEvent } from 'react-native'
import {
  usePanGesture,
  type PanGestureEvent,
} from 'react-native-gesture-handler'
import { force, type Contact } from './brush'

// RN's Android pointer pressure is synthesized from button state. The pan
// recognizer exposes MotionEvent.getPressure for pens, and normalized Apple
// Pencil force on iPad. Observe it without taking over the canvas responder.
export function useBrushInput(enabled: boolean) {
  const contact = useRef<Contact>({})
  function pen(event: PanGestureEvent) {
    const pressure = force(event.stylusData?.pressure)
    if (event.numberOfPointers === 1 && pressure !== undefined)
      contact.current = { pressure }
  }
  const stylus = usePanGesture({
    enabled,
    minDistance: 0,
    runOnJS: true,
    cancelsTouchesInView: false,
    cancelsJSResponder: false,
    onBegin: pen,
    onUpdate: pen,
  })

  function pointer({ nativeEvent: event }: PointerEvent) {
    if (!enabled || event.isPrimary === false || event.pointerType === 'mouse')
      return
    if (Platform.OS === 'android' && event.pointerType === 'pen') return
    const inferred = event.pressure === 0.5 && event.pointerType !== 'pen'
    contact.current = {
      pressure:
        Platform.OS === 'android' || inferred
          ? undefined
          : force(event.pressure),
      diameter: Math.max(event.width, event.height),
    }
  }
  return {
    stylus,
    pointer,
    read(touchForce?: number): Contact {
      return {
        ...contact.current,
        pressure: force(touchForce) ?? contact.current.pressure,
      }
    },
    reset() {
      contact.current = {}
    },
  }
}
