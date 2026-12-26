import { parseHex, themeHex } from '../common/Hex'
import { onAccent, accent, accentText, soft } from '../common/Palette'
import { AppIcon } from '../common/AppIcon'
import { GlassDepth, glassEnabled, GlassModifier } from '../common/Immersive'
import { LibraryViewModel } from '../feature_library/LibraryViewModel'
import { PlayerViewModel } from '../feature_player/PlayerViewModel'
import { pickerLimited, supportsFolders } from '../music_library/FolderSupport'

@Component
export struct SettingsPage {
  @StorageProp('activePalette') activePalette: number = 0
  onTravel: (dy: number) => void = () => {}
  @ObjectLink model: LibraryViewModel
  @ObjectLink player: PlayerViewModel
  @Link tint: boolean
  @Link reduced: boolean
  @Link flow: boolean
  @Link coverArtBackground: boolean
  @Link artBlur: number
  @Link saving: boolean
  @Prop compact: boolean = false
  @Prop split: boolean = false
  @Prop bottomClearance: number = 0
  appearanceChanged: () => void = () => {}
  @State fadeDraft: number = 0
  @State hexInput: string = ''
  @State invalidHex: boolean = false
  @State showHex: boolean = false

  private choosePalette(index: number): void {
    if (index < 0) {
      this.showHex = true
      this.invalidHex = true
      return
    }
    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut }, () => {
      this.invalidHex = false
      this.tint = false
      this.hexInput = themeHex(index)
      this.showHex = index >= 16
    })
    this.appearanceChanged()
    this.player.option('palette', index)
  }

  private showCustomInput(): void {
    this.invalidHex = false
    this.showHex = true
    if (!this.tint && this.player.palette >= 16) {
      this.hexInput = themeHex(this.player.palette)
    }
  }

  private hexVisible(): boolean {
    return this.showHex || (!this.tint && this.player.palette >= 16)
  }


  private glass(): boolean {
    return glassEnabled(this.reduced, this.saving)
  }

  private chooseBackdrop(art: boolean): void {
    if (this.coverArtBackground === art) {
      return
    }
    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut }, () => {
      this.coverArtBackground = art
    })
    this.appearanceChanged()
  }

  private folders(): boolean {
    return supportsFolders() && !pickerLimited() && !this.model.folderUnavailable
  }

  private async confirmRestore(): Promise<void> {
    const name = await this.model.chooseBackup()
    if (!name) { return }
    try {
      this.getUIContext().showAlertDialog({
        title: $r('app.string.restore_library'),
        message: $r('app.string.restore_warning'),
        autoCancel: false,
        primaryButton: {
          value: $r('app.string.cancel'), action: () => this.model.discardBackup(name)
        },
        secondaryButton: {
          value: $r('app.string.restore_library'), fontColor: accentText(this.activePalette),
          action: () => { this.model.snapshot(name) }
        }
      })
    } catch {
      this.model.discardBackup(name)
    }
  }

  private backupStatusText(): Resource {
    if (this.model.status === 'working') { return $r('app.string.backup_working') }
    if (this.model.status === 'backedUp') {
      return $r('app.string.backup_ok')
    }
    if (this.model.status === 'restored') {
      return $r('app.string.restore_ok')
    }
    if (this.model.status === 'invalidBackup') {
      return $r('app.string.invalid_backup')
    }
    if (this.model.status === 'backupFailed') {
      return $r('app.string.backup_failed')
    }
    return $r('app.string.backup_note')
  }

  @Builder
  sectionTitle(title: Resource) {
    Column({ space: 3 }) {
      Text(title)
        .fontSize(this.compact ? 15 : 16)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ink'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 4, right: 4 })
  }

  @Builder
  actionRowContent(icon: Resource, title: Resource, detail: Resource, primary: boolean) {
    Stack() {
      AppIcon({ glyph: icon, iconSize: this.compact ? 18 : 20, tint: primary ? onAccent(this.activePalette) : accentText(this.activePalette) })
    }
    .width(this.compact ? 34 : 38)
    .height(this.compact ? 34 : 38)
    .borderRadius(this.compact ? 11 : 13)
    .backgroundColor(primary ? accent(this.activePalette) : soft(this.activePalette))

    Column({ space: 2 }) {
      Text(title)
        .fontSize(this.compact ? 13 : 14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ink'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(detail)
        .fontSize(this.compact ? 10 : 11)
        .fontColor($r('app.color.muted'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)

    AppIcon({ glyph: $r('sys.symbol.chevron_right'), iconSize: 15, tint: $r('app.color.muted') })
  }

  @Builder
  actionRow(icon: Resource, title: Resource, detail: Resource, primary: boolean, testId: string,
    enabled: boolean, action: () => void) {
    if (this.glass()) {
      Row({ space: 11 }) {
        this.actionRowContent(icon, title, detail, primary)
      }
      .id(testId)
      .width('100%')
      .constraintSize({ minHeight: this.compact ? 48 : 56 })
      .padding({ left: 8, right: 8, top: 7, bottom: 7 })
      .borderRadius(16)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint'), true, false))
      .opacity(enabled ? 1 : 0.48)
      .onClick(() => {
        if (enabled) {
          action()
        }
      })
    } else {
      Row({ space: 11 }) {
        this.actionRowContent(icon, title, detail, primary)
      }
      .id(testId)
      .width('100%')
      .constraintSize({ minHeight: this.compact ? 48 : 56 })
      .padding({ left: 8, right: 8, top: 7, bottom: 7 })
      .borderRadius(16)
      .backgroundColor($r('app.color.surface'))
      .opacity(enabled ? 1 : 0.48)
      .onClick(() => {
        if (enabled) {
          action()
        }
      })
    }
  }

  @Builder
  switchContent() {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Text($r('app.string.motion_label'))
          .fontSize(this.compact ? 13 : 14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink'))
        Text($r('app.string.motion_hint'))
          .fontSize(this.compact ? 10 : 11)
          .fontColor($r('app.color.muted'))
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.reduced })
        .selectedColor(accent(this.activePalette))
        .onChange((value: boolean) => {
          this.reduced = value
          this.appearanceChanged()
        })
    }.width('100%').constraintSize({ minHeight: this.compact ? 46 : 54 }).padding({ left: 8, right: 4 })
  }

  @Builder
  switchCard() {
    if (this.glass()) {
      Column() {
        this.switchContent()
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .borderRadius(18)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint')))
    } else {
      Column() {
        this.switchContent()
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .backgroundColor($r('app.color.surface'))
      .border({ width: 1, color: $r('app.color.line') })
      .borderRadius(18)
    }
  }

  @Builder
  backdropCard() {
    Column({ space: 9 }) {
      Text($r('app.string.player_bg_title')).fontSize(this.compact ? 13 : 14)
        .fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).width('100%')
      Text($r('app.string.player_bg_hint')).fontSize(this.compact ? 10 : 11).lineHeight(this.compact ? 15 : 17)
        .fontColor($r('app.color.muted')).width('100%')
      Row({ space: 8 }) {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 6 }) {
            AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 17,
              tint: this.coverArtBackground ? onAccent(this.activePalette) : $r('app.color.ink') })
            Text($r('app.string.player_bg_art')).fontSize(this.compact ? 12 : 13)
              .fontColor(this.coverArtBackground ? onAccent(this.activePalette) : $r('app.color.ink'))
          }
        }
        .id('backdropArt').layoutWeight(1).height(40).padding(0)
        .backgroundColor(this.coverArtBackground ? accent(this.activePalette) : $r('app.color.plate'))
        .border({ width: this.coverArtBackground ? 0 : 1, color: $r('app.color.line') })
        .onClick(() => this.chooseBackdrop(true))
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 6 }) {
            AppIcon({ glyph: $r('sys.symbol.paintpalette'), iconSize: 17,
              tint: !this.coverArtBackground ? onAccent(this.activePalette) : $r('app.color.ink') })
            Text($r('app.string.player_bg_color')).fontSize(this.compact ? 12 : 13)
              .fontColor(!this.coverArtBackground ? onAccent(this.activePalette) : $r('app.color.ink'))
          }
        }
        .id('backdropColor').layoutWeight(1).height(40).padding(0)
        .backgroundColor(!this.coverArtBackground ? accent(this.activePalette) : $r('app.color.plate'))
        .border({ width: !this.coverArtBackground ? 0 : 1, color: $r('app.color.line') })
        .onClick(() => this.chooseBackdrop(false))
      }.width('100%')
      Divider().color($r('app.color.line')).strokeWidth(1)
      if (this.coverArtBackground) {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text($r('app.string.player_bg_blur')).fontSize(this.compact ? 12 : 13)
              .fontColor($r('app.color.ink')).layoutWeight(1)
            Text(Math.round(this.artBlur).toString()).fontSize(12).fontWeight(FontWeight.Medium)
              .fontColor(accentText(this.activePalette))
          }.width('100%')
          Slider({ value: this.artBlur, min: 0, max: 80, step: 4 })
            .id('backdropBlur')
            .width('100%')
            .trackThickness(5)
            .trackColor($r('app.color.line'))
            .selectedColor(accent(this.activePalette))
            .blockColor(accent(this.activePalette))
            .onChange((value: number, mode: SliderChangeMode) => {
              this.artBlur = Math.max(0, Math.min(80, Math.round(value)))
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.appearanceChanged()
              }
            })
        }.width('100%').padding({ top: 2 })
      } else {
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text($r('app.string.flow_bg'))
              .fontSize(this.compact ? 13 : 14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ink'))
            Text($r('app.string.flow_hint'))
              .fontSize(this.compact ? 10 : 11)
              .fontColor($r('app.color.muted'))
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.flow && !this.reduced }).id('backdropFlow')
            .selectedColor(accent(this.activePalette))
            .enabled(!this.reduced)
            .onChange((value: boolean) => {
              this.flow = value
              this.appearanceChanged()
            })
        }.width('100%').constraintSize({ minHeight: this.compact ? 46 : 54 }).padding({ left: 2, right: 2 })
          .opacity(this.reduced ? 0.48 : 1)
      }
    }
    .width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.surface'))
    .border(this.glass() ? { width: 0, color: Color.Transparent } : { width: 1, color: $r('app.color.line') })
    .borderRadius(18)
    .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint'), this.glass()))
  }

  @Builder
  optionRow(title: Resource, detail: Resource, testId: string, checked: boolean, action: (value: boolean) => void) {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Text(title)
          .fontSize(this.compact ? 13 : 14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink'))
        Text(detail)
          .fontSize(this.compact ? 10 : 11)
          .fontColor($r('app.color.muted'))
          .maxLines(2)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: checked }).id(testId)
        .selectedColor(accent(this.activePalette))
        .onChange((value: boolean) => {
          action(value)
        })
    }.width('100%').constraintSize({ minHeight: this.compact ? 46 : 54 }).padding({ left: 8, right: 4 })
  }

  @Builder
  themeContent() {
    Row({ space: 12 }) {
      Text($r('app.string.palette')).fontSize(this.compact ? 13 : 14).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ink')).layoutWeight(1)
      ForEach(['#254C71', '#694276', '#24655F'], (color: string, index: number) => {
        Button({ type: ButtonType.Circle }).id('palette-' + index).width(38).height(38).padding(0).backgroundColor(color)
          .border({ width: !this.tint && this.player.palette === index ? 3 : 0, color: $r('app.color.ink') })
          .accessibilityText(color)
          .onClick(() => this.choosePalette(index))
      })
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.plus'), iconSize: 18,
          tint: !this.tint && this.player.palette >= 16 ? onAccent(this.player.palette) : accentText(this.activePalette) })
      }
      .id('customPalette').width(38).height(38).padding(0)
      .backgroundColor(!this.tint && this.player.palette >= 16 ? accent(this.player.palette) : soft(this.activePalette))
      .border({ width: !this.tint && this.player.palette >= 16 ? 2 : 0, color: $r('app.color.ink') })
      .accessibilityText($r('app.string.custom_theme'))
      .onClick(() => this.showCustomInput())
    }.width('100%').constraintSize({ minHeight: 46 }).padding({ left: 8, right: 4 })

    if (this.hexVisible()) {
      Divider().color($r('app.color.line')).strokeWidth(1).margin({ left: 8, right: 8 })
      Row({ space: 8 }) {
        TextInput({ text: this.hexInput, placeholder: themeHex(this.player.palette) }).id('hexTheme')
          .layoutWeight(1).height(42).maxLength(8).fontColor($r('app.color.ink'))
          .placeholderColor($r('app.color.muted')).backgroundColor($r('app.color.plate'))
          .borderRadius(13).onChange(value => {
            this.hexInput = value
            this.invalidHex = false
          }).onSubmit(() => this.choosePalette(parseHex(this.hexInput)))
        Button($r('app.string.hex_apply'), { type: ButtonType.Capsule }).id('applyTheme').height(42)
          .fontSize(this.compact ? 13 : 14).backgroundColor(accent(this.activePalette)).fontColor(onAccent(this.activePalette))
          .onClick(() => this.choosePalette(parseHex(this.hexInput)))
      }.width('100%').padding({ left: 8, right: 4, top: 4, bottom: this.invalidHex ? 0 : 6 })
      if (this.invalidHex) {
        Text($r('app.string.hex_hint')).fontSize(this.compact ? 10 : 11).fontColor($r('app.color.ink'))
          .padding({ left: 8, right: 8, bottom: 8 })
      }
    }

    Divider().color($r('app.color.line')).strokeWidth(1).margin({ left: 8, right: 8 })

    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Text($r('app.string.art_theme'))
          .fontSize(this.compact ? 13 : 14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink'))
        Text($r('app.string.tint_hint'))
          .fontSize(this.compact ? 10 : 11)
          .fontColor($r('app.color.muted'))
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.tint }).id('artTint')
        .selectedColor(accent(this.activePalette))
        .onChange((value: boolean) => {
          this.tint = value
          if (value) {
            this.showHex = false
            this.invalidHex = false
          }
          this.appearanceChanged()
        })
    }.width('100%').constraintSize({ minHeight: this.compact ? 46 : 54 }).padding({ left: 8, right: 4 })
  }

  @Builder
  themeCard() {
    if (this.glass()) {
      Column() {
        this.themeContent()
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .borderRadius(18)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint')))
    } else {
      Column() {
        this.themeContent()
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .backgroundColor($r('app.color.surface'))
      .border({ width: 1, color: $r('app.color.line') })
      .borderRadius(18)
    }
  }

  @Builder
  playOptionsContent() {
    this.optionRow($r('app.string.auto_start_title'), $r('app.string.auto_start'), 'autoStart', this.player.autoStart,
      (value: boolean) => { this.player.option('autoStart', value ? 1 : 0) })
    Divider().color($r('app.color.line')).strokeWidth(1).margin({ left: 8, right: 8 })
    this.optionRow($r('app.string.preload_title'), $r('app.string.preload'), 'preload', this.player.preload,
      (value: boolean) => { this.player.option('preload', value ? 1 : 0) })
    Divider().color($r('app.color.line')).strokeWidth(1).margin({ left: 8, right: 8 })
    this.optionRow($r('app.string.transport_fade'), $r('app.string.transport_hint'), 'transportFade', this.player.transportFade,
      (value: boolean) => { this.player.option('transportFade', value ? 1 : 0) })
    Divider().color($r('app.color.line')).strokeWidth(1)
    this.optionRow($r('app.string.fade_title'), $r('app.string.fade'), 'fade', this.player.fade,
      (value: boolean) => { this.player.option('fade', value ? 1 : 0) })
    if (this.player.fade) {
      Row({ space: 8 }) {
        Slider({ value: this.fadeDraft || this.player.fadeSeconds, min: 1, max: 15, step: 1 })
          .id('fadeSeconds').layoutWeight(1).selectedColor(accent(this.activePalette))
          .onChange((n: number, mode: SliderChangeMode) => {
            this.fadeDraft = Math.round(n)
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.player.option('fadeSeconds', this.fadeDraft)
            }
          })
        Text($r('app.string.fade_seconds', this.fadeDraft || this.player.fadeSeconds))
          .fontSize(13).fontColor($r('app.color.ink'))
      }.width('100%').padding({ left: 12, right: 16, bottom: 12 })
    }
  }

  @Builder
  playOptionsCard() {
    if (this.glass()) {
      Column() {
        this.playOptionsContent()
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .borderRadius(18)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint')))
    } else {
      Column() {
        this.playOptionsContent()
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .backgroundColor($r('app.color.surface'))
      .border({ width: 1, color: $r('app.color.line') })
      .borderRadius(18)
    }
  }

  onAbout: () => void = () => {}
  @Prop handEnabled: boolean = true
  @Prop rotation: number = 0
  chooseHand: (value: boolean) => void = () => {}
  chooseRotation: (value: number) => void = () => {}
  private rotations: Resource[] = [$r('app.string.rotation_system'), $r('app.string.rotation_auto'),
    $r('app.string.rotation_landscape'), $r('app.string.rotation_portrait')]

  @Builder
  rotationMenu() {
    Menu() {
      ForEach(this.rotations, (label: Resource, i: number) => {
        MenuItem({ content: label }).selected(this.rotation === i).onClick(() => this.chooseRotation(i))
      }, (label: Resource) => label.id.toString())
    }
  }

  @Builder
  modeMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.mode_auto') }).selected(this.displayMode === -1)
        .onClick(() => this.chooseMode(-1))
      MenuItem({ content: $r('app.string.mode_light') }).selected(this.displayMode === 1)
        .onClick(() => this.chooseMode(1))
      MenuItem({ content: $r('app.string.mode_dark') }).selected(this.displayMode === 0)
        .onClick(() => this.chooseMode(0))
    }
  }

  private modeLabel(): Resource {
    return this.displayMode === -1 ? $r('app.string.mode_auto') :
      (this.displayMode === 1 ? $r('app.string.mode_light') : $r('app.string.mode_dark'))
  }

  @Builder
  choiceContent() {
    Row({ space: 8 }) {
      Text($r('app.string.display_mode')).fontSize(14).fontColor($r('app.color.ink')).layoutWeight(1)
      Button(this.modeLabel()).id('displayModeMenu').fontSize(13).backgroundColor(soft(this.activePalette))
        .fontColor(accentText(this.activePalette)).bindMenu(this.modeMenu())
    }.width('100%').padding(12)

    Divider().color($r('app.color.line')).strokeWidth(1).margin({ left: 12, right: 12 })

    Row({ space: 8 }) {
      Text($r('app.string.rotation_title')).fontSize(14).fontColor($r('app.color.ink')).layoutWeight(1)
      Button(this.rotations[this.rotation]).fontSize(13).backgroundColor(soft(this.activePalette))
        .fontColor(accentText(this.activePalette)).bindMenu(this.rotationMenu())
    }.width('100%').padding(12)

    Divider().color($r('app.color.line')).strokeWidth(1).margin({ left: 12, right: 12 })

    this.optionRow($r('app.string.hand_title'), $r('app.string.hand_hint'), 'handEnabled', this.handEnabled,
      (value: boolean) => this.chooseHand(value))
  }

  @Builder
  choiceCard() {
    if (this.glass()) {
      Column() {
        this.choiceContent()
      }
      .width('100%').padding({ top: 2, bottom: 2 })
      .borderRadius(18)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint')))
    } else {
      Column() {
        this.choiceContent()
      }
      .width('100%').padding({ top: 2, bottom: 2 })
      .backgroundColor($r('app.color.surface'))
      .border({ width: 1, color: $r('app.color.line') })
      .borderRadius(18)
    }
  }

  @Prop displayMode: number = -1
  chooseMode: (mode: number) => void = () => {}

  build() {
    this.settingsList()
  }

  @Builder
  settingsList() {
    Scroll() {
      Column({ space: this.compact ? 10 : 16 }) {
        Column({ space: 3 }) {
          Text($r('app.string.settings'))
            .fontSize(this.compact ? 25 : 30)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ top: this.compact ? 6 : (this.split ? 20 : 14), bottom: this.compact ? 0 : 4 })

        this.sectionTitle($r('app.string.appearance'))
        this.choiceCard()
        this.switchCard()
        this.themeCard()
        this.backdropCard()
        this.sectionTitle($r('app.string.play_options'))
        this.playOptionsCard()

        this.sectionTitle($r('app.string.local_playback'))
        Column({ space: 6 }) {
          this.actionRow($r('sys.symbol.headphones'), $r('app.string.pick'), $r('app.string.pick_hint'), true, 'pick',
            true, () => {
              this.player.choose()
            })
          if (this.player.canRestore) {
            this.actionRow($r('sys.symbol.clock_arrow_2_circlepath'), $r('app.string.restore'), $r('app.string.restore_hint'), false, 'restore',
              true, () => {
                this.player.restore()
              })
          }
          if (this.player.canResume) {
            this.actionRow($r('sys.symbol.play_fill'), $r('app.string.resume'), $r('app.string.resume_hint'), false, 'resume',
              true, () => {
                this.player.resume()
              })
          }
        }.width('100%')

        this.sectionTitle($r('app.string.library_import'))
        Column({ space: 6 }) {
          this.actionRow($r('sys.symbol.doc_plaintext_and_folder'), $r('app.string.import_files'), $r('app.string.import_files_hint'), true, 'importFiles',
            !this.model.busy, () => {
              this.model.pick(false, false)
            })
          if (this.folders()) {
            this.actionRow($r('sys.symbol.folder_fill'), $r('app.string.import_folder'), $r('app.string.import_folder_hint'), false, 'importFolder',
              !this.model.busy, () => {
                this.model.pick(true, false)
              })
          }
          if (this.model.folderUnavailable) {
            Text($r('app.string.folder_unavailable'))
              .id('folderLimit')
              .fontSize(11)
              .fontColor($r('app.color.ink'))
              .padding({ left: 6, right: 6 })
          }
          if (this.model.scanning) {
            Button($r('app.string.cancel_scan', this.model.processed), { type: ButtonType.Capsule })
              .id('cancel')
              .height(36)
              .fontSize(12)
              .fontColor($r('app.color.ink'))
              .backgroundColor($r('app.color.plate'))
              .onClick(() => {
                this.model.cancel()
              })
          } else if (this.model.status === 'rescanned' || this.model.processed > 0) {
            Text(this.model.status === 'rescanned' ?
              $r('app.string.rescan_result', this.model.processed - this.model.duplicates - this.model.failures,
                this.model.duplicates, this.model.skipped, this.model.failures) :
              $r('app.string.summary', this.model.processed, this.model.duplicates, this.model.failures, this.model.temporary))
              .id('scanResult')
              .fontSize(12)
              .fontColor($r('app.color.muted'))
              .padding({ left: 6, right: 6, top: 2 })
          }
        }.width('100%')

        this.sectionTitle($r('app.string.maintenance'))
        Column({ space: 6 }) {
          this.actionRow($r('sys.symbol.magnifyingglass'), $r('app.string.rescan'), $r('app.string.rescan_hint'), false, 'rescan',
            !this.model.busy, () => {
              this.model.pick(true, true)
            })
          this.actionRow($r('sys.symbol.square_and_arrow_down'), $r('app.string.backup_library'), $r('app.string.backup_hint'), false, 'backupLibrary',
            !this.model.busy, () => {
              this.model.snapshot()
            })
          this.actionRow($r('sys.symbol.clock_arrow_2_circlepath'), $r('app.string.restore_library'), $r('app.string.restore_backup_hint'), false, 'restoreLibrary',
            !this.model.busy, () => {
              this.confirmRestore()
            })
          Text(this.backupStatusText())
            .id('backupStatus')
            .fontSize(11)
            .fontColor(this.model.status === 'error' ? $r('app.color.ink') : $r('app.color.muted'))
            .lineHeight(17)
            .padding({ left: 6, right: 6, top: 3 })
        }.width('100%')

        this.actionRow($r('sys.symbol.info_circle'), $r('app.string.about'), $r('app.string.about_hint'),
          false, 'aboutApp', true, () => this.onAbout())
      }
      .width('100%')
      .constraintSize({ maxWidth: 700 })
      .padding({
        left: this.split ? 20 : 16,
        right: this.split ? 20 : 16,
        top: this.compact ? 4 : 8,
        bottom: 8 + this.bottomClearance
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .id('settingsScroll').scrollBar(BarState.Off)
    .onDidScroll((dy: number) => this.onTravel(dy))
    .edgeEffect(EdgeEffect.Spring)
  }
}
