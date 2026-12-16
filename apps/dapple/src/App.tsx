import { useEffect, useRef, useState } from 'react'
import {
  AccessibilityInfo,
  ActivityIndicator,
  Platform,
  Pressable,
  StyleSheet,
  Text,
  useColorScheme,
  View,
} from 'react-native'
import AsyncStorage from '@react-native-async-storage/async-storage'
import { Fraunces_800ExtraBold } from '@expo-google-fonts/fraunces/800ExtraBold'
import { Lora_700Bold } from '@expo-google-fonts/lora/700Bold'
import { useFonts } from 'expo-font'
import * as Haptics from 'expo-haptics'
import { StatusBar } from 'expo-status-bar'
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context'
import { GestureHandlerRootView } from 'react-native-gesture-handler'

import { artworks } from './artwork'
import { bonusArtwork } from './bonusArtwork'
import { createBonusTest } from './bonus'
import type { Access } from './bonus'
import type { Artwork } from './artwork'
import { Editor } from './Editor'
import { useReducedMotion } from './Motion'
import { Library } from './Library'
import type { LibraryPosition } from './Library'
import type {
  Feedback,
  Preferences,
  Project,
  Projects,
  SaveStatus,
  Tab,
} from './model'
import {
  decodePreferences,
  defaultPreferences,
  resolveAppearance,
} from './preferences'
import { createProjectStore } from './project'
import { android, themes } from './theme'
import { DappleContext } from './ui'

const store = createProjectStore(AsyncStorage)
const artworkIds = [...artworks, bonusArtwork].map(({ id }) => id)
// Expo inlines this opt-in at bundle time. No production provider exists.
const bonusTest = createBonusTest(
  AsyncStorage,
  process.env.EXPO_PUBLIC_DAPPLE_BONUS_TEST === '1',
)

function androidHaptic(kind: Feedback) {
  const patterns = Haptics.AndroidHaptics
  const sdk = Number(Platform.Version)
  // Android rejects unsupported patterns. Gesture feedback arrived in
  // Android 11 and the finer ticks are only available from Android 14.
  if (kind === 'pressure')
    return sdk >= 30 ? patterns.Gesture_Start : patterns.Context_Click
  if (sdk < 34)
    return kind === 'stroke' ? patterns.Clock_Tick : patterns.Keyboard_Tap
  return kind === 'stroke'
    ? patterns.Segment_Frequent_Tick
    : patterns.Segment_Tick
}

export default function App() {
  const scheme = useColorScheme()
  const reduceMotion = useReducedMotion()
  const [fontsReady, fontError] = useFonts({
    Fraunces: Fraunces_800ExtraBold,
    Lora: Lora_700Bold,
  })
  const [tab, setTab] = useState<Tab>('Library')
  const [position, setPosition] = useState<LibraryPosition>()
  const [artwork, setArtwork] = useState<Artwork | null>(null)
  const [access, setAccess] = useState<Access>('hidden')
  const [projects, setProjects] = useState<Projects>({})
  const [preferences, setPreferences] = useState(defaultPreferences)
  const [reduceTransparency, setReduceTransparency] = useState(false)
  const [status, setStatus] = useState<'loading' | 'ready' | 'error'>('loading')
  const [loadAttempt, setLoadAttempt] = useState(0)
  const [saveStates, setSaveStates] = useState<Record<string, SaveStatus>>({})
  const [preferenceError, setPreferenceError] = useState(false)
  const currentProjects = useRef(projects)
  const currentPreferences = useRef(preferences)
  const latestSave = useRef(new Map<string, number>())
  const theme = themes[resolveAppearance(preferences.appearance, scheme)]

  useEffect(() => {
    if (Platform.OS !== 'ios') return
    void AccessibilityInfo.isReduceTransparencyEnabled().then(
      setReduceTransparency,
    )
    const subscription = AccessibilityInfo.addEventListener(
      'reduceTransparencyChanged',
      setReduceTransparency,
    )
    return () => subscription.remove()
  }, [])

  useEffect(() => {
    let active = true
    void Promise.all([
      store.load(artworkIds),
      store.loadPreferences(),
      bonusTest.load(),
    ]).then(
      ([loaded, { raw, legacy }, bonus]) => {
        if (!active) return
        setAccess(bonus)
        currentProjects.current = loaded
        currentPreferences.current = decodePreferences(raw, legacy)
        setProjects(loaded)
        setPreferences(currentPreferences.current)
        setStatus('ready')
      },
      () => {
        if (active) setStatus('error')
      },
    )
    return () => {
      active = false
    }
  }, [loadAttempt])

  const lastPulse = useRef(-Infinity)
  function feedback(kind: Feedback = 'selection') {
    if (!currentPreferences.current.haptics || Platform.OS === 'web') return
    if (kind !== 'selection') {
      const now = performance.now()
      if (now - lastPulse.current < (kind === 'pressure' ? 150 : 75)) return
      lastPulse.current = now
    }
    const response = android
      ? Haptics.performAndroidHapticsAsync(androidHaptic(kind))
      : kind === 'selection'
        ? Haptics.selectionAsync()
        : Haptics.impactAsync(
            kind === 'pressure'
              ? Haptics.ImpactFeedbackStyle.Light
              : Haptics.ImpactFeedbackStyle.Soft,
          )
    void response.catch(() => undefined)
  }

  function update(values: Partial<Preferences>) {
    const next = { ...currentPreferences.current, ...values }
    currentPreferences.current = next
    setPreferences(next)
    setPreferenceError(false)
    void store.savePreferences(next).catch(() => {
      if (next === currentPreferences.current) setPreferenceError(true)
    })
  }

  function save(id: string, project: Project) {
    const request = (latestSave.current.get(id) ?? 0) + 1
    latestSave.current.set(id, request)
    setSaveStates((states) => ({ ...states, [id]: 'saving' }))

    function finish(result: SaveStatus) {
      if (latestSave.current.get(id) === request) {
        setSaveStates((states) => ({ ...states, [id]: result }))
      }
    }

    void store.save(id, project).then(
      () => finish('saved'),
      () => finish('error'),
    )
  }

  function changeProject(id: string, fields: Partial<Project>) {
    const project = {
      ...currentProjects.current[id],
      ...fields,
      updatedAt: Date.now(),
    }
    currentProjects.current = { ...currentProjects.current, [id]: project }
    setProjects(currentProjects.current)
    save(id, project)
  }

  const failed = Object.keys(saveStates).filter(
    (id) => saveStates[id] === 'error',
  )
  const ready = status === 'ready' && (fontsReady || fontError)
  const background = { backgroundColor: theme.base }
  const retryStyle = {
    color: theme.accent,
    fontWeight: '600' as const,
    padding: 14,
  }

  return (
    <GestureHandlerRootView style={styles.screen}>
      <SafeAreaProvider style={background}>
        <DappleContext.Provider
          value={{
            theme,
            preferences,
            update,
            feedback,
            reduceTransparency,
            reduceMotion,
          }}
        >
          <StatusBar style={theme.dark ? 'light' : 'dark'} />
          {!ready ? (
            <View style={[styles.load, background]}>
              {status === 'error' ? (
                <>
                  <Text style={{ color: theme.ink }}>
                    Couldn’t open your saved pages.
                  </Text>
                  <Pressable
                    accessibilityRole="button"
                    onPress={() => {
                      setStatus('loading')
                      setLoadAttempt((value) => value + 1)
                    }}
                  >
                    <Text style={retryStyle}>Try again</Text>
                  </Pressable>
                </>
              ) : (
                <ActivityIndicator
                  color={theme.accent}
                  accessibilityLabel="Opening Dapple"
                />
              )}
            </View>
          ) : artwork ? (
            <Editor
              key={artwork.id}
              artwork={artwork}
              project={projects[artwork.id]}
              onBack={() => setArtwork(null)}
              onChange={(strokes) =>
                changeProject(artwork.id, { strokes, finished: false })
              }
              status={saveStates[artwork.id] ?? 'saved'}
              onRetry={() =>
                save(artwork.id, currentProjects.current[artwork.id])
              }
            />
          ) : (
            <View style={styles.screen}>
              {(preferenceError || failed.length > 0) && (
                <SafeAreaView
                  edges={['top', 'left', 'right']}
                  style={{ backgroundColor: theme.panel }}
                >
                  <Pressable
                    accessibilityRole="button"
                    onPress={() => {
                      if (preferenceError) update({})
                      failed.forEach((id) =>
                        save(id, currentProjects.current[id]),
                      )
                    }}
                  >
                    <Text style={retryStyle} accessibilityLiveRegion="polite">
                      Some changes couldn’t be saved. Tap to retry.
                    </Text>
                  </Pressable>
                </SafeAreaView>
              )}
              <Library
                key={tab}
                tab={tab}
                initial={position}
                onTab={(next) => {
                  setPosition(undefined)
                  setTab(next)
                }}
                bonus={{ access, provider: bonusTest, onAccess: setAccess }}
                onOpen={(page, from) => {
                  if (page.id === bonusArtwork.id && access !== 'earned') return
                  setPosition(from)
                  setArtwork(page)
                }}
                projects={projects}
                onChange={changeProject}
                saving={Object.values(saveStates).includes('saving')}
                saveError={failed.length > 0}
              />
            </View>
          )}
        </DappleContext.Provider>
      </SafeAreaProvider>
    </GestureHandlerRootView>
  )
}

const styles = StyleSheet.create({
  screen: { flex: 1 },
  load: { flex: 1, alignItems: 'center', justifyContent: 'center', gap: 10 },
})
