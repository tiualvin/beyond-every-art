import { useState } from 'react'
import {
  Keyboard,
  Pressable,
  StyleSheet,
  Text,
  TextInput,
  View,
  useWindowDimensions,
} from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import Ionicons from '@expo/vector-icons/Ionicons'
import { artworks as freePages } from './artwork'
import { bonusArtwork } from './bonusArtwork'
import { availablePages } from './bonus'
import { BonusPage } from './BonusPage'
import type { BonusProps } from './BonusPage'
import type { Artwork } from './artwork'
import {
  continuePage,
  filters,
  galleryPages,
  isStarted,
  levelFilters,
} from './catalog'
import type { Gallery, Sort } from './catalog'
import { ArtworkPreview } from './Drawing'
import { TodaysPage, useTodaysPage } from './TodaysPage'
import {
  androidHeroGap,
  androidSearchHeight,
  columnGap,
  coverCaption,
  easyRowHeight,
  galleryLayout,
} from './galleryLayout'
import type { Project, Projects } from './model'
import { android, headline } from './theme'
import { Material, Option, rim, Sheet, useDapple } from './ui'

export type GallerySelection = {
  query: string
  filter: string
  sort: Sort
  level?: string
}

export type GalleryProps = {
  width: number
  height: number
  tab: Gallery
  projects: Projects
  bonus: BonusProps
  onChange: (id: string, values: Partial<Project>) => void
  initial?: GallerySelection
  level?: string
  onLevel: (level?: string) => void
  onOpen: (artwork: Artwork, selection: GallerySelection) => void
  saving: boolean
  saveError: boolean
}

function Search({
  tab,
  query,
  setQuery,
  sort,
  setSort,
  overlay,
  byLevel,
  toggleLevels,
}: {
  tab: Gallery
  query: string
  setQuery: (value: string) => void
  sort: Sort
  setSort: (value: Sort) => void
  overlay: boolean
  byLevel: boolean
  toggleLevels: () => void
}) {
  const { theme, feedback } = useDapple()
  const [sortOpen, setSortOpen] = useState(false)
  const [focused, setFocused] = useState(false)
  const { width, fontScale } = useWindowDimensions()
  const searchLabel = tab === 'Library' ? 'Search drawings' : 'Search ' + tab
  const placeholder = width / fontScale < 360 ? 'Search' : searchLabel
  return (
    <View style={[styles.searchRow, overlay && styles.overArt]}>
      {byLevel && (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Back to Library"
          style={({ pressed }) => [styles.sort, pressed && styles.pressed]}
          onPress={() => {
            Keyboard.dismiss()
            feedback()
            toggleLevels()
          }}
        >
          <Feather
            name={android ? 'arrow-left' : 'chevron-left'}
            size={21}
            color={theme.accent}
          />
          <Text
            style={[styles.back, { color: theme.accent }]}
            maxFontSizeMultiplier={1.6}
          >
            Library
          </Text>
        </Pressable>
      )}
      <View
        style={[
          styles.search,
          styles.pill,
          rim(theme),
          focused && { borderColor: theme.accent, borderWidth: 2 },
        ]}
      >
        <Material solid={theme.field} />
        <Feather name="search" size={android ? 20 : 18} color={theme.heading} />
        <TextInput
          accessibilityLabel={searchLabel}
          placeholder={placeholder}
          value={query}
          autoCapitalize="none"
          autoCorrect={false}
          returnKeyType="search"
          selectionColor={theme.accent}
          keyboardAppearance={theme.dark ? 'dark' : 'light'}
          placeholderTextColor={android ? theme.muted : theme.heading}
          onFocus={() => setFocused(true)}
          onBlur={() => setFocused(false)}
          onChangeText={setQuery}
          style={[styles.input, { color: theme.ink }]}
        />
        {query.length > 0 && (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Clear search"
            hitSlop={10}
            onPress={() => setQuery('')}
          >
            <Feather name="x-circle" size={18} color={theme.muted} />
          </Pressable>
        )}
      </View>
      {tab !== 'Library' && (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={'Sort by ' + sort}
          onPress={() => {
            Keyboard.dismiss()
            setSortOpen(true)
          }}
          style={styles.sort}
        >
          <Text
            style={[styles.sortLabel, { color: theme.accent }]}
            maxFontSizeMultiplier={1.3}
          >
            {sort}
          </Text>
          <Feather name="chevron-down" size={15} color={theme.accent} />
        </Pressable>
      )}
      {tab === 'Library' && !byLevel && (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Browse by difficulty"
          accessibilityHint="Show easy, medium and hard collections"
          style={({ pressed }) => [
            styles.pill,
            styles.levels,
            rim(theme),
            pressed && styles.pressed,
          ]}
          onPress={() => {
            Keyboard.dismiss()
            feedback()
            toggleLevels()
          }}
        >
          <Material solid={theme.field} />
          <Feather name="bar-chart" size={19} color={theme.heading} />
          <Text
            maxFontSizeMultiplier={1.3}
            style={[styles.sortLabel, { color: theme.heading }]}
          >
            Levels
          </Text>
        </Pressable>
      )}
      {sortOpen && (
        <Sheet title="Sort by" onClose={() => setSortOpen(false)}>
          {(['Recent', 'Oldest', 'A–Z'] as const).map((value) => (
            <Option
              key={value}
              selected={value === sort}
              title={value}
              onPress={() => {
                feedback()
                setSort(value)
                setSortOpen(false)
              }}
            />
          ))}
        </Sheet>
      )}
    </View>
  )
}

function Card({
  page,
  project,
  tab,
  width,
  height,
  showCollection,
  byLevel,
  onOpen,
  onOptions,
  onFavorite,
}: {
  page: Artwork
  project: Project
  tab: Gallery
  width: number
  height: number
  showCollection: boolean
  byLevel: boolean
  onOpen: () => void
  onOptions: () => void
  onFavorite: () => void
}) {
  const { theme } = useDapple()
  const library = tab === 'Library'
  const favorite = tab === 'Favorites'
  const title = showCollection ? (page.collection ?? page.title) : page.title
  return (
    <View style={{ width }}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={
          title === page.title ? title : title + ', ' + page.title
        }
        accessibilityHint="Opens the drawing. Hold for page options."
        onPress={onOpen}
        onLongPress={onOptions}
        accessibilityActions={[{ name: 'showOptions', label: 'Page options' }]}
        onAccessibilityAction={(event) => {
          if (event.nativeEvent.actionName === 'showOptions') onOptions()
        }}
        style={({ pressed }) => pressed && styles.pressed}
      >
        <View
          style={[
            styles.card,
            { height, boxShadow: '0px 1px 3px ' + theme.shadow },
          ]}
        >
          <ArtworkPreview artwork={page} project={project} />
        </View>
        <Text
          numberOfLines={2}
          style={[
            headline,
            library ? styles.coverTitle : styles.title,
            { color: theme.heading },
          ]}
        >
          {title}
        </Text>
        {(!library || byLevel) && (
          <Text style={[styles.collection, { color: theme.muted }]}>
            {page.collection ?? page.category}
          </Text>
        )}
      </Pressable>
      {favorite && (
        <Pressable
          onPress={onFavorite}
          accessibilityRole="button"
          accessibilityLabel={'Remove ' + page.title + ' from Favorites'}
          style={styles.heart}
        >
          <View style={styles.heartCircle}>
            <Ionicons name="heart" color="#A52646" size={19} />
          </View>
        </Pressable>
      )}
      {!library && (
        <Pressable
          onPress={onOptions}
          accessibilityLabel={'Options for ' + page.title}
          accessibilityRole="button"
          style={[styles.more, { top: height - 3 }]}
        >
          <Feather name="more-horizontal" size={20} color={theme.heading} />
        </Pressable>
      )}
    </View>
  )
}

export function GalleryView({
  bonus,
  tab,
  projects,
  width,
  height,
  initial,
  level,
  onLevel,
  onChange,
  onOpen,
  saving,
  saveError,
}: GalleryProps) {
  const { theme, preferences, feedback, update } = useDapple()
  const [query, setQuery] = useState(initial?.query ?? '')
  const [filter, setFilter] = useState<string>(
    initial?.filter ?? filters[tab][0],
  )
  const [sort, setSort] = useState<Sort>(initial?.sort ?? 'Recent')
  const [menu, setMenu] = useState<Artwork | null>(null)
  const { fontScale } = useWindowDimensions()
  const library = tab === 'Library'
  const byLevel = library && !!level
  const activeFilter = level ?? filter
  const choices = byLevel ? levelFilters : filters[tab]
  const { favorites } = preferences
  const artworks = availablePages(freePages, bonusArtwork, bonus.access)
  const pages = galleryPages(
    artworks,
    projects,
    favorites,
    tab,
    activeFilter,
    sort,
    query,
    byLevel,
  )
  const featured = library && !byLevel && filter === 'All' && !query.trim()
  const hero = featured
    ? (continuePage(artworks, projects) ??
      artworks.find((page) => !isStarted(projects[page.id])))
    : null
  const today = useTodaysPage(featured)
  const dailyCover = !!today && hero === today
  const overlay = Boolean(hero && !android)
  const firstDrawing =
    !!hero && !artworks.some(({ id }) => isStarted(projects[id]))
  const tiles = pages.filter(
    (page) =>
      page !== hero && page !== today && (!featured || page !== bonusArtwork),
  )
  const collections = new Map<string, number>()
  for (const { collection } of tiles) {
    if (collection)
      collections.set(collection, (collections.get(collection) ?? 0) + 1)
  }
  const layout = galleryLayout({
    width,
    height,
    firstDrawing,
    daily: !!today && !dailyCover,
    fontScale,
    android,
    tab,
    hasHero: !!hero,
  })
  const grouped = tab === 'Studio' && filter === 'Collections'
  const groups = new Map<string, Artwork[]>()
  for (const page of tiles) {
    const group = byLevel
      ? page.difficulty
      : grouped
        ? (page.collection ?? page.category)
        : ''
    if (!groups.has(group)) groups.set(group, [])
    groups.get(group)!.push(page)
  }

  function favorite(page: Artwork) {
    feedback()
    const next = favorites.includes(page.id)
      ? favorites.filter((id) => id !== page.id)
      : [page.id, ...favorites]
    update({ favorites: next })
    setMenu(null)
  }

  function open(page: Artwork) {
    Keyboard.dismiss()
    onOpen(page, { query, filter, sort, level })
  }

  function options(page: Artwork) {
    Keyboard.dismiss()
    feedback()
    setMenu(page)
  }

  function change(page: Artwork, values: Partial<Project>) {
    feedback()
    onChange(page.id, values)
    setMenu(null)
  }

  let empty = 'No matching pages'
  if (!query.trim()) {
    if (tab === 'Favorites' && !favorites.length)
      empty = 'Hold a drawing in the Library to add it to Favorites.'
    else if (filter === 'Finished')
      empty = 'Use the page menu to mark a drawing as finished.'
    else if (tab === 'Studio') empty = 'Draw on a page to save it here.'
    else if (filter === 'Unstarted') empty = 'You’ve started every favorite.'
  }

  return (
    <>
      <View>
        <Search
          tab={tab}
          query={query}
          setQuery={setQuery}
          sort={sort}
          setSort={setSort}
          overlay={overlay}
          byLevel={byLevel}
          toggleLevels={() => onLevel(byLevel ? undefined : levelFilters[0])}
        />
        {hero && (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={
              dailyCover
                ? 'Today’s Page, free, ' +
                  (isStarted(projects[hero.id]) ? 'Resume ' : 'Start ') +
                  hero.title
                : (isStarted(projects[hero.id]) ? 'Continue ' : 'Start ') +
                  hero.title
            }
            accessibilityHint="Hold for page options."
            accessibilityActions={[
              { name: 'showOptions', label: 'Page options' },
            ]}
            onAccessibilityAction={(event) => {
              if (event.nativeEvent.actionName === 'showOptions') options(hero)
            }}
            onPress={() => open(hero)}
            onLongPress={() => options(hero)}
            style={({ pressed }) => [
              styles.hero,
              {
                height: layout.heroHeight,
                boxShadow: '0px 1px 3px ' + theme.shadow,
              },
              pressed && styles.pressed,
            ]}
          >
            <ArtworkPreview artwork={hero} project={projects[hero.id]} hero />
            <View
              style={[
                styles.resume,
                {
                  backgroundColor: theme.accent,
                  boxShadow: '0px 3px 9px ' + theme.shadow,
                },
              ]}
            >
              <Ionicons name="play" color={theme.onAccent} size={16} />
              <View style={{ flexShrink: 1 }}>
                {dailyCover && (
                  <Text
                    maxFontSizeMultiplier={1.2}
                    style={{ color: theme.onAccent, fontSize: 12 }}
                  >
                    Today’s Page · Free
                  </Text>
                )}
                <Text
                  numberOfLines={2}
                  maxFontSizeMultiplier={1.45}
                  style={[styles.resumeLabel, { color: theme.onAccent }]}
                >
                  {isStarted(projects[hero.id])
                    ? dailyCover
                      ? 'Resume '
                      : 'Continue '
                    : ''}
                  {hero.title}
                </Text>
              </View>
            </View>
          </Pressable>
        )}
        {firstDrawing && (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Start an easy drawing"
            accessibilityHint="Choose from the Easy collection."
            style={({ pressed }) => [
              styles.easy,
              layout.easyOnCover && [
                styles.easyOnCover,
                { boxShadow: '0px 3px 9px ' + theme.shadow },
              ],
              { backgroundColor: theme.selected },
              pressed && styles.pressed,
            ]}
            onPress={() => {
              Keyboard.dismiss()
              feedback()
              onLevel('Easy')
            }}
          >
            <Feather name="sun" color={theme.accent} size={19} />
            <Text
              maxFontSizeMultiplier={1.5}
              style={[styles.easyLabel, { color: theme.accent }]}
            >
              Start an easy drawing
            </Text>
            <Feather name="chevron-right" color={theme.accent} size={20} />
          </Pressable>
        )}
      </View>
      <View
        style={[
          styles.filters,
          {
            borderColor: theme.edge,
            minHeight: layout.filterHeight,
          },
        ]}
        accessibilityRole="tablist"
      >
        {choices.map((label) => {
          const active = label === activeFilter
          return (
            <Pressable
              key={label}
              accessibilityRole="tab"
              accessibilityLabel={label}
              accessibilityState={{ selected: active }}
              style={styles.filter}
              onPress={() => {
                feedback()
                if (byLevel) onLevel(label)
                else setFilter(label)
              }}
            >
              <Text
                numberOfLines={1}
                adjustsFontSizeToFit
                maxFontSizeMultiplier={1.3}
                style={[
                  styles.filterText,
                  {
                    color: active ? theme.accent : theme.muted,
                    fontWeight: active ? '700' : '400',
                  },
                ]}
              >
                {label}
              </Text>
              {active && (
                <View
                  style={[styles.underline, { backgroundColor: theme.accent }]}
                />
              )}
            </Pressable>
          )
        })}
      </View>
      {today && !dailyCover && (
        <TodaysPage
          page={today}
          projects={projects}
          onOpen={open}
          onOptions={options}
        />
      )}
      {Array.from(groups, ([name, items]) => (
        <View key={name} style={{ marginTop: layout.gridTop }}>
          {(grouped || byLevel) && (
            <View style={styles.groupHeader}>
              <Text
                accessibilityRole="header"
                style={[headline, styles.groupTitle, { color: theme.heading }]}
              >
                {name}
              </Text>
              {byLevel && (
                <Text style={{ color: theme.muted }}>
                  {items.length} {items.length === 1 ? 'page' : 'pages'}
                </Text>
              )}
            </View>
          )}
          <View style={[styles.grid, { rowGap: layout.rowGap }]}>
            {items.map((page) => (
              <Card
                key={page.id}
                page={page}
                project={projects[page.id]}
                tab={tab}
                width={layout.tileWidth}
                height={layout.tileHeight}
                byLevel={byLevel}
                showCollection={
                  featured &&
                  !!page.collection &&
                  collections.get(page.collection) === 1
                }
                onOpen={() => open(page)}
                onOptions={() => options(page)}
                onFavorite={() => favorite(page)}
              />
            ))}
          </View>
        </View>
      ))}
      {featured && bonus.access !== 'hidden' && (
        <BonusPage
          {...bonus}
          project={projects[bonusArtwork.id]}
          onOpen={() => open(bonusArtwork)}
          onOptions={() => options(bonusArtwork)}
        />
      )}
      {!tiles.length && !hero && (
        <View style={styles.empty}>
          <Text style={[styles.message, { color: theme.muted }]}>{empty}</Text>
          {query.trim() ? (
            <Pressable
              accessibilityRole="button"
              onPress={() => {
                setQuery('')
                if (byLevel) onLevel(levelFilters[0])
                else setFilter(choices[0])
              }}
            >
              <Text style={[styles.reset, { color: theme.accent }]}>
                Show all pages
              </Text>
            </Pressable>
          ) : null}
        </View>
      )}
      {tab === 'Studio' && tiles.length > 0 && !saveError && (
        <View style={styles.saved}>
          <Feather name="smartphone" size={15} color={theme.muted} />
          <Text style={[styles.savedLabel, { color: theme.muted }]}>
            {saving ? 'Saving…' : 'Saved on this device'}
          </Text>
        </View>
      )}
      {menu && (
        <Sheet title={menu.title} onClose={() => setMenu(null)}>
          <Option
            icon="edit-2"
            title={
              isStarted(projects[menu.id])
                ? 'Continue coloring'
                : 'Start coloring'
            }
            onPress={() => {
              setMenu(null)
              open(menu)
            }}
          />
          <Option
            icon="heart"
            title={
              favorites.includes(menu.id)
                ? 'Remove from Favorites'
                : 'Add to Favorites'
            }
            onPress={() => favorite(menu)}
          />
          {isStarted(projects[menu.id]) && (
            <Option
              icon="check-circle"
              title={
                projects[menu.id].finished
                  ? 'Move to In progress'
                  : 'Mark as finished'
              }
              onPress={() =>
                change(menu, { finished: !projects[menu.id].finished })
              }
            />
          )}
          {'image' in menu && !menu.lineArt && (
            <Option
              icon="layers"
              title={
                projects[menu.id].starterColors
                  ? 'Hide starter colors'
                  : 'Show starter colors'
              }
              onPress={() =>
                change(menu, {
                  finished: false,
                  starterColors: !projects[menu.id].starterColors,
                })
              }
            />
          )}
        </Sheet>
      )}
    </>
  )
}

const styles = StyleSheet.create({
  searchRow: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  overArt: { position: 'absolute', top: 11, left: 11, right: 11, zIndex: 2 },
  pill: {
    borderRadius: 32,
    overflow: 'hidden',
    height: android ? androidSearchHeight : 44,
    alignItems: 'center',
    justifyContent: 'center',
  },
  search: {
    flex: 1,
    flexDirection: 'row',
    paddingHorizontal: android ? 16 : 13,
    gap: android ? 10 : 8,
  },
  input: {
    position: 'relative',
    flex: 1,
    minWidth: 0,
    height: '100%',
    padding: 0,
    fontSize: android ? 16 : 15,
  },
  levels: { flexDirection: 'row', paddingHorizontal: 13, gap: 5 },
  back: { fontSize: 16, fontWeight: '600' },
  easy: {
    minHeight: easyRowHeight - 10,
    marginTop: 10,
    paddingHorizontal: 14,
    borderRadius: 16,
    alignItems: 'center',
    flexDirection: 'row',
    gap: 10,
  },
  easyOnCover: {
    position: 'absolute',
    right: 12,
    bottom: 10,
    borderRadius: 24,
    marginTop: 0,
  },
  easyLabel: { fontSize: 15, fontWeight: '600', flexGrow: 1, flexShrink: 1 },
  sort: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    minHeight: 44,
    gap: 5,
    paddingHorizontal: 7,
  },
  sortLabel: { fontSize: android ? 15 : 14, fontWeight: '600' },
  hero: {
    borderRadius: android ? 21 : 24,
    overflow: 'hidden',
    marginTop: android ? androidHeroGap : 0,
  },
  resume: {
    position: 'absolute',
    maxWidth: '92%',
    bottom: android ? 11 : 12,
    left: android ? 11 : 12,
    borderRadius: 24,
    paddingHorizontal: 13,
    minHeight: android ? 41 : 38,
    paddingVertical: 6,
    flexDirection: 'row',
    gap: 6,
    alignItems: 'center',
  },
  resumeLabel: { fontSize: 14, fontWeight: '600', flexShrink: 1 },
  filters: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    borderBottomWidth: 1,
    gap: 2,
  },
  filter: {
    flexShrink: 1,
    paddingHorizontal: 8,
    alignItems: 'center',
    justifyContent: 'center',
    minHeight: 44,
    paddingTop: 4,
    minWidth: 48,
  },
  underline: {
    height: 3,
    borderRadius: 3,
    position: 'absolute',
    bottom: -1,
    left: 0,
    right: 0,
  },
  filterText: { fontSize: android ? 16 : 15, lineHeight: 21 },
  grid: { flexDirection: 'row', flexWrap: 'wrap', columnGap },
  card: { borderRadius: 17, overflow: 'hidden' },
  pressed: { opacity: 0.78 },
  title: {
    fontSize: 18,
    lineHeight: 24,
    marginLeft: 2,
    marginTop: 7,
    paddingRight: 26,
  },
  collection: { marginLeft: 2, fontSize: 13, lineHeight: 18, marginTop: 2 },
  coverTitle: { ...coverCaption, fontSize: 16, marginLeft: 2 },
  groupHeader: {
    flexDirection: 'row',
    alignItems: 'baseline',
    gap: 10,
    marginBottom: 10,
  },
  groupTitle: { fontSize: 22 },
  more: {
    position: 'absolute',
    right: -5,
    width: 38,
    height: 44,
    alignItems: 'center',
    justifyContent: 'center',
  },
  heart: {
    position: 'absolute',
    right: 3,
    top: 3,
    width: 44,
    height: 44,
    alignItems: 'center',
    justifyContent: 'center',
  },
  heartCircle: {
    width: 32,
    height: 32,
    borderRadius: 16,
    backgroundColor: 'rgba(255,248,232,0.93)',
    alignItems: 'center',
    justifyContent: 'center',
  },
  saved: {
    flexDirection: 'row',
    justifyContent: 'center',
    alignItems: 'center',
    gap: 6,
    marginTop: 24,
  },
  savedLabel: { fontSize: 12, lineHeight: 17 },
  empty: { alignItems: 'center', paddingVertical: 60, paddingHorizontal: 24 },
  message: { fontSize: 16, lineHeight: 23, textAlign: 'center' },
  reset: { fontSize: 16, fontWeight: '600', padding: 14 },
})
