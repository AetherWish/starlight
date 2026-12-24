@Component
export struct AppIcon {
  @Prop glyph: Resource = $r('sys.symbol.music')
  @Prop iconSize: number = 22
  @Prop tint: ResourceColor = $r('app.color.ink')

  build() {
    SymbolGlyph(this.glyph)
      .fontSize(this.iconSize)
      .fontColor([this.tint])
  }
}
