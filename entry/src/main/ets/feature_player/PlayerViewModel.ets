import { JournalRepository } from '../feature_journal/JournalRepository'
import { JournalViewModel } from '../feature_journal/JournalViewModel'
import { PlayOriginInfo } from '../playback_service/Origin'
import { Rows } from '../common/Rows'
import { Filter } from '../database/Schema'
import { LyricsInfo, LyricsStore } from '../lyrics/LyricsStore'
import { activeLine, LyricLine } from '../lyrics/Lrc'
import { Edit, Mode, QueueRow } from '../playback_service/Policy'
import { Playback, Snapshot } from '../playback_service/Playback'
import { inspectTrack, TrackDetails } from './TrackDetails'

@Observed
export class PlayerViewModel extends Snapshot {
  libraryOpen: boolean = false
  panel: string = ''
  queuePage: number = 1
  rows: QueueRow[] = []
  source: Rows<LyricLine> = new Rows<LyricLine>()
  lines: LyricLine[] = []
  offset: number = 0
  active: number = -1
  lyricError: boolean = false
  lyricSource: string = 'none'
  lyricFormat: string = 'none'
  hasEmbeddedLyric: boolean = false
  details: TrackDetails = new TrackDetails()
  detailsLoading: boolean = false
  private movingQueue: boolean = false
  private request: number = 0
  private closeToken: number = 0
  private detailRequest: number = 0
  private lyrics: LyricsStore
  private service: Playback
  private unsubscribe?: () => void

  journal: JournalViewModel

  constructor(service: Playback, lyrics: LyricsStore, repo: JournalRepository) {
    super()
    this.journal = new JournalViewModel(repo, service)
    this.lyrics = lyrics
    this.service = service
  }

  attach(): void {
    this.detach()
    this.unsubscribe = this.service.observe((state: Snapshot) => {
      this.journal.observe(state)
      const prepared = this.state === 'loading' && (state.state === 'playing' || state.state === 'paused')
      const changed = this.uri !== state.uri
      const updated = this.revision !== state.revision
      this.outputDevice = state.outputDevice
      this.uri = state.uri
      this.entry = state.entry
      this.trackId = state.trackId
      this.liked = state.liked
      this.autoStart = state.autoStart
      this.preload = state.preload
      this.fade = state.fade
      this.fadeSeconds = state.fadeSeconds
      this.transportFade = state.transportFade
      this.fading = state.fading
      this.palette = state.palette
      this.mode = state.mode
      this.speed = state.speed
      this.remaining = state.remaining
      this.editFailed = state.editFailed
      this.revision = state.revision
      this.artist = state.artist
      this.album = state.album
      this.title = state.title
      this.state = state.state
      this.position = state.position
      this.duration = state.duration
      this.index = state.index
      this.count = state.count
      this.saved = state.saved
      this.limited = state.limited
      this.canRestore = state.canRestore
      this.canResume = state.canResume
      this.finishCurrent = state.finishCurrent
      this.finishing = state.finishing
      this.eqPreset = state.eqPreset
      this.eqBands = state.eqBands.slice()
      this.gainDb = state.gainDb
      this.gainLimited = state.gainLimited
      this.originKind = state.originKind
      this.originName = state.originName
      this.originList = state.originList
      this.originAlbum = state.originAlbum
      this.originFolder = state.originFolder
      if (!this.uri && state.state === 'idle' && this.panel === 'queue') {
        this.closePanel()
      }
      if (changed) {
        this.detailRequest++
        this.details = new TrackDetails()
        this.detailsLoading = false
        this.lines = []
        this.source.replace([])
        this.active = -1
        this.offset = 0
        this.lyricError = false
        this.lyricSource = 'none'
        this.lyricFormat = 'none'
        this.hasEmbeddedLyric = false
        if (this.panel !== 'queue' && this.uri) {
          this.read(false, true)
        }
      }
      if (prepared || (changed && (state.state === 'paused' || state.state === 'playing'))) { this.inspect() }
      if (updated && !this.movingQueue && this.panel === 'queue') {
        this.showQueue(this.queuePage)
      }
      if (this.panel !== 'queue') {
        this.active = activeLine(this.lines, this.position + this.offset)
      }
    })
  }

  detach(): void {
    this.unsubscribe?.()
    this.unsubscribe = undefined
  }

  shuffled: boolean = false

  async allQueueRows(): Promise<QueueRow[]> {
    const rows: QueueRow[] = []
    const shuffled = this.shuffled && this.mode === Mode.Shuffle
    const count = this.count
    for (let page = 1; page <= Math.ceil(count / 40); page++) {
      const items = await this.service.entries(page, shuffled)
      for (const item of items) { rows.push(item) }
    }
    if (rows.length !== count || this.count !== count) { throw new Error('Queue changed') }
    return rows
  }

  async showQueue(page: number): Promise<void> {
    this.closeToken++
    this.panel = 'queue'
    this.queuePage = Math.max(1, Math.min(page, Math.ceil(this.count / 40)))
    const request = ++this.request
    try {
      const rows = await this.service.entries(this.queuePage, this.shuffled && this.mode === Mode.Shuffle)
      if (request === this.request) {
        if (rows.length !== this.rows.length || rows.some((row: QueueRow, i: number) => {
          const old = this.rows[i]
          return row.id !== old.id || row.position !== old.position || row.trackId !== old.trackId ||
            row.title !== old.title || row.nextQueued !== old.nextQueued
        })) {
          this.rows = rows
        }
      }
    } catch {
      this.editFailed = true
    }
  }

  closePanel(): void {
    const fromQueue = this.panel === 'queue'
    this.panel = ''
    const token = ++this.closeToken
    if (fromQueue && this.uri) {
      // Let the sheet finish dismissing before restoring lyric state; otherwise a
      // mask tap can briefly present the sheet again in the same frame.
      setTimeout(() => {
        if (token === this.closeToken && this.panel === '' && this.uri) {
          this.read(false, true)
        }
      }, 260)
    }
  }

  // Sheet dismissal can be requested by both onWillDismiss and onDisappear for one tap.
  // Keep it idempotent so the delayed lyric restore is not cancelled by the second callback.
  dismissQueue(): void {
    if (this.panel === 'queue') {
      this.closePanel()
    }
  }

  async read(choose: boolean, preview: boolean = false): Promise<void> {
    if (!preview) {
      this.panel = 'lyrics'
    }
    this.lyricError = false
    const uri = this.uri
    const request = ++this.request
    try {
      const info = new LyricsInfo()
      let lines: LyricLine[] | undefined
      if (choose) {
        const picked = await this.lyrics.choose(uri)
        if (!picked) {
          return
        }
        info.lines = picked.lines
        info.source = picked.source
        info.embedded = picked.embedded
        info.format = picked.format
        lines = picked.lines
      } else {
        const resolved = await this.lyrics.loadInfo(uri)
        info.lines = resolved.lines
        info.source = resolved.source
        info.embedded = resolved.embedded
        info.format = resolved.format
        lines = resolved.lines
      }
      const offset = await this.lyrics.offset(uri)
      if (this.uri === uri && request === this.request && lines) {
        this.offset = offset
        this.lines = lines
        this.source.replace(lines)
        this.active = activeLine(lines, this.position + offset)
        this.lyricSource = info.source
        this.lyricFormat = info.format
        this.hasEmbeddedLyric = info.embedded
        if (choose) {
          this.service.refreshLyrics()
        }
      }
    } catch {
      if (request === this.request) {
        this.lyricError = true
      }
    }
  }

  async adjust(delta: number): Promise<void> {
    this.offset = Math.min(60000, Math.max(-60000, this.offset + delta))
    this.active = activeLine(this.lines, this.position + this.offset)
    try {
      await this.lyrics.adjust(this.uri, this.offset)
      this.service.refreshLyrics()
    } catch {
      this.lyricError = true
    }
  }

  // Removes the current lyric association (manual or automatic) without touching
  // the user's audio file, then clears the on-page lyric list.
  async detachLyric(): Promise<void> {
    const uri = this.uri
    if (!uri) {
      return
    }
    const request = ++this.request
    try {
      await this.lyrics.detach(uri)
      const info = await this.lyrics.loadInfo(uri)
      if (this.uri === uri && request === this.request) {
        this.offset = 0
        this.lyricError = false
        this.lines = []
        this.source.replace([])
        this.active = -1
        this.lyricSource = info.source
        this.lyricFormat = info.format
        this.hasEmbeddedLyric = info.embedded
        this.service.refreshLyrics()
      }
    } catch {
      if (request === this.request) {
        this.lyricError = true
      }
    }
  }

  async relinkEmbeddedLyric(): Promise<void> {
    const uri = this.uri
    if (!uri) {
      return
    }
    const request = ++this.request
    try {
      const linked = await this.lyrics.relinkEmbedded(uri)
      const lines = linked.lines
      const offset = await this.lyrics.offset(uri)
      if (this.uri === uri && request === this.request && lines.length) {
        this.offset = offset
        this.lyricError = false
        this.lines = lines
        this.source.replace(lines)
        this.active = activeLine(lines, this.position + offset)
        this.lyricSource = linked.source
        this.lyricFormat = linked.format
        this.hasEmbeddedLyric = linked.embedded
        this.service.refreshLyrics()
      }
    } catch {
      if (request === this.request) {
        this.lyricError = true
      }
    }
  }

  changeMode(mode: Mode): Promise<void> { return this.service.changeMode(mode) }
  changeSpeed(speed: number): void { this.service.changeSpeed(speed) }
  sleep(minutes: number): void { this.service.sleep(minutes) }
  timer(seconds: number, finishCurrent: boolean): void { this.service.timer(seconds, finishCurrent) }
  setTimerFinish(finishCurrent: boolean): void { this.service.setTimerFinish(finishCurrent) }
  setGain(value: number): void { this.service.setGain(value) }
  setEqualizerPreset(preset: number): void { this.service.setEqualizerPreset(preset) }
  setEqBand(index: number, value: number): void { this.service.setEqBand(index, value) }
  resetEqualizer(): void { this.service.resetEqualizer() }
  jump(row: QueueRow): Promise<void> { return this.service.jump(row) }
  edit(action: Edit, target: number, rest: number[] = [], origin: PlayOriginInfo = new PlayOriginInfo()): Promise<void> { return this.service.edit(action, target, rest, origin) }

  async queueShuffle(): Promise<void> {
    await this.service.queueShuffle()
    await this.showQueue(1)
  }

  async queueMove(entry: number, position: number): Promise<void> {
    this.request++
    this.movingQueue = true
    try {
      await this.service.queueMove(entry, position)
    } catch {
      this.editFailed = true
    } finally {
      this.movingQueue = false
    }
    if (this.panel === 'queue') { await this.showQueue(this.queuePage) }
  }

  async queueRemove(entries: number[]): Promise<void> {
    await this.service.queueRemove(entries)
    await this.showQueue(this.queuePage)
  }

  async clearQueue(): Promise<void> {
    await this.service.clearQueue()
    this.rows = []
    this.queuePage = 1
  }

  play(id: number, filter: Filter, originKind: number = 0, originName: string = ''): void {
    this.panel = ''
    this.libraryOpen = false
    this.service.start(id, filter, originKind, originName)
  }

  choose(): void { this.service.choose() }
  restore(): void { this.service.restore() }
  resume(): void { this.service.resume() }
  toggle(): void { this.service.control(this.state !== 'playing') }
  move(delta: number): void { this.service.move(delta) }
  seek(ms: number): void { this.service.seek(ms) }

  heart(): void { this.service.heart(this.trackId) }
  option(key: string, value: number): void { this.service.option(key, value) }
  totals(id: number = this.trackId): Promise<number[]> { return this.service.totals(id) }

  inspect(): void {
    const uri = this.uri
    const request = ++this.detailRequest
    this.details = new TrackDetails()
    if (!uri) {
      this.detailsLoading = false
      return
    }
    this.detailsLoading = true
    const title = this.title
    const artist = this.artist
    const duration = this.duration
    this.service.detail((codec) => {
      if (request !== this.detailRequest || this.uri !== uri) {
        return
      }
      inspectTrack(uri, title, artist, duration, codec).then((info: TrackDetails) => {
        if (request === this.detailRequest && this.uri === uri) {
          this.details = info
          this.detailsLoading = false
        }
      }).catch(() => {
        if (request === this.detailRequest) {
          this.detailsLoading = false
        }
      })
    })
  }
}
