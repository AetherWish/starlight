import { onAccent, accent, accentText, soft } from '../common/Palette'
import { ViewportMemory, firstVisible } from '../adaptive_layout/Layout'
import { PlayerViewModel } from './PlayerViewModel'
import { Edit, QueueRow } from '../playback_service/Policy'
import { LyricLine } from '../lyrics/Lrc'
import { clockText } from '../adaptive_layout/Layout'

@Component
export struct PlayerPanel {
  @StorageProp('activePalette') activePalette: number = 0
  @ObjectLink player: PlayerViewModel
  memory: ViewportMemory = new ViewportMemory()
  @Prop beside: boolean = false
  @Prop reduced: boolean = false
  @Prop compact: boolean = false
  private scroller: Scroller = new Scroller()
  @Prop @Watch('follow') line: number

  private follow(): void {
    if (this.line >= 0 && this.player.panel !== 'queue') {
      this.scroller.scrollToIndex(this.line, !this.reduced, ScrollAlign.CENTER)
    }
  }

  private keep(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.keep_now'), message: $r('app.string.clear_queue_ask'),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.keep_now'), action: () => this.player.edit(Edit.KeepCurrent, 0) }
    })
  }

  @Builder
  action(label: Resource, id: string, enabled: boolean, callback: () => void) {
    Button(label).id(id).enabled(enabled).fontSize(14)
      .backgroundColor($r('app.color.plate')).fontColor($r('app.color.ink')).onClick(callback)
  }

  @Builder
  queue() {
    if (this.player.editFailed) {
      Text($r('app.string.queue_error')).fontColor($r('app.color.ink'))
    }
    List({ space: 8, initialIndex: this.memory.queuePage === this.player.queuePage ?
      firstVisible(this.memory.queueIndex, this.player.rows.length) : 0 }) {
      ForEach(this.player.rows, (row: QueueRow) => {
        ListItem() {
          Column({ space: 6 }) {
            Row({ space: 10 }) {
              Text(row.position.toString()).fontColor(accentText(this.activePalette))
              Text(row.title).layoutWeight(1).fontSize(17).fontColor($r('app.color.ink'))
                .fontWeight(this.player.entry === row.id ? FontWeight.Bold : FontWeight.Normal)
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.player.entry === row.id) {
                Text($r('app.string.now')).fontSize(13).fontColor(accentText(this.activePalette))
              }
            }.width('100%').padding(6).onClick(() => this.player.jump(row))
            Row({ space: 8 }) {
              this.action($r('app.string.up'), 'up-' + row.position, row.position > 1,
                () => this.player.edit(Edit.Up, row.id))
              this.action($r('app.string.down'), 'down-' + row.position, row.position < this.player.count,
                () => this.player.edit(Edit.Down, row.id))
              if (this.player.entry !== row.id) {
                this.action($r('app.string.remove_row'), 'drop-' + row.position, true,
                  () => this.player.edit(Edit.Remove, row.id))
              }
            }
          }.padding(8).width('100%')
        }
      }, (row: QueueRow) => row.id + '-' + row.position)
    }.id('queueList').onScrollIndex((first: number) => {
      if (first >= 0) {
        this.memory.queueIndex = first
        this.memory.queuePage = this.player.queuePage
      }
    }).layoutWeight(1).width('100%').divider({ strokeWidth: 1, color: $r('app.color.plate') })
    if (this.player.count > 40) {
      Row({ space: 8 }) {
        this.action($r('app.string.back_page'), 'prevPage', this.player.queuePage > 1,
          () => { this.player.showQueue(this.player.queuePage - 1) })
        Text(this.player.queuePage.toString()).fontColor($r('app.color.ink'))
        this.action($r('app.string.forward_page'), 'nextPage', this.player.queuePage * 40 < this.player.count,
          () => { this.player.showQueue(this.player.queuePage + 1) })
      }
    }
    this.action($r('app.string.keep_now'), 'keepNow', this.player.count > 1, () => this.keep())
  }

  @Builder
  lyrics() {
    Row({ space: 8 }) {
      this.action($r('app.string.load_lrc'), 'pickLrc', true, () => { this.player.read(true) })
      Text(clockText(this.player.position)).fontColor(accentText(this.activePalette))
    }
    if (this.player.lyricError) {
      Text($r('app.string.bad_lrc')).fontColor($r('app.color.ink'))
    }
    if (this.player.lines.length > 0) {
      List({ scroller: this.scroller, space: 8 }) {
        LazyForEach(this.player.source, (item: LyricLine, index: number) => {
          ListItem() {
            Text(item.translation ? item.text + '\n' + item.translation : item.text)
              .fontColor(this.player.active === index ? accentText(this.activePalette) : $r('app.color.ink'))
              .opacity(this.player.active === index ? 1 : 0.62)
              .fontWeight(this.player.active === index ? FontWeight.Bold : FontWeight.Normal)
              .fontSize(19).padding(10).width('100%').textAlign(TextAlign.Center)
          }.id('lyric-' + index).onClick(() => this.player.seek(item.time - this.player.offset))
        }, (item: LyricLine) => JSON.stringify(item))
      }.width('100%').layoutWeight(1)
        .onAppear(() => this.follow())
        .onVisibleAreaChange([0], (visible: boolean) => { if (visible) { this.follow() } })
      Row({ space: 8 }) {
        this.action($r('app.string.earlier'), 'earlier', true, () => { this.player.adjust(250) })
        Text($r('app.string.offset', this.player.offset)).fontColor($r('app.color.ink'))
        this.action($r('app.string.later'), 'later', true, () => { this.player.adjust(-250) })
      }
    } else {
      Text($r('app.string.no_lrc')).fontColor($r('app.color.ink')).layoutWeight(1)
    }
  }

  build() {
    Column({ space: this.compact ? 3 : 10 }) {
      Row({ space: 10 }) {
        Text(this.player.title).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        if (!this.beside) {
          this.action($r('app.string.close_panel'), 'closePanel', true, () => { this.player.closePanel() })
        } else if (this.player.panel === 'queue') {
          this.action($r('app.string.lyrics'), 'sideLyrics', true, () => { this.player.read(false) })
        } else if (this.player.count > 0) {
          this.action($r('app.string.queue'), 'sideQueue', true, () => { this.player.showQueue(Math.ceil(this.player.index / 40)) })
        }
      }.width('100%')
      if (this.player.panel === 'queue') {
        this.queue()
      } else {
        this.lyrics()
      }
      if (!this.compact && !this.beside) {
        Button(this.player.state === 'playing' ? $r('app.string.pause') : $r('app.string.play'))
        .id('panelToggle').width('100%').backgroundColor(accent(this.activePalette))
        .fontColor(onAccent(this.activePalette)).onClick(() => this.player.toggle())
      }
    }.width('100%').constraintSize({ maxWidth: 760 }).layoutWeight(1).padding(this.compact ? 3 : 12)
  }
}
