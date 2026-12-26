import { MomentList } from '../feature_journal/MomentList'
import { JournalViewModel } from '../feature_journal/JournalViewModel'
import { DetailBounds, DetailFlight } from './DetailFlight'
import { CircleShape, RectShape } from '@kit.ArkUI'
import { Playlist } from '../feature_playlist/Collections'
import { cachedCover, preloadPlayerCover } from '../media_session/CoverLoader'
import { AboutPage } from './AboutPage'
import { ConfigurationConstant } from '@kit.AbilityKit'
import { themeHex } from '../common/Hex'
import { onAccent, accentText, soft, paletteIndex } from '../common/Palette'
import { motion } from '@kit.MultimodalAwarenessKit'
import { preferences } from '@kit.ArkData'
import { power } from '@kit.BasicServicesKit'
import { bottomChromeClearance, DockScroll, libraryWidth, layoutFor, Layout, isSplit, Insets } from '../adaptive_layout/Layout'
import { PlayOrigin } from '../playback_service/Policy'
import { LibraryGroup } from '../database/Schema'
import { supportsFolders, pickerLimited } from '../music_library/FolderSupport'
import { Services } from '../application/Services'
import { AppIcon } from '../common/AppIcon'
import { applySheetMaterial, GlassDepth, glassEnabled, GlassModifier } from '../common/Immersive'
import { LibraryPage } from '../feature_library/LibraryPage'
import { LibraryViewModel } from '../feature_library/LibraryViewModel'
import { MiniPlayer } from '../feature_player/MiniPlayer'
import { PlayerPage } from '../feature_player/PlayerPage'
import { PlayerViewModel } from '../feature_player/PlayerViewModel'
import { QueueSheet } from '../feature_player/QueueSheet'
import { PlaylistPage } from '../feature_playlist/PlaylistPage'
import { SongManager } from '../feature_playlist/SongManager'
import { SettingsPage } from '../feature_settings/SettingsPage'
import { StatsPage } from '../feature_stats/StatsPage'

const LIBRARYPANE_ID: string = 'libraryPane'

@Entry
@Component
struct Index {
  @StorageProp('activePalette') activePalette: number = 0
  private services: Services = AppStorage.get<Services>('services')!
  @State groupDock: boolean = false
  @State flight?: DetailFlight = undefined
  @State bounds: DetailBounds = new DetailBounds()
  @State hiddenDetail: string = ''
  @State detailOpacity: number = 1
  private flightTicket: number = 0
  private flightTimer: number = -1
  private leavingDetail: boolean = false
  @State playerTransitioning: boolean = false
  private playerTransitionTimer: number = -1
  @State @Watch('syncGroupDock') library: LibraryViewModel = this.services.library
  @State @Watch('playerChanged') player: PlayerViewModel = this.services.player
  @StorageProp('windowInsets') insets: Insets = new Insets()
  @State mode: Layout = Layout.Standard
  @State widthVp: number = 374
  @State heightVp: number = 640
  @State aboutOpen: boolean = false
  @State displayMode: number = -1
  @State tab: number = 0
  @State @Watch('syncPalette') showPlayer: boolean = false
  @State @Watch('syncPalette') tint: boolean = true
  @State flow: boolean = true
  @State backdropArt: boolean = false
  @State artBlur: number = 42
  @State reduced: boolean = false
  @State @Watch('syncPalette') saving: boolean = false
  @State @Watch('syncPalette') miniWash: string = '#00000000'
  @State miniArtist: string = ''
  @State @Watch('syncPalette') playerWash: string = '#00000000'
  @State playerArtist: string = ''
  @State folded: boolean = false
  @State handEnabled: boolean = true
  @State rotation: number = 0
  private activeWindow: boolean = false
  private rotationRequest: number = 0
  @State rightHand: boolean = false
  @StorageLink('playlistTiles') @Watch('saveAppearance') playlistTiles: boolean = false
  @State showPlaylistDetail: boolean = false
  private dockScroll: DockScroll = new DockScroll()
  private host: NavPathStack = new NavPathStack()
  private listening: boolean = false
  private holding = (hand: motion.HoldingHandStatus): void => {
    if (canIUse('SystemCapability.MultimodalAwareness.Motion')) {
      if (this.handEnabled && this.activeWindow) {
        this.rightHand = hand === motion.HoldingHandStatus.RIGHT_HAND_HELD
      }
    }
  }

  private fold(value: boolean): void {
    this.dockScroll.reset()
    if (this.folded !== value) {
      this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 230, curve: Curve.EaseOut },
        () => { this.folded = value })
    }
  }

  // Group filters settle after an async query, outside the initiating tap animation.
  private syncGroupDock(): void {
    const grouped = !!this.library.filter.group
    if (this.groupDock !== grouped) {
      this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 260, curve: Curve.EaseOut },
        () => { this.groupDock = grouped })
    }
  }

  private detailDock(): boolean {
    return this.showPlaylistDetail || (this.tab === 0 && this.groupDock)
  }

  private scrollDock(dy: number): void {
    if (!this.player.uri || this.dual() || this.detailVisible()) {
      return
    }
    const next = this.dockScroll.update(dy, this.folded)
    if (next !== this.folded) {
      this.fold(next)
    }
  }

  private powerTimer: number = -1

  private syncPalette(): void {
    const wash = this.showPlayer || this.dual() ? this.playerWash : this.miniWash
    const selected = this.tint && !this.saving && this.player.uri ? paletteIndex(wash, this.player.palette) : this.player.palette
    if (selected !== this.activePalette) { AppStorage.setOrCreate('activePalette', selected) }
  }

  private playerChanged(): void {
    this.syncPalette()
    // Clearing the last queue entry (including the current track) leaves an idle
    // snapshot. Leave the full player immediately instead of showing an empty deck.
    if (this.showPlayer && !this.player.uri && this.player.state === 'idle') {
      this.presentPlayer(false)
    }
  }

  aboutToAppear(): void {
    this.syncPalette()
    this.activeWindow = true
    this.appearanceSettings(false)
    this.powerCheck()
    this.powerTimer = setInterval(() => this.powerCheck(), 15000)
    this.player.attach()
  }

  aboutToDisappear(): void {
    this.clearFlight()
    this.leavingDetail = false
    this.detailOpacity = 1
    if (this.playerTransitionTimer >= 0) {
      clearTimeout(this.playerTransitionTimer)
      this.playerTransitionTimer = -1
    }
    this.playerTransitioning = false
    clearInterval(this.powerTimer)
    this.player.detach()
    this.activeWindow = false
    this.rotationRequest++
    this.syncHand()
  }

  private syncHand(): void {
    const enabled = this.activeWindow && this.handEnabled
    if (!enabled) { this.rightHand = false }
    if (enabled === this.listening) { return }
    if (canIUse('SystemCapability.MultimodalAwareness.Motion')) {
      try {
        if (enabled) { motion.on('holdingHandChanged', this.holding) }
        else { motion.off('holdingHandChanged', this.holding) }
        this.listening = enabled
      } catch {
        this.rightHand = false
      }
    }
  }

  private async setRotation(mode: number, save: boolean): Promise<void> {
    const ticket = ++this.rotationRequest
    try {
      if (!this.services.orientationChanged || !this.activeWindow) { return }
      await this.services.orientationChanged(mode)
      if (ticket !== this.rotationRequest) { return }
      this.rotation = mode
      if (save) { this.saveAppearance() }
    } catch {
      if (save && ticket === this.rotationRequest) {
        try {
          this.getUIContext().getPromptAction().showToast({ message: $r('app.string.rotation_error') })
        } catch {
          // Preserve the requested rotation state when the error toast is unavailable.
        }
      }
    }
  }

  onBackPress(): boolean {
    if (this.journal.picking || this.journal.managing) {
      this.journal.leaveBooks()
      return true
    }
    if (this.journal.open && this.journal.batch) {
      this.journal.endBatch()
      return true
    }
    if (this.journal.open) {
      this.journal.close()
      return true
    }
    if (!this.showPlayer && this.tab === 2 && this.journal.batch) {
      this.journal.endBatch()
      return true
    }
    if (!this.showPlayer && this.tab === 2 && this.journal.target) {
      this.journal.close()
      return true
    }
    if (!this.showPlayer && this.tab === 2 && this.journal.group) {
      this.journal.section(true)
      return true
    }
    if (this.library.manager) {
      this.library.manager = false
      return true
    }
    if (this.aboutOpen) {
      this.presentAbout(false)
      return true
    }
    if (this.library.selecting && !this.showPlayer && !this.player.panel) {
      this.library.endSelection()
      return true
    }
    if (this.player.panel) {
      this.player.closePanel()
      return true
    }
    if (this.showPlayer) {
      this.presentPlayer(false)
      return true
    }
    if (this.library.searchOpen) {
      this.library.closeSearch()
      return true
    }
    if (this.detailVisible()) {
      this.closePlaylistDetail()
      return true
    }
    return false
  }

  private resize(area: Area): void {
    const w = Number(area.width)
    const h = Number(area.height)
    if (w <= 0 || h <= 0) {
      return
    }
    if (this.flight && (w !== this.widthVp || h !== this.heightVp)) {
      const closing = this.leavingDetail
      this.clearFlight()
      if (closing) {
        this.leavingDetail = false
        this.settleDetailAfterAbort()
      }
    }
    this.widthVp = w
    this.heightVp = h
    this.mode = layoutFor(w, h)
  }

  private compact(): boolean {
    return this.mode === Layout.SquareMini || this.heightVp < 500
  }

  private split(): boolean {
    return isSplit(this.mode)
  }

  private detailVisible(): boolean {
    return !this.showPlayer && (this.showPlaylistDetail || (this.tab === 0 && !!this.library.filter.group))
  }

  private dual(): boolean {
    return this.split() && this.heightVp > this.widthVp && this.tab === 0 && !this.showPlayer && !this.detailVisible()
  }

  private glass(): boolean {
    return glassEnabled(this.reduced, this.saving)
  }

  private bottomClearance(): number {
    return bottomChromeClearance(this.compact(), this.folded, this.detailDock(), this.dual(), this.showPlayer)
  }

  private queueSheetOptions(): SheetOptions {
    const options: SheetOptions = {
      height: SheetSize.MEDIUM,
      dragBar: true,
      onWillDismiss: () => {
        this.player.dismissQueue()
      },
      onDisappear: () => {
        this.player.dismissQueue()
      }
    }
    return applySheetMaterial(options, this.reduced, this.saving, $r('app.color.canvas'))
  }

  private managerSheetOptions(): SheetOptions {
    const options: SheetOptions = {
      height: SheetSize.MEDIUM,
      dragBar: true,
      keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
      onWillDismiss: () => { this.library.manager = false }
    }
    return applySheetMaterial(options, this.reduced, this.saving, $r('app.color.canvas'))
  }

  private async openAlbum(): Promise<void> {
    const track = this.player.trackId
    if (!track || this.library.busy) { return }
    const group = await this.library.albumForTrack(track).catch(() => undefined)
    if (!group || this.library.busy || track !== this.player.trackId) { return }
    this.showPlaylistDetail = false
    this.fold(false)
    this.library.searchOpen = false
    this.services.viewport.songIndex = 0
    await this.library.apply(-3, '', 5, false, group)
    this.player.closePanel()
    this.tab = 0
    this.presentPlayer(false)
  }

  private async openArtist(name: string): Promise<void> {
    if (!name || this.library.busy) { return }
    this.showPlaylistDetail = false
    const group = new LibraryGroup()
    group.name = name
    this.fold(false)
    this.library.searchOpen = false
    this.services.viewport.songIndex = 0
    await this.library.apply(-2, '', 0, false, group)
    this.player.closePanel()
    this.tab = 0
    this.presentPlayer(false)
  }

  private async openOrigin(): Promise<void> {
    if (this.library.busy || !this.player.entry) { return }
    this.showPlaylistDetail = false
    const kind = this.player.originKind
    const group = new LibraryGroup()
    group.name = this.player.originName
    group.folder = this.player.originFolder
    group.albumId = this.player.originAlbum
    const listId = this.player.originList
    this.library.searchOpen = false
    this.aboutOpen = false
    this.fold(false)
    if (kind === PlayOrigin.Playlist || kind === PlayOrigin.Favorites) {
      const scope = kind === PlayOrigin.Favorites ? -1 : listId
      await this.library.apply(scope, '', scope > 0 ? 4 : 0, false)
      this.tab = 1
      this.presentPlayer(false)
      if (scope === -1 || this.library.lists.some(list => list.id === scope)) {
        this.openPlaylistDetail()
      }
      return
    }
    const folders = supportsFolders() && !pickerLimited() && !this.library.folderUnavailable
    const scope = kind === PlayOrigin.Artist ? -2 : (kind === PlayOrigin.Album ? -3 :
      (kind === PlayOrigin.Folder && folders ? -4 : 0))
    this.services.viewport.songIndex = 0
    await this.library.apply(scope, '', scope === -3 ? 5 : 0, false, scope < 0 ? group : undefined)
    this.tab = 0
    this.presentPlayer(false)
  }

  private selectTab(index: number): void {
    this.clearFlight()
    this.leavingDetail = false
    this.detailOpacity = 1
    this.library.endSelection()
    this.fold(false)
    if (this.showPlaylistDetail) {
      this.showPlaylistDetail = false
    }
    this.library.searchOpen = false
    if (index === 0) {
      this.library.apply(0, '', 0, false)
    }
    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 180 },
      () => { this.aboutOpen = false; this.tab = index })
    this.presentPlayer(false)
    this.library.manager = false
    this.player.panel = ''
    if (index === 3 && this.library.stats.tracks === 0) {
      this.library.loadStats()
    }
  }

  private presentAbout(visible: boolean): void {
    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 260, curve: Curve.EaseOut },
      () => { this.aboutOpen = visible })
  }

  private presentPlayer(visible: boolean): void {
    if (visible) { this.clearFlight() }
    this.services.setSystemBarMode(visible)
    if (visible !== this.showPlayer) {
      if (this.playerTransitionTimer >= 0) {
        clearTimeout(this.playerTransitionTimer)
        this.playerTransitionTimer = -1
      }
      this.playerTransitioning = !this.reduced && !this.saving
      if (this.playerTransitioning) {
        this.playerTransitionTimer = setTimeout(() => {
          this.playerTransitionTimer = -1
          this.playerTransitioning = false
        }, 320)
      }
      this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 280, curve: Curve.EaseOut },
        () => { this.showPlayer = visible })
    }
  }

  private openPlayer(): void {
    this.player.panel = ''
    this.library.manager = false
    this.presentPlayer(true)
  }

  private manageCurrent(section: string = 'full'): void {
    this.library.managePlaying(() => this.player.trackId, section)
  }

  private setDisplayMode(mode: number, save: boolean = true): void {
    const value = mode === 0 ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK :
      (mode === 1 ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET)
    if (this.displayMode === value) { return }
    try {
      this.getUIContext().getHostContext()!.getApplicationContext().setColorMode(value)
      this.displayMode = value
      if (save) { this.saveAppearance() }
    } catch {
      console.warn('Display mode unavailable')
    }
  }

  private async appearanceSettings(save: boolean): Promise<void> {
    try {
      const prefs = await preferences.getPreferences(this.getUIContext().getHostContext()!, 'appearance')
      if (save) {
        await prefs.put('displayMode', this.displayMode)
        await prefs.put('handEnabled', this.handEnabled)
        await prefs.put('rotation', this.rotation)
        await prefs.put('options', (this.tint ? 1 : 0) + (this.reduced ? 2 : 0) + (this.flow ? 4 : 0) +
          (this.backdropArt ? 8 : 0))
        await prefs.put('playlistTiles', this.playlistTiles)
        await prefs.put('artBlur', Math.round(this.artBlur))
        await prefs.flush()
      } else {
        this.setDisplayMode(await prefs.get('displayMode', -1) as number, false)
        const flags = await prefs.get('options', 5) as number
        this.tint = (flags & 1) !== 0
        this.reduced = (flags & 2) !== 0
        this.flow = (flags & 4) !== 0
        this.backdropArt = (flags & 8) !== 0
        const blur = await prefs.get('artBlur', 42) as number
        this.handEnabled = await prefs.get('handEnabled', true) as boolean
        const rotation = await prefs.get('rotation', 0) as number
        this.rotation = [0, 1, 2, 3].includes(rotation) ? rotation : 0
        await this.setRotation(this.rotation, false)
        this.playlistTiles = await prefs.get('playlistTiles', false) as boolean
        this.artBlur = Number.isFinite(blur) ? Math.max(0, Math.min(80, Math.round(blur))) : 42
      }
    } catch {
      console.warn('Appearance preferences unavailable')
    } finally {
      this.syncHand()
    }
  }

  private saveAppearance(): void {
    this.appearanceSettings(true)
  }

  private powerCheck(): void {
    try {
      const mode = power.getPowerMode()
      this.saving = mode !== power.DevicePowerMode.MODE_NORMAL && mode !== power.DevicePowerMode.MODE_PERFORMANCE
    } catch {
      this.saving = true
    }
  }

  @Builder
  dockItem(index: number, label: Resource, icon: Resource, testId: string) {
    Button({ type: ButtonType.Capsule }) {
      Column({ space: this.compact() ? 1 : 2 }) {
        AppIcon({ glyph: icon, iconSize: this.compact() ? 19 : 21,
          tint: this.tab === index ? accentText(this.activePalette) : $r('app.color.muted') })
        Text(label).fontSize(this.compact() ? 10 : 11).minFontSize(8).maxFontSize(this.compact() ? 10 : 11).fontWeight(this.tab === index ? FontWeight.Bold : FontWeight.Regular)
          .fontColor(this.tab === index ? accentText(this.activePalette) : $r('app.color.muted')).maxLines(1)
      }
    }
    .id(testId)
    .layoutWeight(1)
    .height(this.compact() ? 48 : 56)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .onClick(() => this.selectTab(index))
  }

  @Builder
  dockItems() {
    this.dockItem(0, $r('app.string.library'), $r('sys.symbol.music_note_list'), 'navLibrary')
    this.dockItem(1, $r('app.string.playlists'), $r('sys.symbol.list_bullet'), 'navPlaylists')
    this.dockItem(2, $r('app.string.journal_tab'), $r('sys.symbol.book_pages'), 'navJournal')
    this.dockItem(3, $r('app.string.nav_stats'), $r('sys.symbol.play_fill'), 'navStats')
    this.dockItem(4, $r('app.string.settings'), $r('sys.symbol.gearshape'), 'navSettings')
  }

  @Builder
  dock() {
    Row() {
      if (this.glass()) {
        Stack() {
          Row({ space: 2 }) {
            this.dockItems()
          }.width('100%').padding(4)
        }
        .width('100%').height(this.compact() ? 56 : 64).constraintSize({ maxWidth: 560 })
        .borderRadius(34)
        .clipShape(new RectShape({ width: '100%', height: '100%', radius: 34 }))
        .attributeModifier(new GlassModifier(GlassDepth.Regular, true))
      } else {
        Row({ space: 2 }) {
          this.dockItems()
        }
        .width('100%').constraintSize({ maxWidth: 560 }).padding(4)
        .backgroundColor($r('app.color.surface')).borderRadius(34)
        .border({ width: 1, color: $r('app.color.line') })
        .shadow({ radius: 16, color: '#10203012', offsetY: 4 })
      }
    }.width('100%').justifyContent(FlexAlign.Center)
    .padding({ left: 12, right: 12, top: 2, bottom: this.compact() ? 4 : 8 })
  }

  @Builder
  libraryView() {
    LibraryPage({ onTravel: (dy: number) => this.scrollDock(dy), model: this.library, player: this.player, memory: this.services.viewport,
      compact: this.compact(), split: this.split(), reduced: this.reduced, saving: this.saving, rightHand: this.rightHand,
      hiddenDetail: this.hiddenDetail, bottomClearance: this.bottomClearance(),
      onOpenAlbum: (group: LibraryGroup, query: string) => {
        this.startFlight('album-' + group.albumId, group.name, 17, this.compact() ? 17 : 20)
        this.library.apply(-3, query, 5, false, group)
      },
      onExit: () => this.closePlaylistDetail(),
      onImport: () => { this.library.pick(false, false) },
      onImportFolder: () => { this.library.pick(true, false) },
      onPlay: () => { this.presentPlayer(true) } })
  }

  @State journal: JournalViewModel = this.player.journal

  private journalOptions(): SheetOptions {
    const options: SheetOptions = {
      height: SheetSize.MEDIUM,
      onDisappear: () => {
        if (this.journal.open || this.journal.target) { this.journal.close() }
      }
    }
    return applySheetMaterial(options, this.reduced, this.saving, $r('app.color.canvas'))
  }

  @Builder
  journalSheet() {
    MomentList({ vm: this.journal, still: this.reduced || this.saving, glass: this.glass() })
  }

  @Builder
  fullPlayer(side: boolean) {
    PlayerPage({ player: this.player, wash: $playerWash, artist: $playerArtist,
      reduced: $reduced, saving: $saving, tint: this.tint, flow: this.flow,
      coverArtBackground: this.backdropArt, artBlur: this.artBlur,
      compact: this.compact(), split: this.split(), side: side, widthVp: this.widthVp, heightVp: this.heightVp,
      onArtist: (name: string) => { this.openArtist(name) },
      onAlbum: () => { this.openAlbum() },
      onOrigin: () => { this.openOrigin() },
      onBack: () => { if (this.journal.open) { this.journal.close() } else { this.presentPlayer(false) } },
      insetTop: this.insets.top, insetBottom: this.insets.bottom,
      insetLeft: this.insets.left, insetRight: this.insets.right,
      onManage: (section: string) => { this.manageCurrent(section) } })
  }

  @Builder
  managerSheet() {
    SongManager({ model: this.library, player: this.player, section: this.library.managerSection, compact: this.compact(), split: this.split(),
      reduced: this.reduced, saving: this.saving,
      onClose: () => { this.library.manager = false },
      onPlay: () => this.openPlayer() })
  }

  @Builder
  queueSheet() {
    QueueSheet({ player: this.player, model: this.library, compact: this.compact(), reduced: this.reduced, saving: this.saving,
      onClose: () => { this.player.closePanel() } })
  }

  @Builder
  content() {
    if (this.showPlayer) {
      Column() {
        this.fullPlayer(false)
      }.width('100%').height('100%').id('playerView')
        .transition(TransitionEffect.OPACITY)
    } else if (this.tab === 0) {
      if (this.dual()) {
        Row() {
          Stack({ alignContent: Alignment.Bottom }) {
            Column() { this.libraryView() }.width('100%').height('100%')
            this.dock()
          }.width(libraryWidth(this.mode, this.widthVp)).height('100%').id(LIBRARYPANE_ID).transition(TransitionEffect.OPACITY)

          Divider().vertical(true).height('86%').color($r('app.color.line')).opacity(0.7)

          Column() {
            this.fullPlayer(true)
          }.layoutWeight(1).height('100%').id('playerPane')
        }.width('100%').height('100%').alignItems(VerticalAlign.Center)
      } else if (!this.library.filter.group) {
        Column() {
          this.libraryView()
        }.width('100%').height('100%').id(LIBRARYPANE_ID).transition(TransitionEffect.OPACITY)
      }
    } else if (this.tab === 1) {
      Column() {
        PlaylistPage({ onTravel: (dy: number) => this.scrollDock(dy), model: this.library, player: this.player,
          compact: this.compact(), split: this.split(), tint: this.tint, reduced: this.reduced, saving: this.saving,
          bottomClearance: this.bottomClearance(),
          onPlay: () => this.openPlayer(), onQueue: () => this.openPlayer(),
          onFavorites: () => {
            this.library.searchOpen = false
            this.library.apply(-1, '', 0, false)
            this.openPlaylistDetail()
          },
          hiddenDetail: this.hiddenDetail,
          onOpenList: (list: Playlist, tiles: boolean) => {
            this.startFlight('playlist-' + list.id, list.name, tiles || this.compact() ? 15 : 17, this.compact() ? 20 : 26)
            if (this.flight && !list.coverRevision && list.firstUri) { preloadPlayerCover(list.firstUri) }
            this.library.apply(list.id, '', 4, false)
            this.openPlaylistDetail()
          }, onCloseDetail: () => { this.closePlaylistDetail() } })
      }.width('100%').height('100%').id('playlistView').transition(TransitionEffect.OPACITY)
    } else if (this.tab === 2) {
      Row() {
        MomentList({ vm: this.journal, listOnly: true, bottomClearance: this.bottomClearance(),
          still: this.reduced || this.saving, compact: this.compact(), split: this.split(),
          glass: this.glass(), onTravel: (dy: number) => this.scrollDock(dy) }).layoutWeight(1)
      }.id('journalWorkspace').width('100%').height('100%')
        .onAppear(() => { this.journal.home = true; this.journal.refresh(this.journal.page) })
        .onDisAppear(() => {
          this.journal.home = false
          if (!this.journal.local) { this.journal.clearEditor(); this.journal.endBatch() }
        })
    } else if (this.tab === 3) {
      Column() {
        StatsPage({ onJournal: () => { this.journal.section(false); this.selectTab(2) },
          onTravel: (dy: number) => this.scrollDock(dy), model: this.library, compact: this.compact(), split: this.split(),
          reduced: this.reduced, saving: this.saving, bottomClearance: this.bottomClearance() })
      }.width('100%').height('100%').id('statsView').transition(TransitionEffect.OPACITY)
    } else {
      Column() {
        SettingsPage({ onAbout: () => this.presentAbout(true), displayMode: this.displayMode,
          rotation: this.rotation, chooseRotation: (value: number) => { this.setRotation(value, true) },
          handEnabled: this.handEnabled, chooseHand: (value: boolean) => {
            this.handEnabled = value
            this.syncHand()
            this.saveAppearance()
          },
          chooseMode: (mode: number) => this.setDisplayMode(mode), onTravel: (dy: number) => this.scrollDock(dy), model: this.library, player: this.player, tint: $tint, reduced: $reduced, flow: $flow,
          coverArtBackground: $backdropArt, artBlur: $artBlur,
          saving: $saving, compact: this.compact(), split: this.split(), bottomClearance: this.bottomClearance(),
          appearanceChanged: () => this.saveAppearance() })
      }.width('100%').height('100%').id('settingsView').transition(TransitionEffect.OPACITY)
    }
  }

  @Builder
  compactNav() {
    Button({ type: ButtonType.Circle }) {
      AppIcon({ glyph: this.tab === 0 ? $r('sys.symbol.music_note_list') :
        (this.tab === 1 ? $r('sys.symbol.list_bullet') :
          (this.tab === 2 ? $r('sys.symbol.book_pages') :
          (this.tab === 3 ? $r('sys.symbol.play_fill') : $r('sys.symbol.gearshape')))),
        iconSize: 24, tint: accentText(this.activePalette) })
    }.width(this.compact() ? 48 : 52).height(this.compact() ? 48 : 52).padding(0)
      .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.surface'))
      .border(this.glass() ? { width: 0, color: Color.Transparent } : { width: 1, color: $r('app.color.line') })
      .clipShape(new CircleShape({ width: '100%', height: '100%' }))
      .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass()))
      .accessibilityText($r('app.string.expand_nav')).id('expandNav')
      .onClick(() => this.fold(false))
  }

  private themeWash(): string {
    const art = this.showPlayer || this.dual() ? this.playerWash : this.miniWash
    if (this.tint && !this.saving && this.player.uri && art.length === 9 && art !== '#00000000') { return art }
    return '#20' + themeHex(this.player.palette).slice(1)
  }

  @Builder
  miniBar(folded: boolean) {
    MiniPlayer({ player: this.player, trackRevision: this.player.revision, wash: $miniWash, artist: $miniArtist,
      tint: this.tint, reduced: this.reduced || this.saving, saving: this.saving, compact: this.compact(),
      folded: folded, playerSharedTransition: this.playerTransitioning,
      onOpen: () => this.openPlayer(), onQueue: () => { this.player.showQueue(1) } }).layoutWeight(1)
  }

  @Builder
  workspace() {
    Stack() {
      Stack({ alignContent: Alignment.Bottom }) {
        Stack() {
          this.content()
          if (this.detailVisible()) {
            this.playlistOverlay()
          }
          if (this.flight) {
            this.flightLayer()
          }
        }.width('100%').height('100%').id('contentArea')
          .bindSheet(this.player.panel === 'queue', this.queueSheet(), this.queueSheetOptions())

        if (!this.showPlayer && !this.dual() && !this.journal.open) {
          Column() {
            Row({ space: 8 }) {
              if (!this.detailDock() && this.folded && !this.rightHand) {
                this.compactNav()
              }
              this.miniBar(this.folded && !this.detailDock())
              if (!this.detailDock() && this.folded && this.rightHand) {
                this.compactNav()
              }
            }.width('100%').constraintSize({ maxWidth: 584 }).padding({ left: 12, right: 12, bottom: 6 })
            if (!this.folded && !this.detailDock()) {
              this.dock()
            }
          }.width('100%')
        }
      }
      .width('100%').height('100%').id('workspace-' + this.mode)
      .enabled(!this.library.restoring)
      .linearGradient({ angle: 155, colors: [[this.themeWash(), 0], ['#00000000', 0.82]] })
      .backgroundColor(this.showPlayer ? '#20283F' : $r('app.color.canvas'))
      .padding(this.showPlayer ? { top: 0, bottom: 0, left: 0, right: 0 } :
        { top: this.insets.top + 'px', bottom: this.insets.bottom + 'px',
          left: this.insets.left + 'px', right: this.insets.right + 'px' })
      .bindSheet(this.library.manager, this.managerSheet(), this.managerSheetOptions())
      .onAreaChange((_old: Area, area: Area) => this.resize(area))
      if (this.aboutOpen) {
        Column() {
          AboutPage({ reduced: this.reduced, saving: this.saving, onBack: () => this.presentAbout(false) })
        }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
          .padding({ top: this.insets.top + 'px', bottom: this.insets.bottom + 'px',
            left: this.insets.left + 'px', right: this.insets.right + 'px' })
          .transition(TransitionEffect.move(TransitionEdge.END).combine(TransitionEffect.OPACITY))
      }
    }
    .width('100%').height('100%')
    .bindSheet(this.journal.open || (this.tab === 2 && !this.showPlayer && !!this.journal.target), this.journalSheet(), this.journalOptions())
  }

  private clearFlight(): void {
    this.flightTicket++
    if (this.flightTimer >= 0) {
      clearTimeout(this.flightTimer)
      this.flightTimer = -1
    }
    const old = this.flight
    this.flight = undefined
    this.hiddenDetail = ''
    old?.cover?.release().catch(() => {})
  }

  private startFlight(key: string, title: string, font: number, destinationFont: number): void {
    // A newly visible parent row can be tapped before the return animation finishes.
    this.leavingDetail = false
    this.clearFlight()
    if (this.reduced || this.saving || !title) { return }
    this.detailOpacity = 1
    try {
      const ui = this.getUIContext()
      const start = DetailBounds.read(ui, key, font)
      if (!start) { return }
      // Only the tapped cover is copied. No full-page capture or disk cache.
      const picture = ui.getComponentSnapshot().getSync(key + '-cover')
      this.bounds = start
      this.flight = new DetailFlight(key, title, picture, destinationFont)
      this.hiddenDetail = key
      this.waitForDetail(this.flightTicket, 0)
    } catch {
      this.clearFlight()
    }
  }

  private waitForDetail(ticket: number, attempt: number): void {
    this.flightTimer = setTimeout(() => {
      if (ticket !== this.flightTicket || !this.flight) { return }
      this.flightTimer = -1
      const filter = this.library.filter
      const key = filter.group ? 'album-' + filter.group.albumId : 'playlist-' + filter.scope
      if (!this.detailVisible() || this.flight.key !== key || this.reduced || this.saving) {
        this.clearFlight()
        return
      }
      try {
        const ui = this.getUIContext()
        const target = DetailBounds.read(ui, 'detail-' + key, this.flight.destinationFont)
        if (!target) {
          if (attempt < 5) { this.waitForDetail(ticket, attempt + 1) } else { this.clearFlight() }
          return
        }
        ui.animateTo({ duration: 310, curve: Curve.EaseOut, onFinish: () => {
          if (ticket !== this.flightTicket) { return }
          ui.animateTo({ duration: 80, onFinish: () => {
            if (ticket === this.flightTicket) { this.clearFlight() }
          } }, () => { this.hiddenDetail = '' })
        } }, () => { this.bounds = target })
      } catch {
        this.clearFlight()
      }
    }, 16)
  }

  @Builder
  flightLayer() {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(this.flight!.cover ?? $r('app.media.starlight'))
        .width(this.bounds.side).height(this.bounds.side).objectFit(ImageFit.Contain)
        .position({ x: this.bounds.coverX, y: this.bounds.coverY })
      Text(this.flight!.title).fontSize(this.bounds.font).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(this.bounds.titleWidth).height(this.bounds.titleHeight)
        .position({ x: this.bounds.titleX, y: this.bounds.titleY })
    }.width('100%').height('100%').clip(true).opacity(this.hiddenDetail ? 1 : 0)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no-hide-descendants')
  }

  private openPlaylistDetail(): void {
    if (this.showPlaylistDetail) {
      return
    }
    this.detailOpacity = 1
    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 280, curve: Curve.EaseOut },
      () => { this.showPlaylistDetail = true })
  }

  private detailKeyNow(): string {
    if (this.tab === 0 && this.library.filter.group) {
      return 'album-' + this.library.filter.group.albumId
    }
    return this.showPlaylistDetail && this.library.filter.scope > 0 ? 'playlist-' + this.library.filter.scope : ''
  }

  private detailTitleNow(key: string): string {
    if (key.startsWith('album-') && this.library.filter.group) { return this.library.filter.group.name }
    if (key.startsWith('playlist-')) {
      const id = Number(key.slice(9))
      const list = this.library.lists.find(item => item.id === id)
      return list ? list.name : ''
    }
    return ''
  }

  private detailSourceFont(key: string): number {
    if (key.startsWith('album-')) { return 17 }
    return this.playlistTiles || this.compact() ? 15 : 17
  }

  private detailDestinationFont(key: string): number {
    if (key.startsWith('album-')) { return this.compact() ? 17 : 20 }
    return this.compact() ? 20 : 26
  }

  private startReturnFlight(key: string, title: string, destinationFont: number): boolean {
    this.clearFlight()
    if (this.reduced || this.saving || !key || !title) { return false }
    try {
      const ui = this.getUIContext()
      const from = DetailBounds.read(ui, 'detail-' + key, destinationFont)
      if (!from) { return false }
      // Album artwork is already decoded. Avoid a synchronous render-service
      // snapshot on the back path, even for a missing or evicted cover.
      const group = this.library.filter.group
      const picture = group && key.startsWith('album-') ?
        (cachedCover(group.coverUri, 112) ?? cachedCover(group.coverUri, 1024)) :
        ui.getComponentSnapshot().getSync('detail-' + key + '-cover')
      this.bounds = from
      this.flight = new DetailFlight(key, title, picture, destinationFont)
      this.hiddenDetail = key
      return true
    } catch {
      this.clearFlight()
      return false
    }
  }

  private closePlaylistState(): void {
    this.library.leavePlaylist()
    this.showPlaylistDetail = false
    this.detailOpacity = 1
  }

  private finishReturnReveal(ticket: number): void {
    if (ticket !== this.flightTicket) { return }
    this.getUIContext().animateTo({ duration: 80, curve: Curve.EaseOut, onFinish: () => {
      if (ticket !== this.flightTicket) { return }
      this.leavingDetail = false
      this.clearFlight()
    } }, () => { this.hiddenDetail = '' })
  }

  private returnPlaylistWithFlight(ticket: number, key: string, sourceFont: number): void {
    const ui = this.getUIContext()
    let target: DetailBounds | undefined = undefined
    try {
      target = DetailBounds.read(ui, key, sourceFont)
    } catch {
      target = undefined
    }
    if (target) {
      ui.animateTo({ duration: 310, curve: Curve.EaseInOut, onFinish: () => {
        if (ticket !== this.flightTicket) { return }
        this.closePlaylistState()
        this.finishReturnReveal(ticket)
      } }, () => {
        this.detailOpacity = 0
        this.bounds = target!
      })
      return
    }
    ui.animateTo({ duration: 150, curve: Curve.EaseOut, onFinish: () => {
      if (ticket !== this.flightTicket) { return }
      this.closePlaylistState()
      this.finishReturnReveal(ticket)
    } }, () => { this.detailOpacity = 0 })
  }

  private waitForAlbumReturn(ticket: number, key: string, sourceFont: number, attempt: number): void {
    this.flightTimer = setTimeout(() => {
      if (ticket !== this.flightTicket || !this.flight) { return }
      this.flightTimer = -1
      let target: DetailBounds | undefined = undefined
      try {
        target = DetailBounds.read(this.getUIContext(), key, sourceFont)
      } catch {
        target = undefined
      }
      if (!target) {
        if (attempt < 6) { this.waitForAlbumReturn(ticket, key, sourceFont, attempt + 1) }
        else { this.finishReturnReveal(ticket) }
        return
      }
      this.getUIContext().animateTo({ duration: 300, curve: Curve.EaseInOut, onFinish: () => {
        if (ticket !== this.flightTicket) { return }
        this.finishReturnReveal(ticket)
      } }, () => { this.bounds = target! })
    }, 16)
  }

  private async restoreAlbumReturn(ticket: number, key: string, sourceFont: number): Promise<void> {
    if (ticket !== this.flightTicket) { return }
    this.fold(false)
    this.services.viewport.songIndex = this.library.parentIndex
    await this.library.leaveGroup()
    if (ticket !== this.flightTicket) { return }
    this.detailOpacity = 1
    this.waitForAlbumReturn(ticket, key, sourceFont, 0)
  }

  private closeWithoutFlight(album: boolean): void {
    this.clearFlight()
    this.library.endSelection()
    this.library.searchOpen = false
    if (album) {
      this.detailOpacity = 1
      this.fold(false)
      this.services.viewport.songIndex = this.library.parentIndex
      this.library.leaveGroup().then(() => { this.leavingDetail = false })
    } else {
      this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 240, curve: Curve.EaseOut },
        () => { this.showPlaylistDetail = false })
      this.library.leavePlaylist()
      this.leavingDetail = false
    }
  }

  private settleDetailAfterAbort(): void {
    this.detailOpacity = 1
    if (this.showPlaylistDetail) {
      this.showPlaylistDetail = false
      this.library.leavePlaylist()
    }
    if (this.tab === 0 && this.library.filter.group) {
      this.fold(false)
      this.services.viewport.songIndex = this.library.parentIndex
      this.library.leaveGroup()
    }
  }

  private closePlaylistDetail(): void {
    if (!this.detailVisible() || this.library.busy || this.leavingDetail) { return }
    const album = this.tab === 0 && !!this.library.filter.group
    this.leavingDetail = true
    this.library.endSelection()
    this.library.searchOpen = false
    const key = this.detailKeyNow()
    const title = this.detailTitleNow(key)
    if (!this.startReturnFlight(key, title, this.detailDestinationFont(key))) {
      this.leavingDetail = false
      this.closeWithoutFlight(album)
      return
    }
    const ticket = this.flightTicket
    const sourceFont = this.detailSourceFont(key)
    if (album) { this.restoreAlbumReturn(ticket, key, sourceFont) }
    else { this.returnPlaylistWithFlight(ticket, key, sourceFont) }
  }

  @Builder
  playlistDetailFrame() {
    Column() {
      if (this.tab === 0 && this.library.filter.group) {
        this.libraryView()
      } else if (this.library.filter.scope <= 0) {
        LibraryPage({ model: this.library, player: this.player, playlistMode: true,
          compact: this.compact(), reduced: this.reduced, saving: this.saving, rightHand: this.rightHand, bottomClearance: this.bottomClearance(),
          onPlay: () => this.openPlayer(), onExit: () => this.closePlaylistDetail() })
      } else {
      PlaylistPage({ onTravel: (dy: number) => this.scrollDock(dy), model: this.library, player: this.player,
        compact: this.compact(), split: this.split(), tint: this.tint, reduced: this.reduced, saving: this.saving,
        bottomClearance: this.bottomClearance(),
        detailMode: true, hiddenDetail: this.hiddenDetail, onPlay: () => { this.openPlayer() }, onQueue: () => { this.openPlayer() },
        onCloseDetail: () => { this.closePlaylistDetail() } })
      }
    }
    .width('100%').height('100%')
  }

  @Builder
  playlistOverlay() {
    Column() {
      this.playlistDetailFrame()
    }
    .width('100%').height('100%')
    .backgroundColor($r('app.color.canvas'))
    .linearGradient({ angle: 155, colors: [[this.themeWash(), 0], ['#00000000', 0.82]] })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down && this.flight && !this.leavingDetail) { this.clearFlight() }
    })
    .opacity(this.detailOpacity)
    .transition((this.library.filter.scope === -3 || this.library.filter.scope > 0 ? TransitionEffect.OPACITY :
      TransitionEffect.move(TransitionEdge.END).combine(TransitionEffect.OPACITY))
      .animation({ duration: this.reduced || this.saving ? 0 : 280, curve: Curve.EaseOut }))
  }

  build() {
    Navigation(this.host) {
      Column().width('100%').height('100%')
    }
    .mode(NavigationMode.Stack)
    .hideBackButton(true)
    .title({ builder: () => { this.workspace() }, height: '100%' }, { barStyle: BarStyle.STACK })
    .backgroundColor(Color.Transparent)
    .width('100%').height('100%').id('navigationHost')
  }
}
