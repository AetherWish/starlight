// Calendar arithmetic keeps local midnights stable across daylight-saving changes.
export function periodStart(period: number, offset: number = 0, now: Date = new Date()): number {
  const y = now.getFullYear()
  const m = now.getMonth()
  const day = now.getDate()
  if (period === 3) { return new Date(y + offset, 0, 1).getTime() }
  if (period === 2) { return new Date(y, m + offset, 1).getTime() }
  if (period === 1) { return new Date(y, m, day - (now.getDay() + 6) % 7 + offset * 7).getTime() }
  return new Date(y, m, day + offset).getTime()
}

export function localDay(ms: number): string {
  const d = new Date(ms)
  return d.getFullYear() + '-' + (d.getMonth() + 1).toString().padStart(2, '0') + '-' +
    d.getDate().toString().padStart(2, '0')
}
