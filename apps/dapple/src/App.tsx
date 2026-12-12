import { useEffect, useRef, useState } from 'react'
import { useColorScheme } from 'react-native'
import AsyncStorage from '@react-native-async-storage/async-storage'
import { StatusBar } from 'expo-status-bar'
import { SafeAreaProvider } from 'react-native-safe-area-context'

import { artworks } from './artwork'
import type { Artwork } from './artwork'
import { Editor } from './Editor'
import { Library } from './Library'
import type { Stroke } from './model'
import { createProjectStore } from './project'
import { darkTheme, lightTheme } from './theme'

const projectStore = createProjectStore(AsyncStorage)
const artworkIds = artworks.map(({ id }) => id)
const appearanceKey = 'dapple.appearance.v1'
const empty: Stroke[] = []

type LibraryStatus = 'loading' | 'ready' | 'error'
type SaveStatus = 'saving' | 'saved' | 'error'

export default function App() {
  const scheme = useColorScheme()
  const [appearance, setAppearance] = useState<'light' | 'dark' | null>(null)
  const [tab, setTab] = useState<'library' | 'studio'>('library')
  const [artwork, setArtwork] = useState<Artwork | null>(null)
  const [projects, setProjects] = useState<Record<string, Stroke[]>>({})
  const [libraryStatus, setLibraryStatus] = useState<LibraryStatus>('loading')
  const [saveStates, setSaveStates] = useState<Record<string, SaveStatus>>({})
  const [loadAttempt, setLoadAttempt] = useState(0)
  const appearanceChanged = useRef(false)
  const currentProjects = useRef(projects)
  const latestSave = useRef(new Map<string, number>())
  const theme = (appearance ?? scheme) === 'dark' ? darkTheme : lightTheme

  useEffect(() => {
    let active = true
    void AsyncStorage.getItem(appearanceKey).then(
      (stored) => {
        if (
          active &&
          !appearanceChanged.current &&
          (stored === 'light' || stored === 'dark')
        ) {
          setAppearance(stored)
        }
      },
      () => undefined,
    )
    return () => {
      active = false
    }
  }, [])

  useEffect(() => {
    let active = true
    void projectStore.load(artworkIds).then(
      (loaded) => {
        if (!active) return
        currentProjects.current = loaded
        setProjects(loaded)
        setLibraryStatus('ready')
      },
      () => {
        if (active) setLibraryStatus('error')
      },
    )
    return () => {
      active = false
    }
  }, [loadAttempt])

  function retryLoad() {
    setLibraryStatus('loading')
    setLoadAttempt((attempt) => attempt + 1)
  }

  function toggleTheme() {
    const next = theme.dark ? 'light' : 'dark'
    appearanceChanged.current = true
    setAppearance(next)
    void AsyncStorage.setItem(appearanceKey, next).catch(() => undefined)
  }

  function save(id: string, strokes: Stroke[]) {
    const request = (latestSave.current.get(id) ?? 0) + 1
    latestSave.current.set(id, request)
    setSaveStates((states) => ({ ...states, [id]: 'saving' }))

    function finish(status: SaveStatus) {
      if (latestSave.current.get(id) === request) {
        setSaveStates((states) => ({ ...states, [id]: status }))
      }
    }

    void projectStore.save(id, strokes).then(
      () => finish('saved'),
      () => finish('error'),
    )
  }

  function changeDrawing(id: string, strokes: Stroke[]) {
    const changed = { ...currentProjects.current, [id]: strokes }
    currentProjects.current = changed
    setProjects(changed)
    save(id, strokes)
  }

  return (
    <SafeAreaProvider>
      <StatusBar style={theme.dark ? 'light' : 'dark'} />
      {artwork ? (
        <Editor
          key={artwork.id}
          artwork={artwork}
          initial={projects[artwork.id] ?? empty}
          theme={theme}
          onBack={() => setArtwork(null)}
          onChange={(strokes) => changeDrawing(artwork.id, strokes)}
          status={saveStates[artwork.id] ?? 'saved'}
          onRetry={() =>
            save(artwork.id, currentProjects.current[artwork.id] ?? empty)
          }
        />
      ) : (
        <Library
          theme={theme}
          tab={tab}
          onTab={setTab}
          onOpen={(next) => {
            if (libraryStatus === 'ready') setArtwork(next)
          }}
          projects={projects}
          status={libraryStatus}
          onRetry={retryLoad}
          onToggleTheme={toggleTheme}
        />
      )}
    </SafeAreaProvider>
  )
}
