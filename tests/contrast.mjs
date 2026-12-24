import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'

function luminance(hex, tint, opacity) {
  const weights = [0.2126, 0.7152, 0.0722]
  return hex.substring(1).match(/../g).reduce((sum, pair, i) => {
    const c = (parseInt(pair, 16) * (1 - opacity) + tint * opacity) / 255
    return sum + weights[i] * (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4)
  }, 0)
}

for (const mode of ['base', 'dark']) {
  const file = new URL('../entry/src/main/resources/' + mode + '/element/color.json', import.meta.url)
  const colors = Object.fromEntries(JSON.parse(readFileSync(file, 'utf8')).color.map(c => [c.name, c.value]))
  const foreground = luminance(colors.ink, 0, 0)
  // The lightest and darkest possible cover colors bound every sRGB channel.
  const low = luminance(colors.canvas, 0, 40 / 255)
  const high = luminance(colors.canvas, 255, 40 / 255)
  const ratio = foreground > high ? (foreground + 0.05) / (high + 0.05) : (low + 0.05) / (foreground + 0.05)
  assert.ok(ratio >= 4.5)
  console.log(mode, ratio.toFixed(2))
}
