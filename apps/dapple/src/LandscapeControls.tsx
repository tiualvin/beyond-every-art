import { useState } from 'react'
import type { ComponentProps, ReactNode } from 'react'
import {
  Image,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native'
import Feather from '@expo/vector-icons/Feather'

import { BrushAdjust, BrushChoices, Setting } from './BrushPicker'
import type { EditorLayout } from './editorLayout'
import type { Tool } from './EditorControls'
import { Reveal } from './Motion'
import { brushDefaults } from './preferences'
import { display } from './theme'
import { Material, rim, useDapple } from './ui'

export type Panel = 'brushes' | 'adjust' | 'more' | 'move' | 'color'
type Icon = ComponentProps<typeof Feather>['name']
export type MoveAction = { label: string; icon: Icon; run: () => void }
type Actions = {
  tool: Tool
  paper: boolean
  color: string
  canUndo: boolean
  canRedo: boolean
  onUndo: () => void
  onRedo: () => void
  onTool: (tool: Tool) => void
  onBack: () => void
  onMode: (paper: boolean) => void
  onFit: () => void
  panel: Panel | null
  open: (panel: Panel | null) => void
}
type Props = Actions & {
  layout: EditorLayout
  moves: MoveAction[]
  picker: ReactNode
}

function Button({
  label,
  icon,
  children,
  selected,
  disabled,
  onPress,
  onLongPress,
  kind = 'text',
  accent,
  hint,
}: {
  label: string
  icon?: Icon
  children?: ReactNode
  selected?: boolean
  disabled?: boolean
  onPress: () => void
  onLongPress?: () => void
  kind?: 'dock' | 'icon' | 'text' | 'menu'
  accent?: boolean
  hint?: string
}) {
  const { theme, feedback } = useDapple()
  const ink = accent || selected ? theme.accent : theme.heading
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityHint={hint}
      accessibilityState={{ selected, disabled }}
      disabled={disabled}
      onPress={() => {
        feedback()
        onPress()
      }}
      onLongPress={onLongPress}
      style={({ pressed }) => [
        styles.button,
        kind === 'dock' && styles.dockItem,
        kind === 'menu' && styles.menuItem,
        selected && {
          backgroundColor: theme.selected,
          borderColor: theme.accent,
        },
        pressed && { backgroundColor: theme.field },
        disabled && { opacity: 0.37 },
      ]}
    >
      {icon && (
        <Feather
          name={icon}
          size={kind === 'icon' ? 21 : kind === 'dock' ? 19 : 16}
          color={ink}
        />
      )}
      {children}
      {kind !== 'icon' && (
        <Text
          numberOfLines={1}
          adjustsFontSizeToFit
          maxFontSizeMultiplier={kind === 'dock' ? 1.18 : 1.25}
          style={[
            styles.label,
            kind === 'dock' && styles.dockLabel,
            { color: ink },
          ]}
        >
          {label}
        </Text>
      )}
    </Pressable>
  )
}

function Footer({
  close,
  children,
}: {
  close: () => void
  children?: ReactNode
}) {
  const { theme } = useDapple()
  return (
    <View style={[styles.footer, { borderColor: theme.edge }]}>
      {children ?? <View />}
      <Button label="Close" icon="x" onPress={close} />
    </View>
  )
}

function Brushes({
  pocket,
  panel,
  color,
  open,
}: Pick<Actions, 'color' | 'panel' | 'open'> & { pocket: boolean }) {
  const { theme, preferences, update, feedback } = useDapple()
  const { brush, brushes } = preferences
  const [preview, setPreview] = useState(brushes[brush])
  const adjust = panel === 'adjust'
  function save(next: typeof preview) {
    setPreview(next)
    update({ brushes: { ...brushes, [brush]: next } })
  }
  return (
    <>
      {!pocket && (
        <View style={styles.titleRow}>
          <Text
            maxFontSizeMultiplier={1.35}
            style={[display, styles.title, { color: theme.heading }]}
          >
            Brushes
          </Text>
          <Button
            kind="icon"
            label={'Reset ' + brush}
            icon="rotate-ccw"
            onPress={() => save(brushDefaults[brush])}
          />
          <Button
            kind="icon"
            label="Close"
            icon="x"
            onPress={() => open(null)}
          />
        </View>
      )}
      <ScrollView
        bounces={false}
        showsVerticalScrollIndicator={!pocket || adjust}
      >
        {!adjust && (
          <BrushChoices
            strip={pocket}
            narrow
            preview={preview}
            color={color}
            rowHeight={pocket ? 55 : 51}
            onSelect={(name) => {
              feedback()
              if (name !== brush) {
                setPreview(brushes[name])
                update({ brush: name })
              }
              if (pocket) open(null)
            }}
          />
        )}
        {(!pocket || adjust) && (
          <View style={styles.adjust}>
            <BrushAdjust
              narrow
              preview={preview}
              setPreview={setPreview}
              save={save}
            />
          </View>
        )}
      </ScrollView>
      {pocket && (
        <Footer close={() => open(null)}>
          {adjust ? (
            <Button
              label="Brushes"
              icon="chevron-left"
              accent
              onPress={() => open('brushes')}
            />
          ) : (
            <Button
              label="Adjust"
              icon="sliders"
              accent
              onPress={() => open('adjust')}
            />
          )}
        </Footer>
      )}
    </>
  )
}

function More({
  open,
  paper,
  tool,
  onTool,
  canRedo,
  onRedo,
  onFit,
  onMode,
}: Actions) {
  const { preferences, update } = useDapple()
  const { brush, brushes } = preferences
  function apply(action: () => void) {
    open(null)
    action()
  }
  return (
    <>
      <ScrollView bounces={false}>
        <View style={styles.grid}>
          <Button
            kind="menu"
            label="Redo"
            icon="corner-up-right"
            disabled={!canRedo}
            onPress={() => apply(onRedo)}
          />
          <Button
            kind="menu"
            label="Erase"
            icon="delete"
            selected={tool === 'erase'}
            onPress={() => onTool(tool === 'erase' ? 'draw' : 'erase')}
          />
          <Button
            kind="menu"
            label="Move"
            icon="move"
            disabled={!paper}
            selected={tool === 'move'}
            hint="Tap again or hold for zoom and rotation."
            onPress={() => onTool('move')}
            onLongPress={() => open('move')}
          />
          <Button
            kind="menu"
            label="Fit"
            icon="maximize"
            hint="Hide tools. Tap with two fingers to return."
            onPress={() => apply(onFit)}
          />
          <Button
            kind="menu"
            label={paper ? 'Paper' : 'Fixed'}
            icon={paper ? 'file' : 'lock'}
            hint={paper ? 'Switch to fixed paper.' : 'Allow moving the paper.'}
            onPress={() => apply(() => onMode(!paper))}
          />
          <Button
            kind="menu"
            label="Reset"
            icon="rotate-ccw"
            hint={'Reset ' + brush + ' size and opacity.'}
            onPress={() =>
              apply(() =>
                update({
                  brushes: { ...brushes, [brush]: brushDefaults[brush] },
                }),
              )
            }
          />
        </View>
      </ScrollView>
      <Footer close={() => open(null)}>
        <Button
          label="Adjust"
          icon="sliders"
          accent
          onPress={() => open('adjust')}
        />
      </Footer>
    </>
  )
}

function Dock({
  pocket,
  panel,
  color,
  paper,
  tool,
  canUndo,
  canRedo,
  onTool,
  onUndo,
  onRedo,
  open,
}: Actions & { pocket: boolean }) {
  const { theme } = useDapple()
  const kind = pocket ? 'dock' : 'icon'
  const undo = (
    <Button
      kind={kind}
      label="Undo"
      icon="corner-up-left"
      disabled={!canUndo}
      onPress={onUndo}
    />
  )
  return (
    <View
      style={[styles.surface, rim(theme), pocket ? styles.dock : styles.rail]}
    >
      <Material radius={24} />
      {!pocket && (
        <>
          {undo}
          <Button
            kind={kind}
            label="Redo"
            icon="corner-up-right"
            disabled={!canRedo}
            onPress={onRedo}
          />
          <View style={[styles.rule, { backgroundColor: theme.edge }]} />
        </>
      )}
      <Button
        label="Brush"
        kind={kind}
        selected={tool === 'draw' && (!panel || panel === 'brushes')}
        onPress={() => (panel === 'brushes' ? open(null) : onTool('draw'))}
      >
        <Image
          accessible={false}
          source={require('../assets/icons/draw.png')}
          style={styles.sticker}
        />
      </Button>
      <Button
        label="Color"
        kind={kind}
        selected={panel === 'color'}
        onPress={() => open(panel === 'color' ? null : 'color')}
      >
        <View
          style={[
            styles.chip,
            { backgroundColor: color, borderColor: theme.heading },
          ]}
        />
      </Button>
      {pocket ? (
        <>
          {undo}
          <Button
            label="More"
            kind={kind}
            icon={
              tool === 'erase'
                ? 'delete'
                : tool === 'move'
                  ? 'move'
                  : 'more-horizontal'
            }
            hint={
              tool === 'draw'
                ? 'More drawing tools'
                : tool === 'erase'
                  ? 'Eraser selected'
                  : 'Move selected'
            }
            selected={tool !== 'draw'}
            onPress={() => open('more')}
          />
        </>
      ) : (
        <>
          <View style={[styles.rule, { backgroundColor: theme.edge }]} />
          <Button
            label="Erase"
            kind={kind}
            selected={tool === 'erase'}
            onPress={() => onTool('erase')}
          >
            <Image
              accessible={false}
              source={require('../assets/icons/erase.png')}
              style={styles.sticker}
            />
          </Button>
          <Button
            label="Move"
            kind={kind}
            disabled={!paper}
            selected={tool === 'move'}
            hint="Tap again or hold to zoom and rotate."
            onPress={() => onTool('move')}
            onLongPress={() => open('move')}
          >
            <Image
              accessible={false}
              source={require('../assets/icons/move.png')}
              style={styles.sticker}
            />
          </Button>
        </>
      )}
    </View>
  )
}

export function LandscapeControls({
  layout,
  moves,
  picker,
  ...actions
}: Props) {
  const { theme, preferences, update } = useDapple()
  const { panel, open, onBack, paper, onMode, onFit } = actions
  const {
    pocket,
    edge,
    left,
    backTop,
    dockBottom,
    panelRight,
    panelWidth,
    panelHeight,
    railWidth,
    top,
    bottom,
  } = layout
  const stackNav = !pocket && layout.controls.left - left < 216
  const aligned = { top, bottom, justifyContent: 'center' as const }
  return (
    <>
      <View
        style={[
          styles.surface,
          styles.navigation,
          stackNav && { flexDirection: 'column' },
          rim(theme),
          pocket ? { right: edge, top: backTop } : { left, top },
        ]}
      >
        <Material />
        <Button
          label="Back"
          kind={pocket ? 'text' : 'icon'}
          icon="chevron-left"
          onPress={onBack}
        />
        {!pocket && (
          <>
            <Button
              label={paper ? 'Paper' : 'Fixed'}
              icon={paper ? 'file' : 'lock'}
              onPress={() => onMode(!paper)}
              hint={
                paper ? 'Switch to fixed paper.' : 'Allow moving the paper.'
              }
            />
            <Button
              label="Fit"
              icon="maximize"
              hint="Hide tools. Tap with two fingers to return."
              onPress={onFit}
            />
          </>
        )}
      </View>
      {!pocket && !panel && !stackNav && (
        <View
          style={[styles.surface, styles.lines, rim(theme), { left, bottom }]}
        >
          <Material />
          <Setting
            narrow
            label="Stay inside the lines"
            enabled={preferences.insideLines}
            onChange={(insideLines) => update({ insideLines })}
          />
        </View>
      )}
      {(!pocket || !panel) && (
        <View
          pointerEvents="box-none"
          style={[
            styles.anchor,
            { right: edge },
            pocket ? { bottom: dockBottom } : { ...aligned, width: railWidth },
          ]}
        >
          <Dock pocket={pocket} {...actions} />
        </View>
      )}
      {panel && (
        <Reveal
          key={panel}
          kind={pocket ? 'dock' : 'rail'}
          pointerEvents="box-none"
          style={[
            styles.anchor,
            { right: panelRight, width: panelWidth },
            pocket ? { bottom: dockBottom, maxHeight: panelHeight } : aligned,
          ]}
          onAccessibilityEscape={() => open(null)}
        >
          {panel === 'color' ? (
            picker
          ) : (
            <View
              style={[
                styles.surface,
                styles.panel,
                rim(theme),
                {
                  maxHeight: panelHeight,
                  paddingVertical: layout.panelPadding,
                  backgroundColor: theme.panel,
                  borderColor: theme.edge,
                },
              ]}
            >
              {panel === 'more' ? (
                <More {...actions} />
              ) : panel === 'move' ? (
                <>
                  <ScrollView bounces={false}>
                    <View style={styles.grid}>
                      {moves.map(({ label, icon, run }, index) => (
                        <Button
                          kind={index === 0 ? 'text' : 'menu'}
                          key={label}
                          label={label}
                          icon={icon}
                          onPress={run}
                        />
                      ))}
                    </View>
                  </ScrollView>
                  <Footer close={() => open(null)} />
                </>
              ) : (
                <Brushes
                  pocket={pocket}
                  panel={panel}
                  color={actions.color}
                  open={open}
                />
              )}
            </View>
          )}
        </Reveal>
      )}
    </>
  )
}

const styles = StyleSheet.create({
  surface: { overflow: 'hidden', borderRadius: 24 },
  anchor: { position: 'absolute' },
  navigation: {
    position: 'absolute',
    flexDirection: 'row',
    alignItems: 'center',
    paddingHorizontal: 4,
  },
  lines: { position: 'absolute', width: 207, paddingHorizontal: 10 },
  dock: { flexDirection: 'row', padding: 4, gap: 2 },
  rail: { padding: 4, gap: 5, alignItems: 'center' },
  button: {
    minWidth: 44,
    minHeight: 44,
    paddingHorizontal: 6,
    gap: 4,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    borderWidth: 1,
    borderColor: 'transparent',
    borderRadius: 19,
  },
  dockItem: {
    width: 48,
    height: 48,
    paddingHorizontal: 0,
    flexDirection: 'column',
    gap: 2,
  },
  label: { fontSize: 13, fontWeight: '600', flexShrink: 1 },
  dockLabel: { fontSize: 11, lineHeight: 14, letterSpacing: -0.15 },
  sticker: { width: 23, height: 23, resizeMode: 'contain' },
  chip: { width: 21, height: 21, borderRadius: 11, borderWidth: 1.4 },
  rule: { width: 28, height: StyleSheet.hairlineWidth, marginVertical: 3 },
  panel: { padding: 5, borderRadius: 21, flexShrink: 1 },
  footer: {
    borderTopWidth: StyleSheet.hairlineWidth,
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingHorizontal: 2,
  },
  titleRow: { flexDirection: 'row', alignItems: 'center', paddingLeft: 7 },
  title: { flex: 1, fontSize: 21 },
  adjust: { paddingHorizontal: 5 },
  grid: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center' },
  menuItem: {
    width: '50%',
    justifyContent: 'flex-start',
    paddingHorizontal: 11,
  },
})
