export type Color = {
  hue: number
  saturation: number
  brightness: number
}

export function normalizeHue(hue: number) {
  return ((hue % 360) + 360) % 360
}

export function unit(value: number) {
  return Math.max(0, Math.min(1, value))
}

export function colorHex({ hue, saturation, brightness }: Color): string {
  const sector = normalizeHue(hue) / 60
  const value = unit(brightness)
  const chroma = value * unit(saturation)

  function channel(offset: number) {
    const position = (sector + offset) % 6
    const amount =
      value - chroma * Math.max(0, Math.min(position, 4 - position, 1))
    return Math.round(amount * 255)
      .toString(16)
      .padStart(2, '0')
  }

  return `#${channel(5)}${channel(3)}${channel(1)}`.toUpperCase()
}

export function hexColor(hex: string): Color | null {
  const match = /^#?([a-f\d]{3}|[a-f\d]{6})$/i.exec(hex.trim())
  if (!match) return null

  const digits = match[1]
  const expanded = digits.length === 3 ? digits.replace(/./g, '$&$&') : digits
  const rgb = Number.parseInt(expanded, 16)
  const red = ((rgb >> 16) & 255) / 255
  const green = ((rgb >> 8) & 255) / 255
  const blue = (rgb & 255) / 255
  const brightness = Math.max(red, green, blue)
  const chroma = brightness - Math.min(red, green, blue)

  if (chroma === 0) return { hue: 0, saturation: 0, brightness }

  let sector: number
  if (brightness === red) sector = (green - blue) / chroma
  else if (brightness === green) sector = 2 + (blue - red) / chroma
  else sector = 4 + (red - green) / chroma

  return {
    hue: normalizeHue(sector * 60),
    saturation: chroma / brightness,
    brightness,
  }
}
