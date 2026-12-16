import { useEffect, useRef, useState } from 'react'
import { AppState, Pressable, StyleSheet, Text, View } from 'react-native'
import Feather from '@expo/vector-icons/Feather'
import type { Access, BonusTest, TestOutcome } from './bonus'
import { bonusArtwork } from './bonusArtwork'
import { ArtworkPreview } from './Drawing'
import type { Project } from './model'
import { headline, paperColor } from './theme'
import { Sheet, useDapple } from './ui'

export type BonusProps = {
  access: Access
  provider: BonusTest
  onAccess: (access: Access) => void
}

type Stage =
  | 'closed'
  | 'offer'
  | 'playing'
  | 'saving'
  | 'earned'
  | 'skipped'
  | 'error'
  | 'writeFailed'

const messages: Record<Exclude<Stage, 'closed'>, string> = {
  offer:
    'Try a simulated rewarded ad to unlock Moonrise Cove on this device. You can skip it and keep every free page.',
  playing:
    'This is a test. Choose an outcome below. No ad network is connected.',
  saving: 'Saving access on this device…',
  earned:
    'Moonrise Cove is yours on this device. You can return to it from the Library.',
  skipped: 'Test ad skipped. The bonus page is still locked.',
  error: 'The test ad failed. The bonus page is still locked.',
  writeFailed:
    'Couldn’t save access. This page is still locked. Try again when storage is available.',
}

function Action({
  title,
  primary,
  onPress,
}: {
  title: string
  primary?: boolean
  onPress: () => void
}) {
  const { theme } = useDapple()
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={title}
      onPress={onPress}
      style={({ pressed }) => [
        styles.action,
        {
          backgroundColor: primary ? theme.accent : theme.field,
          opacity: pressed ? 0.7 : 1,
        },
      ]}
    >
      <Text
        style={{
          color: primary ? theme.onAccent : theme.ink,
          fontSize: 15,
          fontWeight: '600',
        }}
      >
        {title}
      </Text>
    </Pressable>
  )
}

export function BonusPage({
  access,
  provider,
  onAccess,
  project,
  onOpen,
  onOptions,
}: BonusProps & {
  project: Project
  onOpen: () => void
  onOptions: () => void
}) {
  const { theme, feedback } = useDapple()
  const [stage, setStage] = useState<Stage>('closed')
  const session = useRef<ReturnType<BonusTest['start']>>(null)
  const earned = access === 'earned'
  const unavailable = access === 'unavailable'

  useEffect(() => {
    const subscription = AppState.addEventListener('change', (state) => {
      if (state === 'active' || !session.current) return
      void session.current('skip')
      session.current = null
      setStage('skipped')
    })
    return () => {
      subscription.remove()
      void session.current?.('skip')
      session.current = null
    }
  }, [])

  function start() {
    if (session.current) return
    const test = provider.start()
    if (!test) return
    session.current = test
    setStage('playing')
  }

  async function finish(event: TestOutcome) {
    const test = session.current
    if (!test) return
    session.current = null
    if (event === 'complete') setStage('saving')
    const result = await test(event)
    if (result === 'earned') onAccess('earned')
    if (result !== 'ignored')
      setStage((current) => (current === 'closed' ? 'closed' : result))
  }

  function close() {
    void session.current?.('skip')
    session.current = null
    setStage('closed')
  }

  const action = earned
    ? 'Open bonus page'
    : unavailable
      ? 'Retry bonus access'
      : 'Preview rewarded ad test'
  return (
    <>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={action + ', ' + bonusArtwork.title}
        accessibilityHint={earned ? 'Hold for page options.' : undefined}
        onLongPress={earned ? onOptions : undefined}
        accessibilityActions={
          earned ? [{ name: 'showOptions', label: 'Page options' }] : undefined
        }
        onAccessibilityAction={(event) => {
          if (earned && event.nativeEvent.actionName === 'showOptions')
            onOptions()
        }}
        style={({ pressed }) => [
          styles.card,
          {
            backgroundColor: theme.panel,
            borderColor: theme.edge,
            opacity: pressed ? 0.8 : 1,
          },
        ]}
        onPress={() => {
          feedback()
          if (unavailable) void provider.load().then(onAccess)
          else if (earned) onOpen()
          else setStage('offer')
        }}
      >
        <View style={styles.thumb}>
          <ArtworkPreview project={project} artwork={bonusArtwork} />
        </View>
        <View style={styles.text}>
          <Text style={[styles.kicker, { color: theme.accent }]}>
            {earned ? 'Bonus page · Unlocked' : 'Optional bonus page'}
          </Text>
          <Text style={[headline, styles.name, { color: theme.heading }]}>
            {bonusArtwork.title}
          </Text>
          <Text style={{ fontSize: 13, color: theme.muted }}>
            {earned
              ? 'Saved on this device'
              : unavailable
                ? 'Can’t read access. Tap to retry.'
                : 'Rewarded ad test · Simulated'}
          </Text>
        </View>
        <Feather
          name={earned ? 'chevron-right' : unavailable ? 'refresh-cw' : 'lock'}
          size={19}
          color={theme.accent}
        />
      </Pressable>
      {stage !== 'closed' && (
        <Sheet
          title={stage === 'earned' ? 'Page unlocked' : 'Rewarded ad test'}
          onClose={close}
        >
          <View style={[styles.preview, { backgroundColor: theme.field }]}>
            <View style={styles.paper}>
              <ArtworkPreview project={project} artwork={bonusArtwork} />
            </View>
            <View style={styles.text}>
              <Text style={[styles.kicker, { color: theme.accent }]}>
                {stage === 'playing' ? 'Simulated ad' : 'Bonus page'}
              </Text>
              <Text style={[headline, styles.name, { color: theme.heading }]}>
                {bonusArtwork.title}
              </Text>
            </View>
          </View>
          <Text
            accessibilityLiveRegion="polite"
            style={[styles.message, { color: theme.ink }]}
          >
            {messages[stage]}
          </Text>
          {stage === 'earned' ? (
            <Action
              primary
              title="Open Moonrise Cove"
              onPress={() => {
                close()
                onOpen()
              }}
            />
          ) : stage === 'playing' ? (
            <>
              <Action
                primary
                title="Complete test ad"
                onPress={() => void finish('complete')}
              />
              <Action title="Skip" onPress={() => void finish('skip')} />
              <Action
                title="Simulate error"
                onPress={() => void finish('error')}
              />
            </>
          ) : (
            stage !== 'saving' && (
              <>
                <Action
                  primary
                  title={
                    stage === 'offer' ? 'Start test ad' : 'Try test ad again'
                  }
                  onPress={start}
                />
                <Action title="Back to Library" onPress={close} />
              </>
            )
          )}
        </Sheet>
      )}
    </>
  )
}

const styles = StyleSheet.create({
  card: {
    marginTop: 22,
    borderRadius: 20,
    borderWidth: 1,
    padding: 13,
    gap: 13,
    flexDirection: 'row',
    alignItems: 'center',
  },
  thumb: {
    width: 62,
    height: 76,
    borderRadius: 6,
    backgroundColor: paperColor,
    overflow: 'hidden',
  },
  text: { flex: 1, gap: 4 },
  name: { fontSize: 19, lineHeight: 25 },
  kicker: { fontSize: 12, fontWeight: '600' },
  preview: {
    padding: 14,
    flexDirection: 'row',
    gap: 20,
    alignItems: 'center',
    borderRadius: 18,
  },
  paper: {
    backgroundColor: paperColor,
    width: 98,
    height: 120,
    borderRadius: 4,
    transform: [{ rotate: '-4deg' }],
    boxShadow: '0px 2px 6px #0002',
  },
  message: { fontSize: 16, lineHeight: 23, marginVertical: 15 },
  action: {
    minHeight: 48,
    borderRadius: 24,
    justifyContent: 'center',
    alignItems: 'center',
    marginBottom: 10,
    paddingHorizontal: 12,
  },
})
