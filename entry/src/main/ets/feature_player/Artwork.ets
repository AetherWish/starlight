import { image } from '@kit.ImageKit'
import { cachedCover, loadCover } from '../media_session/CoverLoader'
import { effectKit } from '@kit.ArkGraphics2D'
import { Rhythm } from '../adaptive_layout/Layout'

@Component
export struct Artwork {
  @Prop @Watch('uriChanged') uri: string = ''
  @Prop @Watch('tintChanged') tint: boolean = false
  @Prop thumbnail: boolean = false
  @Prop side: number = 0
  @Prop corner: number = 0
  onColors?: (uri: string, colors: string[]) => void
  @Link wash: string
  @Link artist: string
  @State picture: image.PixelMap | undefined = undefined
  @State loading: boolean = false
  private generation: number = 0
  private pending: Promise<void> = Promise.resolve()

  aboutToAppear(): void { this.reload() }

  aboutToDisappear(): void {
    this.generation++
    this.loading = false
    this.clear()
  }

  private clear(): void {
    const old = this.picture
    this.picture = undefined
    old?.release().catch(() => {})
  }

  // Re-reads when the audio source changes. The previous cover stays visible
  // while the next one loads, so no placeholder glyph flashes between songs.
  private reload(): void {
    const ticket = ++this.generation
    this.artist = ''
    if (!this.uri) {
      this.clear()
      this.wash = '#00000000'
      this.loading = false
      return
    }
    const hit = cachedCover(this.uri, this.side <= 56 ? 112 : (this.thumbnail ? 512 : 1024))
    if (hit) {
      const old = this.picture
      this.picture = hit
      this.loading = false
      if (old && old !== hit) {
        old.release().catch(() => {})
      }
      if ((this.side <= 56 || this.thumbnail) && !this.tint) { return }
    } else {
      if (this.side <= 56) { this.clear() }
      if (this.side > 56 && !this.thumbnail && !this.picture) {
        this.picture = cachedCover(this.uri, 512) || cachedCover(this.uri, 112)
      }
      this.loading = true
    }
    this.pending = this.pending.then(async () => {
      if (ticket === this.generation) {
        await this.load(this.uri, ticket)
      }
    }).catch(() => {
      if (ticket === this.generation) {
        this.loading = false
        this.clear()
        this.wash = '#00000000'
      }
    })
  }

  private uriChanged(): void {
    this.reload()
  }

  // Toggling the tint only recolours the ambient wash; the decoded cover is kept.
  private tintChanged(): void {
    const art = this.picture
    if (!this.tint || !art) {
      this.wash = '#00000000'
      return
    }
    this.refreshWash(art, this.generation)
  }

  // Average small patches on the already decoded cover instead of sampling isolated pixels.
  private async sampleColors(art: image.PixelMap, ticket: number): Promise<void> {
    const info = await art.getImageInfo()
    const side = Math.min(16, info.size.width, info.size.height)
    const pixels = new ArrayBuffer(side * side * 4)
    const bytes = new Uint8Array(pixels)
    const bgra = info.pixelFormat === image.PixelMapFormat.BGRA_8888
    const colors: string[] = []
    for (let i = 0; i < 4 && ticket === this.generation; i++) {
      const x = Math.round((info.size.width - side) * (i % 2 ? 0.77 : 0.23))
      const y = Math.round((info.size.height - side) * (i < 2 ? 0.23 : 0.77))
      await art.readPixels({ pixels: pixels, offset: 0, stride: side * 4,
        region: { x: x, y: y, size: { width: side, height: side } } })
      const rgb: number[] = [0, 0, 0]
      for (let j = 0; j < bytes.length; j += 4) {
        rgb[0] += bytes[j + (bgra ? 2 : 0)]
        rgb[1] += bytes[j + 1]
        rgb[2] += bytes[j + (bgra ? 0 : 2)]
      }
      colors.push('#' + rgb.map(n => Math.round(n / (side * side)).toString(16).padStart(2, '0')).join(''))
    }
    if (ticket === this.generation && this.tint) { this.onColors?.(this.uri, colors) }
  }

  private async refreshWash(art: image.PixelMap, ticket: number): Promise<void> {
    try {
      let rgb: number[] = []
      try {
        const picker = await effectKit.createColorPicker(art)
        const c = await picker.getMainColor()
        rgb = [c.red, c.green, c.blue]
      } catch {
        const info = await art.getImageInfo()
        const pixels = new ArrayBuffer(4)
        await art.readPixels({ pixels: pixels, offset: 0, stride: 4, region: {
          x: Math.floor(info.size.width / 2), y: Math.floor(info.size.height / 2), size: { width: 1, height: 1 }
        } })
        const bytes = new Uint8Array(pixels)
        rgb = info.pixelFormat === image.PixelMapFormat.BGRA_8888 ?
          [bytes[2], bytes[1], bytes[0]] : [bytes[0], bytes[1], bytes[2]]
      }
      if (ticket === this.generation && this.tint) {
        this.wash = '#28' + rgb.map((n: number) =>
          Math.round(n).toString(16).padStart(2, '0')).join('')
          if (this.onColors) { await this.sampleColors(art, ticket).catch(() => {}) }
      }
    } catch {
      if (ticket === this.generation) { this.wash = '#00000000' }
    }
  }

  private async load(uri: string, ticket: number): Promise<void> {
    const result = await loadCover(uri, this.side <= 56 ? 112 : (this.thumbnail ? 512 : 1024))
    if (ticket !== this.generation) {
      await result.cover?.release().catch(() => {})
      return
    }
    this.artist = result.artist
    const art = result.cover
    if (!art) {
      // The read finished and there is no artwork: now the app glyph is correct.
      this.clear()
      this.loading = false
      this.wash = '#00000000'
      return
    }
    const old = this.picture
    this.picture = art
    this.loading = false
    if (old && old !== art) {
      old.release().catch(() => {})
    }
    if (this.tint) {
      await this.refreshWash(art, ticket)
    } else {
      this.wash = '#00000000'
    }
  }

  build() {
    Stack() {
      if (this.picture) {
        if (this.side > 56 && !this.thumbnail) {
          Image(this.picture).width('100%').height('100%').objectFit(ImageFit.Cover).blur(26).opacity(0.56)
        }
        Image(this.picture).id('embeddedArtwork').width('100%').height('100%').objectFit(this.thumbnail || this.side <= 56 ? ImageFit.Cover : ImageFit.Contain)
      } else if (!this.loading) {
        Image($r('app.media.starlight')).width('76%').aspectRatio(1).objectFit(ImageFit.Contain)
      }
    }.width(this.thumbnail ? '100%' : this.side).constraintSize({ maxWidth: this.thumbnail ? '100%' : '95%' }).aspectRatio(1)
      .backgroundColor(this.side > 56 && this.picture ? '#20283F' : $r('app.color.plate')).borderRadius(this.corner > 0 ? this.corner : Rhythm.radius).clip(true)
      .visibility(this.side > 0 ? Visibility.Visible : Visibility.None).accessibilityLevel('no')
  }
}
