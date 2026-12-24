export function normalizeHex(value: string): string {
  const raw = value.trim()
  return /^#[0-9a-fA-F]{6}$/.test(raw) ? raw.toUpperCase() : '#254C71'
}

export function relativeLuminance(hex: string): number {
  const color = normalizeHex(hex).slice(1)
  const channels = [0, 2, 4].map((index: number) => {
    const n = parseInt(color.slice(index, index + 2), 16) / 255
    return n <= 0.04045 ? n / 12.92 : Math.pow((n + 0.055) / 1.055, 2.4)
  })
  return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722
}

export function isLightBackground(hex: string): boolean {
  return relativeLuminance(hex) > 0.42
}

export function darkenHex(hex: string, factor: number): string {
  const color = normalizeHex(hex).slice(1)
  const ratio = Math.max(0, Math.min(1, factor))
  return '#' + [0, 2, 4].map((index: number) => {
    const value = Math.round(parseInt(color.slice(index, index + 2), 16) * ratio)
    return value.toString(16).padStart(2, '0')
  }).join('').toUpperCase()
}

export function hasCoverColor(wash: string): boolean {
  return /^#[0-9a-fA-F]{8}$/.test(wash) && wash.slice(1, 3).toLowerCase() !== '00'
}

// Full-page "album colors": every gradient stop comes from the sampled cover color.
// Without artwork (or when artwork tint is unavailable), use the configured theme.
// A light theme is first darkened so white player text stays legible.
export function playerBackdropStops(wash: string, theme: string): string[] {
  const cover = hasCoverColor(wash)
  let base = cover ? '#' + wash.slice(3) : normalizeHex(theme)
  if (!cover && isLightBackground(base)) {
    base = darkenHex(base, 0.42)
  }
  const levels = cover ? [0.62, 0.42, 0.24] : [0.82, 0.6, 0.38]
  return levels.map((factor: number) => darkenHex(base, factor))
}

// Bright source color for the moving glow in Album colors mode. Missing artwork uses
// the configured theme, and very light colors are toned down so the light player text
// remains legible above the animated blobs.
export function backdropGlowColor(wash: string, theme: string): string {
  const cover = hasCoverColor(wash)
  let base = cover ? '#' + wash.slice(3) : normalizeHex(theme)
  if (isLightBackground(base)) {
    base = darkenHex(base, cover ? 0.72 : 0.52)
  }
  return base
}

function clamp(value: number, low: number, high: number): number {
  return Math.max(low, Math.min(high, value))
}

function rgbToHsl(hex: string): number[] {
  const color = normalizeHex(hex).slice(1)
  const r = parseInt(color.slice(0, 2), 16) / 255
  const g = parseInt(color.slice(2, 4), 16) / 255
  const b = parseInt(color.slice(4, 6), 16) / 255
  const max = Math.max(r, g, b)
  const min = Math.min(r, g, b)
  const l = (max + min) / 2
  const d = max - min
  if (d === 0) {
    return [0, 0, l]
  }
  const s = l > 0.5 ? d / (2 - max - min) : d / (max + min)
  let h = 0
  if (max === r) {
    h = (g - b) / d + (g < b ? 6 : 0)
  } else if (max === g) {
    h = (b - r) / d + 2
  } else {
    h = (r - g) / d + 4
  }
  return [h * 60, s, l]
}

function hslToHex(h: number, s: number, l: number): string {
  const hue = ((h % 360) + 360) % 360 / 360
  const sat = clamp(s, 0, 1)
  const light = clamp(l, 0, 1)
  if (sat === 0) {
    const gray = Math.round(light * 255).toString(16).padStart(2, '0')
    return ('#' + gray + gray + gray).toUpperCase()
  }
  const q = light < 0.5 ? light * (1 + sat) : light + sat - light * sat
  const p = 2 * light - q
  const component = (offset: number): number => {
    let t = hue + offset
    if (t < 0) { t += 1 }
    if (t > 1) { t -= 1 }
    let value = p
    if (t < 1 / 6) {
      value = p + (q - p) * 6 * t
    } else if (t < 1 / 2) {
      value = q
    } else if (t < 2 / 3) {
      value = p + (q - p) * (2 / 3 - t) * 6
    }
    return Math.round(clamp(value, 0, 1) * 255)
  }
  return ('#' + component(1 / 3).toString(16).padStart(2, '0') +
    component(0).toString(16).padStart(2, '0') +
    component(-1 / 3).toString(16).padStart(2, '0')).toUpperCase()
}

// A cover-driven light rig: the sampled color stays the dominant light, while an
// analogous highlight, a cooler counter-light and a near-white specular core give
// the same color real depth instead of a flat tint or blurred album picture.
export class BackdropLights {
  main: string = ''
  accent: string = ''
  soft: string = ''
  core: string = ''
}

export function backdropLights(wash: string, theme: string): BackdropLights {
  const main = backdropGlowColor(wash, theme)
  const hsl = rgbToHsl(main)
  const hue = hsl[0]
  const sat = hsl[1]
  const light = clamp(hsl[2], 0.34, 0.62)
  const result = new BackdropLights()
  result.main = hslToHex(hue, clamp(sat * 1.05 + 0.05, 0.42, 0.94), clamp(light + 0.08, 0.46, 0.66))
  result.accent = hslToHex(hue + 38 + sat * 18, clamp(sat * 0.92 + 0.08, 0.44, 0.96),
    clamp(light + 0.02, 0.42, 0.62))
  result.soft = hslToHex(hue - 44 - sat * 22, clamp(sat * 0.86 + 0.06, 0.36, 0.9),
    clamp(light - 0.02, 0.34, 0.56))
  result.core = hslToHex(hue + 12, clamp(sat * 0.42, 0.12, 0.52), 0.88)
  return result
}
