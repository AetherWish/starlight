import { CreatePlaylistRow } from './CreatePlaylistRow'
import { onAccent, accent, accentText, soft } from '../common/Palette'
import { AppIcon } from '../common/AppIcon'
import { glassEnabled } from '../common/Immersive'
import { LibraryViewModel } from '../feature_library/LibraryViewModel'
import { PlayerViewModel } from '../feature_player/PlayerViewModel'
import { Playlist } from './Collections'
import { Edit } from '../playback_service/Policy'

@Component
export struct SongManager {
  @StorageProp('activePalette') activePalette: number = 0
  @ObjectLink model: LibraryViewModel
  @ObjectLink player: PlayerViewModel
  @Prop compact: boolean = false
  @Prop split: boolean = false
  @Prop reduced: boolean = false
  @Prop saving: boolean = false
  @Prop section: string = 'full'
  onClose: () => void = () => {}
  onPlay: () => void = () => {}
  @State page: string = 'full'
  @State batchIds: number[] = []
  @State working: boolean = false
  @State favored: boolean = false
  @State title: string = ''
  @State artist: string = ''
  @State album: string = ''
  @State owner: string = ''

  private glass(): boolean {
    return glassEnabled(this.reduced, this.saving)
  }

  private cardFill(): ResourceColor {
    return this.glass() ? $r('app.color.glass_tint') : $r('app.color.surface')
  }

  private resetFields(): void {
    this.favored = this.model.selected.favorite
    this.title = this.model.selected.title
    this.artist = this.model.selected.artist
    this.album = this.model.selected.albumName
    this.owner = this.model.selected.owner
  }

  aboutToAppear(): void {
    if (this.section === 'batch') {
      this.batchIds = this.model.picks.map(item => item.id)
      this.page = 'full'
    } else {
      this.page = this.section
    }
    this.resetFields()
  }

  private heading(): Resource {
    if (this.page === 'edit') {
      return $r('app.string.edit_song_info')
    }
    if (this.page === 'lists') {
      return $r('app.string.add_to_playlist')
    }
    if (this.page === 'counts') { return $r('app.string.play_counts') }
    return $r('app.string.manage_song')
  }

  private play(): void {
    this.model.manager = false
    const origin = this.model.playOrigin(this.model.filter)
    if (this.batchIds.length) {
      this.player.play(this.batchIds[0], this.model.selectionFilter(this.batchIds), origin.kind, origin.name)
      this.model.endSelection()
    } else {
      this.player.play(this.model.selected.id, this.model.filter, origin.kind, origin.name)
    }
    this.onPlay()
  }

  private async enqueue(action: Edit): Promise<void> {
    if (this.working) { return }
    this.working = true
    const ids = this.batchIds.length ? this.batchIds : [this.model.selected.id]
    try {
      await this.player.edit(action, ids[0], ids.slice(1), this.model.playOrigin())
    } catch {
      this.model.status = 'error'
      return
    } finally {
      this.working = false
    }
    if (this.player.editFailed) {
      this.model.status = 'error'
      return
    }
    if (this.batchIds.length) { this.model.endSelection() }
    this.onClose()
  }

  private confirmRemoval(): void {
    const ids = this.batchIds.length ? this.batchIds.slice() : [this.model.selected.id]
    this.getUIContext().showAlertDialog({
      title: $r('app.string.remove_title'),
      message: this.batchIds.length ? $r('app.string.remove_tracks_hint', ids.length) :
        $r('app.string.remove_hint', this.model.selected.title),
      primaryButton: { value: $r('app.string.keep_song'), action: () => {} },
      secondaryButton: {
        value: $r('app.string.remove_song'),
        fontColor: accentText(this.activePalette),
        action: () => this.model.removeTracks(ids)
      }
    })
  }

  @State counts: number[] = []
  @State countError: boolean = false
  private periods: Resource[] = [$r('app.string.p_day'), $r('app.string.p_week'), $r('app.string.p_month'), $r('app.string.p_year')]

  private removalLabel(): Resource {
    if (this.model.filter.scope === -1) { return $r('app.string.out_favorites') }
    if (this.model.filter.scope > 0) { return $r('app.string.out_playlist') }
    return $r('app.string.remove_from_library')
  }

  private removeHere(): void {
    const scope = this.model.filter.scope
    if (scope !== -1 && scope <= 0) { this.confirmRemoval(); return }
    const song = this.model.selected
    const ids = this.batchIds.length ? this.batchIds : [song.id]
    this.getUIContext().showAlertDialog({
      title: this.removalLabel(), message: $r('app.string.out_confirm', ids.length),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: { value: this.removalLabel(), action: () => {
        if (this.model.filter.scope !== scope) { return }
        this.onClose()
        if (scope > 0) { this.model.removeMembers([song.memberId]) }
        else { this.model.removeFavorites(ids, this.player.trackId) }
      } }
    })
  }

  private openSection(target: string): void {
    this.page = target
    if (target === 'counts') {
      this.countError = false
      this.counts = []
      this.player.totals(this.model.selected.id).then(values => {
        this.counts = values
        this.countError = values.length !== 4
      }).catch(() => { this.countError = true })
    }
  }

  @Builder
  entryRow(glyph: Resource, label: Resource, testId: string, target: string) {
    Row({ space: 10 }) {
      AppIcon({ glyph: glyph, iconSize: 20, tint: accentText(this.activePalette) })
      Text(label).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).layoutWeight(1)
      AppIcon({ glyph: $r('sys.symbol.chevron_right'), iconSize: 16, tint: $r('app.color.muted') })
    }
    .id(testId).width('100%').height(52).padding({ left: 14, right: 12 })
    .backgroundColor($r('app.color.plate')).borderRadius(16)
    .accessibilityText(label)
    .onClick(() => this.openSection(target))
  }

  @Builder
  editForm() {
    Column({ space: 8 }) {
      Text($r('app.string.tags_hint')).fontSize(11).fontColor($r('app.color.muted')).lineHeight(17).width('100%')
      Text($r('app.string.tag_title')).fontSize(12).fontColor($r('app.color.muted')).width('100%')
      TextInput({ text: this.title }).id('tag_title').maxLength(512).height(42).fontSize(14)
        .fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate'))
        .onChange((value: string) => { this.title = value })
      Text($r('app.string.tag_artist')).fontSize(12).fontColor($r('app.color.muted')).width('100%')
      TextInput({ text: this.artist }).id('tag_artist').maxLength(512).height(42).fontSize(14)
        .fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate'))
        .onChange((value: string) => { this.artist = value })
      Text($r('app.string.tag_album')).fontSize(12).fontColor($r('app.color.muted')).width('100%')
      TextInput({ text: this.album }).id('tag_album').maxLength(512).height(42).fontSize(14)
        .fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate'))
        .onChange((value: string) => { this.album = value })
      Text($r('app.string.tag_owner')).fontSize(12).fontColor($r('app.color.muted')).width('100%')
      TextInput({ text: this.owner }).id('tag_owner').maxLength(512).height(42).fontSize(14)
        .fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate'))
        .onChange((value: string) => { this.owner = value })
      Button($r('app.string.save_tags'), { type: ButtonType.Capsule })
        .id('saveTags').height(42).width('100%').fontSize(14)
        .enabled(!this.model.busy && this.title.trim().length > 0)
        .fontColor(onAccent(this.activePalette)).backgroundColor(accent(this.activePalette))
        .onClick(() => this.model.saveTags(this.title, this.artist, this.album, this.owner))
    }
    .id('editSongForm')
    .width('100%').padding(this.compact ? 12 : 16)
    .backgroundColor(this.cardFill())
    .borderRadius(20).border({ width: 1, color: $r('app.color.line') })
  }

  private async createPlaylist(name: string): Promise<void> {
    if (this.working || this.model.busy) { return }
    const batch = this.batchIds.length > 0
    const ids = batch ? this.batchIds.slice() : [this.model.selected.id]
    this.working = true
    const created = await this.model.createWithTracks(name, ids)
    this.working = false
    if (!created) { return }
    if (batch) { this.model.endSelection() }
    this.onClose()
    try {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.added_to_playlist') })
    } catch {}
  }

  @Builder
  playlistList() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text($r('app.string.my_playlists')).fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).layoutWeight(1)
        Text($r('app.string.add_list')).fontSize(11).fontColor($r('app.color.muted'))
      }.width('100%').padding({ left: 4, right: 4, top: 4 })
      CreatePlaylistRow({ glass: this.glass(), busy: this.model.busy || this.working,
        onCreate: (name: string) => { this.createPlaylist(name) } })
      if (this.model.lists.length === 0) {
        Text($r('app.string.no_playlists')).fontSize(12).fontColor($r('app.color.muted'))
          .padding({ left: 4, right: 4, top: 8, bottom: 8 }).width('100%')
      }
      ForEach(this.model.lists, (list: Playlist) => {
        Row({ space: 10 }) {
          Stack() {
            AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 17, tint: accentText(this.activePalette) })
          }
          .width(36).height(36).borderRadius(12).backgroundColor(soft(this.activePalette))
          Column({ space: 2 }) {
            Text(list.name).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text($r('app.string.num_songs', list.count)).fontSize(11).fontColor($r('app.color.muted'))
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Button(list.contains ? $r('app.string.out_list') : $r('app.string.add_list'), { type: ButtonType.Capsule })
            .id('member-' + list.id).height(34).fontSize(12)
            .fontColor(list.contains ? accentText(this.activePalette) : $r('app.color.ink'))
            .backgroundColor(list.contains ? soft(this.activePalette) : $r('app.color.plate'))
            .enabled(!this.model.busy)
            .onClick(() => {
              if (this.batchIds.length) { this.model.addSelection(list.id, this.batchIds) }
              else { this.model.membership(list) }
            })
        }
        .width('100%').constraintSize({ minHeight: 54 }).padding({ left: 8, right: 8, top: 6, bottom: 6 })
        .backgroundColor(this.cardFill()).borderRadius(16)
      }, (list: Playlist) => JSON.stringify(list))
    }.width('100%')
  }

  build() {
    Scroll() {
      Column({ space: this.compact ? 10 : 14 }) {
        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text(this.heading())
              .fontSize(this.compact ? 20 : 24).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            Text(this.batchIds.length ? $r('app.string.selected_count', this.batchIds.length) : this.model.selected.title)
              .fontSize(12).fontColor($r('app.color.muted')).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: $r('sys.symbol.xmark'), iconSize: 20, tint: $r('app.color.ink') })
          }
          .id('closeManager')
          .width(40).height(40).padding(0)
          .backgroundColor($r('app.color.plate'))
          .accessibilityText($r('app.string.close_panel'))
          .onClick(() => this.onClose())
        }.width('100%').padding({ top: this.compact ? 4 : 12, bottom: 4 })

        if (this.page === 'full') {
          Row({ space: 8 }) {
            Button($r('app.string.play_now'), { type: ButtonType.Capsule })
              .id('managerPlay').layoutWeight(1).height(42).fontSize(13)
              .fontColor(onAccent(this.activePalette)).backgroundColor(accent(this.activePalette))
              .onClick(() => this.play())
            if (!this.batchIds.length && this.model.filter.scope !== -1) {
              Button(this.favored ? $r('app.string.fav_remove') : $r('app.string.fav_add'), { type: ButtonType.Capsule })
                .id('managerFav').layoutWeight(1).height(42).fontSize(13)
                .fontColor($r('app.color.ink')).backgroundColor($r('app.color.surface'))
                .border({ width: 1, color: $r('app.color.line') })
                .onClick(() => {
                  this.favored = !this.favored
                  this.model.favorite(this.model.selected)
                })
            }
          }.width('100%')

          Row({ space: 8 }) {
            Button($r('app.string.play_next'), { type: ButtonType.Capsule })
              .id('playNext').layoutWeight(1).height(40).fontSize(12)
              .fontColor($r('app.color.ink')).backgroundColor($r('app.color.surface'))
              .enabled(this.player.entry > 0).opacity(this.player.entry > 0 ? 1 : 0.45)
              .onClick(() => this.enqueue(Edit.Next))
            Button($r('app.string.enqueue'), { type: ButtonType.Capsule })
              .id('append').layoutWeight(1).height(40).fontSize(12)
              .fontColor($r('app.color.ink')).backgroundColor($r('app.color.surface'))
              .enabled(this.player.entry > 0).opacity(this.player.entry > 0 ? 1 : 0.45)
              .onClick(() => this.enqueue(Edit.Append))
          }.width('100%')

          Column({ space: 8 }) {
            if (!this.batchIds.length) {
              this.entryRow($r('sys.symbol.play_fill'), $r('app.string.play_counts'), 'managerCounts', 'counts')
              this.entryRow($r('sys.symbol.doc_plaintext_and_folder'), $r('app.string.edit_song_info'), 'managerEdit', 'edit')
            }
            this.entryRow($r('sys.symbol.plus'), $r('app.string.add_to_playlist'), 'managerAddPlaylist', 'lists')
            if (this.model.filter.scope > 0) {
              Row({ space: 8 }) {
                Text($r('app.string.sort_custom')).fontSize(12).fontColor($r('app.color.muted')).layoutWeight(1)
                Button($r('app.string.up')).id('playlistUp').height(36).fontSize(12)
                  .fontColor($r('app.color.ink')).backgroundColor($r('app.color.surface'))
                  .enabled(!this.model.busy).onClick(() => this.model.move(true))
                Button($r('app.string.down')).id('playlistDown').height(36).fontSize(12)
                  .fontColor($r('app.color.ink')).backgroundColor($r('app.color.surface'))
                  .enabled(!this.model.busy).onClick(() => this.model.move(false))
              }.width('100%').padding({ left: 4, right: 4 })
            }
            Button(this.removalLabel(), { type: ButtonType.Normal })
              .id('removeFromLibrary').width('100%').height(48).borderRadius(16).fontSize(14)
              .backgroundColor($r('app.color.plate')).fontColor($r('sys.color.ohos_id_color_warning'))
              .enabled(!this.model.busy).onClick(() => this.removeHere())
          }.width('100%')
        }

        if (this.page === 'counts') {
          if (this.countError) {
            Text($r('app.string.library_error')).fontColor($r('app.color.ink'))
          } else if (!this.counts.length) {
            LoadingProgress().width(32).height(32)
          } else {
            ForEach(this.periods, (label: Resource, i: number) => {
              Row() {
                Text(label).fontColor($r('app.color.muted'))
                Blank()
                Text(this.counts[i].toString()).fontColor($r('app.color.ink')).fontWeight(FontWeight.Bold)
              }.width('100%').padding(12)
            })
            Text($r('app.string.counts_note')).fontSize(12).fontColor($r('app.color.muted'))
          }
          Button($r('app.string.back')).onClick(() => { this.page = 'full' })
        }
        if (this.page === 'edit') {
          this.editForm()
        }

        if (this.page === 'lists') {
          this.playlistList()
        }

        if (this.model.status === 'error') {
          Text($r('app.string.library_error')).fontSize(12).fontColor(accentText(this.activePalette)).padding({ left: 4, bottom: 10 })
        }
      }
      .width('100%').constraintSize({ maxWidth: 700 })
      .padding({ left: this.split ? 20 : 16, right: this.split ? 20 : 16, top: this.compact ? 4 : 8, bottom: 16 })
    }
    .enabled(!this.working).width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
  }
}
