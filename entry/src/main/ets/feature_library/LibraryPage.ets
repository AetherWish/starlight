import { sectionMotion } from '../common/SectionMotion'
import { SelectionBrush } from '../common/SelectionBrush'
import { artistNames } from '../music_library/Artists'
import { onAccent, accent, accentText, soft } from '../common/Palette'
import { preloadPlayerCover } from '../media_session/CoverLoader'
import { Artwork } from '../feature_player/Artwork'
import { LibraryGroup, supportsTitleIndex, namedGroups, GROUP_COUNT_SORT } from '../database/Schema'
import { ViewportMemory, clockText } from '../adaptive_layout/Layout'
import { AppIcon } from '../common/AppIcon'
import { GlassDepth, glassEnabled, GlassModifier } from '../common/Immersive'
import { Track } from '../music_library/Models'
import { PlayerViewModel } from '../feature_player/PlayerViewModel'
import { LibraryViewModel } from './LibraryViewModel'
import { pickerLimited, supportsFolders } from '../music_library/FolderSupport'

const SORT_ID: string = 'sort'
const INDEX_KEYS: string[] = ['#', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
  'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z']

@Component
export struct LibraryPage {
  private brush: SelectionBrush = new SelectionBrush()
  @StorageProp('activePalette') activePalette: number = 0
  onTravel: (dy: number) => void = () => {}
  @ObjectLink @Watch('syncFilter') model: LibraryViewModel
  @ObjectLink @Watch('playingChanged') player: PlayerViewModel
  memory: ViewportMemory = new ViewportMemory()
  @Prop playlistMode: boolean = false
  @Prop hiddenDetail: string = ''
  @Prop @Watch('clearanceChanged') bottomClearance: number = 0
  onOpenAlbum: (group: LibraryGroup, query: string) => void = () => {}
  onExit: () => void = () => {}
  @Prop compact: boolean = false
  @Prop split: boolean = false
  @Prop reduced: boolean = false
  @Prop saving: boolean = false
  @Prop rightHand: boolean = false
  onImport: () => void = () => {}
  onImportFolder: () => void = () => {}
  onPlay: () => void = () => {}
  @State query: string = ''
  @State sort: number = 0
  @State reverse: boolean = false
  @State firstVisible: number = 0
  @State lastVisible: number = -1
  @State flash: number = 0
  @State thumbWash: string = ''
  @State thumbArtist: string = ''
  @State enterShift: number = 0
  @State enterFade: number = 1
  @State railItem: number = 16
  private enterTimer: number = -1
  @State railShown: boolean = false
  private railAreaHeight: number = 0
  private railTimer: number = -1
  private touchingRail: boolean = false
  private scrolling: boolean = false

  aboutToDisappear(): void {
    this.cancelEnter()
    this.resetRail()
    this.jumpTicket++
  }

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
      this.listScroller.scrollToIndex(n % 50 + this.leadingCount(), true, ScrollAlign.CENTER)
      this.flash = id
      setTimeout(() => { this.flash = 0 }, 1100)
    }, 60)
  }

  @Builder
  locator() {
    if (this.offscreen()) {
      Button({ type: ButtonType.Circle }) {
        Image($r('app.media.locate_o')).width(23).height(23).fillColor(onAccent(this.activePalette))
      }.id('locatePlaying').width(40).height(40)
        .padding(0)
        .backgroundColor(accent(this.activePalette))
        .accessibilityText($r('app.string.locate')).onClick(() => { this.reveal() })
        .margin({ right: (this.split ? 20 : 16) + (this.railShown && this.rightHand ? 24 : 0), bottom: 12 + this.bottomClearance })
    }
  }

  // Search, artist and album are entered inside this same page. Slide and fade the
  // new page in once its rows are ready, without delaying the data query itself.
  private cancelEnter(): void {
    if (this.enterTimer >= 0) {
      clearTimeout(this.enterTimer)
      this.enterTimer = -1
    }
  }

  // Paint the new page at its starting position first, then animate it in.
  private enterPage(): void {
    this.cancelEnter()
    if (this.reduced || this.saving) {
      this.enterShift = 0
      this.enterFade = 1
      return
    }
    this.enterShift = 28
    this.enterFade = 0.2
    this.enterTimer = setTimeout(() => {
      this.enterTimer = -1
      this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut }, () => {
        this.enterShift = 0
        this.enterFade = 1
      })
    }, 32)
  }

  private openSearch(): void {
    if (this.model.searchOpen) {
      return
    }
    this.model.searchOpen = true
    this.enterPage()
  }

  private openGroup(group: LibraryGroup): void {
    if (this.model.busy) { return }
    this.model.parentIndex = this.memory.songIndex
    this.memory.songIndex = 0
    const scope = this.model.filter.scope
    if (scope === -3 && !this.reduced && !this.saving) {
      preloadPlayerCover(group.coverUri)
      this.onOpenAlbum(group, this.query)
    } else {
      this.model.apply(scope, this.query, scope === -3 ? 5 : 0, false, group)
    }
  }

  private listScroller: Scroller = new Scroller()
  private jumpTicket: number = 0
  private sorts: Resource[] = [$r('app.string.sort_title'), $r('app.string.sort_artist'),
    $r('app.string.sort_added'), $r('app.string.sort_time'), $r('app.string.sort_custom')]

  aboutToAppear(): void {
    this.syncFilter()
    this.playingChanged()
  }

  private lastFilter: string = ''

  syncFilter(): void {
    const key = JSON.stringify(this.model.filter)
    if (this.lastFilter === key) { return }
    this.resetRail()
    this.lastFilter = key
    this.query = this.model.filter.text
    this.sort = this.model.filter.sort
    this.reverse = this.model.filter.reverse
    this.memory.search = this.query
  }

  private apply(): void {
    const ticket = ++this.jumpTicket
    this.flash = 0
    this.memory.songIndex = 0
    this.lastFilter = ''
    this.memory.search = this.query
    this.model.apply(this.model.filter.scope, this.query.trim(), this.sort, this.reverse, this.model.filter.group).then(() => {
      if (ticket === this.jumpTicket && this.model.count > 0) {
        this.listScroller.scrollToIndex(0)
      }
    })
  }

  private changePage(page: number): void {
    this.model.browse(page).then(() => {
      if (this.model.count > 0) {
        this.listScroller.scrollToIndex(0)
      }
    })
  }

  private chooseSort(index: number): void {
    this.sort = index
    this.apply()
  }

  private sortedByAdded(): boolean {
    return this.model.filter.sort === 2
  }

  private scopes(): number[] {
    return this.folders() ? [0, -2, -3, -4] : [0, -2, -3]
  }

  // Keep group-only count ordering out of the song list.
  private tabSorts: number[] = [0, 0, 0, 0, 0]
  private tabReverse: boolean[] = [false, false, false, false, false]

  private sectionOffset: number = 16

  private switchScope(scope: number): void {
    if (this.model.busy || this.model.filter.scope === scope || this.model.filter.group) {
      return
    }
    const current = -this.model.filter.scope
    this.tabSorts[current] = this.sort
    this.tabReverse[current] = this.reverse
    this.jumpTicket++
    this.flash = 0
    this.memory.songIndex = 0
    this.lastFilter = ''
    this.memory.search = this.query
    this.sectionOffset = scope < this.model.filter.scope ? 16 : -16
    this.model.parentIndex = 0
    this.model.apply(scope, this.query.trim(), this.tabSorts[-scope], this.tabReverse[-scope])
  }

  private albumGroup(): LibraryGroup | undefined {
    return this.model.filter.scope === -3 && this.model.filter.group ? this.model.filter.group : undefined
  }

  private leadingCount(): number {
    return this.albumGroup() ? 1 : 0
  }

  private indexAvailable(): boolean {
    const filter = this.model.filter
    return !this.model.selecting && supportsTitleIndex(filter) && !this.model.searchOpen &&
      this.model.indexes.length > 0
  }

  private hasIndex(key: string): boolean {
    return this.model.indexes.some(item => item.key === key)
  }

  private railHeight(areaHeight: number): void {
    this.railAreaHeight = areaHeight
    const usable = Math.max(INDEX_KEYS.length, areaHeight - this.bottomClearance - 14)
    const next = Math.max(1, Math.min(16, usable / INDEX_KEYS.length))
    if (next !== this.railItem) {
      this.railItem = next
    }
  }

  private clearanceChanged(): void {
    if (this.railAreaHeight > 0) { this.railHeight(this.railAreaHeight) }
  }

  private clearRailTimer(): void {
    if (this.railTimer >= 0) {
      clearTimeout(this.railTimer)
      this.railTimer = -1
    }
  }

  private resetRail(): void {
    this.clearRailTimer()
    this.scrolling = false
    this.touchingRail = false
    this.railShown = false
    this.railKey = ''
    this.pendingKey = ''
  }

  private hideRailLater(): void {
    this.clearRailTimer()
    if (!this.railShown || this.touchingRail || this.scrolling) { return }
    this.railTimer = setTimeout(() => {
      this.railTimer = -1
      this.railShown = false
    }, 1500)
  }

  private pressSong(song: Track, index: number): void {
    if (this.model.selecting) {
      this.model.togglePick(song.id, index)
    } else if (!this.model.busy) {
      this.model.manage(song)
    }
  }

  private play(song: Track, index: number): void {
    if (this.model.selecting) {
      this.model.togglePick(song.id, index)
      return
    }
    const origin = this.model.playOrigin(this.model.filter)
    this.player.play(song.id, this.model.filter, origin.kind, origin.name)
    this.onPlay()
  }

  private folders(): boolean {
    return supportsFolders() && !pickerLimited() && !this.model.folderUnavailable
  }

  @State refreshing: boolean = false
  private async pull(): Promise<void> {
    if (!this.model.selecting && !this.model.busy && !this.playlistMode) {
      this.memory.songIndex = 0
      this.model.pick(false, true)
      await this.model.importComplete()
      if (this.model.status === 'rescanned') {
        try { this.getUIContext().getPromptAction().showToast({ message: $r('app.string.refresh_done') }) } catch {}
      }
    }
    this.refreshing = false
  }

  private glass(): boolean {
    return glassEnabled(this.reduced, this.saving)
  }

  @Builder
  sortMenu() {
    Menu() {
      if (namedGroups(this.model.filter)) {
        MenuItem({ content: $r('app.string.sort_title') }).selected(this.sort === 0)
          .onClick(() => this.chooseSort(0))
        MenuItem({ content: $r('app.string.sort_group_count') }).selected(this.sort === GROUP_COUNT_SORT)
          .onClick(() => this.chooseSort(GROUP_COUNT_SORT))
      } else if (!this.inAlbum()) {
        ForEach(this.sorts, (label: Resource, index: number) => {
          if (this.model.filter.scope !== -2 || index !== 1) {
            MenuItem({ content: label })
              .selected(index === this.sort)
              .onClick(() => this.chooseSort(index))
          }
        }, (label: Resource) => label.id.toString())
      }
      if (!this.inAlbum()) {
        MenuItem({ content: this.reverse ? $r('app.string.ascending') : $r('app.string.descending') })
          .onClick(() => {
            this.reverse = !this.reverse
            this.apply()
          })
      }
      if (!namedGroups(this.model.filter)) {
        MenuItemGroup() {
          MenuItem({ content: $r('app.string.multi_tracks') }).id('multiTracks')
            .enabled(!this.model.busy && this.model.count > 0)
            .onClick(() => { this.model.selecting = true })
        }
      }
    }
  }

  @Builder
  scopeTab(label: Resource, scope: number, testId: string) {
    Button(label)
      .id(testId)
      .height(40)
      .layoutWeight(1)
      .fontSize(15)
      .fontColor(this.model.filter.scope === scope ? accentText(this.activePalette) : $r('app.color.muted'))
      .backgroundColor(this.model.filter.scope === scope ? soft(this.activePalette) : Color.Transparent)
      .padding({ left: 2, right: 2 })
      .animation({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut })
      .onClick(() => this.switchScope(scope))
  }

  @Builder
  sortButton() {
    if (this.glass()) {
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.slider_horizontal_2_1'), iconSize: 20, tint: $r('app.color.ink') })
      }
      .id(SORT_ID).width(40).height(40).padding(0).backgroundColor(Color.Transparent)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, true))
      .accessibilityText(this.inAlbum() ? $r('app.string.multi_tracks') : $r('app.string.sort_title'))
      .bindMenu(this.sortMenu())
    } else {
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.slider_horizontal_2_1'), iconSize: 20, tint: $r('app.color.ink') })
      }
      .id(SORT_ID).width(40).height(40).padding(0).backgroundColor($r('app.color.plate'))
      .accessibilityText(this.inAlbum() ? $r('app.string.multi_tracks') : $r('app.string.sort_title'))
      .bindMenu(this.sortMenu())
    }
  }

  @Builder
  searchInput() {
    Search({ value: this.query, placeholder: $r('app.string.search_hint') })
      .id('query')
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .placeholderColor($r('app.color.muted'))
      .fontColor($r('app.color.ink'))
      .textFont({ size: 15 })
      .placeholderFont({ size: 15 })
      .searchIcon({ size: 18, color: $r('app.color.muted') })
      .cancelButton({ style: CancelButtonStyle.INPUT })
      .enterKeyType(EnterKeyType.Search)
      .onChange((value: string) => {
        this.query = value
        this.memory.search = value
        if (!value && this.model.filter.text) { this.apply() }
      })
      .onSubmit(() => {
        this.apply()
      })
  }

  @Builder
  selectionHeader() {
    Row({ space: 8 }) {
      Button($r('app.string.cancel')).id('cancelSelection').height(40).fontSize(14)
        .backgroundColor(Color.Transparent).fontColor($r('app.color.ink'))
        .onClick(() => this.model.endSelection())
      Text($r('app.string.selected_count', this.model.picks.length)).layoutWeight(1)
        .fontSize(16).fontWeight(FontWeight.Medium).textAlign(TextAlign.Center).fontColor($r('app.color.ink'))
      Button(this.model.picks.length === this.model.total ? $r('app.string.unselect_all') : $r('app.string.select_all'))
        .height(38).fontSize(13).padding({ left: 8, right: 8 })
        .backgroundColor($r('app.color.plate')).fontColor($r('app.color.ink'))
        .enabled(!this.model.busy && this.model.total > 0).onClick(() => this.model.toggleAll())
      Button($r('app.string.track_actions_short')).id('selectionActions').height(40).fontSize(14)
        .fontColor(onAccent(this.activePalette)).backgroundColor(accent(this.activePalette))
        .enabled(!this.model.busy && this.model.picks.length > 0)
        .onClick(() => this.model.manage(new Track(), undefined, 'batch'))
    }.width('100%').padding({ left: 10, right: 14, top: 8, bottom: 8 })
  }

  @Builder
  header() {
    Column({ space: this.compact ? 8 : 12 }) {
      Row() {
        if (this.model.filter.group || this.model.searchOpen || this.playlistMode) {
          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: $r('sys.symbol.chevron_left'), iconSize: 20, tint: $r('app.color.ink') })
          }.width(40).height(40).padding(0).margin({ right: 10 })
            .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.plate'))
            .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass()))
            .id(this.playlistMode ? 'collectionBack' : 'groupBack').accessibilityText($r('app.string.back')).onClick(() => {
              if (this.playlistMode) { this.onExit() }
              else if (this.model.searchOpen) { this.model.closeSearch() }
              else { this.onExit() }
            })
        }
        Column({ space: 2 }) {
          Text(this.model.filter.group ? this.groupName(this.model.filter.group) :
            (this.model.searchOpen ? $r('app.string.search') : (this.playlistMode ? $r('app.string.favorites') : $r('app.string.library'))))
            .id(this.albumGroup() ? 'detail-album-' + this.albumGroup()!.albumId + '-title' : 'libraryHeading')
            .opacity(this.albumGroup() && this.hiddenDetail === 'album-' + this.albumGroup()!.albumId ? 0 : 1)
            .width('100%').maxLines(1)
            .textOverflow({ overflow: this.model.filter.group && !this.reduced && !this.saving ?
              TextOverflow.MARQUEE : TextOverflow.Ellipsis })
            .marqueeOptions({ start: true, step: 2, loop: -1, fromStart: true, delay: 900 })
            .fontSize(this.model.filter.group || this.playlistMode ? (this.compact ? 17 : 20) : (this.compact ? 25 : 30))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink'))
            .letterSpacing(-0.5)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)

        Row({ space: 10 }) {
          if (!this.model.searchOpen) {
            Button({ type: ButtonType.Circle }) {
              AppIcon({ glyph: $r('sys.symbol.magnifyingglass'), iconSize: 20, tint: $r('app.color.ink') })
            }.id('search').width(40).height(40).padding(0)
              .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.plate'))
              .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass()))
              .accessibilityText($r('app.string.search')).onClick(() => { this.openSearch() })
          }
          if (namedGroups(this.model.filter) || this.model.filter.scope >= -1 ||
            this.model.filter.group) {
            this.sortButton()
          }
        }
      }.width('100%')

      if (this.model.searchOpen) {
      Row({ space: 8 }) {
        if (this.glass()) {
          Row() {
            this.searchInput()
          }
          .layoutWeight(1)
          .height(this.compact ? 40 : 46)
          .borderRadius(23)
          .clip(true)
          .attributeModifier(new GlassModifier(GlassDepth.Thin, false, $r('app.color.glass_tint')))
        } else {
          Row() {
            this.searchInput()
          }
          .layoutWeight(1)
          .height(this.compact ? 40 : 46)
          .backgroundColor($r('app.color.surface'))
          .borderRadius(23)
          .clip(true)
          .border({ width: 1, color: $r('app.color.line') })
        }

      }.width('100%')
      }
      if (!this.model.filter.group && !this.playlistMode) {
      Row({ space: 4 }) {
        this.scopeTab($r('app.string.all_tracks'), 0, 'scope-0')
        this.scopeTab($r('app.string.artists_tab'), -2, 'artists')
        this.scopeTab($r('app.string.albums_tab'), -3, 'albums')
        if (this.folders()) { this.scopeTab($r('app.string.folders_tab'), -4, 'folders') }
      }.width('100%').padding(4).borderRadius(24)
        .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.surface'))
        .attributeModifier(new GlassModifier(GlassDepth.Regular, false, undefined, this.glass()))
      }
    }.width('100%')
    .padding({
      left: this.split ? 20 : 16,
      right: this.split ? 20 : 16,
      top: this.compact ? 8 : (this.split ? 20 : 14),
      bottom: 6
    })
  }

  @Builder
  emptyState() {
    Column({ space: this.compact ? 8 : 14 }) {
      Stack() {
        AppIcon({
          glyph: this.model.scanning ? $r('sys.symbol.play_fill') : $r('sys.symbol.music_note_list'),
          iconSize: this.compact ? 28 : 38,
          tint: accentText(this.activePalette)
        })
      }
      .width(this.compact ? 56 : 72)
      .height(this.compact ? 56 : 72)
      .borderRadius(this.compact ? 28 : 36)
      .backgroundColor($r('app.color.plate'))

      Text(this.model.scanning ? $r('app.string.scanning') : ((this.playlistMode || this.model.filter.text) ? $r('app.string.nothing') : (this.model.filter.scope === -4 ? $r('app.string.empty_folders') : $r('app.string.library_empty'))))
        .fontSize(this.compact ? 13 : 15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ink'))
        .textAlign(TextAlign.Center)
        .maxLines(3)
      if (!this.playlistMode && !this.model.scanning && !this.model.filter.text) {
        Column({ space: 8 }) {
          Button($r('app.string.import_files'), { type: ButtonType.Capsule })
            .id('emptyImportFiles')
            .height(38)
            .fontSize(13)
            .fontColor(onAccent(this.activePalette))
            .backgroundColor(accent(this.activePalette))
            .onClick(() => this.onImport())
          if (supportsFolders() && !pickerLimited()) {
            Button($r('app.string.import_folder'), { type: ButtonType.Capsule })
              .id('emptyImportFolder')
              .height(38)
              .fontSize(13)
              .fontColor($r('app.color.ink'))
              .backgroundColor($r('app.color.plate'))
              .border({ width: 1, color: $r('app.color.line') })
              .onClick(() => this.onImportFolder())
          }
        }.alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(20)
  }

  @Builder
  songRowContent(song: Track, index: number) {
    if (this.inAlbum()) {
      Text(this.trackLabel(song))
        .width(this.compact ? 36 : 42)
        .textAlign(TextAlign.Center)
        .fontSize(this.compact ? 14 : 16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.player.trackId === song.id && this.player.uri ? accentText(this.activePalette) : $r('app.color.muted'))
        .maxLines(1)
    } else {
      Artwork({ uri: song.coverUri, side: this.compact ? 36 : 42, corner: 10, wash: $thumbWash, artist: $thumbArtist })
    }

    Column({ space: 3 }) {
      Text(song.title)
        .fontSize(this.compact ? 14 : 15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.player.trackId === song.id && this.player.uri ? accentText(this.activePalette) : $r('app.color.ink'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(artistNames(song.artist).join(' / ') || song.albumName || $r('app.string.unknown_artist'))
        .fontSize(this.compact ? 11 : 12)
        .fontColor($r('app.color.muted'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }.layoutWeight(1).alignItems(HorizontalAlign.Start)

    if (this.model.selecting) {
      Stack() {
        Checkbox().id('pick-' + song.id).select(this.model.picks.some(item => item.id === song.id))
          .selectedColor(accent(this.activePalette)).hitTestBehavior(HitTestMode.None)
      }.width(48).height('100%')
        .onTouch((event: TouchEvent) => this.brush.arm(event, index, this.model.picks.some(item => item.id === song.id)))
    } else {
      Button({ type: ButtonType.Circle }) {
        AppIcon({
          glyph: song.favorite ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'),
          iconSize: this.compact ? 18 : 20,
          tint: song.favorite ? accentText(this.activePalette) : $r('app.color.muted')
        })
      }
      .id('like-' + song.id)
      .width(this.compact ? 32 : 36)
      .height(this.compact ? 32 : 36)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText(song.favorite ? $r('app.string.fav_remove') : $r('app.string.fav_add'))
      .onClick(() => {
        this.model.favorite(song)
      })
    }
  }

  @Builder
  songRow(song: Track, index: number) {
    Row({ space: this.compact ? 10 : 12 }) {
      this.songRowContent(song, index)
    }
    .id('song-' + song.id)
    .width('100%')
    .height(this.compact ? 54 : 66)
    .padding({ left: this.compact ? 8 : 12, right: this.compact ? 6 : 8 })
    .borderRadius(this.compact ? 15 : 18)
    .backgroundColor(this.player.trackId === song.id && this.player.uri ? soft(this.activePalette) : $r('app.color.surface'))
    .onClick(() => {
      this.play(song, index)
    })
    .gesture(LongPressGesture().onAction(() => {
      this.pressSong(song, index)
    }))
  }

  private groupName(group: LibraryGroup): ResourceStr {
    if (this.model.filter.scope === -4 && !group.folder) { return $r('app.string.manual_import') }
    return group.name || (this.model.filter.scope === -2 ? $r('app.string.unknown_artist') : $r('app.string.missing_album'))
  }

  private playGroup(shuffled: boolean): void {
    const first = this.model.rows.getData(0)
    if (!first) {
      return
    }
    this.model.playGroup(first.id, shuffled)
    this.onPlay()
  }

  private inAlbum(): boolean {
    return this.model.filter.scope === -3 && !!this.model.filter.group
  }

  private trackLabel(song: Track): string {
    const track = song.trackNo > 0 ? song.trackNo.toString() : '—'
    return song.discNo > 1 ? song.discNo.toString() + '-' + track : track
  }

  private monthKey(ms: number): string {
    if (!(ms > 0)) {
      return ''
    }
    const date = new Date(ms)
    return date.getFullYear().toString() + '-' + (date.getMonth() + 1).toString().padStart(2, '0')
  }

  private showMonthHeader(song: Track, index: number): boolean {
    if (!this.sortedByAdded()) {
      return false
    }
    if (index === 0) {
      return true
    }
    const previous = this.model.rows.getData(index - 1)
    return !previous || this.monthKey(previous.addedAt) !== this.monthKey(song.addedAt)
  }

  private monthTitle(ms: number): Resource {
    if (!(ms > 0)) {
      return $r('app.string.unknown_month')
    }
    const date = new Date(ms)
    const month = (date.getMonth() + 1).toString().padStart(2, '0')
    return $r('app.string.year_month', date.getFullYear(), month)
  }

  private resultLabel(): Resource {
    const scope = this.model.filter.scope
    if (this.model.filter.group || scope >= -1) { return $r('app.string.total_tracks', this.model.total) }
    if (scope === -2) { return $r('app.string.total_artists', this.model.total) }
    if (scope === -3) { return $r('app.string.total_albums', this.model.total) }
    return $r('app.string.total_folders', this.model.total)
  }

  private railKey: string = ''
  private pendingKey: string = ''
  private jumping: boolean = false

  private slideIndex(event: TouchEvent): void {
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.touchingRail = false
      this.railKey = ''
      this.hideRailLater()
      return
    }
    this.touchingRail = true
    this.clearRailTimer()
    if (!event.touches.length) { return }
    const slot = Math.floor((event.touches[0].y - 3) / this.railItem)
    const key = INDEX_KEYS[Math.max(0, Math.min(INDEX_KEYS.length - 1, slot))]
    if (key !== this.railKey && this.hasIndex(key)) {
      this.railKey = key
      this.jumpTo(key)
    }
  }

  private jumpTo(key: string): void {
    if (this.jumping) {
      this.pendingKey = key
      return
    }
    this.jumping = true
    const ticket = ++this.jumpTicket
    this.model.jumpIndex(key).then((position: number) => {
      this.jumping = false
      const next = this.pendingKey
      this.pendingKey = ''
      if (next && next !== key && this.indexAvailable()) {
        this.jumpTo(next)
        return
      }
      if (position <= 0 || ticket !== this.jumpTicket) {
        return
      }
      const index = (position - 1) % 50 + this.leadingCount()
      setTimeout(() => {
        if (ticket !== this.jumpTicket || !this.indexAvailable()) {
          return
        }
        this.listScroller.scrollToIndex(index, false, ScrollAlign.START)
      }, 60)
    })
  }

  @Builder
  monthHeader(song: Track) {
    Text(this.monthTitle(song.addedAt))
      .id('month-' + (this.monthKey(song.addedAt) || 'unknown'))
      .fontSize(this.compact ? 17 : 20)
      .fontWeight(FontWeight.Bold)
      .fontColor($r('app.color.ink'))
      .width('100%')
      .padding({ left: 4, right: 4, top: this.compact ? 4 : 8, bottom: 2 })
  }

  @Builder
  albumHero(group: LibraryGroup) {
    Column({ space: this.compact ? 8 : 10 }) {
      Stack() {
        Artwork({ uri: group.coverUri, side: this.compact ? 108 : 172, corner: 20,
          wash: $thumbWash, artist: $thumbArtist })
      }.width(this.compact ? 108 : 172).aspectRatio(1).id('detail-album-' + group.albumId + '-cover')
        .opacity(this.hiddenDetail === 'album-' + group.albumId ? 0 : 1)
      Row({ space: 6 }) {
        Text($r('app.string.group_total', group.count)).fontSize(12).fontColor($r('app.color.muted'))
        Text('·').fontSize(12).fontColor($r('app.color.muted'))
        Text(clockText(group.duration)).id('albumDuration').fontSize(12).fontColor($r('app.color.muted'))
      }
      Row({ space: 8 }) {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 7 }) {
            AppIcon({ glyph: $r('sys.symbol.play_fill'), iconSize: 17, tint: onAccent(this.activePalette) })
            Text($r('app.string.play')).fontSize(14).fontWeight(FontWeight.Medium).fontColor(onAccent(this.activePalette))
          }
        }
        .id('playAlbum').height(this.compact ? 40 : 44).layoutWeight(1)
        .backgroundColor(accent(this.activePalette))
        .enabled(group.count > 0).opacity(group.count > 0 ? 1 : 0.45)
        .accessibilityText($r('app.string.play'))
        .onClick(() => this.playGroup(false))

        Button({ type: ButtonType.Circle }) {
          AppIcon({ glyph: $r('sys.symbol.shuffle'), iconSize: 19, tint: accentText(this.activePalette) })
        }
        .id('shuffleAlbum').width(this.compact ? 40 : 44).height(this.compact ? 40 : 44)
        .backgroundColor(soft(this.activePalette))
        .enabled(group.count > 0).opacity(group.count > 0 ? 1 : 0.45)
        .accessibilityText($r('app.string.shuffle_play'))
        .onClick(() => this.playGroup(true))
      }.width('100%')
    }
    .id('albumHero')
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 4, bottom: this.compact ? 8 : 12 })
  }

  @Builder
  indexBar() {
    Column() {
      ForEach(INDEX_KEYS, (key: string) => {
        Button(key)
          .id('index-' + key)
          .width(24)
          .height(this.railItem)
          .padding(0)
          .fontSize(Math.max(8, this.railItem - 4))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.hasIndex(key) ? accentText(this.activePalette) : $r('app.color.muted'))
          .backgroundColor(Color.Transparent)
          .enabled(this.hasIndex(key))
          .opacity(this.hasIndex(key) ? 1 : 0.42)
          .accessibilityText(key)
          .onClick(() => { this.hideRailLater(); this.jumpTo(key) })
      }, (key: string) => key)
    }
    .padding({ top: 3, bottom: 3 })
    .onTouch((event: TouchEvent) => this.slideIndex(event))
    .gesture(PanGesture({ direction: PanDirection.Vertical, distance: 1 }))
    .borderRadius(12)
    .backgroundColor($r('app.color.surface'))
    .shadow({ radius: 6, color: '#20000000', offsetY: 1 })
    .margin(4)
    .translate({ y: -this.bottomClearance / 2 })
  }

  @Builder
  groupRow(group: LibraryGroup) {
    Row({ space: 12 }) {
      Stack() {
        Artwork({ uri: group.coverUri, side: 48, corner: this.model.filter.scope === -2 ? 24 : 10,
          wash: $thumbWash, artist: $thumbArtist })
      }.width(48).height(48).id(this.model.filter.scope === -3 ? 'album-' + group.albumId + '-cover' : '')
        .opacity(this.model.filter.scope === -3 && this.hiddenDetail === 'album-' + group.albumId ? 0 : 1)
      Column({ space: 4 }) {
        Text(this.groupName(group))
          .id(this.model.filter.scope === -3 ? 'album-' + group.albumId + '-title' : '').fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          .opacity(this.model.filter.scope === -3 && this.hiddenDetail === 'album-' + group.albumId ? 0 : 1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 6 }) {
          if (group.owner) {
            Text(this.model.filter.scope === -3 ? artistNames(group.owner).join(' / ') : group.owner).fontSize(13).fontColor($r('app.color.muted')).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          }
          Text($r('app.string.group_total', group.count)).fontSize(13).fontColor($r('app.color.muted'))
        }.width('100%')
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      AppIcon({ glyph: $r('sys.symbol.chevron_right'), iconSize: 15, tint: $r('app.color.muted') })
    }.width('100%').padding(12).borderRadius(20).backgroundColor($r('app.color.surface'))
      .onClick(() => { this.openGroup(group) })
  }

  @Builder
  results() {
    Column() {
      if (this.model.count === 0 && !(this.model.busy && this.albumGroup())) {
        this.emptyState()
      } else {
        Stack({ alignContent: Alignment.BottomEnd }) {
        List({ scroller: this.listScroller, initialIndex: this.albumGroup() && !this.memory.songIndex ? 0 : Math.min(this.model.groups.length ? this.model.parentIndex : this.memory.songIndex, Math.max(0, this.model.count - 1)) + this.leadingCount(), space: this.compact ? 5 : 7 }) {
          if (this.albumGroup()) {
            ListItem() {
              this.albumHero(this.albumGroup()!)
            }.enabled(!this.model.selecting)
          }
          ForEach(this.model.groups, (group: LibraryGroup, index: number) => {
            ListItem() {
              this.groupRow(group)
            }.id('group-' + index)
          }, (group: LibraryGroup) => this.model.filter.scope.toString() + JSON.stringify(group))
          LazyForEach(this.model.rows, (song: Track, index: number) => {
            ListItem() {
              Column() {
                if (this.showMonthHeader(song, index)) {
                  this.monthHeader(song)
                }
                this.songRow(song, index)
              }.width('100%')
            }.border({ width: this.flash === song.id ? 2 : 0, color: accent(this.activePalette), radius: 16 })
          }, (song: Track, index: number) => song.id.toString() + song.favorite.toString() +
            (this.player.trackId === song.id ? 'a' : 'b') + '-' + index.toString() + '-' +
            this.model.filter.sort.toString() + (this.model.filter.reverse ? 'r' : 'f') + '-' +
            this.model.filter.scope.toString() + '-' + this.model.filter.text + '-' +
            (this.model.filter.group ? this.model.filter.group.name : ''))

          if (this.model.more || this.model.page > 1) {
            ListItem() {
              Row({ space: 10 }) {
                if (this.model.page > 1) {
                  Button($r('app.string.back_page'), { type: ButtonType.Capsule })
                    .id('prev-page')
                    .height(36)
                    .fontSize(12)
                    .fontColor($r('app.color.ink'))
                    .backgroundColor($r('app.color.plate'))
                    .enabled(!this.model.busy)
                    .onClick(() => this.changePage(this.model.page - 1))
                }
                Blank()
                Text($r('app.string.page', this.model.page))
                  .fontSize(12)
                  .fontColor($r('app.color.muted'))
                Blank()
                if (this.model.more) {
                  Button($r('app.string.forward_page'), { type: ButtonType.Capsule })
                    .id('next-page')
                    .height(36)
                    .fontSize(12)
                    .fontColor($r('app.color.ink'))
                    .backgroundColor($r('app.color.plate'))
                    .enabled(!this.model.busy)
                    .onClick(() => this.changePage(this.model.page + 1))
                }
              }.width('100%').padding({ top: 8, bottom: 12, right: 64 })
            }
          }
          ListItem() {
            Text(this.resultLabel()).id('libraryTotal').width('100%').textAlign(TextAlign.Center)
              .fontColor($r('app.color.muted')).fontSize(13)
              .padding({ top: 16, bottom: 96 + this.bottomClearance, left: 44, right: 44 })
          }
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .onScrollStart(() => {
          this.scrolling = true
          this.clearRailTimer()
        })
        .onDidScroll((dy: number) => {
          this.onTravel(dy)
          if (dy !== 0 && this.scrolling && !this.railShown && this.indexAvailable()) {
            this.railShown = true
          }
        })
        .onScrollStop(() => {
          this.scrolling = false
          this.hideRailLater()
        })
        .edgeEffect(EdgeEffect.Spring)
        .padding({
          left: this.split ? 20 : 16,
          right: this.split ? 20 : 16,
          top: 4,
          bottom: this.compact ? 4 : 10
        })
        .id('songs')
        .onAreaChange((_old: Area, area: Area) => this.brush.resize(area))
        .onDisAppear(() => this.brush.stop())
        .onTouch((event: TouchEvent) => this.brush.release(event))
        .onGestureJudgeBegin((info: GestureInfo) => this.brush.judge(info))
        .priorityGesture(PanGesture({ direction: PanDirection.Vertical, distance: 5 }).tag('brush')
          .onActionStart((event: GestureEvent) => this.brush.begin(event, this.listScroller,
            this.model.rows.totalCount(), this.leadingCount(), this.bottomClearance,
            (from: number, to: number, checked: boolean) => this.model.paintPicks(from, to, checked)))
          .onActionUpdate((event: GestureEvent) => this.brush.move(event))
          .onActionEnd(() => this.brush.stop())
          .onActionCancel(() => this.brush.stop()))
        .onScrollIndex((start: number, end: number) => {
          this.firstVisible = start - this.leadingCount()
          this.lastVisible = end - this.leadingCount()
          this.memory.songIndex = Math.max(0, start - this.leadingCount())
        })
        if (this.railShown && this.indexAvailable()) {
          Stack({ alignContent: this.rightHand ? Alignment.End : Alignment.Start }) {
            this.indexBar()
          }
          .width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
        }
        this.locator()
        }.width('100%').layoutWeight(1)
          .onAreaChange((_old: Area, area: Area) => { this.railHeight(Number(area.height)) })
          .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 32 })
            .onActionEnd((event: GestureEvent) => {
              if (this.model.selecting || this.model.filter.group || this.playlistMode || this.model.searchOpen ||
                Math.abs(event.offsetX) < Math.max(72, 1.6 * Math.abs(event.offsetY))) { return }
              const scopes = this.scopes()
              const next = scopes.indexOf(this.model.filter.scope) + (event.offsetX < 0 ? 1 : -1)
              if (next >= 0 && next < scopes.length) { this.switchScope(scopes[next]) }
            }))
      }
    }.width('100%').height('100%')
  }

  build() {
    Column() {
      if (this.model.selecting) {
        this.selectionHeader()
      } else {
        this.header()
      }
      if (this.playlistMode) {
        Column() { this.results() }.layoutWeight(1)
      } else {
        Refresh({ refreshing: $$this.refreshing }) {
          Column() {
            ForEach([this.model.filter.scope], (scope: number) => {
              Column() { this.results() }.width('100%').height('100%')
                .transition(sectionMotion(this.sectionOffset, this.reduced || this.saving))
            }, (scope: number) => scope.toString())
          }.width('100%').height('100%')
        }.id('libraryRefresh').width('100%').layoutWeight(1)
          .onRefreshing(() => { this.pull() })
      }
      if (this.model.status === 'error') {
        Text($r('app.string.library_error'))
          .fontSize(12)
          .fontColor(accentText(this.activePalette))
          .padding({ left: 16, right: 16, bottom: 4 })
      }
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: this.split ? 640 : 760 })
    .translate({ x: this.enterShift })
    .opacity(this.enterFade)
    .onAppear(() => {
      if (!this.model.pageReady && !this.model.busy) {
        this.model.reload()
      }
    })
  }
}
