// The list owns the pan so recycling the starting row cannot end an edge scroll.
export class SelectionBrush {
  private anchor: number = -1
  private checked: boolean = false
  private last: number = -1
  private y: number = 0
  private height: number = 0
  private timer: number = -1
  private scroll?: Scroller
  private paint?: (from: number, to: number, checked: boolean) => void
  private hit?: (y: number) => number
  private inset: number = 0

  resize(area: Area): void { this.height = Number(area.height) }

  arm(event: TouchEvent, index: number, selected: boolean): void {
    if (event.type !== TouchType.Down || event.touches.length !== 1) { return }
    this.stop()
    this.anchor = index
    this.checked = !selected
  }

  release(event: TouchEvent): void {
    if (event.type === TouchType.Up || event.type === TouchType.Cancel || event.touches.length > 1) {
      this.stop()
    }
  }

  judge(info: GestureInfo): GestureJudgeResult {
    return info.tag === 'brush' && this.anchor < 0 ? GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE
  }

  begin(event: GestureEvent, scroll: Scroller, count: number, leading: number,
    inset: number, paint: (from: number, to: number, checked: boolean) => void,
    customHit?: (y: number) => number): void {
    if (this.anchor < 0 || this.anchor >= count) { return }
    this.last = this.anchor
    this.scroll = scroll
    this.inset = inset
    this.paint = paint
    this.hit = customHit || ((y: number): number => {
      // Gaps, headers and the footer have no selectable index. Look back toward the
      // previous row if a fast swipe skipped the final item before the boundary.
      const step = y < this.bottom() / 2 ? 12 : -12
      for (let point = y; point > 0 && point < this.bottom(); point += step) {
        const index = scroll.getItemIndex(28, point) - leading
        if (index >= 0 && index < count) { return index }
      }
      return -1
    })
    paint(this.last, this.last, this.checked)
    this.move(event)
  }

  move(event: GestureEvent): void {
    if (this.last < 0 || !event.fingerList.length) { return }
    this.y = event.fingerList[0].localY
    this.sample()
    if (this.last >= 0 && this.timer < 0 && this.speed() !== 0) {
      this.timer = setInterval(() => {
        const step = this.speed()
        if (!step) { this.pause(); return }
        try {
          this.scroll?.scrollBy(0, step)
          this.sample()
        } catch { this.stop() }
      }, 24)
    }
  }

  private bottom(): number { return Math.max(1, this.height - this.inset) }

  private speed(): number {
    if (!this.height) { return 0 }
    const bottom = this.bottom()
    const zone = Math.min(56, bottom / 4)
    const distance = Math.min(this.y, bottom - this.y)
    if (distance >= zone) { return 0 }
    return (this.y < zone ? -1 : 1) * Math.min(18, 3 + 15 * (1 - distance / zone))
  }

  private sample(): void {
    if (!this.hit || !this.paint || !this.height) { return }
    try {
      const y = Math.max(1, Math.min(this.bottom() - 1, this.y))
      const next = this.hit(y)
      if (next >= 0 && next !== this.last) {
        this.paint(this.last, next, this.checked)
        this.last = next
      }
    } catch { this.stop() }
  }

  private pause(): void {
    if (this.timer >= 0) { clearInterval(this.timer); this.timer = -1 }
  }

  stop(): void {
    this.pause()
    this.anchor = -1
    this.last = -1
    this.scroll = undefined
    this.paint = undefined
    this.hit = undefined
    this.inset = 0
  }
}

export function paintIds(selected: number[], ids: number[], checked: boolean): number[] {
  const result = new Set<number>(selected)
  for (const id of ids) {
    if (checked) { result.add(id) } else { result.delete(id) }
  }
  return Array.from(result)
}
