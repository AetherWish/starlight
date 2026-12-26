import { SelectionBrush, paintIds } from '../common/SelectionBrush'
import { image } from '@kit.ImageKit'
import { MemberEditor } from './MemberEditor'
import { choosePhoto, encodeSquare, SavedCover } from './PlaylistCover'
import { moveSelected } from './PlaylistTools'
import { onAccent, accent, accentText, soft } from '../common/Palette'
import { clockText } from '../adaptive_layout/Layout'
import { AppIcon } from '../common/AppIcon'
import { GlassDepth, applySheetMaterial, glassEnabled, GlassModifier } from '../common/Immersive'
import { Artwork } from '../feature_player/Artwork'
import { LibraryViewModel } from '../feature_library/LibraryViewModel'
import { PlayerViewModel } from '../feature_player/PlayerViewModel'
import { PlaylistTooLarge } from '../music_library/LocalFile'
import { Track } from '../music_library/Models'
import { FavoriteCard } from './FavoriteCard'
import { Playlist } from './Collections'

const CLOSELISTS_ID: string = 'closeLists'

@Component
export struct PlaylistPage {
  private brush: SelectionBrush = new SelectionBrush()
  @StorageProp('activePalette') activePalette: number = 0
  onTravel: (dy: number) => void = () => {}
  @ObjectLink model: LibraryViewModel
  @ObjectLink @Watch('playingChanged') player: PlayerViewModel
  @Prop compact: boolean = false
  @Prop split: boolean = false
  @Prop bottomClearance: number = 0
  @Prop tint: boolean = true
  @Prop reduced: boolean = false
  @Prop saving: boolean = false
  @Prop detailMode: boolean = false
  onPlay: () => void = () => {}
  onQueue: () => void = () => {}
  @Prop hiddenDetail: string = ''
  onOpenList: (list: Playlist, tiles: boolean) => void = () => {}
  onCloseDetail: () => void = () => {}
  @StorageLink('playlistTiles') tiles: boolean = false
  @State listSearch: boolean = false
  @State listQuery: string = ''

  private visibleLists(): Playlist[] {
    const key = this.listQuery.trim().toLowerCase()
    if (!key || this.batch) { return this.model.lists }
    return this.model.lists.filter(list => list.name.toLowerCase().includes(key) ||
      list.description.toLowerCase().includes(key))
  }

  @State batch: boolean = false
  @State chosen: number[] = []
  @State searching: boolean = false
  @State query: string = ''
  @State formOpen: boolean = false
  @State editId: number = 0
  @State editName: string = ''
  @State editDesc: string = ''
  @State heroWash: string = '#00000000'
  @State heroArtist: string = ''
  @State manageId: number = 0
  private pendingEdit?: Playlist
  @State firstVisible: number = 0
  @State lastVisible: number = -1
  @State flash: number = 0
  @State thumbWash: string = ''
  @State thumbArtist: string = ''

  private playingChanged(): void { this.model.locate(this.player.trackId) }

  private offscreen(): boolean {
    const index = this.model.position - 1 - (this.model.page - 1) * 50
    return !this.model.busy && this.model.position > 0 && this.lastVisible >= 0 &&
      (index < this.firstVisible || index > this.lastVisible)
  }

  private async reveal(): Promise<void> {
    const id = this.player.trackId
    const n = this.model.position - 1
    const page = Math.floor(n / 50) + 1
    if (page !== this.model.page) { await this.model.browse(page) }
    setTimeout(() => {
      if (this.player.trackId !== id || this.model.page !== page || this.model.rows.getData(n % 50)?.id !== id) { return }
      this.listScroller.scrollToIndex(n % 50 + 1, true, ScrollAlign.CENTER)
      this.flash = id
      setTimeout(() => { this.flash = 0 }, 1100)
    }, 60)
  }

  @Builder
  locator() {
    if (this.offscreen()) {
      Button('◎', { type: ButtonType.Circle }).id('locatePlaylistPlaying').width(48).height(48).fontSize(28)
        .margin({ right: 12, bottom: 12 + this.bottomClearance })
        .backgroundColor(accent(this.activePalette)).fontColor(onAccent(this.activePalette))
        .accessibilityText($r('app.string.locate')).onClick(() => { this.reveal() })
    }
  }

  onFavorites: () => void = () => {}
  private overviewScroller: Scroller = new Scroller()
  private listScroller: Scroller = new Scroller()

  private glass(): boolean {
    return glassEnabled(this.reduced, this.saving)
  }

  private manageSheetOptions(): SheetOptions {
    return applySheetMaterial({
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      onDisappear: () => {
        this.manageId = 0
        if (this.pendingEdit) {
          this.startEdit(this.pendingEdit)
          this.pendingEdit = undefined
        }
      }
    }, this.reduced, this.saving, $r('app.color.canvas'))
  }

  aboutToAppear(): void {
    if (!this.model.listsReady && !this.model.busy) {
      this.model.reload()
    }
  }

  private detailOpen(): boolean {
    if (!this.detailMode || this.model.filter.scope <= 0) {
      return false
    }
    for (const list of this.model.lists) {
      if (list.id === this.model.filter.scope) {
        return true
      }
    }
    return false
  }

  private openOverview(): void {
    this.formOpen = false
    this.editId = 0
    this.model.exportStatus = 'idle'
    if (this.detailMode) {
      this.onCloseDetail()
    } else {
      this.model.apply(0, '', 0, false)
    }
  }

  private openList(list: Playlist): void {
    if (this.model.busy) {
      return
    }
    this.formOpen = false
    this.editId = 0
    this.model.exportStatus = 'idle'
    this.heroWash = '#00000000'
    this.heroArtist = ''
    this.onOpenList(list, this.tiles)
  }

  private startCreate(): void {
    this.clearPhoto()
    this.hasCover = false
    this.editId = 0
    this.editName = ''
    this.editDesc = ''
    this.formOpen = true
  }

  private startEdit(list: Playlist): void {
    this.clearPhoto()
    this.hasCover = list.coverRevision > 0
    this.editId = list.id
    this.editName = list.name
    this.editDesc = list.description
    this.formOpen = true
  }

  @State photo?: image.PixelMap = undefined
  @State photoBusy: boolean = false
  @State photoError: boolean = false
  @State resetPhoto: boolean = false
  @State hasCover: boolean = false
  @State zoom: number = 1
  @State cropX: number = 50
  @State cropY: number = 50
  @State photoW: number = 1
  @State photoH: number = 1
  @State editingSongs: boolean = false
  @State cropping: boolean = false
  @State cropSide: number = 260
  private panX: number = 50
  private panY: number = 50
  private baseZoom: number = 1
  private photoTicket: number = 0

  private clearPhoto(): void {
    this.cropping = false
    this.photoTicket++
    this.photo?.release().catch(() => {})
    this.photo = undefined
    this.photoError = false
    this.photoBusy = false
    this.resetPhoto = false
  }

  aboutToDisappear(): void { this.clearPhoto() }

  private async pickPhoto(): Promise<void> {
    const ticket = ++this.photoTicket
    this.photoBusy = true
    this.photoError = false
    let picked: image.PixelMap | undefined = undefined
    try {
      picked = await choosePhoto()
      if (!picked || ticket !== this.photoTicket) { return }
      const info = await picked.getImageInfo()
      if (ticket !== this.photoTicket) { return }
      this.photoW = info.size.width
      this.photoH = info.size.height
      this.zoom = 1
      this.cropX = 50
      this.cropY = 50
      this.photo?.release().catch(() => {})
      this.cropping = true
      this.photo = picked
      picked = undefined
      this.resetPhoto = false
    } catch {
      if (ticket === this.photoTicket) { this.photoError = true }
    } finally {
      picked?.release().catch(() => {})
      if (ticket === this.photoTicket) { this.photoBusy = false }
    }
  }

  private cropScale(side: number): number {
    return side * this.zoom / Math.min(this.photoW, this.photoH)
  }

  private shiftCrop(start: number, offset: number, dimension: number): number {
    const travel = dimension * this.cropScale(this.cropSide) - this.cropSide
    return travel <= 0 ? 50 : Math.min(100, Math.max(0, start - offset * 100 / travel))
  }

  @Builder
  square(side: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(this.photo).objectFit(ImageFit.Fill).draggable(false)
        .width(this.photoW * this.cropScale(side)).height(this.photoH * this.cropScale(side))
        .position({ x: (side - this.photoW * this.cropScale(side)) * this.cropX / 100,
          y: (side - this.photoH * this.cropScale(side)) * this.cropY / 100 })
    }.width(side).height(side).clip(true)
  }

  @Builder
  cropPage() {
    Column({ space: 12 }) {
      Text($r('app.string.crop_title')).fontSize(17).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
      Stack() {
        this.square(this.cropSide)
      }.id('cropPreview').width('100%').height(this.cropSide)
        .onAreaChange((_old: Area, area: Area) => {
          this.cropSide = Math.max(1, Math.min(Number(area.width), this.compact ? 164 : 340))
        })
        .gesture(GestureGroup(GestureMode.Exclusive,
          PinchGesture().onActionStart(() => { this.baseZoom = this.zoom })
            .onActionUpdate((event: GestureEvent) => { this.zoom = Math.min(3, Math.max(1, this.baseZoom * event.scale)) }),
          PanGesture().onActionStart(() => { this.panX = this.cropX; this.panY = this.cropY })
            .onActionUpdate((event: GestureEvent) => {
              this.cropX = this.shiftCrop(this.panX, event.offsetX, this.photoW)
              this.cropY = this.shiftCrop(this.panY, event.offsetY, this.photoH)
            })))
      Slider({ value: this.zoom, min: 1, max: 3, step: 0.01 })
        .accessibilityText($r('app.string.crop_zoom')).selectedColor(accent(this.activePalette))
        .onChange((n: number) => { this.zoom = n })
      Row({ space: 12 }) {
        Button($r('app.string.crop_reset')).layoutWeight(1).fontSize(14)
          .backgroundColor($r('app.color.plate')).fontColor($r('app.color.ink'))
          .onClick(() => { this.zoom = 1; this.cropX = 50; this.cropY = 50 })
        Button($r('app.string.batch_done')).layoutWeight(1).fontSize(14)
          .backgroundColor(accent(this.activePalette)).fontColor(onAccent(this.activePalette))
          .onClick(() => { this.cropping = false })
      }.width('100%')
    }.width('100%').padding(16)
  }

  @Builder
  coverForm() {
    if (this.photo) {
      Stack() { this.square(84) }.borderRadius(12).clip(true).onClick(() => { this.cropping = true })
    } else if (this.hasCover && !this.resetPhoto) {
      SavedCover({ model: this.model, listId: this.editId, side: 90 })
    }
    Row({ space: 8 }) {
      Button($r('app.string.photo_pick')).id('pickPlaylistCover').fontSize(13).layoutWeight(1)
        .fontColor(accentText(this.activePalette)).backgroundColor(soft(this.activePalette))
        .onClick(() => { this.pickPhoto() })
      if (this.photo || (this.hasCover && !this.resetPhoto)) {
        Button($r('app.string.photo_clear')).fontSize(13).layoutWeight(1)
          .fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate'))
          .onClick(() => { this.clearPhoto(); this.resetPhoto = true })
      }
    }.width('100%').enabled(!this.photoBusy)
    if (this.photoError) {
      Text($r('app.string.photo_fail')).fontSize(13).fontColor($r('app.color.ink'))
    }
  }

  private async saveForm(): Promise<void> {
    if (this.model.busy || this.photoBusy || !this.editName.trim()) { return }
    const ticket = this.photoTicket
    let data: Uint8Array | undefined = this.resetPhoto ? new Uint8Array(0) : undefined
    if (this.photo) {
      this.photoBusy = true
      const photo = this.photo
      this.photo = undefined
      try {
        data = await encodeSquare(photo, this.zoom, this.cropX, this.cropY)
      } catch {
        if (ticket === this.photoTicket) { this.photoError = true }
        return
      } finally {
        photo.release().catch(() => {})
        if (ticket === this.photoTicket) { this.photoBusy = false }
      }
    }
    if (ticket !== this.photoTicket || !this.formOpen || this.model.busy) { return }
    this.model.write(this.editName, this.editId, this.editDesc, data)
    this.formOpen = false
  }

  private askDelete(list: Playlist): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.delete_list'),
      message: $r('app.string.delete_hint', list.name),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: {
        value: $r('app.string.delete_list'),
        action: () => {
          this.formOpen = false
          this.model.deleteLists([list.id])
        }
      }
    })
  }

  private play(song: Track): void {
    const origin = this.model.playOrigin(this.model.filter)
    this.player.play(song.id, this.model.filter, origin.kind, origin.name)
    this.onPlay()
  }

  private startList(list: Playlist, shuffled: boolean): void {
    if (list.firstTrackId <= 0) {
      return
    }
    this.model.playList(list, shuffled)
    this.onPlay()
  }

  private exportLabel(): Resource | string {
    switch (this.model.exportStatus) {
      case 'working':
        return $r('app.string.exporting')
      case 'textSaved':
        return $r('app.string.txt_saved')
      case 'exported':
        return $r('app.string.exported')
      case 'empty':
        return $r('app.string.export_empty')
      case 'error':
        return $r('app.string.export_error')
      default:
        return $r('app.string.export_hint')
    }
  }

  @Builder
  formCard() {
    if (this.cropping && this.photo) {
      Scroll() { this.cropPage() }.width('100%')
    } else {
      this.editorForm()
    }
  }

  @Builder
  editorForm() {
    Column() {
      Row({ space: 10 }) {
        Text(this.editId > 0 ? $r('app.string.edit_playlist') : $r('app.string.create_list'))
          .fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).layoutWeight(1)
        Button({ type: ButtonType.Circle }) {
          AppIcon({ glyph: $r('sys.symbol.xmark'), iconSize: 16, tint: $r('app.color.muted') })
        }
        .id('cancelForm').width(36).height(36).padding(0).backgroundColor($r('app.color.plate'))
        .accessibilityText($r('app.string.cancel'))
        .onClick(() => { this.formOpen = false })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8 })
      Scroll() {
        Column({ space: 10 }) {
          this.coverForm()
          TextInput({ text: this.editName, placeholder: $r('app.string.name_list') })
            .id('playlistName').width('100%').height(44).fontSize(14)
            .fontColor($r('app.color.ink')).placeholderColor($r('app.color.muted'))
            .backgroundColor($r('app.color.surface'))
            .borderRadius(14).border({ width: 1, color: $r('app.color.line') })
            .maxLength(80)
            .onChange((value: string) => { this.editName = value })
          TextArea({ text: this.editDesc, placeholder: $r('app.string.playlist_desc_hint') })
            .id('playlistDesc').width('100%').height(74).fontSize(13)
            .fontColor($r('app.color.ink')).placeholderColor($r('app.color.muted'))
            .backgroundColor($r('app.color.surface'))
            .borderRadius(14).border({ width: 1, color: $r('app.color.line') })
            .maxLength(240)
            .onChange((value: string) => { this.editDesc = value })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 10, bottom: 10 })
      }
      .width('100%')
      .flexShrink(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      Row({ space: 8 }) {
        Button($r('app.string.cancel'), { type: ButtonType.Capsule }).height(38).fontSize(13).layoutWeight(1)
          .fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate'))
          .onClick(() => { this.formOpen = false })
        Button(this.editId > 0 ? $r('app.string.save_list') : $r('app.string.create_list'), { type: ButtonType.Capsule })
          .id('saveList').height(38).fontSize(13).layoutWeight(1)
          .enabled(!this.model.busy && !this.photoBusy && this.editName.trim().length > 0)
          .fontColor(onAccent(this.activePalette)).backgroundColor(accent(this.activePalette))
          .onClick(() => this.saveForm())
      }.width('100%')
      .padding({ left: 20, right: 20, bottom: 20 })
    }
    .width('100%')
    .backgroundColor($r('app.color.canvas'))
  }

  @Builder
  manageAction(label: Resource, testId: string, action: () => void) {
    Row({ space: 10 }) {
      Text(label).fontSize(15).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).layoutWeight(1)
      AppIcon({ glyph: $r('sys.symbol.chevron_right'), iconSize: 15, tint: $r('app.color.muted') })
    }
    .id(testId)
    .width('100%')
    .height(50)
    .padding({ left: 12, right: 12 })
    .backgroundColor($r('app.color.surface'))
    .borderRadius(14)
    .onClick(() => action())
  }

  @Builder
  manageSheet(list: Playlist) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text(list.name)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text($r('app.string.num_songs', list.count)).fontSize(11).fontColor($r('app.color.muted'))
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Button({ type: ButtonType.Circle }) {
          AppIcon({ glyph: $r('sys.symbol.xmark'), iconSize: 16, tint: $r('app.color.muted') })
        }
        .id('closeManageSheet')
        .width(32)
        .height(32)
        .padding(0)
        .backgroundColor($r('app.color.plate'))
        .accessibilityText($r('app.string.close_panel'))
        .onClick(() => {
          this.manageId = 0
        })
      }.width('100%')
      this.manageAction($r('app.string.rename_list'), 'renameList', () => {
        this.pendingEdit = list
        this.manageId = 0
      })
      this.manageAction($r('app.string.delete_list'), 'deleteList', () => {
        this.manageId = 0
        this.askDelete(list)
      })
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .padding({ left: 16, right: 16, top: 4, bottom: 16 })
  }

  @Builder
  emptyListCover(side: number, corner: number, inner: number, icon: number) {
    Stack() {
      Column()
        .width(inner).height(inner)
        .borderRadius(inner / 2)
        .backgroundColor(soft(this.activePalette)).opacity(0.58)
      AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: icon, tint: accentText(this.activePalette) })
    }
    .width(side).height(side).borderRadius(corner)
    .backgroundColor($r('app.color.plate'))
  }

  @Builder
  overviewCardContent(list: Playlist) {
    Stack() {
      if (list.coverRevision) {
        SavedCover({ model: this.model, listId: list.id, side: this.compact ? 66 : 78 })
      } else if (list.firstUri) {
        Artwork({ uri: list.firstUri, side: this.compact ? 66 : 78, corner: 18, thumbnail: true,
          wash: $thumbWash, artist: $thumbArtist })
      } else {
        this.emptyListCover(this.compact ? 66 : 78, this.compact ? 18 : 22,
          this.compact ? 44 : 52, this.compact ? 24 : 28)
      }
    }.width(this.compact ? 66 : 78).aspectRatio(1)
      .id('playlist-' + list.id + '-cover')
      .opacity(this.hiddenDetail === 'playlist-' + list.id ? 0 : 1)

    Column({ space: 4 }) {
      Text(list.name).id('playlist-' + list.id + '-title')
        .opacity(this.hiddenDetail === 'playlist-' + list.id ? 0 : 1)
        .fontSize(this.compact ? 15 : 17).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      Text(list.description ? list.description : $r('app.string.no_description'))
        .fontSize(this.compact ? 11 : 12).fontColor($r('app.color.muted'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      Row({ space: 6 }) {
        Text($r('app.string.num_songs', list.count)).fontSize(11).fontColor(accentText(this.activePalette))
        Text('·').fontSize(11).fontColor($r('app.color.muted'))
        Text(clockText(list.durationMs)).fontSize(11).fontColor($r('app.color.muted'))
      }.width('100%')
    }.alignItems(HorizontalAlign.Start).layoutWeight(1)

    this.manageButton(list)
  }

  @Builder
  manageButton(list: Playlist) {
    Button({ type: ButtonType.Circle }) {
      Image($r('app.media.ic_public_more_list'))
        .width(19)
        .height(19)
        .fillColor($r('app.color.ink'))
        .objectFit(ImageFit.Contain)
    }
    .id('manage-' + list.id).width(36).height(36).padding(0).backgroundColor($r('app.color.plate'))
    .accessibilityText($r('app.string.more_ops'))
    .onClick(() => {
      this.manageId = list.id
    })
    .bindSheet(this.manageId === list.id, this.manageSheet(list), this.manageSheetOptions())
  }

  @Builder
  overviewCard(list: Playlist) {
    if (this.glass()) {
      Row({ space: this.compact ? 10 : 13 }) {
        this.overviewCardContent(list)
      }
      .id('list-' + list.id).width('100%').constraintSize({ minHeight: this.compact ? 78 : 94 })
      .padding({ left: this.compact ? 8 : 10, right: this.compact ? 4 : 6, top: 6, bottom: 6 })
      .borderRadius(this.compact ? 18 : 22)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint'), true, false))
      .onClick(() => this.openList(list))
    } else {
      Row({ space: this.compact ? 10 : 13 }) {
        this.overviewCardContent(list)
      }
      .id('list-' + list.id).width('100%').constraintSize({ minHeight: this.compact ? 78 : 94 })
      .padding({ left: this.compact ? 8 : 10, right: this.compact ? 4 : 6, top: 6, bottom: 6 })
      .backgroundColor($r('app.color.surface'))
      .borderRadius(this.compact ? 18 : 22)
      .border({ width: 1, color: $r('app.color.line') })
      .onClick(() => this.openList(list))
    }
  }

  private toggle(id: number): void {
    this.chosen = this.chosen.includes(id) ? this.chosen.filter(value => value !== id) : this.chosen.concat([id])
  }

  private shiftLists(up: boolean): void {
    const ids = this.model.lists.map((item: Playlist) => item.id)
    this.model.reorder(moveSelected(ids, this.chosen, up))
  }

  private confirmBatch(): void {
    const ids = this.chosen.slice()
    this.getUIContext().showAlertDialog({
      title: $r('app.string.delete_list'), message: $r('app.string.batch_delete', ids.length),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.delete_list'), action: () => {
        this.model.deleteLists(ids)
        this.chosen = []
        this.batch = false
      } }
    })
  }

  @Builder
  menuLine(symbol: Resource, label: Resource, checked: boolean = false) {
    Row({ space: 12 }) {
      AppIcon({ glyph: symbol, iconSize: 19 })
      Text(label).fontSize(15).fontColor($r('app.color.ink')).layoutWeight(1)
      if (checked) {
        AppIcon({ glyph: $r('sys.symbol.checkmark'), iconSize: 16, tint: accentText(this.activePalette) })
      }
    }.width('100%').padding(12)
  }

  @State missing: string[] = []
  @State imported: number = 0
  @State showMissing: boolean = false
  @State missingPage: number = 0

  @Builder
  missingSheet() {
    Column({ space: 12 }) {
      Row() {
        Text($r('app.string.missing_tracks')).fontSize(18).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink')).layoutWeight(1)
        Button($r('app.string.batch_done')).onClick(() => { this.showMissing = false })
      }.width('100%')
      Text($r('app.string.playlist_loaded', this.imported, this.missing.length))
        .fontSize(13).fontColor($r('app.color.muted')).width('100%')
      List({ space: 6 }) {
        ForEach(this.missing.slice(this.missingPage * 50, this.missingPage * 50 + 50), (label: string, i: number) => {
          ListItem() {
            Text((this.missingPage * 50 + i + 1) + '.  ' + label).fontColor($r('app.color.ink'))
              .fontSize(15).width('100%').padding(12).backgroundColor($r('app.color.plate')).borderRadius(12)
          }
        }, (_label: string, i: number) => (this.missingPage * 50 + i).toString())
      }.width('100%').layoutWeight(1)
      if (this.missing.length > 50) {
        Row() {
          Button($r('app.string.back_page')).enabled(this.missingPage > 0).onClick(() => { this.missingPage-- })
          Blank()
          Button($r('app.string.forward_page')).enabled((this.missingPage + 1) * 50 < this.missing.length)
            .onClick(() => { this.missingPage++ })
        }.width('100%')
      }
    }.width('100%').height('100%').padding(16)
  }

  private async importPlaylist(): Promise<void> {
    this.listSearch = false
    this.listQuery = ''
    let message: Resource
    try {
      const result = await this.model.importPlaylist()
      if (!result) { return }
      this.imported = result.added
      this.missing = result.missing
      this.missingPage = 0
      if (this.missing.length) { this.showMissing = true; return }
      message = result.added ? $r('app.string.playlist_loaded', result.added, 0) : $r('app.string.playlist_unmatched')
    } catch (error) {
      message = error instanceof PlaylistTooLarge ? $r('app.string.playlist_too_large') : $r('app.string.playlist_invalid')
    }
    try {
      this.getUIContext().getPromptAction().showToast({ message: message })
    } catch {
      // The import has completed; a missing toast context must not surface a failure.
    }
  }

  @Builder
  optionsMenu() {
    Menu() {
      MenuItem() { this.menuLine($r('sys.symbol.plus'), $r('app.string.make_playlist')) }
        .id('newList').onClick(() => this.startCreate())
      MenuItem() { this.menuLine($r('sys.symbol.square_and_arrow_down'), $r('app.string.import_playlist')) }
        .id('importPlaylist').enabled(!this.model.busy).onClick(() => this.importPlaylist())
      if (this.missing.length) {
        MenuItem({ content: $r('app.string.missing_tracks') }).onClick(() => { this.showMissing = true })
      }
      MenuItem() { this.menuLine($r('sys.symbol.checkmark_circle'), $r('app.string.multi_list')) }
        .id('batchLists').enabled(this.model.lists.length > 0)
        .onClick(() => { this.listSearch = false; this.listQuery = ''; this.batch = true; this.chosen = [] })
      MenuItemGroup() {
        MenuItem() { this.menuLine($r('sys.symbol.list_bullet'), $r('app.string.cards_style'), !this.tiles) }
          .id('cardsStyle').onClick(() => { this.tiles = false })
        MenuItem() { this.menuLine($r('sys.symbol.square_grid_2x2'), $r('app.string.covers_style'), this.tiles) }
          .id('coversStyle').onClick(() => { this.tiles = true })
      }
    }.width(225)
  }

  @Builder
  tile(list: Playlist) {
    Column({ space: 5 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Stack() {
          if (list.coverRevision) {
            SavedCover({ model: this.model, listId: list.id })
          } else if (list.firstUri) {
            Artwork({ uri: list.firstUri, side: this.split ? 310 : 168, corner: 18, thumbnail: true,
              wash: $thumbWash, artist: $thumbArtist })
          } else {
            Stack() {
              AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 42, tint: accentText(this.activePalette) })
            }.width('95%').aspectRatio(1).borderRadius(18).backgroundColor(soft(this.activePalette))
          }
        }.width('100%').aspectRatio(1)
          .id('playlist-' + list.id + '-cover')
          .opacity(this.hiddenDetail === 'playlist-' + list.id ? 0 : 1)
        this.manageButton(list)
      }.width('100%').aspectRatio(1)
      Text(list.name).id('playlist-' + list.id + '-title')
        .opacity(this.hiddenDetail === 'playlist-' + list.id ? 0 : 1)
        .fontSize(15).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text($r('app.string.num_songs', list.count)).fontSize(12).fontColor($r('app.color.muted'))
    }.layoutWeight(1).id('list-' + list.id).onClick(() => this.openList(list))
  }

  @Builder
  batchBar() {
    Row({ space: 6 }) {
      Button(this.chosen.length === this.model.lists.length ? $r('app.string.unselect_all') : $r('app.string.select_all'))
        .fontSize(13).fontColor(accentText(this.activePalette)).backgroundColor(soft(this.activePalette))
        .onClick(() => {
          this.chosen = this.chosen.length === this.model.lists.length ? [] : this.model.lists.map((item: Playlist) => item.id)
        })
      Text(this.chosen.length.toString()).fontColor($r('app.color.ink')).layoutWeight(1)
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.chevron_up'), iconSize: 18 })
      }.width(40).height(40).padding(0).backgroundColor($r('app.color.plate')).accessibilityText($r('app.string.up'))
        .enabled(this.chosen.length > 0).onClick(() => this.shiftLists(true))
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.chevron_down'), iconSize: 18 })
      }.width(40).height(40).padding(0).backgroundColor($r('app.color.plate')).accessibilityText($r('app.string.down'))
        .enabled(this.chosen.length > 0).onClick(() => this.shiftLists(false))
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.trash'), iconSize: 18, tint: '#E43955' })
      }.width(40).height(40).padding(0).backgroundColor($r('app.color.plate')).accessibilityText($r('app.string.delete_list'))
        .enabled(this.chosen.length > 0).onClick(() => this.confirmBatch())
    }.width('100%').enabled(!this.model.busy)
  }

  @Builder
  overview() {
    Column({ space: this.compact ? 9 : 12 }) {
      Row({ space: 10 }) {
        Text($r('app.string.playlists')).fontSize(this.compact ? 25 : 30).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink')).layoutWeight(1)
        if (this.batch) {
          Button($r('app.string.batch_done')).fontSize(14).backgroundColor(accent(this.activePalette))
            .fontColor(onAccent(this.activePalette)).onClick(() => { this.batch = false; this.chosen = [] })
        } else {
          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: this.listSearch ? $r('sys.symbol.xmark') : $r('sys.symbol.magnifyingglass'), iconSize: 20 })
          }.width(40).height(40).padding(0)
            .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.plate'))
            .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass()))
            .id('playlistSearch').accessibilityText(this.listSearch ? $r('app.string.cancel') : $r('app.string.search')).onClick(() => {
              this.listSearch = !this.listSearch
              this.listQuery = ''
            })
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_public_more')).width(22).height(22).fillColor($r('app.color.ink'))
          }.width(40).height(40).padding(0).id('playlistMore')
            .bindSheet(this.showMissing, this.missingSheet(), applySheetMaterial({
              height: SheetSize.LARGE, dragBar: true, onDisappear: () => { this.showMissing = false }
            }, this.reduced, this.saving, $r('app.color.canvas')))
            .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.plate'))
            .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass()))
            .accessibilityText($r('app.string.more_ops')).bindMenu(this.optionsMenu())
        }
      }.width('100%').padding({ top: this.compact ? 6 : (this.split ? 20 : 14) })
      if (this.listSearch && !this.batch) {
        Search({ value: this.listQuery, placeholder: $r('app.string.find_playlists') })
          .id('listNameSearch').defaultFocus(true)
          .onChange((value: string) => { this.listQuery = value })
      }
      if (this.batch) { this.batchBar() }
      List({ scroller: this.overviewScroller, space: 10 }) {
        if (!this.batch && !this.listQuery.trim()) {
          ListItem() {
            FavoriteCard({ model: this.model, revision: this.model.favoriteRevision, compact: this.compact,
              still: this.reduced || this.saving })
          }.id('scope--1').onClick(() => this.onFavorites())
        }
        if (this.batch) {
          ForEach(this.model.lists, (list: Playlist) => {
            ListItem() {
              Row({ space: 12 }) {
                Checkbox().onTouch((event: TouchEvent) => {
                  if (event.type === TouchType.Down) {
                    this.brush.arm(event, this.model.lists.findIndex(item => item.id === list.id), this.chosen.includes(list.id))
                  }
                }).select(this.chosen.includes(list.id)).selectedColor(accent(this.activePalette))
                  .onChange((value: boolean) => { if (value !== this.chosen.includes(list.id)) { this.toggle(list.id) } })
                Text(list.name).fontSize(16).fontColor($r('app.color.ink')).layoutWeight(1).maxLines(2)
                Text($r('app.string.num_songs', list.count)).fontSize(12).fontColor($r('app.color.muted'))
              }.width('100%').padding(12).backgroundColor($r('app.color.surface')).borderRadius(16)
                .onClick(() => this.toggle(list.id))
            }
          }, (list: Playlist) => JSON.stringify(list))
        } else if (this.tiles) {
          ForEach(this.visibleLists().filter((item: Playlist, i: number) => i % 2 === 0), (list: Playlist, i: number) => {
            ListItem() {
              Row({ space: 12 }) {
                this.tile(list)
                if (this.visibleLists()[i * 2 + 1]) {
                  this.tile(this.visibleLists()[i * 2 + 1])
                } else {
                  Blank().layoutWeight(1)
                }
              }.width('100%')
            }
          }, (list: Playlist, i: number) => JSON.stringify([list, this.visibleLists()[i * 2 + 1]]))
        } else {
          ForEach(this.visibleLists(), (list: Playlist) => {
            ListItem() { this.overviewCard(list) }
          }, (list: Playlist) => JSON.stringify(list))
        }
        ListItem() {
          Text($r('app.string.list_total', this.visibleLists().length)).fontSize(12).fontColor($r('app.color.muted'))
            .width('100%').textAlign(TextAlign.Center).padding({ left: 12, right: 12, top: 16, bottom: 96 + this.bottomClearance })
        }
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
        .onAreaChange((_old: Area, area: Area) => this.brush.resize(area))
        .onDisAppear(() => this.brush.stop())
        .onTouch((event: TouchEvent) => this.brush.release(event))
        .onGestureJudgeBegin((info: GestureInfo) => this.brush.judge(info))
        .priorityGesture(PanGesture({ direction: PanDirection.Vertical, distance: 5 }).tag('brush')
          .onActionStart((event: GestureEvent) => this.brush.begin(event, this.overviewScroller,
          this.model.lists.length, 0, this.bottomClearance, (from: number, to: number, checked: boolean) => {
            if (!this.batch || this.model.busy) { this.brush.stop(); return }
            const ids = this.model.lists.slice(Math.min(from, to), Math.max(from, to) + 1).map(item => item.id)
            this.chosen = paintIds(this.chosen, ids, checked)
          }))
          .onActionUpdate((event: GestureEvent) => this.brush.move(event))
          .onActionEnd(() => this.brush.stop())
          .onActionCancel(() => this.brush.stop()))
        .onDidScroll((dy: number) => this.onTravel(dy)).edgeEffect(EdgeEffect.Spring)
      if (this.model.status === 'error') {
        Text($r('app.string.library_error')).fontSize(12).fontColor(accentText(this.activePalette))
      }
    }.width('100%').height('100%').padding({ left: this.split ? 20 : 16, right: this.split ? 20 : 16 })
  }

  @Builder
  songRowContent(song: Track, index: number) {
    Artwork({ uri: song.coverUri, side: this.compact ? 36 : 42, corner: 10, wash: $thumbWash, artist: $thumbArtist })

    Column({ space: 2 }) {
      Text(song.title).fontSize(this.compact ? 13 : 14).fontWeight(FontWeight.Medium)
        .fontColor(this.player.trackId === song.id && this.player.uri ? accentText(this.activePalette) : $r('app.color.ink'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(song.artist || song.albumName || $r('app.string.unknown_artist'))
        .fontSize(this.compact ? 10 : 11).fontColor($r('app.color.muted')).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }.alignItems(HorizontalAlign.Start).layoutWeight(1)

    if (!this.compact) {
      Text(clockText(song.duration)).fontSize(11).fontColor($r('app.color.muted')).width(38).textAlign(TextAlign.End)
    }
    Button({ type: ButtonType.Circle }) {
      AppIcon({ glyph: song.favorite ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'),
        iconSize: 18, tint: song.favorite ? accentText(this.activePalette) : $r('app.color.muted') })
    }
    .id('playlist-like-' + song.id).width(32).height(32).backgroundColor(Color.Transparent)
    .padding(0)
    .accessibilityText(song.favorite ? $r('app.string.fav_remove') : $r('app.string.fav_add'))
    .onClick(() => this.model.favorite(song))
  }

  @Builder
  songRow(song: Track, index: number) {
    Row({ space: this.compact ? 8 : 10 }) {
      this.songRowContent(song, index)
    }
    .id('playlist-song-' + song.id).width('100%').height(this.compact ? 52 : 60)
    .padding({ left: 8, right: 4 })
    .borderRadius(15)
    .backgroundColor(this.player.trackId === song.id && this.player.uri ? soft(this.activePalette) : $r('app.color.surface'))
    .onClick(() => this.play(song))
    .gesture(LongPressGesture().onAction(() => this.model.manage(song)))
  }

  @Builder
  closeListsButton() {
    if (this.glass()) {
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.chevron_left'), iconSize: 20, tint: $r('app.color.ink') })
      }
      .id(CLOSELISTS_ID).width(40).height(40).padding(0).backgroundColor(Color.Transparent)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, true))
      .accessibilityText($r('app.string.playlists'))
      .onClick(() => this.openOverview())
    } else {
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.chevron_left'), iconSize: 20, tint: $r('app.color.ink') })
      }
      .id(CLOSELISTS_ID).width(40).height(40).padding(0).backgroundColor($r('app.color.plate'))
      .accessibilityText($r('app.string.playlists'))
      .onClick(() => this.openOverview())
    }
  }

  @Builder
  heroContent(list: Playlist) {
    Stack() {
      if (list.coverRevision) {
        SavedCover({ model: this.model, listId: list.id, side: this.compact ? 90 : 148 })
      } else if (list.firstUri) {
        Artwork({ uri: list.firstUri, side: this.compact ? 90 : 148, corner: 20,
          tint: this.tint && !this.saving, wash: $heroWash, artist: $heroArtist })
      } else {
        this.emptyListCover(this.compact ? 90 : 148, 20, this.compact ? 60 : 96, this.compact ? 34 : 52)
      }
    }.width(this.compact ? 90 : 148).aspectRatio(1)
      .id('detail-playlist-' + list.id + '-cover')
      .opacity(this.hiddenDetail === 'playlist-' + list.id ? 0 : 1)
    Column({ space: this.compact ? 3 : 5 }) {
      Text(list.name).id('detail-playlist-' + list.id + '-title')
        .opacity(this.hiddenDetail === 'playlist-' + list.id ? 0 : 1)
        .fontSize(this.compact ? 20 : 26).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '100%' }).textAlign(TextAlign.Center)
      Text(list.description ? list.description : $r('app.string.no_description'))
        .fontSize(this.compact ? 11 : 12).fontColor($r('app.color.muted')).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').textAlign(TextAlign.Center).onClick(() => {
          if (list.description) {
            this.getUIContext().showAlertDialog({ title: list.name, message: list.description,
              confirm: { value: $r('app.string.batch_done'), action: () => {} } })
          }
        })
      Row({ space: 6 }) {
        AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 13, tint: accentText(this.activePalette) })
        Text($r('app.string.num_songs', list.count)).fontSize(12).fontColor(accentText(this.activePalette))
        Text('·').fontSize(12).fontColor($r('app.color.muted'))
        Text(clockText(list.durationMs)).fontSize(12).fontColor($r('app.color.muted'))
      }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 2 })
    }.width('100%')
  }

  @Builder
  heroCard(list: Playlist) {
    if (this.glass()) {
      Column({ space: this.compact ? 8 : 12 }) {
        this.heroContent(list)
      }
      .width('100%').padding(this.compact ? 10 : 14)
      .borderRadius(24)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint')))
    } else {
      Column({ space: this.compact ? 8 : 12 }) {
        this.heroContent(list)
      }
      .width('100%').padding(this.compact ? 10 : 14)
      .backgroundColor($r('app.color.surface')).borderRadius(24)
      .border({ width: 1, color: $r('app.color.line') })
    }
  }

  @Builder
  exportMenu(list: Playlist) {
    Menu() {
      MenuItem({ content: $r('app.string.txt_menu') }).onClick(() => this.model.exportList(list, true))
      MenuItem({ content: $r('app.string.m3u_menu') }).onClick(() => this.model.exportList(list, false))
    }
  }

  @Builder
  detail(list: Playlist) {
    Column({ space: this.compact ? 9 : 12 }) {
      Row({ space: 10 }) {
        this.closeListsButton()
        Text(this.editingSongs ? $r('app.string.manage_tracks') : $r('app.string.playlist_detail'))
          .fontSize(this.compact ? 19 : 22).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.editingSongs) {
          Button($r('app.string.batch_done')).fontSize(14).enabled(!this.model.busy)
            .backgroundColor(accent(this.activePalette)).fontColor(onAccent(this.activePalette))
            .onClick(() => { this.editingSongs = false })
        } else {
          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: this.searching ? $r('sys.symbol.xmark') : $r('sys.symbol.magnifyingglass'), iconSize: 19 })
          }.width(40).height(40).padding(0)
            .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.plate'))
            .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass()))
            .accessibilityText(this.searching ? $r('app.string.cancel') : $r('app.string.find_list_song'))
            .enabled(!this.model.busy).onClick(() => {
              this.searching = !this.searching
              this.query = ''
              if (!this.searching) { this.model.apply(list.id, '', 4, false) }
            })
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_public_edit')).width(21).height(21).fillColor($r('app.color.ink'))
          }.id('editPlaylist').width(40).height(40).padding(0)
            .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.plate'))
            .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass()))
            .accessibilityText($r('app.string.edit_playlist')).enabled(!this.model.busy)
            .onClick(() => this.startEdit(list))
        }
      }.width('100%').padding({ top: this.split ? 18 : 10 })

      if (this.editingSongs) {
        MemberEditor({ model: this.model, bottomClearance: this.bottomClearance })
      } else {
        Stack({ alignContent: Alignment.BottomEnd }) {
          List({ scroller: this.listScroller, space: this.compact ? 4 : 6 }) {
            ListItem() {
              Column({ space: 10 }) {
                if (this.searching) {
                  Search({ value: this.query, placeholder: $r('app.string.find_list_song') })
                    .searchButton($r('app.string.search')).onChange((value: string) => { this.query = value })
                    .onSubmit((value: string) => { this.model.apply(list.id, value, 4, false) })
                } else {
                  this.heroCard(list)
                }

                Row({ space: 8 }) {
                  Button({ type: ButtonType.Capsule }) {
                    Row({ space: 7 }) {
                      AppIcon({ glyph: $r('sys.symbol.play_fill'), iconSize: 17, tint: onAccent(this.activePalette) })
                      Text($r('app.string.all_list_play')).fontSize(14).fontWeight(FontWeight.Medium).fontColor(onAccent(this.activePalette))
                    }
                  }
                  .id('playPlaylist').height(this.compact ? 40 : 44).layoutWeight(1)
                  .backgroundColor(accent(this.activePalette))
                  .enabled(list.count > 0).opacity(list.count > 0 ? 1 : 0.45)
                  .onClick(() => this.startList(list, false))

                  Button({ type: ButtonType.Circle }) {
                    AppIcon({ glyph: $r('sys.symbol.shuffle'), iconSize: 19, tint: accentText(this.activePalette) })
                  }
                  .id('shufflePlaylist').width(this.compact ? 40 : 44).height(this.compact ? 40 : 44).padding(0)
                  .backgroundColor(soft(this.activePalette))
                  .enabled(list.count > 0).opacity(list.count > 0 ? 1 : 0.45)
                  .accessibilityText($r('app.string.shuffle_play'))
                  .onClick(() => this.startList(list, true))

                  if (!this.searching) {
                    Button({ type: ButtonType.Circle }) {
                      AppIcon({ glyph: $r('sys.symbol.checkmark_circle'), iconSize: 20 })
                    }.id('manageMembers').width(this.compact ? 40 : 44).height(this.compact ? 40 : 44).padding(0).backgroundColor($r('app.color.plate'))
                      .enabled(list.count > 0 && !this.model.busy).accessibilityText($r('app.string.manage_tracks'))
                      .onClick(() => { this.editingSongs = true })
                  }
                  Button({ type: ButtonType.Circle }) {
                    AppIcon({ glyph: $r('sys.symbol.square_and_arrow_down'), iconSize: 19, tint: $r('app.color.ink') })
                  }
                  .id('exportList').width(this.compact ? 40 : 44).height(this.compact ? 40 : 44).padding(0)
                  .backgroundColor($r('app.color.plate'))
                  .enabled(!this.model.busy && this.model.exportStatus !== 'working')
                  .accessibilityText($r('app.string.export_m3u'))
                  .bindMenu(this.exportMenu(list))
                }.width('100%')

                if (this.model.exportStatus !== 'idle') {
                  Text(this.exportLabel()).id('exportStatus').fontSize(11)
                  .fontColor(this.model.exportStatus === 'error' ? accentText(this.activePalette) : $r('app.color.muted'))
                  .width('100%').padding({ left: 4, right: 4, bottom: 2 })
                }

                if (this.model.rows.totalCount() === 0) {
                  Column({ space: 8 }) {
                    AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 30, tint: $r('app.color.muted') })
                    Text(this.model.filter.text ? $r('app.string.list_no_match') : $r('app.string.empty_playlist_hint')).fontSize(13).fontColor($r('app.color.muted')).textAlign(TextAlign.Center)
                  }.width('100%').justifyContent(FlexAlign.Center).padding(16)
                }
              }.width('100%').padding({ bottom: 6 })
            }
            LazyForEach(this.model.rows, (song: Track, index: number) => {
              ListItem() {
                this.songRow(song, index)
              }.border({ width: this.flash === song.id ? 2 : 0, color: accent(this.activePalette), radius: 16 })
            }, (song: Track) => song.memberId.toString() + song.favorite.toString() + (this.player.trackId === song.id ? 'a' : 'b'))
            if (this.model.more || this.model.page > 1) {
              ListItem() {
                Row({ space: 10 }) {
                  if (this.model.page > 1) {
                    Button($r('app.string.back_page'), { type: ButtonType.Capsule }).id('playlist-prev-page')
                      .height(34).fontSize(12).fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate'))
                      .enabled(!this.model.busy).onClick(() => this.model.browse(this.model.page - 1))
                  }
                  Blank()
                  Text($r('app.string.page', this.model.page)).fontSize(12).fontColor($r('app.color.muted'))
                  Blank()
                  if (this.model.more) {
                    Button($r('app.string.forward_page'), { type: ButtonType.Capsule }).id('playlist-next-page')
                      .height(34).fontSize(12).fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate'))
                      .enabled(!this.model.busy).onClick(() => this.model.browse(this.model.page + 1))
                  }
                }.width('100%').padding({ top: 6, bottom: 8, right: 64 })
              }
            }
            ListItem() {
              Row().width('100%').height(this.bottomClearance + 8)
            }
          }
          .id('playlistSongs').width('100%').height('100%').scrollBar(BarState.Off)
          .onDidScroll((dy: number) => this.onTravel(dy)).edgeEffect(EdgeEffect.Spring)
          .padding({ bottom: 4 })
          .onScrollIndex((start: number, end: number) => {
            this.firstVisible = start - 1
            this.lastVisible = end - 1
          })
          this.locator()
        }.width('100%').layoutWeight(1).onAppear(() => this.playingChanged())
      }
    }
    .width('100%').height('100%')
    .padding({ left: this.split ? 20 : 16, right: this.split ? 20 : 16 })
  }

  private formOptions(): SheetOptions {
    return applySheetMaterial({
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
      onDisappear: () => { this.formOpen = false; this.clearPhoto() }
    }, this.reduced, this.saving, $r('app.color.canvas'))
  }

  build() {
    Column() {
      if (this.detailOpen()) {
        ForEach(this.model.lists, (list: Playlist) => {
          if (list.id === this.model.filter.scope) {
            this.detail(list)
          }
        }, (list: Playlist) => JSON.stringify(list))
      } else {
        this.overview()
      }
    }
    .width('100%').height('100%').constraintSize({ maxWidth: this.split ? 700 : 760 })
    .bindSheet(this.formOpen, this.formCard(), this.formOptions())
  }
}
