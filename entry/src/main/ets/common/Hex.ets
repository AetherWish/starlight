export function parseHex(value: string): number {
  const input = value.trim().replace(/^#/, '')
  return /^[a-f\d]{6}$/i.test(input) ? parseInt(input, 16) + 16 : -1
}

export function themeHex(index: number): string {
  if (index >= 16 && index <= 0xffffff + 16) {
    return '#' + (index - 16).toString(16).padStart(6, '0').toUpperCase()
  }
  return ['#254C71', '#694276', '#24655F'][index] || '#254C71'
}

export function lightInk(index: number): boolean {
  const rgb = index - 16
  const channels = [(rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255].map((value: number) => {
    const n = value / 255
    return n <= 0.04045 ? n / 12.92 : Math.pow((n + 0.055) / 1.055, 2.4)
  })
  return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722 < 0.179
}
