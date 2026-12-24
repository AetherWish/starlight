import { image } from '@kit.ImageKit'
import { AppIcon } from '../common/AppIcon'
import { loadCover } from '../media_session/CoverLoader'
import { LibraryViewModel } from '../feature_library/LibraryViewModel'

@Component
export struct FavoriteCard {
  @ObjectLink model: LibraryViewModel
  @Prop @Watch('refresh') revision: number = 0
  @Prop @Watch('refresh') still: boolean = false
  @Prop compact: boolean = false
  @State count: number = 0
  @State front?: image.PixelMap = undefined
  @State back?: image.PixelMap = undefined
  @State showFront: boolean = false
  private timer: number = -1
  private ticket: number = 0
  private visible: boolean = false
  private sampled: boolean = false
  private remaining: string[] = []

  aboutToDisappear(): void {
    this.visible = false
    this.stop()
  }

  private stop(): void {
    this.ticket++
    clearTimeout(this.timer)
    this.front?.release().catch(() => {})
    this.back?.release().catch(() => {})
    this.front = undefined
    this.back = undefined
    this.sampled = false
    this.remaining = []
    this.showFront = false
  }

  private async refresh(): Promise<void> {
    this.stop()
    if (!this.visible) { return }
    const ticket = this.ticket
    const sample = await this.model.preview().catch(() => undefined)
    if (!sample || ticket !== this.ticket) { return }
    this.count = sample.count
    this.sampled = true
    this.remaining = sample.uris
    await this.advance(this.remaining, ticket)
  }

  private async advance(uris: string[], ticket: number): Promise<void> {
    while (uris.length && ticket === this.ticket) {
      const uri = uris[0]
      const result = await loadCover(uri, 512).catch(() => undefined)
      const art = result?.cover
      if (ticket !== this.ticket) {
        art?.release().catch(() => {})
        return
      }
      uris.shift()
      if (!art) { continue }
      if (this.showFront) {
        this.back?.release().catch(() => {})
        this.back = art
      } else {
        this.front?.release().catch(() => {})
        this.front = art
      }
      this.getUIContext().animateTo({ duration: this.still ? 0 : 650, curve: Curve.EaseInOut }, () => {
        this.showFront = !this.showFront
      })
      if (!this.still && uris.length) {
        uris.push(uri)
        this.timer = setTimeout(() => { this.advance(uris, ticket) }, 5200)
      }
      return
    }
  }

  build() {
    Column({ space: 5 }) {
      Stack() {
        if (!this.front && !this.back) {
          AppIcon({ glyph: $r('sys.symbol.heart_fill'), iconSize: this.compact ? 38 : 48, tint: '#E43955' })
        }
        if (this.back) {
          Image(this.back).width('100%').height('100%').objectFit(ImageFit.Cover)
        }
        if (this.front) {
          Image(this.front).width('100%').height('100%').objectFit(ImageFit.Cover).opacity(this.showFront ? 1 : 0)
        }
      }.width(this.compact ? 84 : 122).aspectRatio(1).borderRadius(20).clip(true)
        .backgroundColor('#FFE4E8').margin({ bottom: 5 }).accessibilityLevel('no')
      Text($r('app.string.favorites')).fontSize(this.compact ? 18 : 21).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ink'))
      Text($r('app.string.favorite_total', this.count)).fontSize(13).fontColor($r('app.color.muted'))
    }.width('100%').padding(this.compact ? 12 : 20).borderRadius(24).backgroundColor($r('app.color.surface'))
      .border({ width: 1, color: $r('app.color.line') })
      .onVisibleAreaChange([0], (visible: boolean) => {
        if (this.visible === visible) { return }
        this.visible = visible
        if (!visible) {
          clearTimeout(this.timer)
          this.ticket++
        } else if (!this.sampled) {
          this.refresh()
        } else if (!this.front && !this.back && this.remaining.length) {
          this.advance(this.remaining, this.ticket)
        } else if (!this.still && this.remaining.length) {
          const ticket = this.ticket
          this.timer = setTimeout(() => { this.advance(this.remaining, ticket) }, 5200)
        }
      })
  }
}
