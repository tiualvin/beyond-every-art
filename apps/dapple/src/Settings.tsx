import { useState } from 'react'
import type { ReactNode } from 'react'
import {
  Image,
  Pressable,
  StyleSheet,
  Text,
  View,
  useWindowDimensions,
} from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import MaterialCommunityIcons from '@expo/vector-icons/MaterialCommunityIcons'
import { ColorDots, PaletteMenu } from './PaletteMenu'
import { startingPalette } from './preferences'
import { android, display, themes, paperColor } from './theme'
import { Sheet, useDapple } from './ui'

const appearances = [
  { id: 'system', label: 'System' },
  { id: 'light', label: 'Light' },
  { id: 'dark', label: 'Dark' },
  { id: 'pastel', label: 'Pastel' },
] as const

// These samples deliberately have no Appearance IDs or preference write path.
const previewPack = [
  { label: 'Dawn', desk: '#F8D5AF', panel: '#FFF7ED', accent: '#AC4935' },
  { label: 'Dusk', desk: '#453E68', panel: '#27213E', accent: '#D7C2FF' },
]

function ThemeSample({
  desk,
  panel,
  accent,
  split,
  large,
}: {
  desk: string
  panel: string
  accent: string
  split?: boolean
  large?: boolean
}) {
  return (
    <View
      style={[styles.thumb, { backgroundColor: desk }]}
      pointerEvents="none"
    >
      {split && (
        <View style={[styles.split, { backgroundColor: themes.dark.desk }]} />
      )}
      <Image
        source={require('../assets/pages/bakery-nap.jpg')}
        accessible={false}
        style={styles.miniPaper}
      />
      <View
        style={[
          styles.miniDock,
          { backgroundColor: panel },
          large && { height: 22 },
        ]}
      >
        {[accent, '#EE887B', '#EAB34E', '#90B7AE'].map((tint) => (
          <View
            key={tint}
            style={[
              styles.miniChip,
              { backgroundColor: tint },
              large && { width: 12, height: 12 },
            ]}
          />
        ))}
      </View>
    </View>
  )
}

function ThemePack({ onClose }: { onClose: () => void }) {
  const { theme } = useDapple()
  return (
    <Sheet title="Dawn & Dusk" onClose={onClose}>
      <Text style={[styles.about, { color: theme.muted }]}>
        Paid theme pack · Preview only
      </Text>
      <View style={styles.appearances}>
        {previewPack.map((sample) => (
          <View key={sample.label} style={styles.choice}>
            <View style={styles.preview}>
              <ThemeSample {...sample} large />
            </View>
            <Text style={[styles.packName, { color: theme.heading }]}>
              {sample.label}
            </Text>
          </View>
        ))}
      </View>
      <Text style={[styles.about, { color: theme.ink, marginTop: 16 }]}>
        These colors change the tools and desk. Your paper and paint stay the
        same. Purchases are unavailable in this preview.
      </Text>
    </Sheet>
  )
}

function AppearancePicker() {
  const { theme, preferences, update, feedback } = useDapple()
  return (
    <View
      accessibilityRole="radiogroup"
      accessibilityLabel="Appearance"
      style={styles.appearances}
    >
      {appearances.map(({ id, label }) => {
        const selected = preferences.appearance === id
        return (
          <Pressable
            key={id}
            accessibilityRole="radio"
            accessibilityLabel={label}
            accessibilityState={{ checked: selected }}
            style={styles.choice}
            onPress={() => {
              feedback()
              update({ appearance: id })
            }}
          >
            <View style={styles.preview}>
              <ThemeSample
                {...themes[id === 'system' ? 'light' : id]}
                split={id === 'system'}
              />
              {selected && (
                <View
                  style={[styles.selected, { borderColor: theme.accent }]}
                />
              )}
            </View>
            <View style={styles.caption}>
              {selected && (
                <Feather name="check-circle" size={14} color={theme.accent} />
              )}
              <Text
                numberOfLines={1}
                adjustsFontSizeToFit
                maxFontSizeMultiplier={1.4}
                style={[
                  styles.captionText,
                  {
                    color: selected ? theme.accent : theme.muted,
                    fontWeight: selected ? '600' : '400',
                  },
                ]}
              >
                {label}
              </Text>
            </View>
          </Pressable>
        )
      })}
    </View>
  )
}

function Section({ title, children }: { title?: string; children: ReactNode }) {
  const { theme } = useDapple()
  return (
    <View style={styles.section}>
      {title && (
        <Text
          accessibilityRole="header"
          style={[styles.sectionLabel, { color: theme.accent }]}
        >
          {title}
        </Text>
      )}
      <View
        style={[
          styles.rows,
          {
            backgroundColor: android ? undefined : theme.panel,
            borderColor: theme.edge,
            borderWidth: StyleSheet.hairlineWidth,
          },
        ]}
      >
        {children}
      </View>
    </View>
  )
}

const symbols = {
  'Default mode': ['layers-outline', '#E9D9F4'],
  'Gesture tips': ['hand-back-right-outline', '#FAD7CA'],
  'Haptic feedback': ['vibrate', '#FCE4AD'],
  'Starting palette': ['palette-outline', '#CDE7DE'],
  'Saved pages': ['cellphone', '#D7E6F6'],
  'About Dapple': ['information-outline', '#F9D4DF'],
} as const

function Row({
  title,
  divider,
  children,
  onPress,
  checked,
}: {
  title: keyof typeof symbols
  divider?: boolean
  children?: ReactNode
  onPress?: () => void
  checked?: boolean
}) {
  const { theme, preferences } = useDapple()
  const [icon, color] = symbols[title]
  const row = (
    <>
      <View style={[styles.symbol, { backgroundColor: color }]}>
        <MaterialCommunityIcons name={icon} size={19} color="#5A3041" />
      </View>
      <View
        style={[
          styles.rowContent,
          divider &&
            !android && {
              borderBottomWidth: StyleSheet.hairlineWidth,
              borderBottomColor: theme.edge,
            },
        ]}
      >
        <Text style={[styles.rowLabel, { color: theme.ink }]}>{title}</Text>
        {children}
        {checked !== undefined ? (
          <View
            style={[
              styles.track,
              {
                backgroundColor: checked ? theme.accent : theme.edge,
                alignItems: checked ? 'flex-end' : 'flex-start',
              },
            ]}
          >
            <View
              style={[
                styles.thumbSwitch,
                {
                  backgroundColor:
                    android && theme.dark ? theme.panel : '#FFFCFA',
                },
              ]}
            >
              {android && checked && (
                <Feather name="check" color={theme.accent} size={16} />
              )}
            </View>
          </View>
        ) : (
          onPress && (
            <Feather name="chevron-right" size={16} color={theme.ink} />
          )
        )}
      </View>
    </>
  )
  const style = [styles.row, { backgroundColor: theme.panel }]
  if (!onPress) return <View style={style}>{row}</View>
  return (
    <Pressable
      accessibilityRole={checked === undefined ? 'button' : 'switch'}
      accessibilityLabel={title}
      accessibilityState={{ checked }}
      accessibilityValue={
        title === 'Starting palette' ? { text: preferences.palette } : undefined
      }
      style={({ pressed }) => [style, pressed && styles.pressed]}
      onPress={onPress}
    >
      {row}
    </Pressable>
  )
}

function DefaultMode() {
  const { theme, preferences, update, feedback } = useDapple()
  return (
    <View
      style={[
        styles.segment,
        { backgroundColor: theme.field, borderColor: theme.edge },
      ]}
    >
      {(['Paper', 'Fixed'] as const).map((mode) => {
        const selected = preferences.paper === (mode === 'Paper')
        return (
          <Pressable
            accessibilityRole="radio"
            accessibilityLabel={mode}
            accessibilityState={{ checked: selected }}
            key={mode}
            onPress={() => {
              feedback()
              update({ paper: mode === 'Paper' })
            }}
            hitSlop={{ top: 6, bottom: 6 }}
            style={[
              styles.mode,
              selected && {
                backgroundColor: android ? theme.selected : theme.base,
                boxShadow: android ? undefined : '0px 1px 5px ' + theme.shadow,
              },
            ]}
          >
            <Text
              maxFontSizeMultiplier={1.3}
              style={{
                fontSize: 13,
                fontWeight: selected ? '700' : '500',
                color: selected ? theme.accent : theme.ink,
              }}
            >
              {mode}
            </Text>
          </Pressable>
        )
      })}
    </View>
  )
}

export function Settings() {
  const { theme, preferences, update, feedback } = useDapple()
  const [sheet, setSheet] = useState<'palette' | 'pack' | 'about' | null>(null)
  const { width, fontScale } = useWindowDimensions()
  const palette = startingPalette(preferences.palette)
  const muted = [styles.value, { color: theme.muted }]
  return (
    <View style={styles.settings}>
      <Text
        accessibilityRole="header"
        style={[display, styles.title, { color: theme.heading }]}
      >
        Settings
      </Text>
      <Text
        accessibilityRole="header"
        style={[styles.sectionLabel, { color: theme.accent }]}
      >
        Appearance
      </Text>
      <AppearancePicker />
      <Pressable
        accessibilityRole="button"
        accessibilityLabel="Preview paid theme pack"
        onPress={() => setSheet('pack')}
        style={({ pressed }) => [styles.previewLink, pressed && styles.pressed]}
      >
        <Feather name="sunset" size={16} color={theme.accent} />
        <Text style={{ color: theme.accent, fontWeight: '600', flexShrink: 1 }}>
          Preview paid theme pack
        </Text>
        <Feather name="chevron-right" size={16} color={theme.accent} />
      </Pressable>
      {sheet === 'pack' && <ThemePack onClose={() => setSheet(null)} />}
      <Section title="Coloring">
        <Row title="Default mode" divider>
          <DefaultMode />
        </Row>
        <Row
          title="Gesture tips"
          divider
          checked={preferences.tips}
          onPress={() => {
            feedback()
            update({ tips: !preferences.tips })
          }}
        />
        <Row
          title="Haptic feedback"
          checked={preferences.haptics}
          onPress={() => {
            update({ haptics: !preferences.haptics })
            feedback()
          }}
        />
      </Section>
      <Section title="Studio">
        <Row
          title="Starting palette"
          divider
          onPress={() => setSheet('palette')}
        >
          {width / fontScale >= 372 && <ColorDots colors={palette.colors} />}
          <Text style={muted}>{palette.title}</Text>
        </Row>
        <Row title="Saved pages">
          <Text style={muted}>This device</Text>
        </Row>
      </Section>
      <Section>
        <Row title="About Dapple" onPress={() => setSheet('about')} />
      </Section>
      {sheet === 'palette' && (
        <PaletteMenu
          current={palette.title}
          onSelect={(palette) => update({ palette })}
          onClose={() => setSheet(null)}
        />
      )}
      {sheet === 'about' && (
        <Sheet title="About Dapple" onClose={() => setSheet(null)}>
          <Text style={[styles.about, { color: theme.ink }]}>
            Dapple is a coloring book from Beyond Every Art. Your drawings and
            favorites are saved on this device.
          </Text>
          <Text style={[styles.about, { color: theme.ink }]}>
            In the Library, choose Levels to browse by difficulty. On a page,
            tap Brush to pick a stroke. On a small landscape screen, tap Adjust
            for size, opacity, Pressure and Stay inside the lines.
          </Text>
          <Text style={[styles.about, { color: theme.ink }]}>
            Tap Fit to hide the tools. On a small landscape screen, Fit is in
            More. Tap with two fingers to bring them back. In Paper mode, pinch
            or twist to zoom and rotate. Hold Move to center and straighten the
            page.
          </Text>
          <Text style={[styles.about, { color: theme.ink }]}>
            Hold a drawing in the Library to save it to Favorites or hide its
            starter colors. In Studio, use the page menu to mark a drawing as
            finished.
          </Text>
        </Sheet>
      )}
    </View>
  )
}

const styles = StyleSheet.create({
  settings: { alignSelf: 'center', width: '100%', maxWidth: 540 },
  title: {
    fontSize: 34,
    lineHeight: 43,
    marginTop: android ? 5 : 7,
    marginHorizontal: 4,
    marginBottom: 18,
  },
  sectionLabel: {
    fontSize: android ? 14 : 13,
    fontWeight: '600',
    lineHeight: 17,
    marginLeft: 7,
    marginBottom: 9,
  },
  appearances: { flexDirection: 'row', gap: 11 },
  choice: { flex: 1, alignItems: 'center', gap: android ? 8 : 10 },
  preview: { width: '100%', aspectRatio: 116 / 113 },
  thumb: {
    width: '100%',
    height: '100%',
    borderRadius: 17,
    alignItems: 'center',
    justifyContent: 'center',
    overflow: 'hidden',
  },
  split: { position: 'absolute', right: 0, width: '50%', height: '100%' },
  miniPaper: {
    height: '78%',
    width: '53%',
    borderWidth: 2,
    borderColor: paperColor,
    backgroundColor: paperColor,
    borderRadius: 3,
    transform: [{ rotate: '-5deg' }],
  },
  miniDock: {
    position: 'absolute',
    bottom: '8%',
    height: 14,
    flexDirection: 'row',
    gap: 3,
    paddingHorizontal: 5,
    alignItems: 'center',
    borderRadius: 20,
    boxShadow: '0px 1px 4px #0002',
  },
  miniChip: { width: 6, height: 6, borderRadius: 10 },
  previewLink: {
    minHeight: 44,
    gap: 6,
    flexDirection: 'row',
    alignItems: 'center',
    paddingLeft: 6,
    marginTop: 4,
    marginBottom: -10,
  },
  packName: { fontWeight: '600', fontSize: 16 },
  selected: {
    position: 'absolute',
    inset: -2,
    borderRadius: 20,
    borderWidth: 2,
  },
  caption: { flexDirection: 'row', alignItems: 'center', gap: 5 },
  captionText: { flexShrink: 1, fontSize: 14, lineHeight: 20 },
  section: { marginTop: android ? 19 : 16 },
  rows: { borderRadius: 21, overflow: 'hidden', gap: android ? 3 : 0 },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    paddingLeft: 14,
    gap: 11,
    borderRadius: android ? 4 : 0,
  },
  rowContent: {
    minHeight: android ? 61 : 60,
    flex: 1,
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    paddingRight: 14,
    paddingVertical: 6,
  },
  symbol: {
    width: 30,
    height: 30,
    borderRadius: android ? 15 : 9,
    alignItems: 'center',
    justifyContent: 'center',
  },
  rowLabel: { flex: 1, fontSize: 15, lineHeight: 21, letterSpacing: -0.2 },
  value: { fontSize: 12, maxWidth: '44%' },
  segment: {
    flexDirection: 'row',
    minHeight: android ? 40 : 35,
    padding: android ? 0 : 3,
    borderRadius: 23,
    overflow: 'hidden',
    borderWidth: android ? 1 : 0,
  },
  mode: {
    minWidth: android ? 61 : 58,
    justifyContent: 'center',
    alignItems: 'center',
    paddingHorizontal: 7,
    borderRadius: android ? 0 : 18,
  },
  track: {
    width: android ? 52 : 58,
    height: 32,
    padding: android ? 4 : 3,
    borderRadius: 18,
  },
  thumbSwitch: {
    width: android ? 24 : 34,
    height: android ? 24 : 26,
    borderRadius: 16,
    alignItems: 'center',
    justifyContent: 'center',
  },
  pressed: { opacity: 0.7 },
  about: { fontSize: 16, lineHeight: 23, marginBottom: 14 },
})
