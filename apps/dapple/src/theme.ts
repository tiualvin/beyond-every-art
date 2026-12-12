export type Theme = {
  dark: boolean
  base: string
  surface: string
  panel: string
  raised: string
  edge: string
  ink: string
  muted: string
  accent: string
  onAccent: string
  desk: string
  sheet: string
  shadow: string
  outline: string
}

export const lightTheme: Theme = {
  dark: false,
  base: '#FAF8F9',
  surface: '#F1EDF2',
  panel: '#FFFDFD',
  raised: '#EDE5EF',
  edge: '#DDD4DF',
  ink: '#2A232E',
  muted: '#625968',
  accent: '#E7D4E7',
  onAccent: '#402541',
  desk: '#E7E0E8',
  sheet: '#FDF9F0',
  shadow: '#32233044',
  outline: '#B7A8BA',
}

export const darkTheme: Theme = {
  dark: true,
  base: '#19171D',
  surface: '#24212A',
  panel: '#2D2833',
  raised: '#342D3B',
  edge: '#453B4A',
  ink: '#F7F1F7',
  muted: '#BCB1C0',
  accent: '#EAD2E9',
  onAccent: '#37223A',
  desk: '#201D25',
  sheet: '#FDF9F0',
  shadow: '#00000080',
  outline: '#A39AA9',
}
