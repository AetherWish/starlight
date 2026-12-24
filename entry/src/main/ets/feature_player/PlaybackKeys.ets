import { onAccent, accent, soft } from '../common/Palette'
import { deviceInfo } from '@kit.BasicServicesKit'
import { uiMaterial } from '@kit.ArkUI'
import { PlayerViewModel } from './PlayerViewModel'
import { Mode } from '../playback_service/Policy'
import { allowGlass } from '../adaptive_layout/Layout'

class GlassPlate implements AttributeModifier<ColumnAttribute> {
  applyNormalAttribute(column: ColumnAttribute): void {
    if (deviceInfo.sdkApiVersion >= 26) {
      column.systemMaterial(new uiMaterial.ImmersiveMaterial())
    }
  }
}

@Component
export struct PlaybackKeys {
  @StorageProp('activePalette') activePalette: number = 0
  @ObjectLink player: PlayerViewModel
  @Prop reduced: boolean = false
  @Prop saving: boolean = false
  private plate: GlassPlate = new GlassPlate()

  private glass(): boolean {
    if (deviceInfo.sdkApiVersion >= 26 && allowGlass(deviceInfo.sdkApiVersion, this.reduced, this.saving)) {
      try {
        return uiMaterial.isImmersiveMaterialSupported()
      } catch {
        return false
      }
    }
    return false
  }

  @Builder
  glyph(shape: string, primary: boolean) {
    Stack() {
      Shape() {
        Path().commands(shape)
        .fill(primary ? onAccent(this.activePalette) : $r('app.color.ink')).strokeWidth(0)
      }.width(26).height(26).viewPort({ x: 0, y: 0, width: 24, height: 24 }).accessibilityLevel('no')
    }.width(26).height(26).alignContent(Alignment.Center).accessibilityLevel('no')
  }

  build() {
    Stack() {
      if (deviceInfo.sdkApiVersion >= 26 && this.glass()) {
        Column().width('100%').height(64).borderRadius(32).attributeModifier(this.plate)
      } else {
        Column().width('100%').height(64).borderRadius(32).backgroundColor($r('app.color.plate'))
      }
      Row({ space: 6 }) {
        if (this.player.count > 0) {
          Button() {
            this.glyph('M4 4H7V20H4Z M20 4L8 12L20 20Z', false)
          }.height(48).accessibilityText($r('app.string.previous')).layoutWeight(1).id('previous')
            .padding(0)
            .backgroundColor(Color.Transparent)
            .enabled(this.player.index > 1 || this.player.mode === Mode.Shuffle || this.player.mode === Mode.RepeatAll).onClick(() => this.player.move(-1))
        }
        Button() {
          this.glyph(this.player.state === 'playing' ? 'M5 4H10V20H5Z M14 4H19V20H14Z' : 'M5 4L19 12L5 20Z', true)
        }.accessibilityText(this.player.state === 'playing' ? $r('app.string.pause') :
          (this.player.state === 'completed' ? $r('app.string.again') : $r('app.string.play')))
          .id('toggle').width('34%').height(48)
          .padding(0)
          .backgroundColor(accent(this.activePalette)).fontColor(onAccent(this.activePalette))
          .onClick(() => this.player.toggle())
        if (this.player.count > 0) {
          Button() {
            this.glyph('M17 4H20V20H17Z M4 4L16 12L4 20Z', false)
          }.height(48).accessibilityText($r('app.string.next')).layoutWeight(1).id('next')
            .padding(0)
            .backgroundColor(Color.Transparent)
            .enabled(this.player.index < this.player.count || this.player.mode === Mode.Shuffle || this.player.mode === Mode.RepeatAll).onClick(() => this.player.move(1))
        }
      }.width('100%').padding(8)
    }.width('100%')
  }

}
