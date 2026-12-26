import { common } from '@kit.AbilityKit'
import { fileIo } from '@kit.CoreFileKit'
import { image } from '@kit.ImageKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { AppIcon } from '../common/AppIcon'
import { loadCover } from '../media_session/CoverLoader'

async function savePicture(context: common.UIAbilityContext, picture: image.PixelMap): Promise<void> {
  try {
    const gallery = photoAccessHelper.getPhotoAccessHelper(context)
    try {
      const uri = await gallery.createAsset(photoAccessHelper.PhotoType.IMAGE, 'png')
      const file = await fileIo.open(uri, fileIo.OpenMode.WRITE_ONLY)
      try {
        const packer = image.createImagePacker()
        try {
          await packer.packToFile(picture, file.fd, { format: 'image/png', quality: 100 })
        } finally {
          await packer.release()
        }
      } finally {
        await fileIo.close(file)
      }
    } finally {
      await gallery.release()
    }
  } catch {
    throw new Error('Cannot save cover')
  }
}

@Component
export struct CoverViewer {
  @Prop uri: string = ''
  @Prop topInset: number = 0
  @Prop bottomInset: number = 0
  @Prop leftInset: number = 0
  @Prop rightInset: number = 0
  closeViewer: () => void = () => {}
  @State picture?: image.PixelMap = undefined
  @State loading: boolean = true
  private closed: boolean = false
  private writing: boolean = false

  aboutToAppear(): void {
    this.load()
  }

  aboutToDisappear(): void {
    this.closed = true
    this.picture?.release().catch(() => {})
  }

  private async load(): Promise<void> {
    try {
      const result = await loadCover(this.uri, 1024)
      if (this.closed) {
        await result.cover?.release().catch(() => {})
      } else {
        this.picture = result.cover
      }
    } catch {
      // Missing or inaccessible artwork shares the same empty state.
    } finally {
      if (!this.closed) { this.loading = false }
    }
  }

  private async save(): Promise<void> {
    if (!this.picture || this.writing || this.closed) { return }
    this.writing = true
    const ui = this.getUIContext()
    let message = $r('app.string.cover_failed')
    try {
      // Closing the modal must not release the image being encoded.
      const copy = this.picture.cloneSync()
      try {
        await savePicture(ui.getHostContext() as common.UIAbilityContext, copy)
        message = $r('app.string.cover_saved')
      } finally {
        await copy.release().catch(() => {})
      }
    } catch {
      // Keep the generic failure message free of media identifiers.
    } finally {
      this.writing = false
      if (!this.closed) {
        try { ui.getPromptAction().showToast({ message: message }) } catch { /* Window closed. */ }
      }
    }
  }

  build() {
    Stack() {
      if (this.picture) {
        Image(this.picture).width('100%').height('100%').objectFit(ImageFit.Contain)
      } else if (this.loading) {
        LoadingProgress().width(36).height(36).color(Color.White)
      } else {
        Text($r('app.string.cover_missing')).fontColor(Color.White).padding(24)
      }
      Column() {
        Button({ type: ButtonType.Circle }) {
          AppIcon({ glyph: $r('sys.symbol.xmark'), iconSize: 20, tint: Color.White })
        }.width(48).height(48).padding(0).backgroundColor('#333333')
          .alignSelf(ItemAlign.Start).accessibilityText($r('app.string.close_panel'))
          .onClick(() => this.closeViewer())
        Blank()
        if (this.picture && canIUse('SystemCapability.FileManagement.PhotoAccessHelper.Core')) {
          Row() {
            SaveButton({ icon: SaveIconStyle.LINES, buttonType: ButtonType.Circle })
              .width(48).height(48).iconSize(24).iconColor(Color.White).backgroundColor('#333333')
              .onClick((_event: ClickEvent, result: SaveButtonOnClickResult) => {
                if (result === SaveButtonOnClickResult.SUCCESS) { this.save() }
              })
          }.alignSelf(ItemAlign.End).accessibilityText($r('app.string.cover_save'))
        }
      }.width('100%').height('100%')
        .padding({ top: this.topInset + 16, bottom: this.bottomInset + 16,
          left: this.leftInset + 16, right: this.rightInset + 16 })
    }.width('100%').height('100%').backgroundColor(Color.Black)
  }
}
