import { memo, useEffect, useImperativeHandle, useMemo, useState } from 'react'
import type { Ref } from 'react'
import { Image as NativeImage, StyleSheet, View } from 'react-native'
import {
  Box,
  BoxShadow,
  Canvas,
  ColorMatrix,
  drawAsPicture,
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

import type { Artwork, LineDrawing, Region } from './artwork'
import type { SkImage, SkPath } from '@shopify/react-native-skia'
import { paintPlan, type PaintLayer } from './paintLayer'
import { regionAt } from './regions'
import { inkMatrix, inset, widths } from './ink'
import { BrushStroke } from './BrushStroke'
import type { Project, Stroke } from './model'
import { PAPER_HEIGHT, PAPER_WIDTH } from './paper'
import type { Point, Pose } from './paper'
import { android, paperColor } from './theme'

const artworkPaths = new WeakMap<
  LineDrawing,
  ReturnType<typeof makeArtworkPaths>
>()
const sampling = { filter: FilterMode.Linear, mipmap: MipmapMode.Linear }

// Parse only the paths whose bounds contain the contact. Both the live
// stroke and saved previews use this same clip, including the eraser.
const clips = new WeakMap<Region, SkPath>()
function pathFor(region: Region) {
  let path = clips.get(region)
  if (!path) {
    const parsed = Skia.Path.MakeFromSVGString(region[4])
    if (!parsed) return null
    path = parsed
    clips.set(region, path)
  }
  return path
}

export function lineClip(artwork: Artwork, start: Point) {
  const region = regionAt(
    artwork.regions(),
    start,
    (candidate, x, y) => pathFor(candidate)?.contains(x, y) ?? false,
  )
  return region ? pathFor(region) : null
}

const PageStroke = memo(function PageStroke({
  artwork,
  stroke,
}: {
  artwork: Artwork
  stroke: Stroke
}) {
  const start = stroke.insideLines ? stroke.points[0] : null
  const clip = useMemo(
    () => (start ? lineClip(artwork, start) : null),
    // A stationary pressure update replaces the first sample but stays in
    // exactly the same printed area.
    [artwork, start?.x, start?.y],
  )
  const mark = <BrushStroke stroke={stroke} />
  if (!stroke.insideLines) return mark
  return clip ? <Group clip={clip}>{mark}</Group> : null
})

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
      <Path path={paths.outline} strokeWidth={widths.outline} color="#39363C" />
      <Path path={paths.detail} strokeWidth={widths.detail} color="#57535B" />
    </Group>
  )
}

function artBounds(artwork: Artwork) {
  if ('image' in artwork)
    return rect(
      inset.x,
      inset.y,
      PAPER_WIDTH - 2 * inset.x,
      artwork.paperHeight - 2 * inset.y,
    )
  return rect(0, 0, PAPER_WIDTH, PAPER_HEIGHT)
}

function paint(
  artwork: Artwork,
  source: SkImage | null,
  strokes: Stroke[],
  layer: PaintLayer | null,
  end = strokes.length,
) {
  const start = layer?.count ?? 0
  const height = 'image' in artwork ? artwork.paperHeight : PAPER_HEIGHT
  const image = layer?.bitmap ?? source
  return (
    <>
      {image && (
        <Image
          image={image}
          rect={layer ? rect(0, 0, PAPER_WIDTH, height) : artBounds(artwork)}
          sampling={sampling}
          fit="fill"
        />
      )}
      {strokes.slice(start, end).map((stroke, index) => (
        <PageStroke key={start + index} artwork={artwork} stroke={stroke} />
      ))}
    </>
  )
}

// Replaying every textured and blurred mark on every pen event makes long
// sessions expensive. Keep just one high-resolution layer in paper space for
// the active editor. Printed lines, new marks and the undo history stay live.
function usePaintLayer(
  artwork: Artwork,
  source: SkImage | null,
  strokes: Stroke[],
  idle: boolean,
) {
  const [previous, setPrevious] = useState<PaintLayer | null>(null)
  const { layer, next } = paintPlan(strokes, source, previous)
  useEffect(() => {
    if (!idle || !next) return
    let cancelled = false
    async function prepare() {
      const picture = await drawAsPicture(
        paint(artwork, source, strokes, layer, next),
      )
      const scale = 4
      const height = 'image' in artwork ? artwork.paperHeight : PAPER_HEIGHT
      let surface
      try {
        if (cancelled) return
        surface = Skia.Surface.Make(PAPER_WIDTH * scale, height * scale)
        if (!surface) return
        const canvas = surface.getCanvas()
        canvas.clear(Skia.Color('transparent'))
        canvas.scale(scale, scale)
        canvas.drawPicture(picture)
        surface.flush()
        const bitmap = surface.makeImageSnapshot()
        setPrevious({ source, count: next, last: strokes[next - 1], bitmap })
      } finally {
        surface?.dispose()
        picture.dispose()
      }
    }
    const timer = setTimeout(() => {
      // If a surface can't be allocated, keep drawing the original strokes.
      void prepare().catch(() => undefined)
    }, 300)
    return () => {
      cancelled = true
      clearTimeout(timer)
    }
  }, [artwork, idle, layer, next, source, strokes])
  return layer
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
  const image = useImage('image' in artwork ? artwork.image() : null)
  const height = 'image' in artwork ? artwork.paperHeight : PAPER_HEIGHT
  const page = rect(0, 0, PAPER_WIDTH, height)
  const sheet = rrect(page, 5, 5)
  const bounds = artBounds(artwork)
  const radius = 'image' in artwork && artwork.paperHeight === 420 ? 32 : 10
  const clip = 'image' in artwork ? rrect(bounds, radius, radius) : page
  const { strokes, starterColors } = project
  const source = starterColors ? image : null
  const layer = usePaintLayer(
    artwork,
    source,
    strokes,
    !!elevated && (!starterColors || !!image) && !draft,
  )
  const saved = useMemo(
    () => paint(artwork, source, strokes, layer),
    [artwork, source, strokes, layer],
  )
  const savedEraser = useMemo(() => {
    for (let i = layer?.count ?? 0; i < strokes.length; i++) {
      if (strokes[i].erase) return true
    }
    return false
  }, [strokes, layer])
  const erasing = draft?.erase || savedEraser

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
            {saved}
            {draft && <PageStroke artwork={artwork} stroke={draft} />}
          </Group>
          {/* Keep ink present from the first frame, so a dab on one pastry
              never changes the tone of the rest of a starter page. */}
          {image && (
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

export type DraftDisplay = { show: (stroke: Stroke | null) => void }

export const CanvasDrawing = memo(function CanvasDrawing({
  artwork,
  project,
  ref,
  pose,
}: {
  artwork: Artwork
  project: Project
  ref: Ref<DraftDisplay>
  pose: Pose
}) {
  // A frame of live ink is transient. Only a committed stroke needs to
  // update history, the toolbars, preferences and the save queue.
  const [draft, setDraft] = useState<Stroke | null>(null)
  useImperativeHandle(ref, () => ({ show: setDraft }), [])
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
            source={artwork.image()}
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
