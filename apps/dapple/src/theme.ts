import { Platform } from 'react-native'

export const android = Platform.OS === 'android'

export const lightTheme = {
  dark: false,
  base: '#F8F5EE',
  panel: android ? '#EEE6E4' : '#FEFDFB',
  surface: '#FFFBFA',
  field: '#EEE6E4',
  ink: '#301C20',
  heading: '#432125',
  muted: '#715F5B',
  edge: '#E3D8CD',
  accent: '#7A1F32',
  onAccent: '#FFFBF8',
  activeTab: android ? '#FFCEBF' : '#F7DBD9',
  selected: '#F9E1DB',
  tool: '#EACFE5',
  navigation: '#F3EBE8',
  glass: android ? 'rgba(255,249,245,0.67)' : 'rgba(255,249,245,0.39)',
  glassRim: 'rgba(255,255,255,0.9)',
  shadow: 'rgba(78,29,42,0.16)',
  backdrop: 'rgba(41,22,39,0.32)',
  desk: '#E9DBEB',
}

export type Theme = typeof lightTheme

export const darkTheme: Theme = {
  dark: true,
  base: '#291E2C',
  panel: android ? '#443345' : '#382A3B',
  surface: '#39293B',
  field: '#443345',
  ink: '#FFF7F0',
  heading: '#FFF6EE',
  muted: '#D7C5D2',
  edge: '#543D52',
  accent: '#FF9688',
  onAccent: '#381925',
  activeTab: android ? '#794048' : '#62404E',
  selected: '#633540',
  tool: '#754A64',
  navigation: '#3A293B',
  glass: android ? 'rgba(55,36,60,0.74)' : 'rgba(55,36,60,0.47)',
  glassRim: 'rgba(255,238,252,0.37)',
  shadow: 'rgba(5,1,14,0.4)',
  backdrop: 'rgba(9,0,14,0.55)',
  desk: '#39253D',
}

export const display = { fontFamily: 'Fraunces', letterSpacing: -0.8 }
export const headline = { fontFamily: 'Lora', letterSpacing: -0.55 }
export const paperColor = '#FDF9F0'
