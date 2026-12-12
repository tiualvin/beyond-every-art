import { useRef, useState } from 'react'
import type { ComponentRef } from 'react'
import {
  ActivityIndicator,
  Keyboard,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
  useWindowDimensions,
} from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import MaterialCommunityIcons from '@expo/vector-icons/MaterialCommunityIcons'
import { SafeAreaView } from 'react-native-safe-area-context'

import { artworks } from './artwork'
import type { Artwork } from './artwork'
import { ArtworkPreview } from './Drawing'
import type { Stroke } from './model'
import type { Theme } from './theme'

export type LibraryTab = 'library' | 'studio'

type LibraryProps = {
  theme: Theme
  tab: LibraryTab
  onTab: (tab: LibraryTab) => void
  onOpen: (artwork: Artwork) => void
  projects: Record<string, Stroke[]>
  status: 'loading' | 'ready' | 'error'
  onRetry: () => void
  onToggleTheme: () => void
}

const papers = [
  '#F5EBE9',
  '#F5EDDD',
  '#E9EEDF',
  '#EEE6F1',
  '#F4E7DC',
  '#E6EDF0',
]
const paperById = new Map(
  artworks.map((artwork, index) => [artwork.id, papers[index % papers.length]]),
)
const categories = ['All', ...new Set(artworks.map(({ category }) => category))]
const searchable = artworks.map((artwork) => ({
  artwork,
  words: [
    artwork.title,
    artwork.category,
    artwork.description,
    ...artwork.keywords,
  ]
    .join(' ')
    .toLowerCase(),
}))
const tabs = [
  { id: 'library', title: 'Library', icon: 'grid' },
  { id: 'studio', title: 'Studio', icon: 'book' },
] as const

function Tile({
  artwork,
  paper,
  strokes,
  theme,
  disabled,
  onOpen,
}: {
  artwork: Artwork
  paper: string
  strokes?: Stroke[]
  theme: Theme
  disabled: boolean
  onOpen: (artwork: Artwork) => void
}) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={artwork.title}
      accessibilityHint={strokes ? 'Resumes coloring' : 'Opens the drawing'}
      disabled={disabled}
      onPress={() => {
        Keyboard.dismiss()
        onOpen(artwork)
      }}
      style={styles.tile}
    >
      {({ pressed }) => (
        <>
          <View
            pointerEvents="none"
            style={[
              styles.mat,
              { backgroundColor: paper },
              pressed && styles.matPressed,
            ]}
          >
            <ArtworkPreview artwork={artwork} strokes={strokes} paper={paper} />
          </View>
          <Text style={[styles.tileTitle, { color: theme.ink }]}>
            {artwork.title}
          </Text>
        </>
      )}
    </Pressable>
  )
}

export function Library({
  theme,
  tab,
  onTab,
  onOpen,
  projects,
  status,
  onRetry,
  onToggleTheme,
}: LibraryProps) {
  const { width } = useWindowDimensions()
  const scroll = useRef<ComponentRef<typeof ScrollView>>(null)
  const [query, setQuery] = useState('')
  const [category, setCategory] = useState('All')
  const [searchFocused, setSearchFocused] = useState(false)
  const isLibrary = tab === 'library'
  const loading = status === 'loading'
  const hasError = status === 'error'
  const compact = width <= 430
  const inset = width <= 370 ? 16 : 20
  const terms = query.toLowerCase().trim().split(/\s+/).filter(Boolean)
  const visible = isLibrary
    ? searchable
        .filter(
          ({ artwork, words }) =>
            (category === 'All' || artwork.category === category) &&
            terms.every((term) => words.includes(term)),
        )
        .map(({ artwork }) => artwork)
    : artworks.filter(({ id }) => (projects[id]?.length ?? 0) > 0)
  const rows = Array.from({ length: Math.ceil(visible.length / 2) }, (_, i) =>
    visible.slice(i * 2, i * 2 + 2),
  )
  const text = { color: theme.ink }
  const muted = { color: theme.muted }

  function selectTab(next: LibraryTab) {
    if (next === tab) return
    Keyboard.dismiss()
    scroll.current?.scrollTo({ y: 0, animated: false })
    onTab(next)
  }

  return (
    <SafeAreaView style={[styles.safe, { backgroundColor: theme.base }]}>
      <View style={styles.screen}>
        <ScrollView
          ref={scroll}
          contentContainerStyle={styles.scrollContent}
          keyboardDismissMode="on-drag"
          keyboardShouldPersistTaps="handled"
          showsVerticalScrollIndicator={false}
        >
          <View style={[styles.catalog, { paddingHorizontal: inset }]}>
            <View style={styles.masthead}>
              <View style={styles.brand}>
                <MaterialCommunityIcons
                  name="sprout-outline"
                  size={21}
                  color={theme.accent}
                />
                <Text style={[styles.wordmark, text]}>Dapple</Text>
              </View>
              <Pressable
                accessibilityRole="button"
                accessibilityLabel={
                  theme.dark ? 'Switch to light mode' : 'Switch to dark mode'
                }
                onPress={onToggleTheme}
                style={({ pressed }) => [
                  styles.themeButton,
                  {
                    backgroundColor: pressed ? theme.raised : theme.surface,
                  },
                ]}
              >
                <Feather
                  name={theme.dark ? 'sun' : 'moon'}
                  size={22}
                  color={theme.muted}
                />
              </Pressable>
            </View>
            <Text accessibilityRole="header" style={[styles.heading, text]}>
              {isLibrary ? 'Library' : 'Studio'}
            </Text>

            {isLibrary && (
              <>
                <View
                  style={[
                    styles.search,
                    {
                      backgroundColor: theme.surface,
                      borderColor: searchFocused ? theme.accent : theme.edge,
                    },
                  ]}
                >
                  <Feather name="search" size={19} color={theme.muted} />
                  <TextInput
                    accessibilityLabel="Search drawings"
                    placeholder="Search drawings"
                    placeholderTextColor={theme.muted}
                    selectionColor={theme.accent}
                    keyboardAppearance={theme.dark ? 'dark' : 'light'}
                    value={query}
                    onChangeText={setQuery}
                    onFocus={() => setSearchFocused(true)}
                    onBlur={() => setSearchFocused(false)}
                    autoCapitalize="none"
                    autoCorrect={false}
                    returnKeyType="search"
                    style={[styles.searchInput, text]}
                  />
                  {query.length > 0 && (
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel="Clear search"
                      onPress={() => setQuery('')}
                      style={styles.clear}
                    >
                      <Feather name="x" size={18} color={theme.muted} />
                    </Pressable>
                  )}
                </View>
                <ScrollView
                  horizontal
                  accessibilityLabel="Drawing categories"
                  keyboardShouldPersistTaps="handled"
                  showsHorizontalScrollIndicator={false}
                  style={{ marginHorizontal: -inset }}
                  contentContainerStyle={[
                    styles.chips,
                    { paddingHorizontal: inset, gap: compact ? 6 : 7 },
                  ]}
                >
                  {categories.map((name) => {
                    const selected = category === name
                    return (
                      <Pressable
                        key={name}
                        accessibilityRole="button"
                        accessibilityLabel={name}
                        accessibilityState={{ selected }}
                        hitSlop={{ top: 4, bottom: 4 }}
                        onPress={() => setCategory(name)}
                        style={({ pressed }) => [
                          styles.chip,
                          {
                            paddingHorizontal: compact ? 9 : 13,
                            borderColor: selected ? theme.accent : theme.edge,
                            backgroundColor: selected
                              ? theme.accent
                              : pressed
                                ? theme.raised
                                : 'transparent',
                          },
                        ]}
                      >
                        <Text
                          style={[
                            styles.chipText,
                            { color: selected ? theme.onAccent : theme.muted },
                          ]}
                        >
                          {name}
                        </Text>
                      </Pressable>
                    )
                  })}
                </ScrollView>
              </>
            )}

            {(loading || hasError) && (
              <View style={styles.feedback}>
                {loading && (
                  <ActivityIndicator size="small" color={theme.muted} />
                )}
                <Text
                  accessibilityLiveRegion="polite"
                  style={[styles.status, muted]}
                >
                  {loading
                    ? 'Loading your drawings…'
                    : 'Couldn’t load your drawings.'}
                </Text>
                {hasError && (
                  <Pressable
                    accessibilityRole="button"
                    onPress={onRetry}
                    style={({ pressed }) => [
                      styles.retry,
                      pressed && { backgroundColor: theme.raised },
                    ]}
                  >
                    <Text style={[styles.retryText, text]}>Try again</Text>
                  </Pressable>
                )}
              </View>
            )}

            <View style={[styles.grid, !isLibrary && styles.studioGrid]}>
              {rows.map((row) => (
                <View key={row[0].id} style={styles.row}>
                  {row.map((artwork) => (
                    <Tile
                      key={artwork.id}
                      artwork={artwork}
                      paper={
                        isLibrary
                          ? (paperById.get(artwork.id) ?? theme.sheet)
                          : theme.sheet
                      }
                      strokes={isLibrary ? undefined : projects[artwork.id]}
                      theme={theme}
                      disabled={loading || hasError}
                      onOpen={onOpen}
                    />
                  ))}
                  {row.length === 1 && <View style={styles.tile} />}
                </View>
              ))}
            </View>
            {status === 'ready' && visible.length === 0 && (
              <Text
                accessibilityLiveRegion="polite"
                style={[styles.empty, muted]}
              >
                {isLibrary
                  ? 'No drawings found. Try a different search or category.'
                  : 'Your drawings will appear here after you add color.'}
              </Text>
            )}
          </View>
        </ScrollView>

        <View style={styles.dockPosition} pointerEvents="box-none">
          <View
            accessibilityRole="tablist"
            style={[
              styles.dock,
              {
                backgroundColor: theme.panel,
                borderColor: theme.edge,
                boxShadow: `0px 10px 24px ${theme.shadow}`,
              },
            ]}
          >
            {tabs.map(({ id, title, icon }) => {
              const selected = tab === id
              return (
                <Pressable
                  key={id}
                  accessibilityRole="tab"
                  accessibilityLabel={title}
                  accessibilityState={{ selected }}
                  onPress={() => selectTab(id)}
                  style={({ pressed }) => [
                    styles.tab,
                    (selected || pressed) && { backgroundColor: theme.raised },
                  ]}
                >
                  <Feather
                    name={icon}
                    size={18}
                    color={selected ? theme.ink : theme.muted}
                  />
                  <Text style={[styles.tabText, selected ? text : muted]}>
                    {title}
                  </Text>
                </Pressable>
              )
            })}
          </View>
        </View>
      </View>
    </SafeAreaView>
  )
}

const styles = StyleSheet.create({
  safe: { flex: 1 },
  screen: { flex: 1 },
  scrollContent: { paddingTop: 19, paddingBottom: 104 },
  catalog: { alignSelf: 'center', width: '100%', maxWidth: 680 },
  masthead: {
    minHeight: 44,
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: 11,
  },
  brand: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  wordmark: {
    fontFamily: Platform.OS === 'android' ? 'serif' : 'Georgia',
    fontSize: 24,
    letterSpacing: -0.8,
    includeFontPadding: false,
  },
  themeButton: {
    width: 44,
    minHeight: 44,
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: 22,
  },
  heading: {
    fontSize: 39,
    fontWeight: '700',
    lineHeight: 43,
    letterSpacing: -1.9,
    includeFontPadding: false,
    marginBottom: 17,
  },
  search: {
    minHeight: 48,
    flexDirection: 'row',
    alignItems: 'center',
    paddingLeft: 13,
    paddingRight: 8,
    gap: 10,
    borderWidth: StyleSheet.hairlineWidth,
    borderRadius: 14,
  },
  searchInput: {
    flex: 1,
    minWidth: 0,
    minHeight: 46,
    paddingVertical: 0,
    paddingHorizontal: 0,
    fontSize: 16,
  },
  clear: {
    width: 44,
    minHeight: 44,
    alignItems: 'center',
    justifyContent: 'center',
  },
  chips: { paddingTop: 15, paddingBottom: 21 },
  chip: {
    minWidth: 38,
    minHeight: 36,
    alignItems: 'center',
    justifyContent: 'center',
    borderWidth: StyleSheet.hairlineWidth,
    borderRadius: 22,
  },
  chipText: { fontSize: 13, fontWeight: '600' },
  grid: { gap: 17 },
  studioGrid: { marginTop: 4 },
  row: { flexDirection: 'row', alignItems: 'flex-start', gap: 13 },
  tile: { flex: 1, minWidth: 0, gap: 8 },
  mat: {
    aspectRatio: 1 / 1.055,
    width: '100%',
    borderRadius: 14,
    overflow: 'hidden',
  },
  matPressed: { opacity: 0.86 },
  tileTitle: { fontSize: 14, fontWeight: '600', paddingHorizontal: 2 },
  feedback: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: 8,
    marginBottom: 12,
  },
  status: { fontSize: 15, lineHeight: 22 },
  empty: { fontSize: 15, lineHeight: 22, marginVertical: 17 },
  retry: {
    minHeight: 44,
    justifyContent: 'center',
    borderRadius: 12,
    paddingHorizontal: 10,
  },
  retryText: {
    fontSize: 14,
    fontWeight: '600',
    textDecorationLine: 'underline',
  },
  dockPosition: {
    position: 'absolute',
    left: 14,
    right: 14,
    bottom: 12,
    alignItems: 'center',
  },
  dock: {
    maxWidth: '100%',
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
    padding: 5,
    borderWidth: StyleSheet.hairlineWidth,
    borderRadius: 29,
  },
  tab: {
    minHeight: 44,
    minWidth: 106,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    flexShrink: 1,
    gap: 7,
    paddingHorizontal: 13,
    borderRadius: 23,
  },
  tabText: { flexShrink: 1, fontSize: 14, fontWeight: '600' },
})
