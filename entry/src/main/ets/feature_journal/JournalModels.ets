export class Moment {
  id: number = 0
  track: number = 0
  start: number = 0
  end: number = 0
  title: string = ''
  note: string = ''
  color: number = -1
  mood: number = 0
  song: string = ''
  available: boolean = true
  duration: number = 0

  constructor(track: number = 0, start: number = 0, duration: number = 0) {
    this.track = track
    this.start = Math.floor(start)
    this.duration = duration
  }

  valid(): boolean {
    return this.track > 0 && Number.isSafeInteger(this.start) && this.start >= 0 &&
      (this.duration <= 0 || this.start < this.duration) &&
      (this.end === 0 || (Number.isSafeInteger(this.end) && this.end > this.start &&
      (this.duration <= 0 || this.end <= this.duration)))
  }
}

export function bucket(ms: number, duration: number, slots: number): number {
  return Math.min(slots - 1, Math.max(0, Math.floor(ms * slots / Math.max(1, duration))))
}

export class JournalGroup {
  id: number = 0
  count: number = 0
  name: string = ''
  member: boolean = false
}
