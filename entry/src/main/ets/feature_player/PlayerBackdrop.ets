import { image } from '@kit.ImageKit'
import { themeHex } from '../common/Hex'
import { cachedCover, loadCover } from '../media_session/CoverLoader'
import { backdropLights, BackdropLights, normalizeHex, playerBackdropStops } from './Backdrop'

// Player-owned full-page backdrop.
// Album colors mode paints light and shadow only from the sampled cover color (and the
// configured theme when there is no cover); it never decodes artwork in that mode.
// Album artwork mode is the only branch that decodes a cover (up to 1024 px), and it
// always releases that PixelMap when the track or mode changes.
@Component
export struct PlayerBackdrop {
  @Prop @Watch('uriChanged') uri: string = ''
  @Prop @Watch('modeChanged') coverArt: boolean = false
  @Prop wash: string = '#00000000'
  @Prop colors: string[] = []
  @Prop palette: number = 0
  @Prop @Watch('flowChanged') flow: boolean = false
  @Prop softness: number = 42
  @State picture: image.PixelMap | undefined = undefined
  @State phase: boolean = false
  private generation: number = 0
  private pending: Promise<void> = Promise.resolve()
  private flowTimer: number = -1

  aboutToAppear(): void {
    this.reload()
    this.syncFlow()
  }

  aboutToDisappear(): void {
    this.generation++
    this.stopFlow()
    this.release()
  }

  private release(): void {
    const old = this.picture
    this.picture = undefined
    old?.release().catch(() => {})
  }

  private uriChanged(): void {
    this.reload()
  }

  private modeChanged(): void {
    this.reload()
    this.syncFlow()
  }

  private flowChanged(): void {
    this.syncFlow()
  }

  private stopFlow(): void {
    if (this.flowTimer !== -1) {
      clearInterval(this.flowTimer)
      this.flowTimer = -1
    }
  }

  private syncFlow(): void {
    if (this.flow && !this.coverArt) {
      if (this.flowTimer === -1) {
        this.phase = false
        this.flowTimer = setInterval(() => {
          this.phase = !this.phase
        }, 7600)
      }
    } else {
      this.stopFlow()
      this.phase = false
    }
  }

  private reload(): void {
    const ticket = ++this.generation
    // Color-light mode is deliberately image-free: it derives every light layer from
    // the sampled cover color and never falls back to a blurred album picture.
    if (!this.coverArt || !this.uri) {
      this.release()
      return
    }
    const hit = cachedCover(this.uri, 1024)
    if (hit) {
      const old = this.picture
      this.picture = hit
      if (old && old !== hit) {
        old.release().catch(() => {})
      }
      return
    } else {
      this.release()
    }
    this.pending = this.pending.then(async () => {
      if (ticket !== this.generation) {
        return
      }
      try {
        const info = await loadCover(this.uri, 1024)
        const cover = info.cover
        if (ticket !== this.generation) {
          await cover?.release().catch(() => {})
          return
        }
        if (cover) {
          this.picture = cover
        }
      } catch {
        if (ticket === this.generation) {
          this.release()
        }
      }
    }).catch(() => {})
  }

  private stops(): string[] {
    return playerBackdropStops(this.wash, themeHex(this.palette))
  }

  private lights(): BackdropLights {
    return backdropLights(this.wash, themeHex(this.palette))
  }

  private artActive(): boolean {
    return this.coverArt && this.picture !== undefined
  }

  private shade(color: string, alpha: string): string {
    return '#' + alpha + normalizeHex(color).slice(1)
  }

  private light(index: number): string {
    if (this.colors.length === 4) { return this.colors[index] }
    return index % 2 ? this.lights().accent : this.lights().main
  }

  @Builder
  bloom(index: number, x: string, y: string, dx: number, dy: number) {
    Column().width('150%').height('150%').radialGradient({
      center: [x, y], radius: '62%',
      colors: [[this.shade(this.light(index), 'B0'), 0], [this.shade(this.light(index), '87'), 0.27],
        [this.shade(this.light(index), '3B'), 0.56], [this.shade(this.light(index), '0D'), 0.82],
        [this.shade(this.light(index), '00'), 1]]
    })
      .opacity(this.phase ? 0.78 : 0.62)
      .translate({ x: this.phase ? dx : -dx, y: this.phase ? dy : -dy })
      .animation({ duration: 7600, curve: Curve.EaseInOut })
  }

  @Builder
  colorLights() {
    if (this.flow) {
      this.bloom(0, '29%', '26%', 32, -18)
      this.bloom(1, '73%', '37%', -26, 42)
      this.bloom(2, '34%', '69%', -30, -38)
      this.bloom(3, '72%', '76%', 24, 28)
    } else {
      Column().width('100%').height('100%').radialGradient({
        center: ['24%', '20%'], radius: '100%',
        colors: [[this.shade(this.lights().main, '55'), 0], [this.shade(this.lights().main, '00'), 1]]
      })
    }
  }

  build() {
    Stack() {
      if (this.coverArt) {
        // Album artwork mode: a fixed dim base underneath the adjustable blurred cover.
        Column().width('100%').height('100%').linearGradient({
          angle: 155,
          colors: [[this.stops()[0], 0], [this.stops()[1], 0.54], [this.stops()[2], 1]]
        })
        if (this.artActive()) {
          Image(this.picture).width('100%').height('100%').objectFit(ImageFit.Cover)
            .scale({ x: 1.08, y: 1.08 }).blur(this.softness).opacity(0.92)
          Column().width('100%').height('100%').backgroundColor('#99000000')
        }
      } else {
        Column().width('100%').height('100%').linearGradient({
          angle: 155,
          colors: [[this.stops()[0], 0], [this.stops()[1], 0.54], [this.stops()[2], 1]]
        })
        this.colorLights()
      }
      // Cinematic falloff: the light stays strongest in the backdrop, while the title,
      // lyrics and controls sit over a progressively deeper shadow for white text contrast.
      Column().width('100%').height('100%').linearGradient({
        angle: 180,
        colors: [['#24000000', 0], ['#08000000', 0.3], ['#52000000', 0.68], ['#B8000000', 1]]
      })
    }
    .width('100%').height('100%').clip(true)
    .backgroundColor('#101827')
    .animation({ duration: this.coverArt ? 220 : 0, curve: Curve.EaseOut })
    .accessibilityLevel('no')
  }
}
