export enum Mode {
  Sequence, RepeatAll, RepeatOne, Shuffle
}

export function nextMode(mode: Mode): Mode {
  return mode === Mode.Shuffle ? Mode.Sequence : mode + 1
}

export function nextPosition(mode: Mode, current: number, count: number, delta: number,
  automatic: boolean, random: number): number {
  if (count <= 0 || current < 1 || current > count) {
    return 0
  }
  if (automatic && mode === Mode.RepeatOne) {
    return current
  }
  if (mode === Mode.Shuffle) {
    return count === 1 ? 1 : (current + Math.floor(random * (count - 1))) % count + 1
  }
  const pos = current + delta
  if (mode === Mode.RepeatAll) {
    return (pos + count - 1) % count + 1
  }
  return pos < 1 || pos > count ? 0 : pos
}

export function secondsLeft(deadline: number, now: number): number {
  return Math.max(0, Math.ceil((deadline - now) / 1000))
}

export const TIMER_MIN_MINUTES: number = 1
export const TIMER_MAX_MINUTES: number = 1440
export const TIMER_MAX_SECONDS: number = 86400

// Custom sleep-timer input: whole minutes only, bounded to 24 hours.
export function parseTimerMinutes(text: string): number {
  const trimmed = text.trim()
  if (!/^\d+$/.test(trimmed)) {
    return 0
  }
  const minutes = Number(trimmed)
  if (!Number.isFinite(minutes) || minutes < TIMER_MIN_MINUTES || minutes > TIMER_MAX_MINUTES) {
    return 0
  }
  return Math.floor(minutes)
}

export class QueueRow {
  id: number = 0
  title: string = ''
  position: number = 0
  trackId: number = 0
  nextQueued: boolean = false
}

// Dragging moves entries between the existing slots of one page. Keep the
// original rows untouched so a rejected write can restore the same snapshot.
export function dragQueueRows(rows: QueueRow[], from: number, to: number): QueueRow[] {
  if (!rows[from] || !rows[to] || from === to) { return rows }
  const order = rows.slice()
  order.splice(to, 0, order.splice(from, 1)[0])
  return order.map((item: QueueRow, index: number) => {
    if (item === rows[index]) { return item }
    const row = new QueueRow()
    row.id = item.id
    row.trackId = item.trackId
    row.title = item.title
    row.nextQueued = item.nextQueued
    row.position = rows[index].position
    return row
  })
}

export function queueRowKey(row: QueueRow): string {
  return row.id.toString() + ':' + row.nextQueued + ':' + row.title
}

export enum PlayOrigin {
  All, Artist, Album, Playlist, Favorites, Folder
}

export enum Edit {
  Up, Down, Remove, KeepCurrent, Next, Append
}

// The app lists repeat-all before repeat-one. AVSession uses the opposite order.
export function sessionMode(value: number): number {
  return [0, 2, 1, 3][value] ?? 0
}

export function supportsModeList(api: number, available: boolean): boolean {
  return api >= 26 && available
}

export function fadeVolume(ms: number, duration: number, interval: number = 900): number {
  if (duration <= 0) { return 1 }
  const span = Math.max(1, Math.min(interval, duration / 2))
  return Math.max(0, Math.min(1, ms / span, (duration - ms) / span))
}

export function hiRes(hz: number, bits: number): boolean {
  return hz >= 96000 && bits >= 24
}

export function momentOffset(start: number, lead: number, duration: number): number {
  return Math.max(0, Math.min(duration - 1, Math.floor(start) - (lead === 3 || lead === 5 ? lead * 1000 : 0)))
}
