import { CreatePlaylistRow } from '../feature_playlist/CreatePlaylistRow'
import { SelectionBrush } from '../common/SelectionBrush'
import { onAccent, accent, accentText, soft } from '../common/Palette'
import { AppIcon } from '../common/AppIcon'
import { glassEnabled } from '../common/Immersive'
import { LibraryViewModel } from '../feature_library/LibraryViewModel'
import { Playlist } from '../feature_playlist/Collections'
import { Mode, Edit, QueueRow, dragQueueRows, nextMode, queueRowKey } from '../playback_service/Policy'
import { PlayerViewModel } from './PlayerViewModel'

const CLEAR_RED: string = '#E5484D'

@Component
export struct QueueSheet {
  private brush: SelectionBrush = new SelectionBrush()
  @StorageProp('activePalette') activePalette: number = 0
  @ObjectLink player: PlayerViewModel
  @ObjectLink model: LibraryViewModel
  @Prop compact: boolean = false
  @Prop reduced: boolean = false
  @Prop saving: boolean = false
  onClose: () => void = () => {}
  @State selecting: boolean = false
  @State selected: QueueRow[] = []
  @State choosingPlaylist: boolean = false
  @State movingId: number = 0
  @State movingFrom: number = 0
  @State movingTo: number = 0
  @State movingTitle: string = ''
  @State working: boolean = false
  @State localError: boolean = false

  private glass(): boolean {
    return glassEnabled(this.reduced, this.saving)
  }

  private rowFill(current: boolean): ResourceColor {
    if (this.glass()) {
      return current ? soft(this.activePalette) : $r('app.color.glass_tint')
    }
    return current ? soft(this.activePalette) : $r('app.color.surface')
  }

  private iconFill(): ResourceColor {
    return this.glass() ? Color.Transparent : $r('app.color.plate')
  }

  private modeIcon(): Resource {
    switch (this.player.mode) {
      case Mode.RepeatAll:
        return $r('sys.symbol.repeat')
      case Mode.RepeatOne:
        return $r('sys.symbol.repeat_1')
      case Mode.Shuffle:
        return $r('sys.symbol.shuffle')
      default:
        return $r('sys.symbol.order_play')
    }
  }

  private modeLabel(): Resource {
    switch (this.player.mode) {
      case Mode.RepeatAll:
        return $r('app.string.repeat_list')
      case Mode.RepeatOne:
        return $r('app.string.repeat_one')
      case Mode.Shuffle:
        return $r('app.string.shuffle')
      default:
        return $r('app.string.sequence')
    }
  }

  private async cycleMode(): Promise<void> {
    if (this.working) {
      return
    }
    this.working = true
    this.localError = false
    try {
      await this.player.changeMode(nextMode(this.player.mode))
      this.clearMove()
      await this.player.showQueue(1)
    } catch {
      this.localError = true
    } finally {
      this.working = false
    }
    if (this.player.editFailed) {
      this.localError = true
    }
  }

  private canReorder(): boolean {
    return !this.selecting && this.player.count > 1 && (this.player.mode !== Mode.Shuffle || !this.player.shuffled)
  }

  private isSelected(id: number): boolean {
    return this.selected.some(item => item.id === id)
  }

  private selectedCount(): number { return this.selected.length }

  private allSelected(): boolean {
    return this.player.count > 0 && this.selected.length === this.player.count
  }

  private toggleRow(row: QueueRow): void {
    if (this.working) { return }
    this.selected = this.isSelected(row.id) ? this.selected.filter(item => item.id !== row.id) : this.selected.concat([row])
  }

  private async toggleAll(): Promise<void> {
    if (this.working) { return }
    if (this.allSelected()) { this.selected = []; return }
    this.working = true
    try {
      this.selected = await this.player.allQueueRows()
    } catch {
      this.localError = true
    } finally {
      this.working = false
    }
  }

  private queueScroller: Scroller = new Scroller()
  private listHeight: number = 0
  private dragRows: QueueRow[] = []
  private dragFrom: number = -1
  private dropSlot: number = -1
  private pointerY: number = 0
  private edgeTimer: number = -1
  @State liftedId: number = 0
  @State lineY: number = -1

  aboutToDisappear(): void {
    this.stopEdgeScroll()
    this.dragRows = []
    this.dragFrom = -1
  }

  private beginDrag(event: GestureEvent): void {
    if (!this.canReorder() || this.working || !event.fingerList.length) { return }
    const finger = event.fingerList[0]
    let from = -1
    try {
      from = this.queueScroller.getItemIndex(finger.localX, finger.localY)
    } catch { return }
    const row = this.player.rows[from]
    if (!row) { return }
    this.dragRows = this.player.rows.slice()
    this.dragFrom = from
    this.dropSlot = from
    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 130, curve: Curve.EaseOut },
      () => { this.liftedId = row.id })
  }

  private stopEdgeScroll(): void {
    if (this.edgeTimer >= 0) {
      clearInterval(this.edgeTimer)
      this.edgeTimer = -1
    }
  }

  private edgeStep(): number {
    const edge = Math.min(32, this.listHeight / 4)
    return this.pointerY < edge ? -8 : (this.pointerY > this.listHeight - edge ? 8 : 0)
  }

  private updateDrag(event: GestureEvent): void {
    if (this.dragFrom < 0 || !event.fingerList.length) { return }
    this.pointerY = event.fingerList[0].localY
    this.updateLine()
    if (!this.edgeStep() || this.dragFrom < 0) {
      this.stopEdgeScroll()
    } else if (this.edgeTimer < 0) {
      this.edgeTimer = setInterval(() => {
        try {
          this.queueScroller.scrollBy(0, this.edgeStep())
          this.updateLine()
        } catch { this.endDrag(false) }
      }, 32)
    }
  }

  // Use the actual visible row midpoints, including wrapped names and next-up labels.
  // Slots refer to gaps in the unchanged list until the finger is released.
  private updateLine(): void {
    let slot = -1
    let y = 0
    try {
      for (let i = 0; i < this.dragRows.length; i++) {
        const rect = this.queueScroller.getItemRect(i)
        if (rect.height <= 0 || rect.y + rect.height <= 0) { continue }
        if (rect.y >= this.listHeight) { break }
        if (this.pointerY < rect.y + rect.height / 2) {
          slot = i
          y = rect.y - 4
          break
        }
        slot = i + 1
        y = rect.y + rect.height + 1
      }
    } catch {
      this.endDrag(false)
      return
    }
    this.dropSlot = slot
    this.lineY = slot < 0 ? -1 : Math.max(0, Math.min(this.listHeight - 3, y))
  }

  private endDrag(commit: boolean): void {
    this.stopEdgeScroll()
    const from = this.dragFrom
    if (from < 0) { return }
    const to = this.dropSlot > from ? this.dropSlot - 1 : this.dropSlot
    const samePage = this.dragRows.length === this.player.rows.length &&
      this.dragRows.every((row: QueueRow, i: number) => row.id === this.player.rows[i].id)
    this.dragFrom = -1
    this.dragRows = []
    this.lineY = -1
    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut }, () => {
      this.liftedId = 0
      if (commit && samePage && to >= 0 && to !== from) { this.drag(from, to) }
    })
  }

  private async drag(from: number, to: number): Promise<void> {
    if (!this.canReorder() || this.working) { return }
    const before = this.player.rows
    const rows = dragQueueRows(before, from, to)
    if (rows === before) { return }
    this.player.rows = rows
    this.localError = false
    this.working = true
    try {
      await this.player.queueMove(rows[to].id, rows[to].position)
      if (this.player.editFailed) {
        this.localError = true
        if (this.player.rows === rows) { this.player.rows = before }
      }
    } finally {
      this.working = false
    }
  }

  private enterSelection(): void {
    if (this.working || this.player.count === 0) {
      return
    }
    this.clearMove()
    this.choosingPlaylist = false
    this.localError = false
    this.selected = []
    this.selecting = true
  }

  private exitSelection(): void {
    this.selecting = false
    this.choosingPlaylist = false
    this.selected = []
    this.localError = false
  }

  // Swipe reveals a precise destination for moves across pages.
  private clearMove(): void {
    this.movingId = 0
    this.movingFrom = 0
    this.movingTo = 0
    this.movingTitle = ''
  }

  // ForEach retains the original builder arguments for stable keys.
  private currentRow(row: QueueRow): QueueRow {
    return this.player.rows.find(item => item.id === row.id) || row
  }

  private startMove(row: QueueRow): void {
    if (this.working || !this.canReorder()) {
      return
    }
    this.choosingPlaylist = false
    this.localError = false
    this.movingId = row.id
    this.movingFrom = row.position
    this.movingTo = row.position
    this.movingTitle = row.title
  }

  private setMoveTarget(position: number): void {
    const count = Math.max(1, this.player.count)
    this.movingTo = Math.max(1, Math.min(count, Math.round(position)))
  }

  private async finishMove(): Promise<void> {
    if (this.working || this.movingId <= 0 || this.player.count <= 1) {
      return
    }
    const id = this.movingId
    const target = this.movingTo
    this.working = true
    this.localError = false
    await this.player.queueMove(id, target)
    this.working = false
    if (this.player.editFailed) {
      this.localError = true
      return
    }
    this.clearMove()
    await this.player.showQueue(Math.max(1, Math.ceil(target / 40)))
  }

  private async shuffleAgain(): Promise<void> {
    if (this.working) {
      return
    }
    this.working = true
    this.localError = false
    await this.player.queueShuffle()
    this.working = false
  }

  private async removeSelected(): Promise<void> {
    if (this.working || this.selectedCount() === 0) {
      return
    }
    const ids = this.selected.map(row => row.id)
    this.working = true
    this.localError = false
    await this.player.queueRemove(ids)
    this.working = false
    if (this.player.editFailed) {
      this.localError = true
      return
    }
    if (this.player.count === 0) {
      this.exitSelection()
      this.onClose()
      return
    }
    this.exitSelection()
  }

  private async openPlaylistPicker(): Promise<void> {
    if (this.working || this.selectedCount() === 0) {
      return
    }
    this.working = true
    this.localError = false
    await this.model.loadLists(this.player.trackId)
    this.working = false
    this.choosingPlaylist = true
  }

  private async addToPlaylist(list?: Playlist, name: string = ''): Promise<void> {
    if (this.working) {
      return
    }
    const ids = this.selected.map(row => row.trackId)
    if (ids.length === 0) {
      return
    }
    this.working = true
    this.localError = false
    const ok = list ? await this.model.addTracksToPlaylist(list.id, ids) : await this.model.createWithTracks(name, ids)
    this.working = false
    if (!ok) {
      this.localError = true
      return
    }
    this.exitSelection()
    try {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.added_to_playlist') })
    } catch {
      // The playlist change has already been saved; a toast failure must not undo it.
    }
  }

  private confirmClearQueue(): void {
    if (this.player.count <= 0 || this.working) {
      return
    }
    this.getUIContext().showAlertDialog({
      title: $r('app.string.clear_queue_title'),
      message: $r('app.string.clear_queue_ask'),
      buttons: [
        { value: $r('app.string.cancel'), fontColor: $r('app.color.muted'), action: () => {} },
        {
          value: $r('app.string.keep_now'),
          fontColor: accentText(this.activePalette),
          action: async () => {
            this.working = true
            await this.player.edit(Edit.KeepCurrent, 0)
            this.working = false
            if (!this.player.editFailed) {
              this.exitSelection()
            }
          }
        },
        {
          value: $r('app.string.clear_all_entries'),
          fontColor: CLEAR_RED,
          action: () => { this.clearAllQueue() }
        }
      ]
    })
  }

  private async clearAllQueue(): Promise<void> {
    if (this.working) {
      return
    }
    this.working = true
    this.localError = false
    await this.player.clearQueue()
    this.working = false
    if (this.player.editFailed) {
      this.localError = true
      return
    }
    this.exitSelection()
    try {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.clear_queue_done') })
    } catch {
      // The queue is already cleared; a toast failure must not keep the sheet open.
    }
    this.onClose()
  }

  private async removeRow(row: QueueRow): Promise<void> {
    if (this.working) {
      return
    }
    this.working = true
    this.localError = false
    await this.player.queueRemove([row.id])
    this.working = false
    if (this.player.editFailed) {
      this.localError = true
      return
    }
    if (this.player.count === 0) {
      this.exitSelection()
      this.onClose()
    }
  }

  @Builder
  iconButton(glyph: Resource, id: string, label: Resource, tint: ResourceColor, enabled: boolean, action: () => void) {
    Button({ type: ButtonType.Circle }) {
      AppIcon({ glyph: glyph, iconSize: 20, tint: tint })
    }
    .id(id)
    .width(40)
    .height(40)
    .padding(0)
    .backgroundColor($r('app.color.plate'))
    .enabled(enabled)
    .opacity(enabled ? 1 : 0.35)
    .accessibilityText(label)
    .onClick(action)
  }

  @Builder
  header() {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text(this.choosingPlaylist ? $r('app.string.add_to_playlist') :
          (this.selecting ? $r('app.string.select_songs') : $r('app.string.queue')))
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        Text(this.choosingPlaylist ? $r('app.string.choose_playlist_hint') :
          (this.selecting ? '' : $r('app.string.ordinal', this.player.index, this.player.count)))
          .fontSize(11).fontColor($r('app.color.muted'))
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      if (this.choosingPlaylist) {
        this.iconButton($r('sys.symbol.chevron_left'), 'playlistBack', $r('app.string.back'), $r('app.color.ink'), !this.working,
          () => { this.choosingPlaylist = false })
      } else {
        this.iconButton($r('sys.symbol.checkmark_circle'), 'queueSelect', $r('app.string.select_songs'),
          this.selecting ? accentText(this.activePalette) : $r('app.color.ink'), !this.working && this.player.count > 0,
          () => { if (this.selecting) { this.exitSelection() } else { this.enterSelection() } })
        this.iconButton($r('sys.symbol.trash'), 'clearQueue', $r('app.string.clear_queue'), CLEAR_RED,
          !this.working && this.player.count > 0, () => this.confirmClearQueue())
      }
      this.iconButton($r('sys.symbol.xmark'), 'queueClose', $r('app.string.close_panel'), $r('app.color.ink'),
        !this.working, () => { this.onClose() })
    }.width('100%')
  }

  @Builder
  modeButton() {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 5 }) {
        AppIcon({ glyph: this.modeIcon(), iconSize: 15, tint: accentText(this.activePalette) })
        Text(this.modeLabel()).fontSize(this.compact ? 11 : 12).fontColor(accentText(this.activePalette)).maxLines(1)
      }
    }
    .id('queueMode')
    .layoutWeight(1)
    .height(38)
    .padding(0)
    .backgroundColor(soft(this.activePalette))
    .enabled(!this.working)
    .accessibilityText(this.modeLabel())
    .onClick(() => { this.cycleMode() })
  }

  @Builder
  orderActions() {
    if (!this.selecting && !this.choosingPlaylist) {
      if (this.player.mode === Mode.Shuffle) {
        Row({ space: 6 }) {
          this.modeButton()
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              AppIcon({ glyph: $r('sys.symbol.shuffle'), iconSize: 15, tint: accentText(this.activePalette) })
              Text($r('app.string.reshuffle')).fontSize(this.compact ? 11 : 12)
                .fontColor(accentText(this.activePalette)).maxLines(1)
            }
          }
          .id('shuffleAgain')
          .layoutWeight(1)
          .height(38)
          .padding(0)
          .backgroundColor(soft(this.activePalette))
          .enabled(!this.working)
          .onClick(() => this.shuffleAgain())
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              AppIcon({ glyph: this.player.shuffled ? $r('sys.symbol.repeat') : $r('sys.symbol.list_bullet'), iconSize: 15,
                tint: this.player.shuffled ? onAccent(this.activePalette) : $r('app.color.ink') })
              Text(this.player.shuffled ? $r('app.string.shuffle_order') : $r('app.string.original_order'))
                .fontSize(this.compact ? 11 : 12)
                .fontColor(this.player.shuffled ? onAccent(this.activePalette) : $r('app.color.ink')).maxLines(1)
            }
          }
          .id('queueOrder')
          .layoutWeight(1)
          .height(38)
          .padding(0)
          .backgroundColor(this.player.shuffled ? accent(this.activePalette) : this.iconFill())
          .border(this.glass() || this.player.shuffled ? { width: 0, color: Color.Transparent } : { width: 1, color: $r('app.color.line') })
          .enabled(!this.working)
          .onClick(() => {
            this.exitSelection()
            this.clearMove()
            this.player.shuffled = !this.player.shuffled
            this.player.showQueue(1)
          })
        }.width('100%')
      } else {
        Row() {
          this.modeButton()
        }.width('100%')
      }
    }
  }

  @Builder
  selectionActions() {
    if (this.selecting && !this.choosingPlaylist) {
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Text($r('app.string.selected_count', this.selectedCount())).fontSize(12).fontColor($r('app.color.muted'))
          Blank()
          Button(this.allSelected() ? $r('app.string.unselect_all') : $r('app.string.select_all'), { type: ButtonType.Capsule })
            .id('queueSelectAll').height(30).fontSize(11).padding({ left: 12, right: 12 })
            .fontColor(accentText(this.activePalette)).backgroundColor(soft(this.activePalette))
            .enabled(!this.working && this.player.rows.length > 0)
            .onClick(() => this.toggleAll())
        }.width('100%')
        Row({ space: 8 }) {
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 6 }) {
              AppIcon({ glyph: $r('sys.symbol.plus'), iconSize: 15, tint: $r('app.color.ink') })
              Text($r('app.string.add_to_playlist')).fontSize(13).fontColor($r('app.color.ink'))
            }
          }
          .id('selectedAddPlaylist').layoutWeight(1).height(38).padding(0)
          .backgroundColor(this.iconFill()).border({ width: 1, color: $r('app.color.line') })
          .enabled(!this.working && this.selectedCount() > 0)
          .opacity(this.selectedCount() > 0 ? 1 : 0.4)
          .onClick(() => this.openPlaylistPicker())
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 6 }) {
              AppIcon({ glyph: $r('sys.symbol.trash'), iconSize: 15, tint: CLEAR_RED })
              Text($r('app.string.remove_selected')).fontSize(13).fontColor(CLEAR_RED)
            }
          }
          .id('selectedRemove').layoutWeight(1).height(38).padding(0)
          .backgroundColor(this.iconFill()).border({ width: 1, color: $r('app.color.line') })
          .enabled(!this.working && this.selectedCount() > 0)
          .opacity(this.selectedCount() > 0 ? 1 : 0.4)
          .onClick(() => this.removeSelected())
        }.width('100%')
      }.width('100%')
    }
  }

  @Builder
  moveAction(row: QueueRow) {
    Button($r('app.string.move_to_position')).fontSize(12).onClick(() => this.startMove(this.currentRow(row)))
  }

  @Builder
  row(row: QueueRow) {
    ListItem() {
      Row({ space: 8 }) {
        if (this.selecting) {
          Stack() {
            Checkbox({ name: 'queue-' + row.id, group: 'queueSelection' })
              .select(this.isSelected(row.id))
              .selectedColor(accent(this.activePalette))
              .enabled(!this.working)
              .hitTestBehavior(HitTestMode.None)
          }.width(40).height(40).onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.brush.arm(event, this.player.rows.findIndex(item => item.id === row.id), this.isSelected(row.id))
            }
          })
        }
        if (row.id === this.player.entry) {
          AppIcon({ glyph: $r('sys.symbol.play_fill'), iconSize: 16, tint: accent(this.activePalette) })
        }
        Column({ space: 2 }) {
          Text(row.title)
            .fontSize(13).fontWeight(FontWeight.Medium)
            .fontColor(row.id === this.player.entry ? accentText(this.activePalette) : $r('app.color.ink'))
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          if (row.nextQueued && row.id !== this.player.entry) {
            Row({ space: 3 }) {
              AppIcon({ glyph: $r('sys.symbol.forward_end_fill'), iconSize: 11, tint: accentText(this.activePalette) })
              Text($r('app.string.next_in_queue')).fontSize(10).fontColor(accentText(this.activePalette))
            }.id('nextMark-' + this.currentRow(row).position)
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1).clip(true)
        if (!this.selecting) {
          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: $r('sys.symbol.xmark'), iconSize: 16, tint: $r('app.color.muted') })
          }
          .id('removeQueue-' + this.currentRow(row).position).width(34).height(38).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.remove_row')).enabled(!this.working)
          .onClick(() => { this.removeRow(row) })
        }
      }
      .id('queue-row-' + this.currentRow(row).position)
      .opacity(this.liftedId === row.id ? 0.58 : 1)
      .scale({ x: this.liftedId === row.id && !this.reduced && !this.saving ? 0.97 : 1, y: 1 })
      .width('100%').constraintSize({ minHeight: 56 }).padding({ left: 8, right: 6, top: 5, bottom: 5 })
      .backgroundColor(row.id === this.player.entry ? soft(this.activePalette) : $r('app.color.surface'))
      .borderRadius(16)
      .onClick(() => {
        if (this.selecting) {
          this.toggleRow(row)
        } else if (!this.working) {
          this.player.jump(this.currentRow(row))
          this.onClose()
        }
      })
    }.swipeAction({ end: this.canReorder() ? () => this.moveAction(row) : undefined })
  }

  @Builder
  playlistPicker() {
    CreatePlaylistRow({ glass: this.glass(), busy: this.model.busy || this.working,
      onCreate: (name: string) => { this.addToPlaylist(undefined, name) } })
    if (this.model.lists.length === 0) {
      Column({ space: 10 }) {
        AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 34, tint: $r('app.color.muted') })
        Text($r('app.string.no_playlists')).fontSize(13).fontColor($r('app.color.muted'))
      }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
    } else {
      List({ space: 6 }) {
        ForEach(this.model.lists, (list: Playlist) => {
          ListItem() {
            Row({ space: 10 }) {
              Stack() {
                AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 18, tint: accentText(this.activePalette) })
              }.width(38).height(38).borderRadius(12).backgroundColor(soft(this.activePalette))
              Column({ space: 2 }) {
                Text(list.name).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text($r('app.string.num_songs', list.count)).fontSize(11).fontColor($r('app.color.muted'))
              }.alignItems(HorizontalAlign.Start).layoutWeight(1).clip(true)
              AppIcon({ glyph: $r('sys.symbol.plus'), iconSize: 18, tint: accentText(this.activePalette) })
            }
            .width('100%').height(56).padding({ left: 10, right: 12 })
            .backgroundColor(this.glass() ? $r('app.color.glass_tint') : $r('app.color.surface'))
            .borderRadius(16).border({ width: 1, color: $r('app.color.line') })
            .enabled(!this.working)
            .onClick(() => { this.addToPlaylist(list) })
          }
        }, (list: Playlist) => list.id.toString() + ':' + list.name + ':' + list.count.toString())
      }.id('queuePlaylistPicker').width('100%').layoutWeight(1).scrollBar(BarState.Off)
    }
  }

  @Builder
  movePicker() {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        Stack() {
          AppIcon({ glyph: $r('sys.symbol.line_3_horizontal'), iconSize: 19, tint: accentText(this.activePalette) })
        }.width(40).height(40).borderRadius(13).backgroundColor(soft(this.activePalette))
        Column({ space: 2 }) {
          Text($r('app.string.move_to_title')).fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
          Text(this.movingTitle).fontSize(12).fontColor($r('app.color.muted')).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1).clip(true)
      }.width('100%')
      Column({ space: 8 }) {
        Text($r('app.string.move_target', this.movingTo, this.player.count)).id('moveTargetLabel')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).textAlign(TextAlign.Center).width('100%')
        Slider({ value: this.movingTo, min: 1, max: Math.max(2, this.player.count), step: 1 })
          .id('moveTarget').width('100%').trackThickness(6)
          .trackColor($r('app.color.line')).selectedColor(accent(this.activePalette)).blockColor(accent(this.activePalette))
          .enabled(!this.working)
          .onChange((value: number) => { this.setMoveTarget(value) })
        Row({ space: 8 }) {
          Button($r('app.string.move_to_top'), { type: ButtonType.Capsule }).id('moveToTop')
            .layoutWeight(1).height(36).fontSize(12).fontColor($r('app.color.ink'))
            .backgroundColor(this.iconFill()).border({ width: 1, color: $r('app.color.line') })
            .enabled(!this.working).onClick(() => { this.setMoveTarget(1) })
          Button($r('app.string.move_to_bottom'), { type: ButtonType.Capsule }).id('moveToBottom')
            .layoutWeight(1).height(36).fontSize(12).fontColor($r('app.color.ink'))
            .backgroundColor(this.iconFill()).border({ width: 1, color: $r('app.color.line') })
            .enabled(!this.working).onClick(() => { this.setMoveTarget(this.player.count) })
        }.width('100%')
      }.width('100%').padding(16).backgroundColor(this.rowFill(false)).borderRadius(20)
      Text($r('app.string.move_picker_hint')).fontSize(11).fontColor($r('app.color.muted'))
        .lineHeight(17).width('100%').padding({ left: 4 })
      Row({ space: 8 }) {
        Button($r('app.string.cancel'), { type: ButtonType.Capsule }).id('moveCancel')
          .layoutWeight(1).height(42).fontSize(13).fontColor($r('app.color.ink')).backgroundColor(this.iconFill())
          .enabled(!this.working).onClick(() => { this.clearMove() })
        Button($r('app.string.move_confirm'), { type: ButtonType.Capsule }).id('moveConfirm')
          .layoutWeight(1).height(42).fontSize(13).fontColor(onAccent(this.activePalette)).backgroundColor(accent(this.activePalette))
          .enabled(!this.working && this.movingTo !== this.movingFrom)
          .opacity(!this.working && this.movingTo !== this.movingFrom ? 1 : 0.45)
          .onClick(() => { this.finishMove() })
      }.width('100%')
    }.width('100%').layoutWeight(1).padding({ top: 4 })
  }

  build() {
    Column({ space: 8 }) {
      this.header()

      if (this.choosingPlaylist) {
        this.playlistPicker()
      } else if (this.movingId > 0) {
        if (this.player.editFailed || this.localError) {
          Text($r('app.string.queue_error')).fontSize(12).fontColor(accentText(this.activePalette)).padding({ left: 4 })
        }
        this.movePicker()
      } else {
        if (this.player.editFailed || this.localError) {
          Text($r('app.string.queue_error')).fontSize(12).fontColor(accentText(this.activePalette)).padding({ left: 4 })
        }
        this.orderActions()
        this.selectionActions()
        if (this.canReorder() && !this.compact) {
          Text($r('app.string.move_hint')).fontSize(11).fontColor($r('app.color.muted')).maxLines(1)
        }

        Stack({ alignContent: Alignment.TopStart }) {
          List({ scroller: this.queueScroller, space: 5 }) {
            ForEach(this.player.rows, (row: QueueRow) => {
              this.row(row)
            }, (row: QueueRow) => queueRowKey(row))
          }
          .id('queueList').hitTestBehavior(this.working ? HitTestMode.None : HitTestMode.Default)
          .width('100%').height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .onAreaChange((_old: Area, area: Area) => { this.listHeight = Number(area.height); this.brush.resize(area) })
          .onDisAppear(() => this.brush.stop())
          .onTouch((event: TouchEvent) => this.brush.release(event))
          .onGestureJudgeBegin((info: GestureInfo) => this.brush.judge(info))
          .priorityGesture(PanGesture({ direction: PanDirection.Vertical, distance: 5 }).tag('brush')
            .onActionStart((event: GestureEvent) => this.brush.begin(event, this.queueScroller,
            this.player.rows.length, 0, 0, (from: number, to: number, checked: boolean) => {
              if (!this.selecting || this.working) { this.brush.stop(); return }
              for (const item of this.player.rows.slice(Math.min(from, to), Math.max(from, to) + 1)) {
                if (this.isSelected(item.id) !== checked) { this.toggleRow(item) }
              }
            }))
            .onActionUpdate((event: GestureEvent) => this.brush.move(event))
            .onActionEnd(() => this.brush.stop())
            .onActionCancel(() => this.brush.stop()))
          .gesture(GestureGroup(GestureMode.Sequence,
            LongPressGesture({ repeat: false, duration: 400 })
              .onAction((event: GestureEvent) => this.beginDrag(event)),
            PanGesture({ direction: PanDirection.Vertical, distance: 2 })
              .onActionStart((event: GestureEvent) => this.updateDrag(event))
              .onActionUpdate((event: GestureEvent) => this.updateDrag(event))
              .onActionEnd(() => this.endDrag(true))
              .onActionCancel(() => this.endDrag(false))
          ).onCancel(() => this.endDrag(false)))
          if (this.lineY >= 0) {
            Divider().strokeWidth(3).color(accent(this.activePalette)).width('100%')
              .position({ x: 0, y: this.lineY }).hitTestBehavior(HitTestMode.None)
          }
        }.width('100%').layoutWeight(1).padding({ top: 1, bottom: 8 }).clip(true)
      }

      if (!this.choosingPlaylist && this.movingId <= 0 && this.player.count > 40) {
        Row({ space: 10 }) {
          if (this.player.queuePage > 1) {
            Button($r('app.string.back_page'), { type: ButtonType.Capsule })
              .id('queuePrev').height(34).fontSize(12).fontColor($r('app.color.ink')).backgroundColor(this.iconFill())
              .enabled(!this.working)
              .onClick(() => {
                this.clearMove()
                this.player.showQueue(this.player.queuePage - 1)
              })
          }
          Blank()
          Text($r('app.string.page', this.player.queuePage)).fontSize(11).fontColor($r('app.color.muted'))
          Blank()
          if (this.player.queuePage < Math.ceil(this.player.count / 40)) {
            Button($r('app.string.forward_page'), { type: ButtonType.Capsule })
              .id('queueNext').height(34).fontSize(12).fontColor($r('app.color.ink')).backgroundColor(this.iconFill())
              .enabled(!this.working)
              .onClick(() => {
                this.clearMove()
                this.player.showQueue(this.player.queuePage + 1)
              })
          }
        }.width('100%').padding({ bottom: 6 })
      }
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: 620 })
    .padding({
      left: this.compact ? 12 : 18,
      right: this.compact ? 12 : 18,
      top: 4,
      bottom: 8
    })
  }
}
