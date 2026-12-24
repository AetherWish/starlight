import { themeHex, lightInk } from './Hex'
export function paletteIndex(wash: string, fallback: number): number {
  if (!/^#[0-9a-f]{8}$/i.test(wash) || wash.startsWith('#00')) { return fallback }
  const red = parseInt(wash.slice(3, 5), 16)
  const green = parseInt(wash.slice(5, 7), 16)
  const blue = parseInt(wash.slice(7), 16)
  if (Math.max(red, green, blue) - Math.min(red, green, blue) < 28) { return fallback }
  if (green >= red && green >= blue) { return 2 }
  if (blue > red) { return red > green * 1.25 ? 1 : 0 }
  return green > blue ? 3 : 4
}

export function accent(index: number): ResourceColor {
  if (index >= 16) { return themeHex(index) }
  return [$r('app.color.blue_accent'), $r('app.color.purple_accent'), $r('app.color.green_accent'),
    $r('app.color.amber_accent'), $r('app.color.accent')][index] || $r('app.color.accent')
}

export function soft(index: number): ResourceColor {
  if (index >= 16) { return '#24' + themeHex(index).slice(1) }
  return [$r('app.color.blue_soft'), $r('app.color.purple_soft'), $r('app.color.green_soft'),
    $r('app.color.amber_soft'), $r('app.color.soft_accent')][index] || $r('app.color.soft_accent')
}

export function onAccent(index: number): ResourceColor {
  if (index >= 16) { return lightInk(index) ? '#FFFFFF' : '#000000' }
  return $r('app.color.on_accent')
}

// Custom theme colors are chosen by the user, so they may be too light for text on a pale card.
// Keep the default accents for the built-in presets and use the theme ink for custom accents.
export function accentText(index: number): ResourceColor {
  if (index >= 16) { return $r('app.color.ink') }
  return accent(index)
}
