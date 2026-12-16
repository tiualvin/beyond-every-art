import type { Appearance, Brush, Preferences } from './model'

export const palettes = [
  {
    title: 'Sunday Morning',
    colors: [
      '#7A243D',
      '#ED8178',
      '#F4B35D',
      '#FADA91',
      '#9CAF86',
      '#83B3C7',
      '#BBA6CB',
    ],
  },
  {
    title: 'Flower Market',
    colors: [
      '#5D345D',
      '#DA667B',
      '#EE9CA9',
      '#F6CC7F',
      '#71A87B',
      '#58847C',
      '#9C86B5',
    ],
  },
  {
    title: 'After Hours',
    colors: [
      '#31244D',
      '#605C9C',
      '#899AE0',
      '#BCCEE6',
      '#83B7B5',
      '#FDCB72',
      '#CF808F',
    ],
  },
]

export function startingPalette(title: string) {
  return palettes.find((palette) => palette.title === title) ?? palettes[0]
}

export const brushDefaults: Preferences['brushes'] = {
  Pencil: { size: 5, opacity: 0.86 },
  Ink: { size: 12, opacity: 1 },
  Marker: { size: 21, opacity: 0.72 },
  Pastel: { size: 26, opacity: 0.85 },
  Wash: { size: 34, opacity: 0.42 },
}
export const brushNames = Object.keys(brushDefaults) as Brush[]

export const defaultPreferences: Preferences = {
  appearance: 'system',
  paper: true,
  tips: true,
  haptics: true,
  pressure: true,
  insideLines: false,
  brush: 'Ink',
  brushes: brushDefaults,
  palette: palettes[0].title,
  favorites: ['moonlit-story', 'bakery-nap', 'flower-shop', 'window-seat'],
  recent: [],
}

export function decodePreferences(
  raw: string | null,
  legacy: string | null,
): Preferences {
  let values: Partial<Preferences> = {}
  if (raw) {
    try {
      const parsed = JSON.parse(raw)
      if (parsed && typeof parsed === 'object') values = parsed
    } catch {
      // Discard malformed preferences independently of saved artwork.
    }
  }
  const appearance = values.appearance ?? legacy
  const { favorites, recent } = values
  const brushes = { ...brushDefaults }
  for (const key of brushNames) {
    const saved = values.brushes?.[key]
    if (
      saved &&
      Number.isFinite(saved.size) &&
      saved.size >= 1 &&
      saved.size <= 56 &&
      Number.isFinite(saved.opacity) &&
      saved.opacity >= 0.05 &&
      saved.opacity <= 1
    )
      brushes[key] = { size: saved.size, opacity: saved.opacity }
  }
  return {
    brushes,
    brush:
      brushNames.find((name) => name === values.brush) ??
      defaultPreferences.brush,
    pressure: typeof values.pressure === 'boolean' ? values.pressure : true,
    insideLines: values.insideLines === true,
    appearance:
      appearance === 'light' || appearance === 'dark' || appearance === 'pastel'
        ? appearance
        : 'system',
    paper: typeof values.paper === 'boolean' ? values.paper : true,
    tips: typeof values.tips === 'boolean' ? values.tips : true,
    haptics: typeof values.haptics === 'boolean' ? values.haptics : true,
    palette: startingPalette(values.palette ?? '').title,
    favorites: Array.isArray(favorites)
      ? [...new Set(favorites.filter((id) => typeof id === 'string'))]
      : defaultPreferences.favorites,
    recent: Array.isArray(recent)
      ? [
          ...new Set(
            recent.filter(
              (color) =>
                typeof color === 'string' && /^#[0-9a-f]{6}$/i.test(color),
            ),
          ),
        ].slice(0, 7)
      : [],
  }
}

export function withRecent(colors: string[], selected: string) {
  return [selected, ...colors.filter((color) => color !== selected)].slice(0, 7)
}

export function resolveAppearance(
  appearance: Appearance,
  scheme: string | null | undefined,
) {
  if (appearance !== 'system') return appearance
  return scheme === 'dark' ? 'dark' : 'light'
}
