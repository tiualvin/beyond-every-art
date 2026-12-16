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
import { android, display } from './theme'
import { Sheet, useDapple } from './ui'

const appearances = [
  {
    id: 'light',
    label: 'Light',
    image: require('../assets/desk/light-preview.jpg'),
  },
  {
    id: 'dark',
    label: 'Dark',
    image: require('../assets/desk/dark-preview.jpg'),
  },
  {
    id: 'system',
    label: 'System',
    image: require('../assets/desk/system-preview.jpg'),
  },
] as const

function AppearancePicker() {
  const { theme, preferences, update, feedback } = useDapple()
  return (
    <View
      accessibilityRole="radiogroup"
      accessibilityLabel="Appearance"
      style={styles.appearances}
    >
      {appearances.map(({ id, label, image }) => {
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
              <Image
                source={image}
                accessible={false}
                resizeMode="stretch"
                style={styles.thumb}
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
          { backgroundColor: android ? undefined : theme.panel },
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
  const [sheet, setSheet] = useState<'palette' | 'about' | null>(null)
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
            tap the selected brush or hold Brush to see the five brushes. In
            Adjust, set size and opacity for each brush. Pressure and Stay
            inside the lines apply to all five.
          </Text>
          <Text style={[styles.about, { color: theme.ink }]}>
            Tap the diagonal arrows to hide the tools. Tap the brush bubble or
            tap with two fingers to bring them back. In Paper mode, pinch or
            twist to zoom and rotate. Tap the four corners to fit the page or
            hold Move to center and straighten it.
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
  thumb: { width: '100%', height: '100%', borderRadius: 17 },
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
