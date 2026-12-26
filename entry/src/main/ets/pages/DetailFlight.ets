import { UIContext } from '@kit.ArkUI'
import { image } from '@kit.ImageKit'

// Both endpoints live inside contentArea. Layout coordinates deliberately omit
// ancestor transforms: the overlay inherits the same window scale as the list.
export class DetailBounds {
  coverX: number = 0
  coverY: number = 0
  side: number = 0
  titleX: number = 0
  titleY: number = 0
  titleWidth: number = 0
  titleHeight: number = 0
  font: number = 17

  static read(ui: UIContext, key: string, font: number): DetailBounds | undefined {
    const root = ui.getFrameNodeById('contentArea')
    const cover = ui.getFrameNodeById(key + '-cover')
    const title = ui.getFrameNodeById(key + '-title')
    if (!root || !cover || !title) { return undefined }
    const origin = root.getPositionToWindow()
    const art = cover.getPositionToWindow()
    const label = title.getPositionToWindow()
    const size = title.getMeasuredSize()
    const result = new DetailBounds()
    result.coverX = art.x - origin.x
    result.coverY = art.y - origin.y
    result.side = ui.px2vp(cover.getMeasuredSize().width)
    result.titleX = label.x - origin.x
    result.titleY = label.y - origin.y
    result.titleWidth = ui.px2vp(size.width)
    result.titleHeight = ui.px2vp(size.height)
    result.font = font
    if (result.side <= 0 || result.titleWidth <= 0 || result.titleHeight <= 0) { return undefined }
    return result
  }
}

export class DetailFlight {
  key: string
  title: string
  cover?: image.PixelMap
  destinationFont: number

  constructor(key: string, title: string, cover: image.PixelMap | undefined, destinationFont: number) {
    this.key = key
    this.title = title
    this.cover = cover
    this.destinationFont = destinationFont
  }
}
