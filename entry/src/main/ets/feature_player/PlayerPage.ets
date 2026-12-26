import { MomentTimeline, MomentNotice } from '../feature_journal/MomentTimeline'
import { artistNames } from '../music_library/Artists'
import { fileUri } from '@kit.CoreFileKit'
import { pasteboard } from '@kit.BasicServicesKit'
import { SymbolGlyphModifier } from '@kit.ArkUI'
import { onAccent, accent, accentText, soft } from '../common/Palette'
import { systemShare } from '@kit.ShareKit'
import { common } from '@kit.AbilityKit'
import { AVCastPicker, AVCastPickerColorMode, AVCastPickerStyle } from '@kit.AVSessionKit'
import { clockText } from '../adaptive_layout/Layout'
import { bandLabel, EQ_BANDS_HZ, presetBands, signedDb } from '../audio_engine/Tuning'
import { AppIcon } from '../common/AppIcon'
import { applySheetMaterial, glassEnabled } from '../common/Immersive'
import { lineTimestamp, LyricLine } from '../lyrics/Lrc'
import { Mode, parseTimerMinutes, PlayOrigin } from '../playback_service/Policy'
import { Artwork } from './Artwork'
import { CoverViewer } from './CoverViewer'
import { PlayerBackdrop } from './PlayerBackdrop'
import { PlayerViewModel } from './PlayerViewModel'
import { bitrateText, channelText, depthText, rateText, sizeText } from './TrackDetails'

@Component
export struct PlayerPage {
  @StorageProp('activePalette') activePalette: number = 0
  @ObjectLink @Watch('activeChanged') player: PlayerViewModel
  @Link wash: string
  @Link artist: string
  @Link reduced: boolean
  @Link saving: boolean
  @Prop tint: boolean = true
  @Prop flow: boolean = true
  @Prop coverArtBackground: boolean = false
  @Prop artBlur: number = 42
  @Prop compact: boolean = false
  @Prop split: boolean = false
  @Prop side: boolean = false
  @Prop widthVp: number = 374
  @Prop heightVp: number = 640
  @Prop insetTop: number = 0
  @Prop insetBottom: number = 0
  @Prop insetLeft: number = 0
  @Prop insetRight: number = 0
  @State colors: string[] = []
  @State colorUri: string = ''
  onArtist: (name: string) => void = () => {}
  @State artistChoices: string[] = []
  @State showArtists: boolean = false
  private artistTrack: string = ''
  private lyricTrack: string = ''
  onAlbum: () => void = () => {}
  onOrigin: () => void = () => {}
  onBack: () => void = () => {}
  onManage: (section: string) => void = () => {}
  @State dragging: number = -1
  // Slider.End can precede PanGesture.onActionEnd. Reset only on a new hit test.
  private seekTouch: boolean = false
  @State showCover: boolean = false
  private previewUri: string = ''
  @State showInfo: boolean = false
  @State showTimer: boolean = false
  @State morePage: string = ''
  @State showCopyMenu: boolean = false
  @State manualLyric: boolean = false
  @State lyricFocus: number = -1
  @State lyricSize: number = 2
  @State showTranslation: boolean = true
  @State countValues: number[] = [0, 0, 0, 0]
  @State countsLoading: boolean = false
  @State countsError: boolean = false
  private countRequest: number = 0
  @State timerInput: string = ''
  @State gainValue: number = 0
  @State gainDragging: boolean = false
  @State eqDraft: number[] = [0, 0, 0, 0, 0]
  @State lyricLeft: boolean = false
  @State activeIndex: number = -1
  @State karaokeMs: number = 0
  private lastActive: number = -2
  @State lyricHeight: number = 0
  @State firstLineHeight: number = 1
  @State lastLineHeight: number = 1
  private lyricScroller: Scroller = new Scroller()
  private autoScrollUntil: number = 0
  private lyricTouching: boolean = false
  private lyricIdleTimer: number = -1
  private autoScrollTimer: number = -1
  private karaokeTimer: number = -1
  private karaokeBaseMs: number = 0
  private karaokeBaseAt: number = 0
  private karaokeSpeed: number = 1
  private karaokeSync: number = -1
  private modes: Resource[] = [$r('app.string.sequence'), $r('app.string.repeat_list'),
    $r('app.string.repeat_one'), $r('app.string.shuffle')]
  private speeds: number[] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 3]

  aboutToAppear(): void {
    if (this.karaokeTimer === -1) {
      this.karaokeTimer = setInterval(() => { this.karaokeTick() }, 40)
    }
  }

  aboutToDisappear(): void {
    if (this.karaokeTimer !== -1) {
      clearInterval(this.karaokeTimer)
      this.karaokeTimer = -1
    }
    this.clearLyricIdle()
    if (this.autoScrollTimer !== -1) {
      clearTimeout(this.autoScrollTimer)
      this.autoScrollTimer = -1
    }
  }

  @State slide: number = 0

  private async shareAudio(): Promise<void> {
    try {
      const uri = this.player.uri.startsWith('/') ? fileUri.getUriFromPath(this.player.uri) : this.player.uri
      const data = new systemShare.SharedData({ utd: 'general.audio', uri: uri })
      const controller = new systemShare.ShareController(data)
      await controller.show(this.getUIContext().getHostContext() as common.UIAbilityContext, {})
    } catch {
      try {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.share_failed') })
      } catch { return }
    }
  }

  private async showCounts(): Promise<void> {
    const track = this.player.trackId
    const request = ++this.countRequest
    this.morePage = 'counts'
    this.countValues = [0, 0, 0, 0]
    this.countsLoading = true
    this.countsError = false
    try {
      const values = await this.player.totals()
      if (track === this.player.trackId && request === this.countRequest) {
        this.countValues = values.slice(0, 4)
      } else if (request === this.countRequest && this.showInfo && this.morePage === 'counts' &&
        track !== this.player.trackId) {
        // The current track changed while its statistics were loading: follow it.
        await this.showCounts()
      }
    } catch {
      if (request === this.countRequest) {
        this.countsError = true
      }
    } finally {
      if (request === this.countRequest) {
        this.countsLoading = false
      }
    }
  }

  private async copyValue(text: string): Promise<void> {
    this.showCopyMenu = false
    if (!text || !text.trim()) {
      return
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
      await pasteboard.getSystemPasteboard().setData(data)
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.copied_toast') })
    } catch {
      // Clipboard access can be unavailable on restricted devices.
    }
  }

  private originLabel(): ResourceStr {
    switch (this.player.originKind) {
      case PlayOrigin.Artist:
        return this.player.originName || $r('app.string.unknown_artist')
      case PlayOrigin.Album:
        return this.player.originName || $r('app.string.missing_album')
      case PlayOrigin.Playlist:
        return this.player.originName || $r('app.string.playlists')
      case PlayOrigin.Favorites:
        return $r('app.string.favorites')
      case PlayOrigin.Folder:
        return this.player.originName || $r('app.string.manual_import')
      default:
        return $r('app.string.all_tracks')
    }
  }

  private artSide(): number {
    if (this.landscape()) { return Math.max(78, Math.min(this.widthVp * 0.32, this.heightVp - 156)) }
    if (this.heightVp < 430) { return 68 }
    if (this.compact) {
      return this.heightVp < 360 ? 88 : 128
    }
    if (this.split && this.side) {
      return Math.min(230, Math.max(150, this.heightVp - 390))
    }
    if (this.heightVp < 640) {
      return Math.min(210, Math.max(150, this.widthVp - 140))
    }
    return Math.min(420, this.widthVp - 48, Math.max(200, this.heightVp - 420))
  }

  private modeGlyph(mode: number): Resource {
    switch (mode) {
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

  private playing(): boolean {
    return this.player.state === 'playing'
  }

  private glass(): boolean {
    return glassEnabled(this.reduced, this.saving)
  }

  private safe(px: number): number {
    return this.side ? 0 : this.getUIContext().px2vp(px)
  }

  private landscape(): boolean {
    return !this.side && this.widthVp >= 540 && this.widthVp > this.heightVp && this.heightVp < 600
  }

  private lyricMode(): boolean {
    return this.player.panel === 'lyrics'
  }

  private activeChanged(): void {
    if (this.showArtists && this.artistTrack !== this.player.uri) { this.showArtists = false }
    if (this.lyricTrack !== this.player.uri) {
      this.lyricTrack = this.player.uri
      this.lastActive = -2
      this.activeIndex = -1
      this.resumeLyricFollow()
    }
    if (!this.lyricMode() && !this.landscape()) {
      return
    }
    const index = this.player.active
    if (index < 0 || index >= this.player.lines.length || index === this.lastActive) {
      return
    }
    this.lastActive = index
    this.activeIndex = index
    if (this.manualLyric) {
      // While the centre guide is visible the user owns the viewport. Keep the
      // playing line's data fresh, but never pull the list back until the idle timer
      // resumes following (or the user taps a line).
      return
    }
    try {
      this.markAutoScroll()
      this.lyricScroller.scrollToIndex(index, !this.reduced && !this.saving, ScrollAlign.CENTER)
    } catch {
      // The list can still be measuring when a fast preview changes the source.
    }
  }

  private toggleLyrics(): void {
    if (this.landscape()) { this.player.read(true, true); return }
    this.dragging = -1
    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 240, curve: Curve.EaseOut }, () => {
      this.clearLyricIdle()
      this.manualLyric = false
      this.lyricFocus = -1
      if (this.lyricMode()) {
        this.player.closePanel()
      } else {
        this.lastActive = -2
        this.activeIndex = -1
        this.player.read(false)
      }
    })
  }

  private markAutoScroll(): void {
    this.autoScrollUntil = Date.now() + 360
    if (this.autoScrollTimer !== -1) {
      clearTimeout(this.autoScrollTimer)
    }
    this.autoScrollTimer = setTimeout(() => {
      this.autoScrollTimer = -1
      this.autoScrollUntil = 0
    }, 380)
  }

  private beginManualScroll(): void {
    // Programmatic follow-scroll is silent, but the very first finger-driven scroll
    // must activate selection even if it starts inside the previous auto-scroll window.
    if (!this.lyricTouching && Date.now() < this.autoScrollUntil) {
      return
    }
    this.manualLyric = true
    if (this.lyricFocus < 0 || this.lyricFocus >= this.player.lines.length) {
      this.lyricFocus = this.activeIndex >= 0 ? this.activeIndex : 0
    }
    this.scheduleLyricIdle()
  }

  private updateLyricFocus(center: number): void {
    if (!this.manualLyric || this.player.lines.length === 0) {
      return
    }
    this.lyricFocus = Math.max(0, Math.min(this.player.lines.length - 1, center))
    this.scheduleLyricIdle()
  }

  private resumeLyricFollow(): void {
    this.clearLyricIdle()
    this.manualLyric = false
    this.lyricFocus = -1
  }

  private clearLyricIdle(): void {
    if (this.lyricIdleTimer !== -1) {
      clearTimeout(this.lyricIdleTimer)
      this.lyricIdleTimer = -1
    }
  }

  private scheduleLyricIdle(): void {
    this.clearLyricIdle()
    if (!this.manualLyric) {
      return
    }
    this.lyricIdleTimer = setTimeout(() => {
      this.lyricIdleTimer = -1
      if (!this.manualLyric) {
        return
      }
      if (!this.landscape() && !this.lyricMode()) { this.resumeLyricFollow(); return }
      if (this.lyricTouching) {
        this.scheduleLyricIdle()
        return
      }
      // Five seconds without manual interaction: hide the guide and its frame,
      // then smoothly return the normal enlarged active-line highlight into view.
      this.manualLyric = false
      this.lyricFocus = -1
      const target = this.activeIndex >= 0 ? this.activeIndex : this.player.active
      if (target >= 0 && target < this.player.lines.length) {
        this.lastActive = target
        this.activeIndex = target
        this.markAutoScroll()
        try {
          this.lyricScroller.scrollToIndex(target, !this.reduced && !this.saving, ScrollAlign.CENTER)
        } catch {
          // The lyric list may be rebuilding after a source change.
        }
      }
    }, 5000)
  }

  private hasTranslation(): boolean {
    return this.player.lines.some((line: LyricLine) => line.translation.trim().length > 0)
  }

  private karaokeActive(): boolean {
    if (!this.lyricMode() && !this.landscape()) {
      return false
    }
    if (this.activeIndex < 0 || this.activeIndex >= this.player.lines.length) {
      return false
    }
    return this.player.lines[this.activeIndex].words.length > 0
  }

  private karaokeTick(): void {
    const target = this.player.position + this.player.offset
    const speed = this.player.speed > 0 ? this.player.speed : 1
    const active = this.karaokeActive() && this.player.state === 'playing' && !this.reduced && !this.saving
    if (!active) {
      this.karaokeBaseMs = target
      this.karaokeBaseAt = Date.now()
      this.karaokeSpeed = speed
      this.karaokeSync = target
      if (this.karaokeMs !== target) {
        this.karaokeMs = target
      }
      return
    }
    const now = Date.now()
    const predicted = this.karaokeBaseMs + (now - this.karaokeBaseAt) * this.karaokeSpeed
    const arrived = target !== this.karaokeSync
    if (arrived && (this.karaokeSync < 0 || Math.abs(target - predicted) > 420)) {
      // A seek, track change or large clock correction: restart from the player clock.
      this.karaokeBaseMs = target
      this.karaokeBaseAt = now
    }
    if (arrived) {
      this.karaokeSync = target
    }
    if (speed !== this.karaokeSpeed) {
      this.karaokeBaseMs = predicted
      this.karaokeBaseAt = now
      this.karaokeSpeed = speed
    }
    const value = this.karaokeBaseMs + (now - this.karaokeBaseAt) * this.karaokeSpeed
    if (this.karaokeMs !== value) {
      this.karaokeMs = value
    }
  }

  // Integer percentage drives both the colour and the Span key so the currently
  // filling word is the only span rebuilt on each frame. Short per-character
  // timestamps get a minimum 220 ms sweep, longer gaps fill smoothly until the next word.
  private wordProgress(word: LyricLine, wordIndex: number, line: LyricLine): number {
    if (this.karaokeMs < word.time) {
      return 0
    }
    const next = wordIndex + 1 < line.words.length ? line.words[wordIndex + 1].time : -1
    const duration = next > word.time ? Math.max(220, next - word.time) : Math.max(220, word.text.length * 120)
    const progress = (this.karaokeMs - word.time) / duration
    return Math.round(Math.max(0, Math.min(1, progress)) * 100)
  }

  private wordColor(word: LyricLine, wordIndex: number, line: LyricLine): string {
    const alpha = Math.round((0.36 + 0.64 * this.wordProgress(word, wordIndex, line) / 100) * 255)
    return '#' + alpha.toString(16).padStart(2, '0').toUpperCase() + 'FFFFFF'
  }

  private lyricFontSize(active: boolean): number {
    const inactive = [12, 14, 16, 18, 21]
    const activeSize = [16, 18, 21, 24, 28]
    const level = Math.max(0, Math.min(4, this.lyricSize))
    const size = active ? activeSize[level] : inactive[level]
    return this.compact ? Math.max(11, size - 1) : size
  }

  private lyricFontLabel(): Resource {
    return this.lyricFontResource(this.lyricSize)
  }

  private lyricSourceLabel(): Resource {
    if (this.player.lyricSource === 'embedded') {
      return this.player.lyricFormat === 'ttml' ? $r('app.string.lyric_source_builtin_ttml') :
        $r('app.string.lyric_source_builtin_lrc')
    }
    if (this.player.lyricSource === 'external') {
      return this.player.lyricFormat === 'ttml' ? $r('app.string.lyric_source_external_ttml') :
        $r('app.string.lyric_source_external_lrc')
    }
    return $r('app.string.lyric_source_none')
  }

  private lyricFontResource(level: number): Resource {
    if (level === 0) { return $r('app.string.lyric_size_small') }
    if (level === 1) { return $r('app.string.lyric_size_normal') }
    if (level === 2) { return $r('app.string.lyric_size_large') }
    if (level === 3) { return $r('app.string.lyric_size_xlarge') }
    return $r('app.string.lyric_size_huge')
  }

  private chooseArtist(): void {
    const names = artistNames(this.player.artist || this.artist)
    if (names.length === 1) {
      this.onArtist(names[0])
    } else if (names.length > 1) {
      this.artistTrack = this.player.uri
      this.artistChoices = names
      this.showArtists = true
    }
  }

  private artistSheetOptions(): SheetOptions {
    return applySheetMaterial({
      height: SheetSize.FIT_CONTENT, dragBar: true,
      onDisappear: () => { this.showArtists = false }
    }, this.reduced, this.saving, $r('app.color.canvas'))
  }

  @Builder
  artistSheet() {
    Scroll() {
      Column({ space: 8 }) {
        Text($r('app.string.choose_artist')).fontSize(18).fontWeight(FontWeight.Bold)
          .width('100%').fontColor($r('app.color.ink')).padding(8)
        ForEach(this.artistChoices, (name: string) => {
          Row({ space: 12 }) {
            Text(name).layoutWeight(1).fontSize(16).fontColor($r('app.color.ink'))
            AppIcon({ glyph: $r('sys.symbol.chevron_right'), iconSize: 16, tint: $r('app.color.muted') })
          }.width('100%').padding(16).backgroundColor($r('app.color.plate')).borderRadius(14)
            .onClick(() => {
              this.showArtists = false
              if (this.artistTrack === this.player.uri) { this.onArtist(name) }
            })
        }, (name: string) => name)
      }.width('100%').padding({ left: 18, right: 18, bottom: 22 })
    }.width('100%').constraintSize({ maxHeight: Math.max(160, this.heightVp * 0.72) })
  }

  private moreSheetOptions(): SheetOptions {
    const options: SheetOptions = {
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.showInfo = false
        this.morePage = ''
        this.gainDragging = false
      }
    }
    return applySheetMaterial(options, this.reduced, this.saving, $r('app.color.canvas'))
  }

  private timerSheetOptions(): SheetOptions {
    const options: SheetOptions = {
      height: SheetSize.MEDIUM,
      dragBar: true,
      keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
      onDisappear: () => {
        this.showTimer = false
        this.timerInput = ''
      }
    }
    return applySheetMaterial(options, this.reduced, this.saving, $r('app.color.canvas'))
  }

  private openMorePage(page: string): void {
    if (page === 'journal') { this.showInfo = false; this.player.journal.showTrack(); return }
    if (page === 'counts') { this.showCounts(); return }
    if (page === 'share') { this.shareAudio(); return }
    if (page === 'album') { this.showInfo = false; this.morePage = ''; this.onAlbum(); return }
    if (page === 'edit') { this.showInfo = false; this.morePage = ''; this.onManage('edit'); return }
    if (page === 'lists') { this.showInfo = false; this.morePage = ''; this.onManage('lists'); return }
    this.morePage = page
    if (page === 'info') {
      this.player.inspect()
    } else if (page === 'eq') {
      this.eqDraft = this.player.eqBands.slice()
    } else if (page === 'gain') {
      this.gainValue = this.player.gainDb
      this.gainDragging = false
    }
  }

  private moreTitle(): Resource {
    if (this.morePage === 'info') {
      return $r('app.string.song_info')
    }
    if (this.morePage === 'eq') {
      return $r('app.string.equalizer_title')
    }
    if (this.morePage === 'gain') {
      return $r('app.string.gain_title')
    }
    if (this.morePage === 'counts') {
      return $r('app.string.play_counts')
    }
    return $r('app.string.more_options')
  }

  private presetName(preset: number): Resource {
    if (preset === 1) {
      return $r('app.string.eq_preset_bass')
    }
    if (preset === 2) {
      return $r('app.string.eq_preset_vocal')
    }
    if (preset === 3) {
      return $r('app.string.eq_preset_treble')
    }
    return $r('app.string.eq_preset_flat')
  }

  private timerText(): string {
    const sec = Math.max(0, Math.floor(this.player.remaining))
    const minutes = Math.floor(sec / 60)
    const seconds = sec % 60
    return (minutes < 10 ? '0' : '') + minutes.toString() + ':' + (seconds < 10 ? '0' : '') + seconds.toString()
  }

  private castAvailable(): boolean {
    return canIUse('SystemCapability.Multimedia.AVSession.AVCast')
  }

  private currentGain(): number {
    return this.gainDragging ? this.gainValue : this.player.gainDb
  }

  private canPrev(): boolean {
    return this.player.count > 0 && (this.player.index > 1 || this.player.mode === Mode.Shuffle ||
      this.player.mode === Mode.RepeatAll)
  }

  private canNext(): boolean {
    return this.player.count > 0 && (this.player.index < this.player.count || this.player.mode === Mode.Shuffle ||
      this.player.mode === Mode.RepeatAll)
  }

  private back(): void {
    if (this.player.panel && this.player.panel !== 'queue') {
      this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 240, curve: Curve.EaseOut }, () => {
        this.player.panel = ''
        this.lastActive = -2
        this.activeIndex = -1
      })
      return
    }
    this.player.panel = ''
    this.showInfo = false
    this.onBack()
  }

  private openQueue(): void {
    this.player.showQueue(1)
  }

  private toggleInfo(): void {
    this.showInfo = !this.showInfo
    if (this.showInfo) {
      this.morePage = ''
      this.gainDragging = false
    }
  }

  private toggleTimer(): void {
    this.showTimer = !this.showTimer
    if (this.showTimer) {
      this.timerInput = ''
    }
  }

  @Builder
  modeMenu() {
    Menu() {
      ForEach(this.modes, (label: Resource, index: number) => {
        MenuItem({ content: label, symbolStartIcon: new SymbolGlyphModifier(this.modeGlyph(index)) })
          .id('modeChoice-' + index).selected(index === this.player.mode)
          .onClick(() => this.player.changeMode(index))
      }, (label: Resource, index: number) => label.id.toString() + index.toString())
    }
  }

  @Builder
  speedMenu() {
    Menu() {
      ForEach(this.speeds, (value: number) => {
        MenuItem({ content: value.toString() + '×' })
          .selected(value === this.player.speed)
          .onClick(() => this.player.changeSpeed(value))
      }, (value: number) => value.toString())
    }
  }

  @Builder
  circleButton(glyph: Resource, iconSize: number, testId: string, label: Resource, action: () => void) {
    // Keep icon buttons on the neutral theme plate in every mode. Interactive
    // system material adds a blue focus/press pool behind tiny close icons.
    Button({ type: ButtonType.Circle }) {
      AppIcon({ glyph: glyph, iconSize: iconSize, tint: $r('app.color.ink') })
    }
    .id(testId).width(40).height(40).padding(0)
    .backgroundColor($r('app.color.plate'))
    .accessibilityText(label)
    .onClick(() => action())
  }

  @Builder
  pageHeader(title: Resource, backId: string, backAction: () => void, rightAction: () => void) {
    Row({ space: 10 }) {
      this.circleButton($r('sys.symbol.chevron_left'), 21, backId, $r('app.string.back'), backAction)

      Text(title).fontSize(15).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
        .textAlign(TextAlign.Center).layoutWeight(1)

      if (this.player.count > 0) {
        this.circleButton($r('sys.symbol.music_note_list'), 19, backId + '-queue', $r('app.string.queue'), rightAction)
      } else {
        Column().width(40).height(40)
      }
    }.width('100%')
  }

  @Builder
  idleState() {
    Column({ space: 12 }) {
      Stack() {
        AppIcon({ glyph: $r('sys.symbol.headphones'), iconSize: this.compact ? 32 : 42, tint: accentText(this.activePalette) })
      }
      .width(this.compact ? 72 : 88).height(this.compact ? 72 : 88)
      .borderRadius(this.compact ? 24 : 30).backgroundColor(soft(this.activePalette))
      Text($r('app.string.player_empty_title')).fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
      Text($r('app.string.player_empty_hint')).fontSize(13).fontColor($r('app.color.muted'))
        .textAlign(TextAlign.Center).lineHeight(20).maxLines(3)
      if (!this.side) {
        Button($r('app.string.browse_library'), { type: ButtonType.Capsule }).height(40).fontSize(13)
          .fontColor(onAccent(this.activePalette)).backgroundColor(accent(this.activePalette))
          .onClick(() => this.onBack())
      }
    }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding(20)
  }

  @Builder
  detailsBody() {
    Column({ space: 8 }) {
      if (this.player.detailsLoading) {
        Text($r('app.string.details_loading')).fontSize(12).fontColor($r('app.color.muted')).padding({ top: 6, bottom: 6 })
      } else {
        this.infoRow($r('app.string.detail_format'), this.player.details.format || $r('app.string.details_unavailable'))
        this.infoRow($r('app.string.detail_bitrate'), bitrateText(this.player.details.bitrate))
        this.infoRow($r('app.string.detail_sample_rate'), rateText(this.player.details.sampleRate))
        this.infoRow($r('app.string.detail_depth'), depthText(this.player.details.sampleDepth))
        this.infoRow($r('app.string.track_rg'), this.player.details.trackGain || '—')
        this.infoRow($r('app.string.album_rg'), this.player.details.albumGain || '—')
        this.infoRow($r('app.string.detail_channels'), channelText(this.player.details.channels))
        this.infoRow($r('app.string.detail_encoder'), this.player.details.encoder || $r('app.string.details_unavailable'))
        this.infoRow($r('app.string.detail_decoder'), this.player.details.decoder || $r('app.string.details_unavailable'))
        this.infoRow($r('app.string.detail_file'), this.player.details.fileName || '—')
        this.infoRow($r('app.string.detail_file_size'), sizeText(this.player.details.fileSize))
      }
    }
    .width('100%')
  }

  @Builder
  detailsCard() {
    if (this.glass()) {
      Column({ space: 8 }) {
        this.detailsBody()
      }
      .width('100%').padding(this.compact ? 12 : 15).borderRadius(20)
    } else {
      Column({ space: 8 }) {
        this.detailsBody()
      }
      .width('100%').padding(this.compact ? 12 : 15)
      .backgroundColor($r('app.color.surface')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.line') })
    }
  }

  @Builder
  infoRow(label: Resource, value: string | Resource) {
    Row({ space: 12 }) {
      Text(label).fontSize(12).fontColor($r('app.color.muted')).width(96)
      Text(value).fontSize(12).fontColor($r('app.color.ink')).layoutWeight(1)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.End)
    }.width('100%').alignItems(VerticalAlign.Top)
  }

  @Builder
  moreHeader() {
    Row({ space: 8 }) {
      if (this.morePage !== '') {
        Button({ type: ButtonType.Circle }) {
          AppIcon({ glyph: $r('sys.symbol.chevron_left'), iconSize: 19, tint: $r('app.color.ink') })
        }
        .id('moreBack').width(36).height(36).padding(0).backgroundColor($r('app.color.plate'))
        .accessibilityText($r('app.string.back'))
        .onClick(() => { this.morePage = '' })
      } else {
        Image($r('app.media.ic_public_more_list')).width(20).height(20)
          .fillColor(accentText(this.activePalette)).objectFit(ImageFit.Contain).accessibilityLevel('no')
      }
      Text(this.moreTitle()).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).layoutWeight(1)
      this.circleButton($r('sys.symbol.xmark'), 19, 'moreDone', $r('app.string.close_panel'), () => { this.showInfo = false })
    }.width('100%').height(42).padding({ left: 4, right: 4 })
  }

  @Builder
  countCard(index: number, label: Resource) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Stack() {
          AppIcon({ glyph: $r('sys.symbol.play_fill'), iconSize: 14, tint: accentText(this.activePalette) })
        }.width(30).height(30).borderRadius(10).backgroundColor(soft(this.activePalette))
        Text(label).fontSize(13).fontColor($r('app.color.muted'))
      }.width('100%')
      Text((this.countValues[index] || 0).toString()).fontSize(32).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ink')).width('100%')
    }
    .id('count-' + index)
    .layoutWeight(1).alignItems(HorizontalAlign.Start)
    .padding({ left: 14, right: 12, top: 14, bottom: 14 })
    .backgroundColor($r('app.color.plate')).borderRadius(20)
  }

  @Builder
  countsPage() {
    Column({ space: 10 }) {
      if (this.countsLoading) {
        Text($r('app.string.details_loading')).fontSize(12).fontColor($r('app.color.muted')).padding(16)
      } else if (this.countsError) {
        Text($r('app.string.library_error')).fontSize(12).fontColor($r('app.color.muted')).padding(16)
      } else {
        Row({ space: 10 }) {
          this.countCard(0, $r('app.string.p_day'))
          this.countCard(1, $r('app.string.p_week'))
        }.width('100%')
        Row({ space: 10 }) {
          this.countCard(2, $r('app.string.p_month'))
          this.countCard(3, $r('app.string.p_year'))
        }.width('100%')
        Text($r('app.string.counts_note')).fontSize(11).fontColor($r('app.color.muted'))
          .lineHeight(17).width('100%').padding({ left: 4, top: 4 })
      }
    }.width('100%')
  }

  @Builder
  optionRow(glyph: Resource, label: Resource, testId: string, page: string) {
    Row({ space: 10 }) {
      AppIcon({ glyph: glyph, iconSize: 20, tint: accentText(this.activePalette) })
      Text(label).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).layoutWeight(1)
      AppIcon({ glyph: $r('sys.symbol.chevron_right'), iconSize: 16, tint: $r('app.color.muted') })
    }
    .id(testId).width('100%').height(52).padding({ left: 14, right: 12 })
    .backgroundColor($r('app.color.plate')).borderRadius(16)
    .accessibilityText(label)
    .onClick(() => this.openMorePage(page))
  }

  @Builder
  castRow() {
    Row({ space: 10 }) {
      AppIcon({ glyph: $r('sys.symbol.cast_smartscreen'), iconSize: 20, tint: accentText(this.activePalette) })
      Text($r('app.string.cast_title')).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
      Text(this.player.outputDevice || $r('app.string.cast_choose')).fontSize(12).fontColor($r('app.color.muted'))
        .layoutWeight(1).textAlign(TextAlign.End).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      AppIcon({ glyph: $r('sys.symbol.chevron_right'), iconSize: 16, tint: $r('app.color.muted') })
    }.width('100%').height(52).padding({ left: 14, right: 12 })
    .backgroundColor($r('app.color.plate')).borderRadius(16)
  }

  @Builder
  equalizerPage() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        ForEach([0, 1, 2, 3], (preset: number) => {
          Button(this.presetName(preset), { type: ButtonType.Capsule })
            .id('eqPreset' + preset.toString()).height(34).layoutWeight(1).padding({ left: 4, right: 4 })
            .fontSize(12).fontColor(this.player.eqPreset === preset ? onAccent(this.activePalette) : $r('app.color.ink'))
            .backgroundColor(this.player.eqPreset === preset ? accent(this.activePalette) : $r('app.color.plate'))
            .onClick(() => {
              this.eqDraft = presetBands(preset)
              this.player.setEqualizerPreset(preset)
            })
        }, (preset: number) => preset.toString())
      }.width('100%')
      Column({ space: 2 }) {
        ForEach(EQ_BANDS_HZ, (hz: number, index: number) => {
          Row({ space: 8 }) {
            Text(bandLabel(hz)).fontSize(11).fontColor($r('app.color.muted')).width(54)
            Slider({ value: this.eqDraft[index], min: -6, max: 6, step: 1 })
              .id('eqBand' + index.toString()).layoutWeight(1).trackThickness(4)
              .trackColor($r('app.color.line')).selectedColor(accent(this.activePalette)).blockColor(accent(this.activePalette))
              .accessibilityText(bandLabel(hz))
              .onChange((value: number, mode: SliderChangeMode) => {
                if (mode === SliderChangeMode.Begin) {
                  return
                }
                const next: number[] = this.eqDraft.slice()
                next[index] = value
                this.eqDraft = next
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.player.setEqBand(index, value)
                }
              })
            Text(signedDb(this.eqDraft[index])).fontSize(11).fontColor($r('app.color.ink'))
              .textAlign(TextAlign.End).width(54)
          }.width('100%').height(36).alignItems(VerticalAlign.Center)
        }, (hz: number) => hz.toString())
      }.width('100%').padding({ top: 2, bottom: 2 })
      Text($r('app.string.eq_note')).fontSize(12).fontColor($r('app.color.muted')).lineHeight(18).width('100%')
      Row() {
        Blank()
        Button($r('app.string.eq_reset'), { type: ButtonType.Capsule }).id('eqReset')
          .height(34).fontSize(12).fontColor($r('app.color.ink'))
          .backgroundColor($r('app.color.plate')).padding({ left: 14, right: 14 })
          .onClick(() => {
            this.eqDraft = presetBands(0)
            this.player.resetEqualizer()
          })
      }.width('100%')
    }.width('100%')
  }

  @Builder
  gainPage() {
    Column({ space: 12 }) {
      this.infoRow($r('app.string.track_rg'), this.player.details.trackGain || '—')
      this.infoRow($r('app.string.album_rg'), this.player.details.albumGain || '—')
      Text(signedDb(this.currentGain())).id('gainValue').fontSize(32).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ink'))
      Column({ space: 2 }) {
        Slider({ value: this.currentGain(), min: -12, max: 12, step: 0.5 })
          .id('gainSlider').width('100%').trackThickness(6)
          .trackColor($r('app.color.line')).selectedColor(accent(this.activePalette)).blockColor(accent(this.activePalette))
          .accessibilityText($r('app.string.gain_title'))
          .onChange((value: number, mode: SliderChangeMode) => {
            this.gainValue = value
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.gainDragging = false
              this.player.setGain(value)
            } else if (mode !== SliderChangeMode.Begin) {
              this.gainDragging = true
            }
          })
        Row() {
          Text('-12 dB').fontSize(10).fontColor($r('app.color.muted'))
          Blank()
          Text('0 dB').fontSize(10).fontColor($r('app.color.muted'))
          Blank()
          Text('+12 dB').fontSize(10).fontColor($r('app.color.muted'))
        }.width('100%')
      }.width('100%')
      Text($r('app.string.gain_note')).fontSize(12).fontColor($r('app.color.muted')).lineHeight(18).width('100%')
      if (this.player.gainLimited) {
        Text($r('app.string.gain_limited')).fontSize(12).fontColor(accentText(this.activePalette))
          .lineHeight(18).width('100%')
      }
      Row() {
        Blank()
        Button($r('app.string.gain_reset'), { type: ButtonType.Capsule }).id('gainReset')
          .height(34).fontSize(12).fontColor($r('app.color.ink'))
          .backgroundColor($r('app.color.plate')).padding({ left: 14, right: 14 })
          .onClick(() => {
            this.gainValue = 0
            this.gainDragging = false
            this.player.setGain(0)
          })
      }.width('100%')
    }.width('100%')
  }

  @Builder
  moreSheet() {
    Scroll() {
      Column({ space: 10 }) {
        this.moreHeader()
        if (this.morePage === 'info') {
          this.detailsCard()
        } else if (this.morePage === 'eq') {
          this.equalizerPage()
        } else if (this.morePage === 'gain') {
          this.gainPage()
        } else if (this.morePage === 'counts') {
          this.countsPage()
        } else {
          if (this.castAvailable()) {
            AVCastPicker({
              colorMode: AVCastPickerColorMode.AUTO,
              pickerStyle: AVCastPickerStyle.STYLE_PANEL,
              sessionType: 'audio',
              customPicker: () => { this.castRow() }
            })
              .width('100%').height(52).id('moreCast')
          } else {
            Column({ space: 6 }) {
              this.castRow()
              Text($r('app.string.cast_unavailable')).fontSize(11).fontColor($r('app.color.muted'))
                .width('100%').lineHeight(16)
            }.width('100%').opacity(0.5)
          }
          this.optionRow($r('sys.symbol.book_pages'), $r('app.string.journal_view'), 'moreJournal', 'journal')
          this.optionRow($r('sys.symbol.info_circle'), $r('app.string.song_info'), 'moreInfo', 'info')
          if (this.player.trackId && this.player.album.trim()) {
            this.optionRow($r('sys.symbol.music_note_list'), $r('app.string.view_album'), 'moreAlbum', 'album')
          }
          this.optionRow($r('sys.symbol.slider_vertical_3'), $r('app.string.equalizer_title'), 'moreEqualizer', 'eq')
          this.optionRow($r('sys.symbol.speaker_wave_3'), $r('app.string.gain_title'), 'moreGain', 'gain')
          if (this.player.trackId) {
            this.optionRow($r('sys.symbol.doc_plaintext_and_folder'), $r('app.string.edit_song_info'), 'moreEdit', 'edit')
            this.optionRow($r('sys.symbol.plus'), $r('app.string.add_to_playlist'), 'moreAddPlaylist', 'lists')
            this.optionRow($r('sys.symbol.play_fill'), $r('app.string.play_counts'), 'moreCounts', 'counts')
          }
          if (canIUse('SystemCapability.Collaboration.SystemShare')) {
            this.optionRow($r('sys.symbol.share'), $r('app.string.share'), 'moreShare', 'share')
          }
        }
      }
      .width('100%').constraintSize({ maxWidth: 560 })
      .padding({ left: 16, right: 16, top: 6, bottom: 20 })
    }
    .width('100%').height('100%').align(Alignment.Top)
    .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  timerPreset(minutes: number) {
    Button($r('app.string.minutes', minutes), { type: ButtonType.Capsule })
      .id('timerPreset' + minutes.toString()).height(36).layoutWeight(1).padding({ left: 2, right: 2 })
      .fontSize(12).fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate'))
      .border({ width: 1, color: $r('app.color.line') })
      .onClick(() => {
        this.player.sleep(minutes)
        this.showTimer = false
      })
  }

  @Builder
  timerSheet() {
    Scroll() {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          AppIcon({ glyph: $r('sys.symbol.clock_arrow_2_circlepath'), iconSize: 20, tint: accentText(this.activePalette) })
          Text($r('app.string.sleep')).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).layoutWeight(1)
          this.circleButton($r('sys.symbol.xmark'), 19, 'timerDone', $r('app.string.close_panel'),
            () => { this.showTimer = false })
        }.width('100%').height(42).padding({ left: 4, right: 4 })
        Column({ space: 6 }) {
          if (this.player.remaining > 0) {
            Text(this.timerText()).id('timerCountdown').fontSize(44).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ink')).textAlign(TextAlign.Center)
            if (this.player.finishing) {
              Text($r('app.string.timer_finishing_hint')).fontSize(12).fontColor($r('app.color.muted'))
                .textAlign(TextAlign.Center).lineHeight(17)
            }
          } else if (this.player.finishing) {
            Text($r('app.string.timer_waiting_finish')).id('timerWaitingFinish').fontSize(36)
              .fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).textAlign(TextAlign.Center)
          } else {
            Text('00:00').id('timerZero').fontSize(44).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ink')).textAlign(TextAlign.Center)
          }
        }.width('100%').alignItems(HorizontalAlign.Center).justifyContent(FlexAlign.Center)
          .padding({ top: 12, bottom: 12 }).backgroundColor($r('app.color.plate')).borderRadius(18)
        Row({ space: 6 }) {
          ForEach([1, 5, 15], (minutes: number) => {
            this.timerPreset(minutes)
          }, (minutes: number) => minutes.toString())
        }.width('100%')
        Row({ space: 6 }) {
          ForEach([30, 60, 90], (minutes: number) => {
            this.timerPreset(minutes)
          }, (minutes: number) => minutes.toString())
        }.width('100%')
        Column({ space: 6 }) {
          Text($r('app.string.timer_custom_label')).fontSize(12).fontColor($r('app.color.muted')).width('100%')
          Row({ space: 8 }) {
            TextInput({ text: this.timerInput, placeholder: $r('app.string.timer_custom_hint') })
              .id('timerCustom').type(InputType.Number).maxLength(4).height(40).layoutWeight(1)
              .fontSize(13).fontColor($r('app.color.ink')).placeholderColor($r('app.color.muted'))
              .backgroundColor($r('app.color.plate')).borderRadius(12)
              .onChange((value: string) => { this.timerInput = value })
            Button($r('app.string.timer_start'), { type: ButtonType.Capsule }).id('timerStart')
              .height(40).fontSize(13).fontColor(onAccent(this.activePalette)).backgroundColor(accent(this.activePalette))
              .enabled(parseTimerMinutes(this.timerInput) > 0)
              .opacity(parseTimerMinutes(this.timerInput) > 0 ? 1 : 0.4)
              .onClick(() => {
                const minutes = parseTimerMinutes(this.timerInput)
                if (minutes > 0) {
                  this.player.timer(minutes * 60, this.player.finishCurrent)
                  this.timerInput = ''
                  this.showTimer = false
                }
              })
          }.width('100%')
          if (this.timerInput.length > 0 && parseTimerMinutes(this.timerInput) === 0) {
            Text($r('app.string.timer_invalid_hint')).fontSize(11).fontColor(accentText(this.activePalette)).width('100%')
          }
        }.width('100%')
        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text($r('app.string.timer_finish_label')).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
            Text($r('app.string.timer_finish_note')).fontSize(11).fontColor($r('app.color.muted')).lineHeight(16)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.player.finishCurrent }).id('timerFinish')
            .selectedColor(accent(this.activePalette))
            .onChange((isOn: boolean) => this.player.setTimerFinish(isOn))
        }.width('100%').padding(12).backgroundColor($r('app.color.plate')).borderRadius(16)
        Button($r('app.string.off'), { type: ButtonType.Capsule }).id('timerOff')
          .width('100%').height(40).fontSize(13).fontColor($r('app.color.ink')).backgroundColor(Color.Transparent)
          .border({ width: 1, color: $r('app.color.line') })
          .enabled(this.player.remaining > 0 || this.player.finishing)
          .opacity(this.player.remaining > 0 || this.player.finishing ? 1 : 0.4)
          .onClick(() => {
            this.player.sleep(0)
            this.showTimer = false
          })
      }
      .width('100%').constraintSize({ maxWidth: 560 })
      .padding({ left: 16, right: 16, top: 6, bottom: 20 })
    }
    .width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  deckBody() {
        Column({ space: 1 }) {
          Stack() {
            Slider({ value: this.dragging >= 0 ? this.dragging : this.player.position,
              min: 0, max: Math.max(1, this.player.duration), step: 1 })
              .id('progress').width('100%')
              .onTouchIntercept(() => {
                this.seekTouch = true
                return HitTestMode.Default
              })
              .trackThickness(6).trackColor('#45FFFFFF').selectedColor(Color.White).blockColor(Color.White)
              .enabled(this.player.state !== 'completed' && this.player.duration > 0)
              .accessibilityText($r('app.string.seek'))
              .onChange((value: number, mode: SliderChangeMode) => {
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.player.seek(value)
                  this.dragging = -1
                } else {
                  this.dragging = value
                }
              })
            MomentTimeline({ vm: this.player.journal, player: this.player, ticksOnly: true })
              .width('94%').hitTestBehavior(HitTestMode.None)
          }.width('100%')
          Row() {
            Text(clockText(this.dragging >= 0 ? this.dragging : this.player.position)).id('elapsed')
              .fontSize(11).fontColor('#DAFFFFFF')
            MomentTimeline({ vm: this.player.journal, player: this.player,
              glass: this.glass() }).layoutWeight(1)
            Text(clockText(this.player.duration)).fontSize(11).fontColor('#DAFFFFFF')
          }.width('100%').padding({ left: 6, right: 6 })
        }.width('100%').padding({ top: 0, bottom: 1 })

        Row({ space: this.compact ? 4 : 7 }) {
          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: this.modeGlyph(this.player.mode), iconSize: this.compact ? 19 : 21, tint: Color.White })
          }
          .id('mode').width(this.compact ? 40 : 46).height(this.compact ? 40 : 46).padding(0)
          .backgroundColor(Color.Transparent)
          .accessibilityText(this.modes[this.player.mode])
          .bindMenu(this.modeMenu())

          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: $r('sys.symbol.backward_end_fill'), iconSize: this.compact ? 22 : 25, tint: Color.White })
          }
          .id('previous').width(this.compact ? 43 : 50).height(this.compact ? 43 : 50).padding(0)
          .backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.previous')).enabled(this.canPrev())
          .opacity(this.canPrev() ? 1 : 0.4)
          .onClick(() => this.player.move(-1))

          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: this.playing() ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'),
                  iconSize: this.compact ? 25 : 29, tint: '#293956' })
          }
          .id('toggle').width(this.compact ? 58 : 72).height(this.compact ? 58 : 72).padding(0)
          .backgroundColor(Color.White)
          .accessibilityText(this.playing() ? $r('app.string.pause') :
            (this.player.state === 'completed' ? $r('app.string.again') : $r('app.string.play')))
          .shadow({ radius: 14, color: this.tint ? this.wash : '#00000018', offsetY: 5 })
          .onClick(() => this.player.toggle())

          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: $r('sys.symbol.forward_end_fill'), iconSize: this.compact ? 22 : 25, tint: Color.White })
          }
          .id('next').width(this.compact ? 43 : 50).height(this.compact ? 43 : 50).padding(0)
          .backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.next')).enabled(this.canNext())
          .opacity(this.canNext() ? 1 : 0.4)
          .onClick(() => this.player.move(1))

          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: this.player.liked ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'), iconSize: this.compact ? 19 : 21, tint: Color.White })
          }
          .id('playerLike').width(this.compact ? 40 : 46).height(this.compact ? 40 : 46).padding(0)
          .backgroundColor(Color.Transparent)
          .enabled(this.player.trackId > 0).opacity(this.player.trackId > 0 ? 1 : 0.4)
          .accessibilityText($r('app.string.player_favorite'))
          .onClick(() => this.player.heart())
        }.width('100%').justifyContent(FlexAlign.SpaceBetween)

        Row({ space: this.compact ? 5 : 8 }) {
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              AppIcon({ glyph: $r('sys.symbol.play_fill'), iconSize: 15, tint: Color.White })
              Text(this.player.speed === 1 ? $r('app.string.speed_short') : this.player.speed.toString() + '×')
                .fontSize(12).fontWeight(FontWeight.Medium).fontColor(Color.White).maxLines(1)
            }
          }
          .id('speed').height(this.compact ? 36 : 40).layoutWeight(1)
          .padding({ left: 4, right: 4 })
          .backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.playback_speed')).bindMenu(this.speedMenu())

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              AppIcon({ glyph: $r('sys.symbol.clock_arrow_2_circlepath'), iconSize: 15,
                tint: this.player.remaining > 0 ? Color.White : Color.White })
              Text(this.player.remaining > 0 ? clockText(this.player.remaining * 1000) :
                (this.player.finishing ? $r('app.string.timer_finishing') : $r('app.string.timer_short')))
                .fontSize(12).fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
          }
          .id('timer').height(this.compact ? 36 : 40).layoutWeight(1)
          .padding({ left: 4, right: 4 })
          .backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.sleep')).onClick(() => this.toggleTimer())

          if (this.landscape()) {
            Button($r('app.string.lyric_link')).id('lyricsLandscape').fontSize(12).fontColor(Color.White)
              .height(this.compact ? 36 : 40).layoutWeight(1).padding(0).backgroundColor(Color.Transparent)
              .bindMenu(this.linkMenu())
          } else {
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 4 }) {
                Image($r('app.media.ic_lyric')).width(16).height(16).fillColor(Color.White)
                  .objectFit(ImageFit.Contain).accessibilityLevel('no')
                Text($r('app.string.lyrics')).maxLines(1).fontSize(12).fontWeight(FontWeight.Medium).fontColor(Color.White)
              }
            }
            .id('lyrics').height(this.compact ? 36 : 40).layoutWeight(1)
            .padding({ left: 4, right: 4 })
            .backgroundColor(this.lyricMode() ? '#26FFFFFF' : Color.Transparent)
            .accessibilityText(this.lyricMode() ? $r('app.string.hide_lyrics') : $r('app.string.show_lyrics'))
            .onClick(() => this.toggleLyrics())
          }

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              Image($r('app.media.ic_public_more_list')).width(19).height(19)
                .fillColor(Color.White).objectFit(ImageFit.Contain).accessibilityLevel('no')
              Text($r('app.string.more_short')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(Color.White)
            }
          }
          .id('more').height(this.compact ? 36 : 40).layoutWeight(1)
          .padding({ left: 4, right: 4 })
          .backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.more_options'))
          .onClick(() => this.toggleInfo())
        }.width('100%')

        MomentNotice({ still: this.reduced || this.saving, vm: this.player.journal, player: this.player, glass: this.glass() })
  }

  @Builder
  deck() {
    Column({ space: this.compact ? 6 : 12 }) {
      this.deckBody()
    }.width('100%')
  }

  @Builder
  topBar() {
    Row() {
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.chevron_down'), iconSize: 22, tint: Color.White })
      }.id('playerBack').width(42).height(42).padding(0).backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.back')).onClick(() => this.back())
      if (this.lyricMode() && !this.landscape()) {
        Column({ space: 1 }) {
          this.marqueeTitle('lyricTitle', 15, TextAlign.Center, FontWeight.Medium)
          Text(this.player.artist || this.artist || $r('app.string.unknown_artist')).id('lyricArtist').onClick(() => this.chooseArtist())
            .fontSize(11).fontColor('#BFFFFFFF').textAlign(TextAlign.Center)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }.layoutWeight(1).alignItems(HorizontalAlign.Center).padding({ left: 6, right: 6 })
      } else {
        Text(this.originLabel()).id('playSource').fontSize(14).fontColor('#DAFFFFFF')
          .layoutWeight(1).textAlign(TextAlign.Center).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 6, right: 6 }).height(42).onClick(() => this.onOrigin())
      }
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 22, tint: Color.White })
      }.id('playerBack-queue').width(42).height(42).padding(0).backgroundColor(Color.Transparent)
        .enabled(this.player.count > 0).accessibilityText($r('app.string.queue')).onClick(() => this.openQueue())
    }.width('100%')
  }

  @Builder
  coverViewer() {
    CoverViewer({ uri: this.previewUri, closeViewer: () => { this.showCover = false },
      topInset: this.getUIContext().px2vp(this.insetTop), bottomInset: this.getUIContext().px2vp(this.insetBottom),
      leftInset: this.getUIContext().px2vp(this.insetLeft), rightInset: this.getUIContext().px2vp(this.insetRight) })
  }

  @Builder
  coverBlock() {
    Stack() {
      Stack() {
        Artwork({ uri: this.player.uri, side: this.artSide(), corner: 10,
          onColors: (uri: string, colors: string[]) => {
            if (uri === this.player.uri) { this.colors = colors; this.colorUri = uri }
          },
          tint: (this.tint || !this.coverArtBackground) && !this.saving, wash: $wash, artist: $artist })
      }
      .geometryTransition(this.side || this.saving || this.reduced ? '' : 'nowCover')
      .id('coverSwipe').translate({ x: this.slide })
      .parallelGesture(LongPressGesture({ repeat: false }).onAction(() => {
        this.previewUri = this.player.uri
        this.showCover = true
      }))
      .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 18 })
        .onActionUpdate((event: GestureEvent) => { this.slide = event.offsetX * 0.65 })
        .onActionCancel(() => { this.slide = 0 })
        .onActionEnd((event: GestureEvent) => {
          if (Math.abs(event.offsetX) > Math.max(60, Math.abs(event.offsetY) * 1.5)) {
            this.player.move(event.offsetX < 0 ? 1 : -1)
          }
          this.getUIContext().animateTo({ duration: this.reduced ? 0 : 200 }, () => { this.slide = 0 })
        }))
      .borderRadius(10)
      .scale({ x: this.playing() ? 1 : 0.94, y: this.playing() ? 1 : 0.94 })
      .animation({ duration: this.reduced || this.saving ? 0 : 320, curve: Curve.EaseOut })
      .shadow({ radius: 22, color: '#5509152A', offsetY: 9 })
    }
    // Explicit height keeps toggling background effects from reflowing the cover and controls.
    .width('100%').height(this.artSide() + (this.compact ? 2 : 4))
    .alignContent(Alignment.Center).padding({ top: 1, bottom: this.compact ? 1 : 3 })
  }

  @Builder
  marqueeTitle(testId: string, size: number, align: TextAlign, weight: FontWeight) {
    Text(this.player.title || $r('app.string.empty')).id(testId)
      .geometryTransition(this.side || this.saving || this.reduced || testId !== 'title' ? '' : 'nowTitle')
      .fontSize(size).fontWeight(weight).fontColor(Color.White)
      .textAlign(align).maxLines(1).width('100%')
      .textOverflow({ overflow: TextOverflow.MARQUEE })
      .marqueeOptions({ start: true, step: 2, loop: -1, fromStart: true, delay: 900 })
      .bindContextMenu(this.showCopyMenu, this.copyMenu(), {
        onDisappear: () => { this.showCopyMenu = false }
      })
      .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => {
        this.showCopyMenu = this.player.title.trim().length > 0 || this.player.artist.trim().length > 0 ||
          this.player.album.trim().length > 0
      }))
  }

  @Builder
  copyMenu() {
    Menu() {
      if (this.player.title.trim().length > 0) {
        MenuItem({ content: $r('app.string.copy_title') }).id('copyTitle')
          .onClick(() => { this.copyValue(this.player.title) })
      }
      if (this.player.artist.trim().length > 0) {
        MenuItem({ content: $r('app.string.copy_artist') }).id('copyArtist')
          .onClick(() => { this.copyValue(this.player.artist) })
      }
      if (this.player.album.trim().length > 0) {
        MenuItem({ content: $r('app.string.copy_album') }).id('copyAlbum')
          .onClick(() => { this.copyValue(this.player.album) })
      }
    }
  }

  @Builder
  titleBlock() {
    Column({ space: 4 }) {
      this.marqueeTitle('title', this.compact ? 19 : 24, this.landscape() ? TextAlign.Center : TextAlign.Start, FontWeight.Bold)
      Text(this.player.artist || this.artist || $r('app.string.unknown_artist')).id('artist')
        .geometryTransition(this.side || this.saving || this.reduced ? '' : 'nowArtist').onClick(() => this.chooseArtist())
        .fontSize(this.compact ? 12 : 14).fontColor('#DAFFFFFF').textAlign(TextAlign.Center)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.player.state === 'error' || this.player.limited) {
        Text(this.player.state === 'error' ? $r('app.string.retry') : $r('app.string.limited'))
          .fontSize(11).fontColor(Color.White).textAlign(TextAlign.Start).maxLines(2)
      }
    }.width('100%').alignItems(this.landscape() ? HorizontalAlign.Center : HorizontalAlign.Start).padding({ left: 6, right: 6, top: 6 })
  }

  @Builder
  lyricLine(line: LyricLine, index: number) {
    Row({ space: 6 }) {
      Column({ space: 3 }) {
        Text() {
          if (line.words.length && this.activeIndex === index) {
            ForEach(line.words, (word: LyricLine, wordIndex: number) => {
              Span(word.text).fontColor(this.wordColor(word, wordIndex, line))
            }, (word: LyricLine, wordIndex: number) => wordIndex.toString() + ':' + word.time.toString() + ':' +
              this.wordProgress(word, wordIndex, line).toString())
          } else {
            Span(line.text)
          }
        }.fontSize(this.activeIndex === index ? this.lyricFontSize(true) : this.lyricFontSize(false))
          .fontWeight(this.activeIndex === index ? FontWeight.Bold : FontWeight.Regular)
          .fontColor(this.activeIndex === index ? Color.White : (index < this.activeIndex ? '#80FFFFFF' : '#C7FFFFFF'))
          .textAlign(this.lyricLeft ? TextAlign.Start : TextAlign.Center)
          .width('100%').maxLines(4)
          .lineHeight(this.activeIndex === index ? this.lyricFontSize(true) + 9 : this.lyricFontSize(false) + 8)
        if (line.romanization) {
          Text(line.romanization).fontSize(Math.max(11, this.lyricFontSize(false) - 3)).fontColor('#BFFFFFFF')
            .textAlign(this.lyricLeft ? TextAlign.Start : TextAlign.Center).width('100%').maxLines(2).lineHeight(18)
        }
        if (line.translation && this.showTranslation) {
          Text(line.translation).fontSize(Math.max(11, this.lyricFontSize(false) - 2))
            .fontColor(this.activeIndex === index ? '#E6FFFFFF' : '#99FFFFFF')
            .textAlign(this.lyricLeft ? TextAlign.Start : TextAlign.Center).width('100%').maxLines(3).lineHeight(20)
        }
      }
      .layoutWeight(1).alignItems(this.lyricLeft ? HorizontalAlign.Start : HorizontalAlign.Center)
      if (this.manualLyric) {
        Text(lineTimestamp(line.time)).id('lyricTime-' + index).fontSize(10)
          .fontColor(this.lyricFocus === index ? Color.White : '#80FFFFFF')
          .fontWeight(this.lyricFocus === index ? FontWeight.Bold : FontWeight.Regular)
          .textAlign(TextAlign.End).width(58).maxLines(1)
      }
    }
    .width('100%').alignItems(VerticalAlign.Center)
    .padding({ left: this.lyricLeft ? 14 : 10, right: 8, top: 8, bottom: 8 }).borderRadius(14)
    .backgroundColor(this.manualLyric && this.lyricFocus === index ? '#26FFFFFF' : Color.Transparent)
    .border({ width: this.manualLyric && this.lyricFocus === index ? 1.2 : 0, color: '#99FFFFFF' })
    .scale({
      x: !this.manualLyric && this.activeIndex === index ? 1.025 : 1,
      y: !this.manualLyric && this.activeIndex === index ? 1.025 : 1
    })
    .animation({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut })
    .gesture(LongPressGesture().onAction(() => {
      this.player.journal.mark(this.player, true, Math.max(0, line.time - this.player.offset))
    }))
    .onClick(() => {
      this.clearLyricIdle()
      this.manualLyric = false
      this.lyricFocus = -1
      this.lastActive = index
      this.activeIndex = index
      this.markAutoScroll()
      try {
        this.lyricScroller.scrollToIndex(index, !this.reduced && !this.saving, ScrollAlign.CENTER)
      } catch {
        // The list can still be measuring during a fast source switch.
      }
      this.player.seek(Math.max(0, line.time - this.player.offset))
    })
  }

  @Builder
  lyricStage() {
    Stack() {
      if (this.player.lines.length === 0) {
        Column({ space: 10 }) {
          AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 30, tint: '#BFFFFFFF' })
          Text(this.player.lyricError ? $r('app.string.bad_lrc') : $r('app.string.no_lrc')).fontSize(13)
            .fontColor(this.player.lyricError ? '#FFFFC2CF' : '#C7FFFFFF')
            .textAlign(TextAlign.Center).lineHeight(20).maxLines(4)
          Button($r('app.string.load_lrc'), { type: ButtonType.Capsule }).id('loadLrc')
            .height(34).fontSize(12).fontColor(Color.White).backgroundColor('#26FFFFFF')
            .border({ width: 1, color: '#38FFFFFF' })
            .onClick(() => this.player.read(true))
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding(16)
      } else {
        List({ scroller: this.lyricScroller, space: 2 }) {
          ForEach(this.player.lines, (line: LyricLine, index: number) => {
            ListItem() {
              this.lyricLine(line, index)
            }.onSizeChange((_old: SizeOptions, size: SizeOptions) => {
              if (index === 0) { this.firstLineHeight = Number(size.height) }
              if (index === this.player.lines.length - 1) { this.lastLineHeight = Number(size.height) }
            })
          }, (line: LyricLine, index: number) => index.toString() + ':' + line.time.toString())
        }
        .width('100%').height('100%').scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .padding({ left: 2, right: 2 })
        .onSizeChange((_old: SizeOptions, size: SizeOptions) => { this.lyricHeight = Number(size.height) })
        // Scrollable margins let both end rows reach the guide without adding fake lyric indices.
        .contentStartOffset(Math.max(0, (this.lyricHeight - this.firstLineHeight) / 2))
        .contentEndOffset(Math.max(0, (this.lyricHeight - this.lastLineHeight) / 2))
        .fadingEdge(true)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.lyricTouching = true
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.lyricTouching = false
          }
        })
        .onScrollStart(() => { this.beginManualScroll() })
        .onScrollIndex((_start: number, _end: number, center: number) => { this.updateLyricFocus(center) })
        if (this.manualLyric) {
          Row()
          .id('lyricCenterLine').width('100%').height(1).backgroundColor('#B3FFFFFF')
          .opacity(0.85).zIndex(2).hitTestBehavior(HitTestMode.None)
        }
      }
    }.width('100%').layoutWeight(1).clip(true)
  }

  @Builder
  offsetMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.offset_earlier_half') }).onClick(() => this.player.adjust(500))
      MenuItem({ content: $r('app.string.offset_later_half') }).onClick(() => this.player.adjust(-500))
      MenuItem({ content: $r('app.string.lyric_offset_reset') })
        .enabled(this.player.offset !== 0)
        .onClick(() => this.player.adjust(-this.player.offset))
    }
  }

  @Builder
  fontMenu() {
    Menu() {
      ForEach([0, 1, 2, 3, 4], (level: number) => {
        MenuItem({ content: this.lyricFontResource(level) }).id('lyricFont-' + level)
          .selected(this.lyricSize === level)
          .onClick(() => { this.lyricSize = level })
      }, (level: number) => level.toString())
    }
  }

  @Builder
  linkMenu() {
    Menu() {
      MenuItem({ content: this.lyricSourceLabel() }).id('lyricSourceLabel')
        .enabled(false)
      MenuItem({ content: $r('app.string.change_lrc') }).onClick(() => { this.player.read(true) })
      if (this.player.hasEmbeddedLyric && this.player.lyricSource !== 'embedded') {
        MenuItem({ content: $r('app.string.relink_embedded') })
          .id('relinkEmbeddedLyric')
          .onClick(() => { this.player.relinkEmbeddedLyric() })
      }
      MenuItem({ content: $r('app.string.unlink_lrc') })
        .enabled(this.player.lyricSource === 'external' && this.player.lines.length > 0)
        .onClick(() => { this.player.detachLyric() })
    }
  }

  @Builder
  lyricTools() {
    Row({ space: 6 }) {
      if (this.player.offset !== 0) {
        Text($r('app.string.offset', this.player.offset)).fontSize(10).fontColor('#BFFFFFFF')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 98 })
      }
      Blank()
      Button({ type: ButtonType.Circle }) {
        Image($r('app.media.arrow_up_down')).width(19).height(19).fillColor(Color.White)
          .objectFit(ImageFit.Contain).opacity(this.player.offset !== 0 ? 1 : 0.7)
      }.id('lyricOffset').width(36).height(36).padding(0).backgroundColor('#26FFFFFF')
        .border({ width: 1, color: this.player.offset !== 0 ? '#66FFFFFF' : '#38FFFFFF' })
        .accessibilityText($r('app.string.lyric_offset'))
        .bindMenu(this.offsetMenu())
      Button({ type: ButtonType.Circle }) {
        Image(this.lyricLeft ? $r('app.media.ic_lyric_align_left') : $r('app.media.ic_lyric_align_center'))
          .width(19).height(19).fillColor(Color.White).objectFit(ImageFit.Contain)
      }.id('lyricAlign').width(36).height(36).padding(0).backgroundColor('#26FFFFFF')
        .border({ width: 1, color: '#38FFFFFF' })
        .accessibilityText($r('app.string.lyric_align_hint'))
        .onClick(() => { this.lyricLeft = !this.lyricLeft })
      Button({ type: ButtonType.Circle }) {
        Image($r('app.media.ic_lyric_link')).width(19).height(19).fillColor(Color.White)
          .objectFit(ImageFit.Contain)
      }.id('lyricLink').width(36).height(36).padding(0).backgroundColor('#26FFFFFF')
        .border({ width: 1, color: '#38FFFFFF' })
        .accessibilityText($r('app.string.lyric_link'))
        .bindMenu(this.linkMenu())
      if (this.hasTranslation()) {
        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.ic_lyric_translate_bilingual')).width(19).height(19).fillColor(Color.White)
            .objectFit(ImageFit.Contain).opacity(this.showTranslation ? 1 : 0.5)
        }.id('lyricTranslate').width(36).height(36).padding(0).backgroundColor('#26FFFFFF')
          .border({ width: 1, color: this.showTranslation ? '#66FFFFFF' : '#38FFFFFF' })
          .accessibilityText(this.showTranslation ? $r('app.string.lyric_translation_hide') : $r('app.string.lyric_translation_show'))
          .onClick(() => { this.showTranslation = !this.showTranslation })
      }
      Button({ type: ButtonType.Circle }) {
        Image($r('app.media.ic_lyric_font')).width(20).height(20).fillColor(Color.White)
          .objectFit(ImageFit.Contain)
      }.id('lyricFont').width(36).height(36).padding(0).backgroundColor('#26FFFFFF')
        .border({ width: 1, color: '#38FFFFFF' })
        .accessibilityText(this.lyricFontLabel())
        .bindMenu(this.fontMenu())
    }.width('100%').height(38)
  }

  @Builder
  horizontalPlayer() {
    Row({ space: 16 }) {
      Column({ space: 6 }) {
        this.topBar()
        Blank()
        this.coverBlock()
        this.titleBlock()
        Blank()
      }.width('38%').height('100%')
      Column({ space: 4 }) {
        this.lyricStage()
        this.deck()
      }.layoutWeight(1).height('100%')
    }.id('landscapePlayer').width('100%').height('100%')
      .padding({ left: this.safe(this.insetLeft) + 16, right: this.safe(this.insetRight) + 16,
        top: this.safe(this.insetTop) + 6, bottom: this.safe(this.insetBottom) + 6 })
  }

  @Builder
  playerBody() {
    if (this.landscape()) {
      this.horizontalPlayer()
    } else {
    Column() {
      Row() { this.topBar() }.id('playerHeader')
        .parallelGesture(PanGesture({ direction: PanDirection.Vertical, distance: 20 })
          .onActionEnd((event: GestureEvent) => {
            if (event.offsetY > Math.max(72, Math.abs(event.offsetX) * 1.6)) { this.back() }
          }))
      if (this.lyricMode()) {
        Column({ space: this.compact ? 5 : 9 }) {
          if (this.heightVp >= 430) {
          Column() { this.deck() }
            .onTouchIntercept(() => {
              this.seekTouch = false
              return HitTestMode.Default
            })
            .parallelGesture(PanGesture({ direction: PanDirection.Vertical, distance: 22 })
              .onActionEnd((event: GestureEvent) => {
                if (this.seekTouch) { return }
                if (this.lyricMode() && event.offsetY > Math.max(80, Math.abs(event.offsetX) * 1.6)) {
                  this.toggleLyrics()
                }
              }))
          }
          this.lyricStage()
          this.lyricTools()
        }.width('100%').layoutWeight(1).padding({ top: this.compact ? 5 : 9 })
      } else {
        Scroll() {
          Column({ space: this.compact ? 7 : (this.split ? 10 : 13) }) {
            if (this.player.uri) {
              if (this.heightVp < 430) {
                Row({ space: 10 }) {
                  Column() { this.coverBlock() }.width(74)
                  Column() { this.titleBlock() }.layoutWeight(1)
                }.width('100%')
              } else {
                this.coverBlock()
                this.titleBlock()
              }
              this.deck()
            }
          }.width('100%').constraintSize({ maxWidth: 560 }).padding({ top: this.compact ? 7 : (this.split ? 10 : 13) })
        }
        .onTouchIntercept(() => {
          this.seekTouch = false
          return HitTestMode.Default
        })
        .parallelGesture(PanGesture({ direction: PanDirection.Vertical, distance: 22 })
          .onActionEnd((event: GestureEvent) => {
            if (this.seekTouch) { return }
            if (Math.abs(event.offsetY) < Math.max(86, Math.abs(event.offsetX) * 1.6)) { return }
            if (event.offsetY < 0) { this.toggleLyrics() } else { this.back() }
          }))
        .width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%').height('100%').constraintSize({ maxWidth: this.lyricMode() ? 720 : 10000 })
    .padding({
      left: this.compact ? 12 : 18, right: this.compact ? 12 : 18,
      top: this.safe(this.insetTop) + (this.compact ? 4 : (this.side ? 10 : (this.lyricMode() ? 12 : 14))),
      bottom: this.safe(this.insetBottom) + (this.lyricMode() ? (this.compact ? 4 : 8) : (this.compact ? 6 : 16))
    })
    }
  }

  build() {
    Stack() {
      Stack() {
        PlayerBackdrop({ uri: this.player.uri, coverArt: this.coverArtBackground, wash: this.wash,
          colors: this.colorUri === this.player.uri ? this.colors : [],
          palette: this.player.palette,
          flow: this.flow && !this.coverArtBackground && !this.reduced && !this.saving,
          softness: this.artBlur })
        if (!this.player.uri) {
          this.idleState()
        } else {
          Column() {
            this.playerBody()
          }.bindSheet(this.showArtists, this.artistSheet(), this.artistSheetOptions()).width('100%').height('100%')
            .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#00000000', 0.6], ['#52000000', 1]] })
        }
      }
      .width('100%').height('100%')
      // A component supports one bindSheet at a time. Anchor the timer sheet on the
      // inner surface and keep the more sheet on the outer root so both can open.
      .bindSheet(this.showTimer, this.timerSheet(), this.timerSheetOptions())
    }
    .width('100%').height('100%').backgroundColor('#101827')
    .bindContentCover($$this.showCover, this.coverViewer())
    .bindSheet(this.showInfo, this.moreSheet(), this.moreSheetOptions())
    .onAppear(() => {
      if (this.player.uri) {
        this.player.read(false, true)
      }
    })
  }
}
