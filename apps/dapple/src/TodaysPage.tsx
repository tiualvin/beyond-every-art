import { useEffect, useState } from 'react'
import { AppState, Pressable, StyleSheet, Text, View } from 'react-native'
import Feather from '@expo/vector-icons/Feather'

import { artworks } from './artwork'
import type { Artwork } from './artwork'
import { isStarted } from './catalog'
import { pageForDay, untilTomorrow } from './daily'
import { dailyRow } from './galleryLayout'
import { ArtworkPreview } from './Drawing'
import type { Projects } from './model'
import { headline, paperColor } from './theme'
import { useDapple } from './ui'

export function useTodaysPage(featured: boolean) {
  const [id, setId] = useState(() => pageForDay(new Date()))
  useEffect(() => {
    if (!featured) return
    let timer: ReturnType<typeof setTimeout>
    function refresh() {
      clearTimeout(timer)
      const now = new Date()
      setId(pageForDay(now))
      // A foreground time zone change can precede the scheduled midnight.
      timer = setTimeout(refresh, Math.min(60000, untilTomorrow(now)))
    }
    refresh()
    const subscription = AppState.addEventListener('change', (state) => {
      if (state === 'active') refresh()
      else clearTimeout(timer)
    })
    return () => {
      clearTimeout(timer)
      subscription.remove()
    }
  }, [featured])
  return featured ? artworks.find((item) => item.id === id) : undefined
}

export function TodaysPage({
  page,
  projects,
  onOpen,
  onOptions,
}: {
  page: Artwork
  projects: Projects
  onOpen: (page: Artwork) => void
  onOptions: (page: Artwork) => void
}) {
  const { theme, feedback } = useDapple()
  const project = projects[page.id]
  const action = project.finished
    ? 'Revisit'
    : isStarted(project)
      ? 'Resume'
      : 'Start'
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`Today’s Page, free, ${action} ${page.title}`}
      accessibilityHint="Open the free drawing. Hold for page options."
      accessibilityActions={[{ name: 'showOptions', label: 'Page options' }]}
      onAccessibilityAction={(event) => {
        if (event.nativeEvent.actionName === 'showOptions') onOptions(page)
      }}
      onLongPress={() => onOptions(page)}
      onPress={() => {
        feedback()
        onOpen(page)
      }}
      style={({ pressed }) => [
        styles.row,
        { backgroundColor: theme.field, opacity: pressed ? 0.78 : 1 },
      ]}
    >
      <View
        style={[styles.thumb, { boxShadow: '0px 1px 4px ' + theme.shadow }]}
      >
        <ArtworkPreview artwork={page} project={project} />
      </View>
      <View style={styles.copy}>
        <View style={styles.heading}>
          <Feather name="calendar" color={theme.accent} size={14} />
          <Text style={[styles.kicker, { color: theme.accent }]}>
            Today’s Page · Free
          </Text>
        </View>
        <Text style={[headline, styles.title, { color: theme.heading }]}>
          {page.title}
        </Text>
      </View>
      <View style={styles.heading}>
        <Text style={[styles.action, { color: theme.accent }]}>{action}</Text>
        <Feather name="chevron-right" color={theme.accent} size={16} />
      </View>
    </Pressable>
  )
}

const styles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    paddingHorizontal: 12,
    paddingVertical: dailyRow.padding,
    borderRadius: 18,
    marginTop: dailyRow.marginTop,
  },
  thumb: {
    width: 48,
    height: dailyRow.thumbnail,
    borderRadius: 5,
    backgroundColor: paperColor,
    overflow: 'hidden',
    transform: [{ rotate: '-4deg' }],
  },
  copy: { flex: 1, gap: 4 },
  heading: { flexDirection: 'row', alignItems: 'center', gap: 4 },
  kicker: { fontSize: 12, fontWeight: '600', flexShrink: 1 },
  action: { fontSize: 13, fontWeight: '600' },
  title: { fontSize: 18, lineHeight: 23 },
})
