import { RectShape } from '@kit.ArkUI'
import { onAccent, accent, soft } from '../common/Palette'
import { AppIcon } from '../common/AppIcon'
import { GlassDepth, glassEnabled, GlassModifier } from '../common/Immersive'
import { preloadPlayerCover } from '../media_session/CoverLoader'
import { Artwork } from './Artwork'
import { PlayerViewModel } from './PlayerViewModel'
import { slideEnter, slideExit, slideResistance, swipeDirection } from './SwipeMotion'

const MINIPLAYER_ID: string = 'miniPlayer'
const SWIPE_DISTANCE: number = 18

@Component
export struct MiniPlayer {
  @StorageProp('activePalette') activePalette: number = 0
  @ObjectLink player: PlayerViewModel
  @Link wash: string
  @Link artist: string
  @Prop tint: boolean = true
  @Prop reduced: boolean = false
  @Prop saving: boolean = false
  @Prop compact: boolean = false
  @Prop folded: boolean = false
  @Prop playerSharedTransition: boolean = false
  @Prop @Watch('trackArrived') trackRevision: number = 0
  @State slideX: number = 0
  onOpen: () => void = () => {}
  onQueue: () => void = () => {}
  private switching: boolean = false
  private pendingDir: number = 0
  private resetTimer: number = -1

  aboutToDisappear(): void {
    this.clearResetTimer()
    this.switching = false
    this.pendingDir = 0
  }

  private clearResetTimer(): void {
    if (this.resetTimer !== -1) {
      clearTimeout(this.resetTimer)
      this.resetTimer = -1
    }
  }

  private motionDuration(ms: number): number {
    return this.reduced || this.saving ? 0 : ms
  }

  private followSwipe(offsetX: number): void {
    if (this.switching) {
      return
    }
    this.slideX = (this.reduced || this.saving) ? 0 : slideResistance(offsetX)
  }

  private finishSwipe(offsetX: number): void {
    if (this.switching) {
      return
    }
    const dir = swipeDirection(offsetX)
    if (dir === 0) {
      this.settle()
      return
    }
    this.switching = true
    this.pendingDir = dir
    const exit = slideExit(dir)
    this.getUIContext().animateTo({ duration: this.motionDuration(140), curve: Curve.EaseIn },
      () => { this.slideX = exit })
    this.player.move(dir)
    // If the queue has no next track (or the switch fails), settle the track back.
    this.clearResetTimer()
    this.resetTimer = setTimeout(() => {
      this.resetTimer = -1
      if (this.switching) {
        this.switching = false
        this.pendingDir = 0
        this.settle()
      }
    }, this.motionDuration(140) + 900)
  }

  private cancelSwipe(): void {
    if (!this.switching) {
      this.settle()
    }
  }

  private settle(): void {
    if (this.slideX === 0) {
      return
    }
    this.getUIContext().animateTo({ duration: this.motionDuration(180), curve: Curve.EaseOut },
      () => { this.slideX = 0 })
  }

  // The new track's cover and labels slide in from the side the swipe was travelling toward.
  trackArrived(): void {
    if (!this.switching) {
      return
    }
    this.clearResetTimer()
    const dir = this.pendingDir
    this.switching = false
    this.pendingDir = 0
    if ((this.reduced || this.saving)) {
      this.slideX = 0
      return
    }
    this.slideX = slideEnter(dir)
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, () => { this.slideX = 0 })
  }

  private glass(): boolean {
    return glassEnabled(this.reduced, this.saving)
  }

  private barHeight(): number {
    if (this.compact) {
      return 48
    }
    return this.folded ? 52 : 58
  }

  @Builder
  body() {
    Row({ space: this.compact ? 4 : 7 }) {
      Stack({ alignContent: Alignment.Start }) {
        Row({ space: this.compact ? 4 : 7 }) {
          Stack() {
            Artwork({
              uri: this.player.uri,
              tint: this.tint && !this.saving,
              side: this.compact ? 38 : 44,
              corner: 24,
              artist: $artist,
              wash: $wash
            })
          }.width(this.compact ? 38 : 44).aspectRatio(1)
            .geometryTransition(this.saving || this.reduced ? '' : 'nowCover')

          Column({ space: 2 }) {
            Text(this.player.title || $r('app.string.now_here'))
              .geometryTransition(this.saving || this.reduced ? '' : 'nowTitle')
              .fontSize(this.compact ? 13 : 14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ink'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.player.uri ? (this.player.artist || $r('app.string.unknown_artist')) : $r('app.string.mini_hint'))
              .geometryTransition(this.saving || this.reduced ? '' : 'nowArtist')
              .fontSize(this.compact ? 10 : 11)
              .fontColor($r('app.color.muted'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          .clip(this.slideX !== 0)
        }.width('100%').translate({ x: this.slideX })
      }.id('miniTrack').layoutWeight(1).clip(this.slideX !== 0)
        .onTouch((event: TouchEvent) => {
          if (!this.saving && event.type === TouchType.Down) { preloadPlayerCover(this.player.uri) }
        })

      Button({ type: ButtonType.Circle }) {
        AppIcon({
          glyph: this.player.state === 'playing' ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'),
          iconSize: this.compact ? 21 : 23,
          tint: onAccent(this.activePalette)
        })
      }
      .id('miniToggle')
      .width(this.compact ? 36 : 40)
      .height(this.compact ? 36 : 40)
      .padding(0)
      .backgroundColor(accent(this.activePalette))
      .accessibilityText(this.player.state === 'playing' ? $r('app.string.pause') : $r('app.string.play'))
      .onClick(() => {
        this.player.toggle()
      })


      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.list_bullet'), iconSize: this.compact ? 20 : 22, tint: $r('app.color.ink') })
      }
      .id('miniQueue')
      .width(this.compact ? 34 : 38)
      .height(this.compact ? 34 : 38)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.queue'))
      .onClick(() => {
        this.onQueue()
      })
    }
    .width('100%')
    .padding({
      left: this.compact ? 9 : 12,
      right: this.compact ? 5 : 7,
      top: this.compact ? 4 : (this.folded ? 3 : 6),
      bottom: this.compact ? 4 : (this.folded ? 3 : 6)
    })
    .onClick(() => {
      this.onOpen()
    })

    // Inset the track itself at the capsule tangent, without clipping shared artwork.
    Row() {
      Progress({
        value: Math.max(0, this.player.position),
        total: Math.max(1, this.player.duration),
        type: ProgressType.Linear
      })
        .layoutWeight(1).height(2)
        .color(accent(this.activePalette))
        .backgroundColor($r('app.color.line'))
        .style({ strokeWidth: 2 })
    }.width('100%').height(2).padding({ left: this.barHeight() / 2, right: this.barHeight() / 2 }).clip(true)
  }

  @Builder
  root() {
    if (this.glass()) {
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
          this.body()
        }.width('100%')
      }
      .width('100%')
      .height(this.barHeight())
      .borderRadius(32)
      .clipShape(this.playerSharedTransition ? undefined : new RectShape({ width: '100%', height: '100%', radius: 32 }))
      .attributeModifier(new GlassModifier(GlassDepth.Regular, true))
      .clip(this.slideX !== 0)
      .id(MINIPLAYER_ID)
      .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: SWIPE_DISTANCE })
        .onActionUpdate((event: GestureEvent) => {
          this.followSwipe(event.offsetX)
        })
        .onActionEnd((event: GestureEvent) => {
          this.finishSwipe(event.offsetX)
        })
        .onActionCancel(() => {
          this.cancelSwipe()
        }))
    } else {
      Column() {
        this.body()
      }
      .width('100%')
      .height(this.barHeight())
      .borderRadius(32)
      .backgroundColor($r('app.color.surface'))
      .border({ width: 1, color: $r('app.color.line') })
      .shadow({ radius: this.reduced || this.saving ? 0 : 18, color: '#120E2E28', offsetY: 4 })
      .clip(this.slideX !== 0)
      .id(MINIPLAYER_ID)
      .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: SWIPE_DISTANCE })
        .onActionUpdate((event: GestureEvent) => {
          this.followSwipe(event.offsetX)
        })
        .onActionEnd((event: GestureEvent) => {
          this.finishSwipe(event.offsetX)
        })
        .onActionCancel(() => {
          this.cancelSwipe()
        }))
    }
  }

  build() {
    this.root()
  }
}
