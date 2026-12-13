import { memo, useState } from 'react'
import { Image as NativeImage, StyleSheet, View } from 'react-native'
import {
  Box,
  BoxShadow,
  Canvas,
  ColorMatrix,
  FilterMode,
  Group,
  Image,
  MipmapMode,
  Path,
  Rect,
  Skia,
  rect,
  rrect,
  useImage,
} from '@shopify/react-native-skia'

import type { Artwork, LineDrawing } from './artwork'
import type { Project, Stroke } from './model'
import { PAPER_HEIGHT, PAPER_WIDTH } from './paper'
import type { Pose } from './paper'
import { android, paperColor } from './theme'

const artworkPaths = new WeakMap<
  LineDrawing,
  ReturnType<typeof makeArtworkPaths>
>()
const sampling = { filter: FilterMode.Linear, mipmap: MipmapMode.Linear }

function makeArtworkPaths({ id, outlines, details }: LineDrawing) {
  const outline = Skia.Path.MakeFromSVGString(outlines.join(' '))
  const detail = Skia.Path.MakeFromSVGString(details.join(' '))
  if (!outline || !detail) throw new Error(`Invalid line artwork for ${id}`)
  return { outline, detail }
}

function LineArt({ artwork }: { artwork: LineDrawing }) {
  const paths = artworkPaths.get(artwork) ?? makeArtworkPaths(artwork)
  artworkPaths.set(artwork, paths)
  return (
    <Group style="stroke" strokeCap="round" strokeJoin="round">
      <Path path={paths.outline} strokeWidth={1.7} color="#39363C" />
      <Path path={paths.detail} strokeWidth={0.95} color="#57535B" />
    </Group>
  )
}

const BrushStroke = memo(function BrushStroke({ stroke }: { stroke: Stroke }) {
  const { points, size } = stroke
  const first = points[0]
  if (!first) return null
  const path = Skia.PathBuilder.Make()
  const dot = points.length === 1

  if (dot) {
    path.addCircle(first.x, first.y, size / 2)
  } else {
    path.moveTo(first.x, first.y)
    for (let i = 1; i < points.length - 1; i++) {
      const current = points[i]
      const next = points[i + 1]
      path.quadTo(
        current.x,
        current.y,
        (current.x + next.x) / 2,
        (current.y + next.y) / 2,
      )
    }
    const end = points[points.length - 1]
    path.lineTo(end.x, end.y)
  }

  return (
    <Path
      path={path.detach()}
      color={stroke.color}
      opacity={stroke.opacity}
      blendMode={stroke.erase ? 'clear' : 'srcOver'}
      style={dot ? 'fill' : 'stroke'}
      strokeCap="round"
      strokeJoin="round"
      strokeWidth={size}
    />
  )
})

// Isolate dark printed contours from the supplied flat illustrations. Skia
// clamps the luma-derived alpha, leaving light paper and pigments transparent.
// The ink sits above the editable color layer so even an eraser can't cut it.
const inkMatrix = [
  0, 0, 0, 0, 0.2, 0, 0, 0, 0, 0.1, 0, 0, 0, 0, 0.09, -1.9, -1.15, -1.15, 0,
  1.69,
]

function artBounds(artwork: Artwork) {
  if ('image' in artwork)
    return rect(11, 13, PAPER_WIDTH - 22, artwork.paperHeight - 26)
  return rect(0, 0, PAPER_WIDTH, PAPER_HEIGHT)
}

const PageContent = memo(function PageContent({
  artwork,
  project,
  draft,
  elevated,
}: {
  artwork: Artwork
  project: Project
  draft?: Stroke | null
  elevated?: boolean
}) {
  const image = useImage('image' in artwork ? artwork.image : null)
  const height = 'image' in artwork ? artwork.paperHeight : PAPER_HEIGHT
  const page = rect(0, 0, PAPER_WIDTH, height)
  const sheet = rrect(page, 5, 5)
  const bounds = artBounds(artwork)
  const radius = 'image' in artwork && artwork.paperHeight === 420 ? 32 : 10
  const clip = 'image' in artwork ? rrect(bounds, radius, radius) : page
  const { strokes, starterColors } = project
  const needsInk = !starterColors || strokes.length > 0 || draft
  const erasing = draft?.erase || strokes.some((stroke) => stroke.erase)

  return (
    <>
      {elevated && (
        <Box box={sheet} color={paperColor}>
          <BoxShadow dx={0} dy={6} blur={12} color="#26122F44" />
        </Box>
      )}
      <Group clip={sheet}>
        <Rect rect={page} color={paperColor} />
        <Group clip={clip}>
          <Group layer={erasing}>
            {starterColors && image && (
              <Image
                sampling={sampling}
                image={image}
                rect={bounds}
                fit="fill"
              />
            )}
            {strokes.map((stroke, index) => (
              <BrushStroke key={index} stroke={stroke} />
            ))}
            {draft && <BrushStroke stroke={draft} />}
          </Group>
          {image && needsInk && (
            <Image
              image={image}
              sampling={sampling}
              rect={bounds}
              fit="fill"
              blendMode="darken"
            >
              <ColorMatrix matrix={inkMatrix} />
            </Image>
          )}
          {'outlines' in artwork && <LineArt artwork={artwork} />}
        </Group>
      </Group>
    </>
  )
})

export const CanvasDrawing = memo(function CanvasDrawing({
  artwork,
  project,
  draft,
  pose,
}: {
  artwork: Artwork
  project: Project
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
              project={project}
              draft={draft}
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
  project,
  hero = false,
}: {
  artwork: Artwork
  project: Project
  hero?: boolean
}) {
  const [frame, setFrame] = useState({ width: 0, height: 0 })
  const bounds = artBounds(artwork)
  const bakery = 'image' in artwork && artwork.cover === 'window'
  const crop = bakery && (!hero || android) ? 1.05 : 1
  const scale =
    crop *
    ('image' in artwork || hero ? Math.max : Math.min)(
      frame.width / bounds.width,
      frame.height / bounds.height,
    )
  const width = bounds.width * scale
  const height = bounds.height * scale
  const left = (frame.width - width) / 2
  let top = (frame.height - height) / 2
  if (bakery) {
    top = hero ? Math.min(0, frame.height - height * 0.49) : -height * 0.015
  }

  // Covers without user marks use the native image cache instead of allocating
  // a separate Skia surface for each card in the scrolling library.
  const cover =
    project.starterColors ||
    ('image' in artwork && artwork.lineArt) ||
    (artwork.id === 'moonlit-story' && !project.updatedAt)
  return (
    <View
      pointerEvents="none"
      style={styles.preview}
      onLayout={({ nativeEvent: { layout } }) =>
        setFrame((previous) =>
          previous.width === layout.width && previous.height === layout.height
            ? previous
            : { width: layout.width, height: layout.height },
        )
      }
    >
      {scale > 0 &&
        ('image' in artwork && cover && !project.strokes.length ? (
          <NativeImage
            accessible={false}
            source={artwork.image}
            resizeMode="stretch"
            style={{ position: 'absolute', width, height, left, top }}
          />
        ) : (
          <Canvas style={styles.canvas} accessible={false} colorSpace="srgb">
            <Group
              transform={[
                { translateX: left - bounds.x * scale },
                { translateY: top - bounds.y * scale },
              ]}
            >
              <Group transform={[{ scale }]}>
                <PageContent artwork={artwork} project={project} />
              </Group>
            </Group>
          </Canvas>
        ))}
    </View>
  )
})

const styles = StyleSheet.create({
  canvas: { flex: 1 },
  preview: { flex: 1, overflow: 'hidden', backgroundColor: paperColor },
})
