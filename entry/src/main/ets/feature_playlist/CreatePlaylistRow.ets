import { AppIcon } from '../common/AppIcon'
import { GlassDepth, GlassModifier } from '../common/Immersive'
import { accent, accentText, onAccent, soft } from '../common/Palette'

@Component
export struct CreatePlaylistRow {
  @StorageProp('activePalette') activePalette: number = 0
  @Prop glass: boolean = false
  @Prop busy: boolean = false
  @State editing: boolean = false
  @State name: string = ''
  onCreate: (name: string) => void = () => {}

  build() {
    Column({ space: 6 }) {
      if (this.editing) {
        Row({ space: 6 }) {
          TextInput({ text: this.name, placeholder: $r('app.string.name_list') })
            .id('newPlaylistName').layoutWeight(1).maxLength(80).defaultFocus(true)
            .onChange(value => { this.name = value })
            .onSubmit(() => { if (!this.busy && this.name.trim()) { this.onCreate(this.name.trim()) } })
          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: $r('sys.symbol.xmark'), iconSize: 16, tint: $r('app.color.ink') })
          }.width(40).height(40).padding(0).backgroundColor($r('app.color.plate'))
            .accessibilityText($r('app.string.cancel')).onClick(() => { this.editing = false; this.name = '' })
        }.width('100%')
        Button($r('app.string.create_and_add')).id('confirmCreateAndAdd').width('100%').height(42).fontSize(14)
          .enabled(!!this.name.trim()).fontColor(onAccent(this.activePalette)).backgroundColor(accent(this.activePalette))
          .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass))
          .onClick(() => this.onCreate(this.name.trim()))
      } else {
        Button() {
          Row({ space: 8 }) {
            AppIcon({ glyph: $r('sys.symbol.plus'), iconSize: 17, tint: accentText(this.activePalette) })
            Text($r('app.string.make_playlist')).fontColor(accentText(this.activePalette)).fontSize(15)
          }
        }.id('createAndAdd').width('100%').height(44).backgroundColor(soft(this.activePalette))
          .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass))
          .onClick(() => { this.editing = true })
      }
    }.width('100%').enabled(!this.busy)
  }
}
