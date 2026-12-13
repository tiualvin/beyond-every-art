import type { Point } from './paper'

export type { Point } from './paper'

export type Stroke = {
  color: string
  size: number
  opacity: number
  points: Point[]
  erase?: boolean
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
export type Appearance = 'system' | 'light' | 'dark'
export type Preferences = {
  appearance: Appearance
  paper: boolean
  tips: boolean
  haptics: boolean
  palette: string
  favorites: string[]
  recent: string[]
}
