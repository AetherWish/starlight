import { image } from '@kit.ImageKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { fileIo } from '@kit.CoreFileKit'
import { LibraryViewModel } from '../feature_library/LibraryViewModel'
import { AppIcon } from '../common/AppIcon'
import { cropBounds } from './PlaylistTools'

export async function choosePhoto(): Promise<image.PixelMap | undefined> {
  const options = new photoAccessHelper.PhotoSelectOptions()
  options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
  options.maxSelectNumber = 1
  try {
    const result = await new photoAccessHelper.PhotoViewPicker().select(options)
    if (!result.photoUris.length) { return undefined }
    const file = await fileIo.open(result.photoUris[0], fileIo.OpenMode.READ_ONLY)
    try {
      const src = image.createImageSource(file.fd)
      try {
        const info = await src.getImageInfo()
        const ratio = Math.min(1, 1536 / Math.max(info.size.width, info.size.height))
        return await src.createPixelMap({ editable: true, desiredSize: {
          width: Math.max(1, Math.round(info.size.width * ratio)), height: Math.max(1, Math.round(info.size.height * ratio))
        } })
      } finally {
        await src.release()
      }
    } finally {
      await fileIo.close(file)
    }
  } catch {
    throw new Error('Photo unavailable')
  }
}

export async function encodeSquare(photo: image.PixelMap, zoom: number, x: number, y: number): Promise<Uint8Array> {
  try {
    const size = (await photo.getImageInfo()).size
    const crop = cropBounds(size.width, size.height, zoom, x, y)
    await photo.crop({ x: crop[0], y: crop[1], size: { width: crop[2], height: crop[2] } })
    if (crop[2] > 512) { await photo.scale(512 / crop[2], 512 / crop[2]) }
    const packer = image.createImagePacker()
    try {
      return new Uint8Array(await packer.packToData(photo, { format: 'image/jpeg', quality: 88 }))
    } finally {
      await packer.release()
    }
  } catch {
    throw new Error('Cannot encode cover')
  }
}

@Component
export struct SavedCover {
  @ObjectLink model: LibraryViewModel
  @Prop listId: number = 0
  @Prop side: number = 0
  @State picture?: image.PixelMap = undefined
  private generation: number = 0

  aboutToAppear(): void {
    this.load(++this.generation).catch(() => {})
  }

  aboutToDisappear(): void {
    this.generation++
    this.picture?.release().catch(() => {})
    this.picture = undefined
  }

  private async load(ticket: number): Promise<void> {
    const data = await this.model.readCover(this.listId)
    if (!data.length || ticket !== this.generation) { return }
    const src = image.createImageSource(data.buffer)
    try {
      const side = this.side > 0 && this.side <= 80 ? 160 : 512
      const art = await src.createPixelMap({ desiredSize: { width: side, height: side } })
      if (ticket === this.generation) { this.picture = art } else { await art.release() }
    } finally {
      await src.release()
    }
  }

  build() {
    Stack() {
      if (this.picture) {
        Image(this.picture).id('savedCover-' + this.listId).width('100%').height('100%').objectFit(ImageFit.Cover)
      } else {
        AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 26, tint: $r('app.color.muted') })
      }
    }.width(this.side || '100%').aspectRatio(1).clip(true).borderRadius(16).backgroundColor($r('app.color.plate'))
  }
}
