import { Platform } from 'react-native'

export const android = Platform.OS === 'android'

// Chrome only. The Skia page, pigments, starter art and palette values are
// independent of appearance, including when the OS changes while drawing.
export const lightTheme = {
  dark: false,
  textured: false,
  base: '#FFFFFF',
  panel: '#FFFFFF',
  surface: '#FFFFFF',
  field: '#F1F1F4',
  ink: '#202024',
  heading: '#17171A',
  muted: '#626269',
  edge: '#DFDFE4',
  accent: '#9B2446',
  onAccent: '#FFFFFF',
  activeTab: '#FBE6EB',
  selected: '#FBE6EB',
  tool: '#FADCE5',
  navigation: '#FFFFFF',
  glass: android ? 'rgba(255,255,255,0.81)' : 'rgba(255,255,255,0.63)',
  glassRim: 'rgba(35,35,42,0.12)',
  shadow: 'rgba(27,25,39,0.13)',
  backdrop: 'rgba(19,18,22,0.26)',
  desk: '#F3F3F5',
}

export type Theme = typeof lightTheme

export const darkTheme: Theme = {
  dark: true,
  textured: false,
  base: '#0B0B0D',
  panel: '#1B1B1E',
  surface: '#19191C',
  field: '#2C2C30',
  ink: '#F3F3F4',
  heading: '#FFFFFF',
  muted: '#BCBCC3',
  edge: '#39393F',
  accent: '#FF998B',
  onAccent: '#30181B',
  activeTab: '#462B32',
  selected: '#4E2D34',
  tool: '#543038',
  navigation: '#19191C',
  glass: android ? 'rgba(23,23,26,0.85)' : 'rgba(23,23,26,0.67)',
  glassRim: 'rgba(255,255,255,0.22)',
  shadow: 'rgba(0,0,0,0.35)',
  backdrop: 'rgba(0,0,0,0.56)',
  desk: '#101012',
}

export const pastelTheme: Theme = {
  ...lightTheme,
  textured: true,
  base: '#FFF3F5',
  panel: '#FFF9F7',
  surface: '#FFFBFA',
  field: '#F3E7F1',
  ink: '#432D47',
  heading: '#412442',
  muted: '#775E73',
  edge: '#E7D6E4',
  accent: '#8B2855',
  activeTab: '#F3D8EA',
  selected: '#FADCE6',
  tool: '#EACFE5',
  navigation: '#F6E8F1',
  glass: android ? 'rgba(255,243,251,0.75)' : 'rgba(255,243,251,0.48)',
  glassRim: 'rgba(255,255,255,0.9)',
  shadow: 'rgba(78,29,70,0.16)',
  desk: '#E9DBEB',
}

export const themes = {
  light: lightTheme,
  dark: darkTheme,
  pastel: pastelTheme,
}
export const display = { fontFamily: 'Fraunces', letterSpacing: -0.8 }
export const headline = { fontFamily: 'Lora', letterSpacing: -0.55 }
export const paperColor = '#FDF9F0'
