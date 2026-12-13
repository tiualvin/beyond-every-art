import { createContext, useContext } from 'react'
import type { ComponentProps, ReactNode } from 'react'
import {
  Modal,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import { BlurView } from 'expo-blur'
import { useSafeAreaInsets } from 'react-native-safe-area-context'

import type { Preferences } from './model'
import { android, display } from './theme'
import type { Theme } from './theme'

type UI = {
  theme: Theme
  preferences: Preferences
  update: (values: Partial<Preferences>) => void
  feedback: () => void
  reduceTransparency: boolean
}

export const DappleContext = createContext<UI | null>(null)

export function useDapple() {
  const value = useContext(DappleContext)
  if (!value) throw new Error('Dapple controls need the app context')
  return value
}

// Put behind content inside the rounded, clipped surface. Android uses the
// solid tonal surfaces from its design, including over detailed drawings.
export function Material({ solid, tint }: { solid?: string; tint?: string }) {
  const { theme, reduceTransparency } = useDapple()
  if (android || reduceTransparency) {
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

  return (
    <View pointerEvents="none" style={StyleSheet.absoluteFill}>
      <BlurView
        style={StyleSheet.absoluteFill}
        tint={theme.dark ? 'dark' : 'light'}
        intensity={60}
      />
      <View
        style={[
          StyleSheet.absoluteFill,
          { backgroundColor: tint ?? theme.glass },
        ]}
      />
    </View>
  )
}

export function rim(theme: Theme) {
  return android
    ? undefined
    : {
        borderWidth: 1,
        borderColor: theme.glassRim,
        boxShadow: '0px 3px 10px ' + theme.shadow,
      }
}

export function Sheet({
  title,
  onClose,
  children,
}: {
  title: string
  onClose: () => void
  children: ReactNode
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
            paddingTop: insets.top + 12,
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
            {
              backgroundColor: theme.surface,
              paddingBottom: Math.max(16, insets.bottom),
            },
          ]}
        >
          <View style={styles.sheetHeader}>
            <Text
              accessibilityRole="header"
              style={[display, styles.sheetTitle, { color: theme.heading }]}
            >
              {title}
            </Text>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Close"
              onPress={onClose}
              style={styles.close}
            >
              <Feather name="x" size={21} color={theme.ink} />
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
  sheetTitle: { flex: 1, fontSize: 24, lineHeight: 32 },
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
