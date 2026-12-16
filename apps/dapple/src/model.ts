import type { Point } from './paper'

export type { Point } from './paper'

export type Brush = 'Pencil' | 'Ink' | 'Marker' | 'Pastel' | 'Wash'
export type BrushSettings = { size: number; opacity: number }
export type Feedback = 'selection' | 'stroke' | 'pressure'

export type Stroke = {
  color: string
  size: number
  opacity: number
  points: Point[]
  erase?: boolean
  // An untagged stroke is from the original round, constant-width brush.
  brush?: Brush
  insideLines?: boolean
}

export type Project = {
  strokes: Stroke[]
  updatedAt: number
  finished: boolean
  starterColors: boolean
}

export type Projects = Record<string, Project>
export type SaveStatus = 'saving' | 'saved' | 'error'
export type Tab = 'Library' | 'Favorites' | 'Studio' | 'Settings'
export type Appearance = 'system' | 'light' | 'dark' | 'pastel'
export type Preferences = {
  appearance: Appearance
  paper: boolean
  tips: boolean
  haptics: boolean
  brush: Brush
  brushes: Record<Brush, BrushSettings>
  pressure: boolean
  insideLines: boolean
  palette: string
  favorites: string[]
  recent: string[]
}
