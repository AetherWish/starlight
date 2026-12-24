import { bundleManager, common } from '@kit.AbilityKit'
import { GlassDepth, GlassModifier, glassEnabled } from '../common/Immersive'
import { AppIcon } from '../common/AppIcon'
import { accentText } from '../common/Palette'

@Component
export struct AboutPage {
  @StorageProp('activePalette') activePalette: number = 0
  onBack: () => void = () => {}
  @Prop reduced: boolean = false
  @Prop saving: boolean = false
  private taps: number = 0
  private lastTap: number = 0

  private tapIcon(): void {
    const now = Date.now()
    this.taps = now - this.lastTap <= 800 ? this.taps + 1 : 1
    this.lastTap = now
    if (this.taps === 5) {
      this.taps = 0
      try {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.about_surprise') })
      } catch {
        // The surprise is optional; a missing UI context must not break the page.
      }
    }
  }

  @State version: string = ''

  aboutToAppear(): void {
    try {
      this.version = bundleManager.getBundleInfoForSelfSync(0).versionName
    } catch {
      this.version = ''
    }
  }

  private async visit(url: string): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    try {
      await context.startAbility({ action: 'ohos.want.action.viewData', uri: url, bundleName: 'com.huawei.hmos.browser' })
    } catch {
      try {
        await context.startAbility({ action: 'ohos.want.action.viewData', uri: url, entities: ['entity.system.browsable'] })
      } catch {
        try {
          this.getUIContext().getPromptAction().showToast({ message: $r('app.string.browser_error') })
        } catch {
          // Keep the failed navigation silent when no toast can be displayed.
        }
      }
    }
  }

  @Builder
  profile(icon: Resource, label: Resource, url: string) {
    Button({ type: ButtonType.Circle }) {
      Image(icon).width(25).height(25).objectFit(ImageFit.Contain).fillColor($r('app.color.ink'))
    }.width(44).height(44).padding(0).backgroundColor($r('app.color.plate'))
      .accessibilityText(label).onClick(() => this.visit(url))
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Button({ type: ButtonType.Circle }) {
          AppIcon({ glyph: $r('sys.symbol.chevron_left'), iconSize: 20, tint: $r('app.color.ink') })
        }.width(44).height(44).padding(0)
          .backgroundColor(glassEnabled(this.reduced, this.saving) ? Color.Transparent : $r('app.color.plate'))
          .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, glassEnabled(this.reduced, this.saving)))
          .id('aboutBack').accessibilityText($r('app.string.back')).onClick(() => this.onBack())
        Text($r('app.string.about')).fontSize(21).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
      }.width('100%').padding(16)
      List({ space: 2 }) {
        ListItem() {
          Column({ space: 12 }) {
            Image($r('app.media.starlight')).width(96).height(96).borderRadius(24)
              .id('aboutIcon').accessibilityText($r('app.string.app_name')).onClick(() => this.tapIcon())
            Text($r('app.string.app_name')).fontSize(24).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            if (this.version) {
              Text('v' + this.version).fontSize(13).fontColor($r('app.color.muted'))
                .padding({ left: 14, right: 14, top: 5, bottom: 5 }).backgroundColor($r('app.color.plate')).borderRadius(20)
            }
          }.width('100%').padding({ top: 18, bottom: 32 })
        }
        ListItem() {
          Row({ space: 8 }) {
            Column({ space: 4 }) {
              Text($r('app.string.author_info')).fontSize(13).fontColor($r('app.color.muted'))
              Text('AetherWish').fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            this.profile($r('app.media.bilibili_line'), $r('app.string.bili_profile'), 'https://space.bilibili.com/472438370')
            this.profile($r('app.media.github_fill'), $r('app.string.git_profile'), 'https://github.com/AetherWish')
          }.width('100%').padding(16).backgroundColor($r('app.color.surface')).borderRadius({ topLeft: 20, topRight: 20 })
        }
        ListItem() {
          Column({ space: 6 }) {
            Text($r('app.string.licenses_info')).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
            Text($r('app.string.license_body')).fontSize(13).fontColor($r('app.color.muted'))
          }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor($r('app.color.surface'))
            .borderRadius({ bottomLeft: 20, bottomRight: 20 })
        }
      }.width('100%').constraintSize({ maxWidth: 620 }).layoutWeight(1).padding({ left: 16, right: 16, bottom: 24 })
      Row({ space: 8 }) {
        AppIcon({ glyph: $r('sys.symbol.checkmark_shield'), iconSize: 16, tint: accentText(this.activePalette) })
        Text($r('app.string.privacy_note'))
          .fontSize(11)
          .fontColor($r('app.color.muted'))
          .lineHeight(17)
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: '86%' })
      }
      .width('100%').justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16, top: 6, bottom: 20 })
    }.id('aboutPage').width('100%').height('100%').backgroundColor($r('app.color.canvas'))
  }
}
