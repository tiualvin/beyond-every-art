import type { Preferences } from './model'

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

export const defaultPreferences: Preferences = {
  appearance: 'system',
  paper: true,
  tips: true,
  haptics: true,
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
  return {
    appearance:
      appearance === 'light' || appearance === 'dark' ? appearance : 'system',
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
