import { LibraryViewModel } from '../feature_library/LibraryViewModel'
import { Track } from '../music_library/Models'
import { AppIcon } from '../common/AppIcon'
import { accent, accentText, soft } from '../common/Palette'
import { dragOrder } from './PlaylistTools'

@Component
export struct MemberEditor {
  @ObjectLink model: LibraryViewModel
  @Prop bottomClearance: number = 0
  @StorageProp('activePalette') activePalette: number = 0
  @State songs: Track[] = []
  @State selected: number[] = []
  private slots: number[] = []

  aboutToAppear(): void { this.sync() }

  private sync(): void {
    const page: Track[] = []
    for (let i = 0; i < this.model.rows.totalCount(); i++) {
      page.push(this.model.rows.getData(i))
    }
    this.slots = page.map(song => Number(song.cursor))
    this.songs = page
  }

  private async browse(page: number): Promise<void> {
    await this.model.browse(page)
    this.sync()
  }

  private async move(from: number, to: number): Promise<void> {
    if (this.model.busy || from === to) { return }
    const order = dragOrder(this.songs.map(song => song.memberId), this.selected, from, to)
    const current = this.songs
    this.songs = order.map(id => current.find(song => song.memberId === id)!)
    await this.model.orderMembers(order, this.slots)
    this.sync()
  }

  private toggle(id: number): void {
    this.selected = this.selected.includes(id) ? this.selected.filter(n => n !== id) : this.selected.concat([id])
  }

  private async toggleAll(): Promise<void> {
    if (this.selected.length === this.model.total) { this.selected = []; return }
    try {
      this.selected = await this.model.allIds(true)
    } catch {
      this.model.status = 'error'
    }
  }

  private confirm(): void {
    const ids = this.selected.slice()
    this.getUIContext().showAlertDialog({
      title: $r('app.string.remove_members_btn'), message: $r('app.string.remove_members', ids.length),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.remove_members_btn'), action: () => {
        this.model.removeMembers(ids).then(() => {
          this.selected = []
          this.sync()
        })
      } }
    })
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Button(this.selected.length === this.model.total ? $r('app.string.unselect_all') : $r('app.string.select_all'))
          .fontSize(13).backgroundColor(soft(this.activePalette)).fontColor(accentText(this.activePalette))
          .onClick(() => this.toggleAll())
        Button($r('app.string.reverse_list')).fontSize(13).enabled(this.model.total > 1)
          .backgroundColor($r('app.color.plate')).fontColor($r('app.color.ink'))
          .onClick(() => {
            this.model.reverseMembers().then(() => { this.selected = []; this.sync() })
          })
        Text(this.selected.length.toString()).layoutWeight(1).fontColor($r('app.color.ink'))
        Button({ type: ButtonType.Circle }) {
          AppIcon({ glyph: $r('sys.symbol.trash'), iconSize: 19, tint: '#E43955' })
        }.id('removeMembers').width(40).height(40).padding(0).backgroundColor($r('app.color.plate'))
          .accessibilityText($r('app.string.remove_members_btn')).enabled(this.selected.length > 0)
          .onClick(() => this.confirm())
      }.width('100%')
      Text(this.model.status === 'error' ? $r('app.string.library_error') : $r('app.string.drag_hint'))
        .width('100%').fontSize(12).fontColor($r('app.color.muted'))
      List({ space: 5 }) {
        ForEach(this.songs, (song: Track) => {
          ListItem() {
            Row({ space: 10 }) {
              Checkbox().select(this.selected.includes(song.memberId)).selectedColor(accent(this.activePalette))
                .onChange((value: boolean) => {
                  if (value !== this.selected.includes(song.memberId)) { this.toggle(song.memberId) }
                })
              Column({ space: 3 }) {
                Text(song.title).fontSize(15).fontColor($r('app.color.ink')).maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(song.artist || $r('app.string.unknown_artist')).fontSize(12).fontColor($r('app.color.muted')).maxLines(1)
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Text('≡').fontSize(25).fontColor($r('app.color.muted'))
            }.width('100%').padding(12).borderRadius(15).backgroundColor($r('app.color.surface'))
              .onClick(() => this.toggle(song.memberId))
          }.id('member-' + song.memberId)
        }, (song: Track) => song.memberId.toString())
          .onMove((from: number, to: number) => { this.move(from, to) })
        ListItem() {
          Row().width('100%').height(this.bottomClearance + 8)
        }
      }.layoutWeight(1).width('100%')
      if (this.model.page > 1 || this.model.more) {
        Row() {
          Button($r('app.string.back_page')).fontSize(13).enabled(this.model.page > 1)
            .onClick(() => this.browse(this.model.page - 1))
          Blank()
          Text($r('app.string.page', this.model.page)).fontSize(13).fontColor($r('app.color.muted'))
          Blank()
          Button($r('app.string.forward_page')).fontSize(13).enabled(this.model.more)
            .onClick(() => this.browse(this.model.page + 1))
        }.width('100%')
      }
    }.width('100%').layoutWeight(1).enabled(!this.model.busy)
  }
}
