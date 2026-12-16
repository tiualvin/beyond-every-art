import { createContext, useContext } from 'react'
import type { ComponentProps, ComponentRef, ReactNode, RefObject } from 'react'
import {
  Modal,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import { BlurView } from 'expo-blur'
import {
  GlassView,
  isLiquidGlassAvailable,
  isGlassEffectAPIAvailable,
} from 'expo-glass-effect'
import { useSafeAreaInsets } from 'react-native-safe-area-context'

import type { Feedback, Preferences } from './model'
import { android, display } from './theme'
import type { Theme } from './theme'

type UI = {
  theme: Theme
  preferences: Preferences
  update: (values: Partial<Preferences>) => void
  feedback: (kind?: Feedback) => void
  reduceTransparency: boolean
  reduceMotion: boolean
}

export const DappleContext = createContext<UI | null>(null)

export function useDapple() {
  const value = useContext(DappleContext)
  if (!value) throw new Error('Dapple controls need the app context')
  return value
}

// Each screen supplies the view *behind* its floating controls. Keeping the
// controls out of the target avoids sampling the blur itself on Android.
export const Backdrop = createContext<
  RefObject<ComponentRef<typeof View> | null> | undefined
>(undefined)

const liquidGlass =
  Platform.OS === 'ios' &&
  isGlassEffectAPIAvailable() &&
  isLiquidGlassAvailable()

export function Material({
  solid,
  radius = 24,
}: {
  solid?: string
  radius?: number
}) {
  const { theme, reduceTransparency } = useDapple()
  const target = useContext(Backdrop)
  const shape = [StyleSheet.absoluteFill, { borderRadius: radius }]
  if (reduceTransparency || (android && !target)) {
    return (
      <View
        pointerEvents="none"
        style={[
          StyleSheet.absoluteFill,
          { backgroundColor: solid ?? theme.surface },
        ]}
      />
    )
  }

  if (liquidGlass) {
    return (
      <GlassView
        pointerEvents="none"
        style={shape}
        colorScheme={theme.dark ? 'dark' : 'light'}
        glassEffectStyle="regular"
      />
    )
  }

  const live = !android || Number(Platform.Version) >= 31
  return (
    <View pointerEvents="none" style={StyleSheet.absoluteFill}>
      {live && (
        <BlurView
          style={shape}
          blurTarget={android ? target : undefined}
          blurMethod={android ? 'dimezisBlurViewSdk31Plus' : undefined}
          tint={theme.dark ? 'dark' : 'light'}
          intensity={android ? 72 : 56}
        />
      )}
      <View
        style={[
          StyleSheet.absoluteFill,
          {
            backgroundColor: live ? theme.glass : theme.surface,
            opacity: live ? 1 : 0.91,
          },
        ]}
      />
    </View>
  )
}

export function rim(theme: Theme) {
  return {
    borderWidth: liquidGlass ? 0 : StyleSheet.hairlineWidth,
    borderColor: theme.glassRim,
    boxShadow: '0px 3px 10px ' + theme.shadow,
  }
}

export function Sheet({
  title,
  onClose,
  children,
  done,
  wide,
  action,
}: {
  title: string
  onClose: () => void
  children: ReactNode
  done?: boolean
  wide?: boolean
  action?: ReactNode
}) {
  const { theme } = useDapple()
  const insets = useSafeAreaInsets()
  return (
    <Modal transparent visible onRequestClose={onClose} statusBarTranslucent>
      <View
        style={[
          styles.modal,
          {
            backgroundColor: theme.backdrop,
            paddingTop: insets.top + (wide ? 4 : 12),
            paddingLeft: insets.left,
            paddingRight: insets.right,
          },
        ]}
      >
        <Pressable
          style={StyleSheet.absoluteFill}
          accessibilityLabel="Dismiss"
          accessibilityRole="button"
          onPress={onClose}
        />
        <View
          accessibilityViewIsModal
          style={[
            styles.sheet,
            wide && styles.wideSheet,
            {
              backgroundColor: theme.surface,
              paddingBottom: Math.max(wide ? 6 : 16, insets.bottom),
            },
          ]}
        >
          <View style={[styles.sheetHeader, wide && { marginBottom: 4 }]}>
            <Text
              accessibilityRole="header"
              maxFontSizeMultiplier={1.5}
              style={[display, styles.sheetTitle, { color: theme.heading }]}
            >
              {title}
            </Text>
            {action}
            <Pressable
              accessibilityRole="button"
              accessibilityLabel={done ? 'Done' : 'Close'}
              onPress={onClose}
              style={
                done
                  ? [styles.done, { backgroundColor: theme.accent }]
                  : styles.close
              }
            >
              {done ? (
                <Text
                  maxFontSizeMultiplier={1.4}
                  style={{ color: theme.onAccent, fontWeight: '600' }}
                >
                  Done
                </Text>
              ) : (
                <Feather name="x" size={21} color={theme.ink} />
              )}
            </Pressable>
          </View>
          <ScrollView bounces={false} keyboardShouldPersistTaps="handled">
            {children}
          </ScrollView>
        </View>
      </View>
    </Modal>
  )
}

export function Option({
  title,
  icon,
  selected,
  onPress,
  children,
}: {
  title: string
  icon?: ComponentProps<typeof Feather>['name']
  selected?: boolean
  onPress: () => void
  children?: ReactNode
}) {
  const { theme } = useDapple()
  const color = selected ? theme.accent : theme.ink
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={title}
      accessibilityState={{ selected }}
      style={({ pressed }) => [
        styles.option,
        { borderColor: theme.edge, opacity: pressed ? 0.55 : 1 },
      ]}
      onPress={onPress}
    >
      {icon && <Feather name={icon} size={20} color={color} />}
      <Text style={{ flex: 1, fontSize: 16, color }}>{title}</Text>
      {children}
      {selected && <Feather name="check" size={20} color={color} />}
    </Pressable>
  )
}

const styles = StyleSheet.create({
  modal: { flex: 1, justifyContent: 'flex-end', alignItems: 'center' },
  sheet: {
    width: '100%',
    maxWidth: 560,
    maxHeight: '96%',
    padding: 20,
    borderTopLeftRadius: 30,
    borderTopRightRadius: 30,
  },
  sheetHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 10,
    marginBottom: 8,
  },
  wideSheet: {
    maxWidth: 850,
    maxHeight: '100%',
    paddingTop: 8,
    paddingHorizontal: 16,
  },
  sheetTitle: { flex: 1, fontSize: 24, lineHeight: 32 },
  done: {
    minHeight: 44,
    paddingHorizontal: 18,
    borderRadius: 24,
    justifyContent: 'center',
  },
  close: {
    width: 44,
    height: 44,
    alignItems: 'center',
    justifyContent: 'center',
  },
  option: {
    minHeight: 54,
    flexDirection: 'row',
    alignItems: 'center',
    gap: 13,
    borderTopWidth: StyleSheet.hairlineWidth,
    paddingVertical: 8,
  },
})
