import { useEffect, useRef, useState } from 'react'
import type { ComponentRef } from 'react'
import { BlurTargetView } from 'expo-blur'
import {
  BackHandler,
  Image,
  Keyboard,
  Pressable,
  ScrollView,
  type ScrollViewInstance,
  StyleSheet,
  Text,
  View,
  useWindowDimensions,
} from 'react-native'
import { SafeAreaView, useSafeAreaInsets } from 'react-native-safe-area-context'

import { GalleryView } from './Gallery'
import type { GalleryProps, GallerySelection } from './Gallery'
import type { Artwork } from './artwork'
import type { Tab } from './model'
import { Settings } from './Settings'
import { android } from './theme'
import { Backdrop, Material, rim, useDapple } from './ui'

const tabs = [
  { label: 'Library', icon: require('../assets/icons/library.png') },
  { label: 'Favorites', icon: require('../assets/icons/favorites.png') },
  { label: 'Studio', icon: require('../assets/icons/studio.png') },
  { label: 'Settings', icon: require('../assets/icons/settings.png') },
] as const

type Navigation = {
  tab: Tab
  onTab: (tab: Tab) => void
}

function TabBar({ tab, onTab }: Navigation) {
  const { theme, feedback } = useDapple()
  const { bottom } = useSafeAreaInsets()
  return (
    <View style={styles.barContainer} pointerEvents="box-none">
      <View
        accessibilityRole="tablist"
        style={[styles.bar, rim(theme), { marginBottom: Math.max(10, bottom) }]}
      >
        <Material radius={android ? 26 : 36} />
        {tabs.map(({ label, icon }) => {
          const selected = tab === label
          return (
            <Pressable
              key={label}
              accessibilityRole="tab"
              accessibilityLabel={label}
              accessibilityState={{ selected }}
              onPress={() => {
                Keyboard.dismiss()
                if (!selected) feedback()
                onTab(label)
              }}
              style={({ pressed }) => [
                styles.tab,
                selected && !android && { backgroundColor: theme.activeTab },
                pressed && styles.pressed,
              ]}
            >
              <View
                style={[
                  styles.iconPill,
                  selected && android && { backgroundColor: theme.activeTab },
                ]}
              >
                <Image
                  source={icon}
                  accessible={false}
                  style={styles.tabIcon}
                />
              </View>
              <Text
                numberOfLines={1}
                adjustsFontSizeToFit
                maxFontSizeMultiplier={1.35}
                style={[
                  styles.tabText,
                  {
                    color: selected ? theme.accent : theme.heading,
                    fontWeight: selected ? '700' : android ? '400' : '600',
                  },
                ]}
              >
                {label}
              </Text>
            </Pressable>
          )
        })}
      </View>
    </View>
  )
}

export type LibraryPosition = GallerySelection & { offset: number }

type LibraryProps = Navigation &
  Omit<
    GalleryProps,
    'tab' | 'width' | 'height' | 'initial' | 'onOpen' | 'level' | 'onLevel'
  > & {
    initial?: LibraryPosition
    onOpen: (artwork: Artwork, position: LibraryPosition) => void
  }

export function Library({
  tab,
  onTab,
  initial,
  onOpen,
  ...gallery
}: LibraryProps) {
  const { theme } = useDapple()
  const insets = useSafeAreaInsets()
  const { width, height } = useWindowDimensions()
  const available = Math.min(820, width - insets.left - insets.right)
  const [barHeight, setBarHeight] = useState(
    styles.bar.minHeight + Math.max(10, insets.bottom),
  )
  const backdrop = useRef<ComponentRef<typeof View>>(null)
  const scroll = useRef<ScrollViewInstance>(null)
  const offset = useRef(initial?.offset ?? 0)
  const restore = useRef(initial?.offset)
  const [level, setLevel] = useState(initial?.level)

  function showLevel(next?: string) {
    restore.current = undefined
    offset.current = 0
    scroll.current?.scrollTo({ y: 0, animated: false })
    setLevel(next)
  }

  useEffect(() => {
    if (!android || !level) return
    const back = BackHandler.addEventListener('hardwareBackPress', () => {
      showLevel()
      return true
    })
    return () => back.remove()
  }, [level])
  const compactLibrary = tab === 'Library' && width > height && height < 550
  const top = compactLibrary
    ? Math.max(insets.top + 8, 12)
    : android
      ? Math.max(insets.top + 8, tab === 'Library' ? 45 : 42)
      : Math.max(insets.top + 4, tab === 'Library' ? 51 : 57)

  return (
    <SafeAreaView
      edges={['left', 'right']}
      style={[styles.screen, { backgroundColor: theme.base }]}
    >
      {tab !== 'Library' && (
        <Image
          pointerEvents="none"
          accessible={false}
          source={
            theme.dark
              ? require('../assets/desk/dark-header.png')
              : require('../assets/desk/light-header.png')
          }
          style={styles.headerWash}
          resizeMode="stretch"
        />
      )}
      <BlurTargetView ref={backdrop} style={styles.screen}>
        <ScrollView
          ref={scroll}
          scrollEventThrottle={32}
          onScroll={(event) => {
            offset.current = Math.max(0, event.nativeEvent.contentOffset.y)
          }}
          onContentSizeChange={() => {
            if (restore.current) {
              scroll.current?.scrollTo({ y: restore.current, animated: false })
              restore.current = undefined
            }
          }}
          keyboardDismissMode="on-drag"
          keyboardShouldPersistTaps="handled"
          showsVerticalScrollIndicator={false}
          contentContainerStyle={[
            styles.scroll,
            { paddingTop: top, paddingBottom: barHeight + 18 },
          ]}
        >
          <View style={[styles.content, { maxWidth: available }]}>
            {tab === 'Settings' ? (
              <Settings />
            ) : (
              <GalleryView
                {...gallery}
                tab={tab}
                width={available - 32}
                height={height - top - barHeight}
                initial={initial}
                level={level}
                onLevel={showLevel}
                onOpen={(artwork, selection) =>
                  onOpen(artwork, { ...selection, offset: offset.current })
                }
              />
            )}
          </View>
        </ScrollView>
      </BlurTargetView>
      <View
        pointerEvents="box-none"
        style={[styles.bottom, { left: insets.left, right: insets.right }]}
        onLayout={(event) => setBarHeight(event.nativeEvent.layout.height)}
      >
        <Backdrop.Provider value={backdrop}>
          <TabBar
            tab={tab}
            onTab={(next) => {
              if (next === tab) showLevel()
              else onTab(next)
            }}
          />
        </Backdrop.Provider>
      </View>
    </SafeAreaView>
  )
}

const styles = StyleSheet.create({
  screen: { flex: 1 },
  scroll: { alignItems: 'center' },
  content: { width: '100%', paddingHorizontal: 16 },
  headerWash: {
    position: 'absolute',
    top: 0,
    left: 0,
    right: 0,
    height: 218,
    width: '100%',
  },
  bottom: { position: 'absolute', bottom: 0, alignItems: 'center' },
  barContainer: {
    width: '100%',
    alignItems: 'center',
    paddingHorizontal: 13,
  },
  bar: {
    flexDirection: 'row',
    padding: android ? 5 : 4,
    gap: android ? 4 : 0,
    width: '100%',
    minHeight: android ? 67 : 64,
    maxWidth: 560,
    alignItems: 'stretch',
    borderRadius: android ? 26 : 36,
    overflow: 'hidden',
  },
  tab: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'center',
    gap: android ? 3 : 0,
    borderRadius: 40,
    paddingVertical: 3,
  },
  tabIcon: { width: 29, height: 29 },
  iconPill: {
    alignItems: 'center',
    justifyContent: 'center',
    width: '100%',
    maxWidth: 68,
    height: 30,
    borderRadius: 22,
  },
  tabText: { fontSize: 12, lineHeight: 15 },
  pressed: { opacity: 0.68 },
})
