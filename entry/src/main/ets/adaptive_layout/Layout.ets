export enum Layout {
  Standard, WideCompact, SquareMini, DualPane, Desktop
}

export function layoutFor(w: number, h: number): Layout {
  if (w < 300 || (w < 460 && h < 480) || (w < 620 && h < 360)) {
    return Layout.SquareMini
  }
  if (w >= 900 && h >= 560) {
    return Layout.Desktop
  }
  if (w >= 660 || (w >= 620 && w > h * 1.25)) {
    return Layout.DualPane
  }
  return w >= 420 && (w / h >= 0.56 || w >= 520) ? Layout.WideCompact : Layout.Standard
}

export function isSplit(mode: Layout): boolean {
  return mode === Layout.DualPane || mode === Layout.Desktop
}

export function libraryWidth(mode: Layout, width: number): number {
  if (!isSplit(mode)) {
    return width
  }
  return Math.round(mode === Layout.Desktop ? Math.min(620, width * 0.44) : width * 0.5)
}

export function firstVisible(index: number, count: number): number {
  return Math.max(0, Math.min(index, count - 1))
}

// Owned by Services so a rebuilt window stage can reuse the last visible anchors.
export class ViewportMemory {
  songIndex: number = 0
  queueIndex: number = 0
  queuePage: number = 1
  playerY: number = 0
  playlistY: number = 0
  draft: string = ''
  editing: number = 0
  search: string = ''
}

export function clockText(ms: number): string {
  const sec = Math.max(0, Math.floor(ms / 1000))
  return Math.floor(sec / 60).toString() + ':' + (sec % 60 < 10 ? '0' : '') + (sec % 60).toString()
}

export class Insets {
  top: number = 0
  bottom: number = 0
  left: number = 0
  right: number = 0

  merge(top: number, bottom: number, left: number, right: number): void {
    this.top = Math.max(this.top, top)
    this.bottom = Math.max(this.bottom, bottom)
    this.left = Math.max(this.left, left)
    this.right = Math.max(this.right, right)
  }
}

export class Rhythm {
  static readonly gap: number = 10
  static readonly radius: number = 24
  static readonly title: number = 23
  static readonly caption: number = 14
  static readonly fade: number = 180
  static readonly rail: number = 112
}

export function coverSide(mode: Layout, height: number): number {
  if (mode === Layout.SquareMini || height < 390) {
    return 0
  }
  const ratio = mode === Layout.WideCompact ? 0.29 : (mode === Layout.Desktop ? 0.4 : 0.37)
  return Math.min(440, Math.round(height * ratio))
}

export function allowGlass(api: number, reduced: boolean, saving: boolean): boolean {
  return api >= 26 && !reduced && !saving
}

// Immersive material additionally requires the device to report support at runtime.
export function glassSurfaceEnabled(api: number, supported: boolean, reduced: boolean, saving: boolean): boolean {
  return allowGlass(api, reduced, saving) && supported
}

export function dockClearance(compact: boolean): number {
  return compact ? 62 : 74
}

// Content remains visible behind the floating chrome; reserve only enough
// trailing scroll space to bring the last row above its controls.
export function bottomChromeClearance(compact: boolean, folded: boolean, detailDock: boolean,
  dual: boolean, playerOpen: boolean): number {
  if (playerOpen) { return 0 }
  if (dual) { return dockClearance(compact) }
  const bar = compact ? 48 : (folded && !detailDock ? 52 : 58)
  const miniRow = bar + 6
  return folded || detailDock ? miniRow : miniRow + dockClearance(compact)
}

export class DockScroll {
  private distance: number = 0

  reset(): void {
    this.distance = 0
  }

  update(dy: number, folded: boolean): boolean {
    // onDidScroll reports positive offsets when the content moves up (finger swipes up).
    // Reveal the dock on a downward pull, and fold it while scrolling the list upward.
    if ((folded && dy > 0) || (!folded && dy < 0)) {
      this.reset()
      return folded
    }
    this.distance += dy
    if (this.distance > 40 || this.distance < -16) {
      this.reset()
      return !folded
    }
    return folded
  }
}
