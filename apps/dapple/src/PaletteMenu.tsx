import { StyleSheet, View } from 'react-native'
import { palettes } from './preferences'
import { Option, Sheet, useDapple } from './ui'

export function ColorDots({ colors }: { colors: string[] }) {
  const { theme } = useDapple()
  return (
    <View style={styles.dots}>
      {[colors[0], colors[1], colors[2], colors[4]].map((color) => (
        <View
          key={color}
          style={[
            styles.dot,
            { backgroundColor: color, borderColor: theme.panel },
          ]}
        />
      ))}
    </View>
  )
}

export function PaletteMenu({
  current,
  onSelect,
  onClose,
}: {
  current: string
  onSelect: (title: string) => void
  onClose: () => void
}) {
  const { feedback } = useDapple()
  return (
    <Sheet title="Choose a palette" onClose={onClose}>
      {palettes.map(({ title, colors }) => (
        <Option
          key={title}
          title={title}
          selected={current === title}
          onPress={() => {
            feedback()
            onSelect(title)
            onClose()
          }}
        >
          <ColorDots colors={colors} />
        </Option>
      ))}
    </Sheet>
  )
}

const styles = StyleSheet.create({
  dots: { flexDirection: 'row', alignItems: 'center', paddingLeft: 5 },
  dot: {
    width: 16,
    height: 16,
    borderRadius: 8,
    marginLeft: -6,
    borderWidth: 1,
  },
})
