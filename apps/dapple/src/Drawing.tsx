import { memo, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import {
  Box,
  BoxShadow,
  Canvas,
  Group,
  Path,
  Rect,
  Skia,
  rect,
  rrect,
} from '@shopify/react-native-skia'

import type { Artwork } from './artwork'
import type { Stroke } from './model'
import { PAPER_HEIGHT, PAPER_WIDTH } from './paper'
import type { Pose } from './paper'

const paperRect = rect(0, 0, PAPER_WIDTH, PAPER_HEIGHT)
const sheetBox = rrect(paperRect, 2.5, 2.5)
const paperColor = '#FDF9F0'
const emptyStrokes: Stroke[] = []
const artworkPaths = new WeakMap<Artwork, ReturnType<typeof makeArtworkPaths>>()

function makeArtworkPaths({ id, outlines, details }: Artwork) {
  const outline = Skia.Path.MakeFromSVGString(outlines.join(' '))
  const detail = Skia.Path.MakeFromSVGString(details.join(' '))
  if (!outline || !detail) throw new Error(`Invalid line artwork for ${id}`)
  return { outline, detail }
}

function getArtworkPaths(artwork: Artwork) {
  const cached = artworkPaths.get(artwork)
  if (cached) return cached
  const paths = makeArtworkPaths(artwork)
  artworkPaths.set(artwork, paths)
  return paths
}

const BrushStroke = memo(function BrushStroke({ stroke }: { stroke: Stroke }) {
  const [first, ...rest] = stroke.points
  if (!first) return null
  const path = Skia.PathBuilder.Make()

  if (rest.length === 0) {
    path.addCircle(first.x, first.y, stroke.size / 2)
    return (
      <Path
        path={path.detach()}
        color={stroke.color}
        opacity={stroke.opacity}
      />
    )
  }

  path.moveTo(first.x, first.y)
  for (let i = 0; i < rest.length - 1; i++) {
    const current = rest[i]
    const next = rest[i + 1]
    path.quadTo(
      current.x,
      current.y,
      (current.x + next.x) / 2,
      (current.y + next.y) / 2,
    )
  }
  const end = rest[rest.length - 1]
  path.lineTo(end.x, end.y)

  return (
    <Path
      path={path.detach()}
      color={stroke.color}
      opacity={stroke.opacity}
      style="stroke"
      strokeCap="round"
      strokeJoin="round"
      strokeWidth={stroke.size}
    />
  )
})

const PageContent = memo(function PageContent({
  artwork,
  strokes,
  draft,
  paper,
  elevated,
}: {
  artwork: Artwork
  strokes: Stroke[]
  draft?: Stroke | null
  paper: string
  elevated?: boolean
}) {
  const { outline, detail } = getArtworkPaths(artwork)

  return (
    <>
      {elevated && (
        <Box box={sheetBox} color={paper}>
          <BoxShadow dx={0} dy={9} blur={18} color="#00000055" />
        </Box>
      )}
      <Group clip={elevated ? sheetBox : paperRect}>
        <Rect rect={paperRect} color={paper} />
        {strokes.map((stroke, index) => (
          <BrushStroke key={index} stroke={stroke} />
        ))}
        {draft && <BrushStroke stroke={draft} />}
        <Path
          path={outline}
          style="stroke"
          strokeWidth={1.7}
          strokeCap="round"
          strokeJoin="round"
          color="#39363C"
        />
        <Path
          path={detail}
          style="stroke"
          strokeWidth={0.95}
          strokeCap="round"
          strokeJoin="round"
          color="#57535B"
        />
      </Group>
    </>
  )
})

export const CanvasDrawing = memo(function CanvasDrawing({
  artwork,
  strokes,
  draft,
  pose,
}: {
  artwork: Artwork
  strokes: Stroke[]
  draft: Stroke | null
  pose: Pose
}) {
  return (
    <View style={StyleSheet.absoluteFill} pointerEvents="none">
      <Canvas style={styles.canvas} accessible={false} colorSpace="srgb">
        <Group transform={[{ translateX: pose.x }, { translateY: pose.y }]}>
          <Group transform={[{ rotate: pose.angle }, { scale: pose.scale }]}>
            <PageContent
              artwork={artwork}
              strokes={strokes}
              draft={draft}
              paper={paperColor}
              elevated
            />
          </Group>
        </Group>
      </Canvas>
    </View>
  )
})

export const ArtworkPreview = memo(function ArtworkPreview({
  artwork,
  strokes = emptyStrokes,
  paper = paperColor,
}: {
  artwork: Artwork
  strokes?: Stroke[]
  paper?: string
}) {
  const [frame, setFrame] = useState({ width: 0, height: 0 })
  const scale = Math.min(frame.width / PAPER_WIDTH, frame.height / PAPER_HEIGHT)

  return (
    <View
      pointerEvents="none"
      style={[styles.canvas, { backgroundColor: paper }]}
      onLayout={({
        nativeEvent: {
          layout: { width, height },
        },
      }) =>
        setFrame((previous) =>
          previous.width === width && previous.height === height
            ? previous
            : { width, height },
        )
      }
    >
      {scale > 0 && (
        <Canvas style={styles.canvas} accessible={false} colorSpace="srgb">
          <Group
            transform={[
              { translateX: (frame.width - PAPER_WIDTH * scale) / 2 },
              { translateY: (frame.height - PAPER_HEIGHT * scale) / 2 },
            ]}
          >
            <Group transform={[{ scale }]}>
              <PageContent artwork={artwork} strokes={strokes} paper={paper} />
            </Group>
          </Group>
        </Canvas>
      )}
    </View>
  )
})

const styles = StyleSheet.create({
  canvas: { flex: 1 },
})
