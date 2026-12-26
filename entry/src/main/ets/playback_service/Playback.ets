import { fileIo } from '@kit.CoreFileKit'
import { momentOffset } from './Policy'
import { PlayOriginInfo } from './Origin'
import { Settings } from '../settings/Settings'
import { Filter } from '../database/Schema'
import { fadeVolume, Edit, Mode, nextMode, nextPosition, QueueRow, secondsLeft, TIMER_MAX_SECONDS } from './Policy'
import { BusinessError } from '@kit.BasicServicesKit'
import { common } from '@kit.AbilityKit'
import { media } from '@kit.MediaKit'
import { CodecInfo, Engine, IAudioEngine } from '../audio_engine/Engine'
import { IMediaSource } from '../music_library/LocalFile'
import { IPlaybackQueue } from '../music_library/Repository'
import { filename, QueueItem, resumeAt } from '../music_library/Models'
import { SystemPlayback } from '../media_session/SystemPlayback'
import { LyricsStore } from '../lyrics/LyricsStore'
import { activeLine, lrcText, LyricLine } from '../lyrics/Lrc'
import { clampBand, clampGain, effectiveGainDb, EQ_BANDS_HZ, EQ_CUSTOM, EQ_PRESET_COUNT,
  parseTuning, presetBands, serializeTuning, TuningState } from '../audio_engine/Tuning'

export class Snapshot {
  outputDevice: string = ''
  artist: string = ''
  album: string = ''
  uri: string = ''
  entry: number = 0
  liked: boolean = false
  autoStart: boolean = false
  preload: boolean = false
  fade: boolean = false
  fadeSeconds: number = 1
  transportFade: boolean = false
  fading: boolean = false
  palette: number = 0
  trackId: number = 0
  mode: Mode = Mode.Sequence
  remaining: number = 0
  revision: number = 0
  editFailed: boolean = false
  index: number = 0
  count: number = 0
  canResume: boolean = false
  title: string = ''
  state: string = 'idle'
  position: number = 0
  duration: number = 0
  saved: boolean = false
  limited: boolean = false
  canRestore: boolean = false
  speed: number = 1
  finishCurrent: boolean = false
  finishing: boolean = false
  eqPreset: number = 0
  eqBands: number[] = [0, 0, 0, 0, 0]
  gainDb: number = 0
  gainLimited: boolean = false
  originKind: number = 0
  originName: string = ''
  originList: number = 0
  originAlbum: number = 0
  originFolder: string = ''
}

export class Playback {
  private data: Snapshot = new Snapshot()
  private listeners: Set<(value: Snapshot) => void> = new Set()
  private playlist: IPlaybackQueue
  private settings: Settings
  private deadline: number = 0
  private timerId: number = -1
  private current?: QueueItem
  private lastSave: number = 0
  private engine?: IAudioEngine
  private queue: Promise<void> = Promise.resolve()
  private system: SystemPlayback
  private source: IMediaSource
  private disposed: boolean = false
  private picking: boolean = false
  private lyrics?: LyricsStore
  private lyricLines: LyricLine[] = []
  private lyricOffset: number = 0
  private lyricIndex: number = -2
  private lyricTicket: number = 0
  private finishOnExpiry: boolean = false
  private waitingFinish: boolean = false
  private tuning: TuningState = new TuningState()

  constructor(context: common.UIAbilityContext, source: IMediaSource, playlist: IPlaybackQueue, settings: Settings,
    lyrics?: LyricsStore) {
    this.settings = settings
    this.system = new SystemPlayback(context)
    this.system.outputChanged = () => { this.run(async () => { this.emit() }) }
    this.system.cycleMode = () => this.changeMode()
    this.system.heartChanged = id => this.heart(Number(id))
    this.source = source
    this.playlist = playlist
    this.lyrics = lyrics
    this.run(async () => {
      try {
        this.data.autoStart = await settings.option('autoStart') === 1
        this.data.preload = await settings.option('preload') === 1
        this.data.fade = await settings.option('fade') === 1
        this.data.fadeSeconds = Math.min(15, Math.max(1, Math.round(await settings.option('fadeSeconds'))))
        this.data.transportFade = await settings.option('transportFade') === 1
        this.data.palette = await settings.option('palette')
        this.data.mode = await settings.mode()
        this.data.speed = await settings.speed()
        this.data.canRestore = (await this.source.last()).length > 0
      } catch {
        this.data.canRestore = false
      }
      try {
        this.data.canResume = (await this.playlist.last()) !== undefined
      } catch {
        this.data.canResume = false
      }
      try {
        this.tuning = parseTuning(await settings.tuning())
        this.copyTuning()
      } catch {
        // Missing or unreadable preferences fall back to flat tuning.
      }
      this.emit()
      if (this.data.canResume) { await this.restoreQueue() }
    })
  }

  private copyTuning(): void {
    this.data.eqPreset = this.tuning.preset
    this.data.eqBands = this.tuning.bands.slice()
    this.data.gainDb = this.tuning.gainDb
  }

  private async applyTuning(expected?: IAudioEngine): Promise<void> {
    const engine = expected ?? this.engine
    if (!engine || !engine.setGain) {
      return
    }
    try {
      await engine.setGain(effectiveGainDb(this.tuning.gainDb, this.tuning.bands))
      if (this.data.gainLimited) {
        this.data.gainLimited = false
        this.emit()
      }
    } catch {
      if (!this.data.gainLimited) {
        this.data.gainLimited = true
        this.emit()
      }
    }
  }

  private async saveTuning(): Promise<void> {
    try {
      await this.settings.saveTuning(serializeTuning(this.tuning))
    } catch {
      this.data.limited = true
      this.emit()
    }
  }

  observe(callback: (value: Snapshot) => void): () => void {
    this.listeners.add(callback)
    callback(this.data)
    return () => { this.listeners.delete(callback) }
  }

  private emit(): void {
    this.data.outputDevice = this.system.outputName()
    this.listeners.forEach(listener => listener(this.data))
  }

  private async checkpoint(): Promise<void> {
    if (this.current && this.data.duration > 0) {
      this.lastSave = Date.now()
      try {
        await this.playlist.save(this.current.id, this.data.state === 'completed' ? 0 : this.data.position,
          this.data.originKind, this.data.originName)
      } catch {
        this.data.limited = true
      }
    }
  }

  private pausedStart: boolean = false
  private counted: boolean = false
  onHeart: () => void = () => {}

  private async restoreQueue(): Promise<void> {
    const item = await this.playlist.last()
    if (item) { await this.load(item.uri, false, item, !this.data.autoStart) }
  }

  async totals(id: number): Promise<number[]> {
    return await this.playlist.totals?.(id) || []
  }

  option(key: string, value: number): void {
    this.run(async () => {
      try {
        await this.settings.setOption(key, value)
        if (key === 'autoStart') { this.data.autoStart = value === 1 }
        if (key === 'palette') { this.data.palette = value }
        if (key === 'preload') {
          this.data.preload = value === 1
          await this.resetStandby()
        }
        if (key === 'transportFade') { this.data.transportFade = value === 1 }
        if (key === 'fade' || key === 'fadeSeconds') {
          if (key === 'fade') { this.data.fade = value === 1 }
          else { this.data.fadeSeconds = Math.min(15, Math.max(1, Math.round(value))) }
          this.updateVolume()
        }
      } catch {
        this.data.limited = true
      }
      this.emit()
    })
  }

  heart(id: number, toggle: boolean = true): void {
    this.run(async () => {
      if (!id || this.data.trackId !== id) { return }
      try {
        this.data.liked = await this.playlist.liked?.(id, toggle) || false
        if (toggle) { this.onHeart() }
        this.emit()
        await this.sync()
      } catch {
        this.data.limited = true
        this.emit()
      }
    })
  }

  changeMode(requested?: Mode): Promise<void> {
    return this.run(async () => {
      // Resolve each system tap against the preceding serialized command.
      const mode = requested ?? nextMode(this.data.mode)
      await this.resetStandby()
      this.data.mode = mode
      this.data.revision++
      this.emit()
      try {
        await this.sync()
        await this.settings.saveMode(mode)
      } catch {
        this.data.limited = true
        this.emit()
      }
    })
  }

  changeSpeed(speed: number): void {
    if (speed !== 0.5 && speed !== 0.75 && speed !== 1 && speed !== 1.25 &&
      speed !== 1.5 && speed !== 1.75 && speed !== 2 && speed !== 3) {
      return
    }
    this.run(async () => {
      const expected = this.engine
      if (expected && expected.setSpeed) {
        try {
          expected.setSpeed(speed)
        } catch {
          return
        }
      }
      this.data.speed = speed
      this.emit()
      try {
        await this.settings.saveSpeed(speed)
      } catch {
        this.data.limited = true
        this.emit()
      }
      await this.sync()
    })
  }

  detail(callback: (codec: CodecInfo | undefined) => void): void {
    this.run(async () => {
      const engine = this.engine
      let info: CodecInfo | undefined = undefined
      if (engine && engine.codec) {
        try {
          info = await engine.codec()
        } catch {
          info = undefined
        }
      }
      if (this.engine === engine) {
        callback(info)
      }
    })
  }

  sleep(minutes: number): void {
    if (minutes <= 0) {
      this.timer(0, false)
    } else {
      this.timer(minutes * 60, this.finishOnExpiry)
    }
  }

  // Custom sleep timer. When finishCurrent is set and audio is active, reaching zero
  // leaves the current track running and stops advancing once it completes.
  timer(seconds: number, finishCurrent: boolean = this.finishOnExpiry): void {
    if (this.timerId !== -1) {
      clearInterval(this.timerId)
      this.timerId = -1
    }
    const total = Math.max(0, Math.min(TIMER_MAX_SECONDS, Math.floor(seconds)))
    const finish = total > 0 && finishCurrent
    this.finishOnExpiry = finish
    this.data.finishCurrent = finish
    this.waitingFinish = false
    this.data.finishing = false
    this.deadline = total > 0 ? Date.now() + total * 1000 : 0
    this.data.remaining = secondsLeft(this.deadline, Date.now())
    this.emit()
    if (total > 0) {
      this.timerId = setInterval(() => {
        this.data.remaining = secondsLeft(this.deadline, Date.now())
        if (this.data.remaining === 0) {
          this.finishTimer()
        } else {
          this.emit()
        }
      }, 1000)
    }
  }

  setTimerFinish(finishCurrent: boolean): void {
    this.run(async () => {
      this.finishOnExpiry = finishCurrent
      this.data.finishCurrent = finishCurrent
      // Turning the option off after expiry has already started stops the audio now.
      if (!finishCurrent && this.waitingFinish) {
        this.waitingFinish = false
        this.data.finishing = false
        this.emit()
        await this.engine?.pause()
        return
      }
      this.emit()
    })
  }

  private finishTimer(): void {
    if (this.timerId !== -1) {
      clearInterval(this.timerId)
      this.timerId = -1
    }
    this.deadline = 0
    this.data.remaining = 0
    const active = this.data.state === 'playing' || this.data.state === 'loading'
    if (this.finishOnExpiry && active) {
      this.waitingFinish = true
      this.data.finishing = true
      this.emit()
      return
    }
    this.finishOnExpiry = false
    this.waitingFinish = false
    this.data.finishCurrent = false
    this.data.finishing = false
    this.emit()
    this.run(async () => { await this.engine?.pause() })
  }

  setGain(value: number): void {
    this.run(async () => {
      this.tuning.gainDb = clampGain(value)
      this.copyTuning()
      this.emit()
      await this.applyTuning()
      await this.saveTuning()
    })
  }

  setEqualizerPreset(preset: number): void {
    if (preset < 0 || preset >= EQ_PRESET_COUNT) {
      return
    }
    this.run(async () => {
      this.tuning.preset = preset
      this.tuning.bands = presetBands(preset)
      this.copyTuning()
      this.emit()
      await this.applyTuning()
      await this.saveTuning()
    })
  }

  setEqBand(index: number, value: number): void {
    if (index < 0 || index >= EQ_BANDS_HZ.length) {
      return
    }
    this.run(async () => {
      const bands = this.tuning.bands.slice()
      bands[index] = clampBand(value)
      this.tuning.bands = bands
      this.tuning.preset = EQ_CUSTOM
      this.copyTuning()
      this.emit()
      await this.applyTuning()
      await this.saveTuning()
    })
  }

  resetEqualizer(): void {
    this.setEqualizerPreset(0)
  }

  entries(page: number, shuffled: boolean = false): Promise<QueueRow[]> {
    return this.playlist.entries(page, shuffled)
  }

  edit(action: Edit, target: number, rest: number[] = [], origin: PlayOriginInfo = new PlayOriginInfo()): Promise<void> {
    return this.run(async () => {
      if (!this.current) {
        return
      }
      try {
        await this.resetStandby()
        this.current = await this.playlist.edit(action, target, this.current.id, rest, origin)
        this.data.index = this.current.position
        this.data.count = this.current.count
        this.data.editFailed = false
        this.data.revision++
      } catch {
        this.data.editFailed = true
      }
      this.emit()
    })
  }

  jump(row: QueueRow): Promise<void> {
    return this.run(async () => {
      if (this.current && row.position <= this.current.count) {
        const item = await this.playlist.at(row.position)
        if (item.id === row.id) {
          await this.load(item.uri, false, item)
        }
      }
    })
  }

  start(id: number, filter: Filter, originKind: number = 0, originName: string = ''): void {
    this.run(async () => {
      await this.checkpoint()
      const item = await this.playlist.start(id, filter, originKind, originName)
      this.current = undefined
      await this.load(item.uri, false, item)
    })
  }

  queueShuffle(): Promise<void> {
    return this.run(async () => {
      try {
        await this.resetStandby()
        await this.playlist.shuffle?.()
        this.data.editFailed = false
      } catch {
        this.data.editFailed = true
      }
      this.data.revision++
      this.emit()
    })
  }

  queueMove(entry: number, position: number): Promise<void> {
    return this.run(async () => {
      if (!this.current || !this.playlist.reorder) {
        return
      }
      try {
        await this.resetStandby()
        this.current = await this.playlist.reorder(entry, position, this.current.id)
        this.data.index = this.current.position
        this.data.count = this.current.count
        this.data.editFailed = false
      } catch {
        this.data.editFailed = true
      }
      this.data.revision++
      this.emit()
    })
  }

  queueRemove(entries: number[]): Promise<void> {
    return this.run(async () => {
      if (!this.current || !this.playlist.removeMany) {
        return
      }
      const current = this.current
      const removingCurrent = entries.includes(current.id)
      try {
        await this.resetStandby()
        const successor = removingCurrent ? await this.successorAfterRemoval(current, entries) : 0
        const result = await this.playlist.removeMany(entries, current.id)
        if (removingCurrent) {
          let next: QueueItem | undefined
          if (successor > 0 && this.playlist.byId) {
            next = await this.playlist.byId(successor)
          }
          if (next && next.id > 0) {
            // The repository removed the active state together with its queue entry.
            // Clear the stale in-memory owner before load() checkpoints the successor.
            this.current = undefined
            await this.load(next.uri, false, next)
          } else {
            this.timer(0, false)
            await this.resetToIdle(true)
          }
        } else if (result) {
          this.current = result
          this.data.index = result.position
          this.data.count = result.count
        }
        this.data.editFailed = false
      } catch {
        this.data.editFailed = true
      }
      this.data.revision++
      this.emit()
    })
  }

  private async successorAfterRemoval(current: QueueItem, removed: number[]): Promise<number> {
    if (this.data.mode === Mode.Shuffle && this.playlist.neighbor) {
      let cursor = current.id
      for (let step = 0; step < current.count; step++) {
        const position = await this.playlist.neighbor(cursor, 1)
        if (!position) { break }
        const item = await this.playlist.at(position)
        if (!item.id || item.id === current.id) { break }
        if (!removed.includes(item.id)) { return item.id }
        cursor = item.id
      }
    }
    for (let position = current.position + 1; position <= current.count; position++) {
      const item = await this.playlist.at(position)
      if (item.id && !removed.includes(item.id)) { return item.id }
    }
    for (let position = current.position - 1; position >= 1; position--) {
      const item = await this.playlist.at(position)
      if (item.id && !removed.includes(item.id)) { return item.id }
    }
    return 0
  }

  private async resetToIdle(closeSession: boolean): Promise<void> {
    if (closeSession) {
      await this.release()
    } else {
      await this.releaseEngine()
    }
    this.current = undefined
    this.waitingFinish = false
    this.finishOnExpiry = false
    const last = this.data
    const next = new Snapshot()
    next.autoStart = last.autoStart
    next.preload = last.preload
    next.fade = last.fade
    next.fadeSeconds = last.fadeSeconds
    next.transportFade = last.transportFade
    next.palette = last.palette
    next.mode = last.mode
    next.speed = last.speed
    next.revision = last.revision + 1
    next.state = 'idle'
    this.data = next
    this.copyTuning()
    this.lyricLines = []
    this.lyricIndex = -2
    this.lyricTicket++
  }

  clearQueue(): Promise<void> {
    return this.run(async () => {
      try {
        this.timer(0, false)
        await this.checkpoint()
        await this.playlist.clear?.()
        await this.resetToIdle(true)
        this.data.editFailed = false
      } catch {
        this.data.editFailed = true
      }
      this.data.revision++
      this.emit()
    })
  }

  resume(): void {
    this.run(async () => {
      const item = await this.playlist.last()
      if (item) {
        await this.load(item.uri, false, item)
      }
    })
  }

  move(delta: number, expected: IAudioEngine | undefined = this.engine, automatic: boolean = false): void {
    this.run(async () => {
      const entry = this.current
      if (expected !== this.engine) {
        return
      }
      if (!entry) {
        if (automatic && (this.data.mode === Mode.RepeatOne || this.data.mode === Mode.RepeatAll)) {
          await expected?.play()
        }
        return
      }
      // The persisted marker is the single source of truth, including after a manual jump or restart.
      const forced = delta > 0 ? (await this.playlist.marked?.(entry.id).catch(() => 0) || 0) : 0
      let pos = 0
      if (forced > 0 && forced !== entry.position) {
        pos = forced
      } else {
        pos = nextPosition(this.data.mode, entry.position, entry.count, delta, automatic, Math.random())
        if (this.data.mode === Mode.Shuffle && this.playlist.neighbor) {
          pos = await this.playlist.neighbor(entry.id, delta)
        }
      }
      if (pos === entry.position && automatic) {
        await expected?.play()
      } else if (pos > 0) {
        const item = await this.playlist.at(pos)
        await this.load(item.uri, false, item)
      }
    })
  }

  private momentRequest: number = 0
  private pendingOffset: number = -1

  async playMoment(track: number, start: number, lead: number): Promise<boolean> {
    const request = ++this.momentRequest
    let ok = false
    await this.run(async () => {
      if (request !== this.momentRequest || !Number.isSafeInteger(start) || start < 0 || track <= 0) { return }
      const engine = this.engine
      if (engine && this.data.trackId === track && this.data.state !== 'completed' && this.data.state !== 'error') {
        if (this.data.state === 'loading') {
          this.pendingOffset = momentOffset(start, lead, Number.MAX_SAFE_INTEGER)
          this.pausedStart = false
          ok = true
          return
        }
        if (this.data.state !== 'playing' && this.data.state !== 'paused') { return }
        await this.resetStandby()
        const target = momentOffset(start, lead, this.data.duration)
        const actual = await this.seekEngine(engine, target)
        if (request !== this.momentRequest || engine !== this.engine || track !== this.data.trackId) { return }
        this.data.position = actual
        this.updateVolume()
        this.emit()
        this.applyLyric()
        if (this.data.state === 'paused') { await engine.play() }
        await this.checkpoint()
        await this.sync()
        ok = true
        return
      }
      if (!this.playlist.momentEntry) { return }
      let item: QueueItem
      try {
        item = await this.playlist.momentEntry(track, this.data.entry, async (root, uri) => {
          await this.source.activate(root).catch(() => {})
          const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
          await fileIo.close(file)
          return request === this.momentRequest
        })
      } catch { return }
      if (request !== this.momentRequest || item.trackId !== track) { return }
      await this.load(item.uri, false, item, false, momentOffset(start, lead, Number.MAX_SAFE_INTEGER))
      ok = true
    })
    return ok || request !== this.momentRequest
  }

  private async seekEngine(engine: IAudioEngine, ms: number): Promise<number> {
    if (engine.confirmedSeek) { return engine.confirmedSeek(ms) }
    engine.seek(ms)
    return ms
  }

  seek(ms: number, expected: IAudioEngine | undefined = this.engine): void {
    this.run(async () => {
      if (!expected || expected !== this.engine ||
        (this.data.state !== 'playing' && this.data.state !== 'paused')) {
        return
      }
      const value = Math.min(this.data.duration, Math.max(0, Math.floor(ms)))
      this.data.position = await this.seekEngine(expected, value)
      this.updateVolume()
      this.emit()
      this.applyLyric()
      await this.checkpoint()
      await this.sync()
    })
  }

  private async sync(): Promise<void> {
    try {
      await this.system.update(this.data.uri, this.data.title, this.data.artist, this.data.duration,
        this.data.state, this.data.position, this.data.speed, this.data.mode, this.data.liked, this.data.trackId)
    } catch {
      this.data.limited = true
      this.emit()
    }
  }

  // Pushes the current lyric line to the system media panel. Called from time updates
  // and state transitions; the system layer ignores unchanged lines.
  private applyLyric(): void {
    const index = this.lyricLines.length > 0 ? activeLine(this.lyricLines, this.data.position + this.lyricOffset) : -1
    if (index === this.lyricIndex) {
      return
    }
    this.lyricIndex = index
    const text = index >= 0 && index < this.lyricLines.length ? this.lyricLines[index].text : ''
    this.system.setLine(text).catch(() => {})
  }

  private loadLyrics(uri: string): void {
    const store = this.lyrics
    const ticket = ++this.lyricTicket
    this.lyricLines = []
    this.lyricOffset = 0
    this.lyricIndex = -2
    if (!store) {
      return
    }
    store.load(uri).then(async (lines: LyricLine[]) => {
      const offset = await store.offset(uri)
      if (ticket !== this.lyricTicket || this.data.uri !== uri) {
        return
      }
      this.lyricLines = lines
      this.lyricOffset = offset
      this.lyricIndex = -2
      await this.system.setLyric(lrcText(lines, offset))
      this.applyLyric()
    }).catch(() => {})
  }

  refreshLyrics(): void {
    if (this.data.uri) {
      this.loadLyrics(this.data.uri)
    }
  }

  private run(job: () => Promise<void>): Promise<void> {
    this.queue = this.queue.then(async () => {
      try {
        if (!this.disposed) {
          await job()
        }
      } catch (err) {
        console.error('Playback operation failed ' + (err as BusinessError).code + ' ' + (err as Error).name)
        await this.release()
        this.data.state = 'error'
        this.emit()
      }
    })
    return this.queue
  }

  async choose(): Promise<void> {
    if (this.picking) {
      return
    }
    this.picking = true
    try {
      const uri = await this.source.select()
      if (uri) {
        this.run(() => this.load(uri, false))
      }
    } catch {
      if (!this.engine) {
        this.data.state = 'error'
        this.emit()
      }
    } finally {
      this.picking = false
    }
  }

  restore(): void {
    this.run(async () => this.load(await this.source.restore(), true))
  }

  private async load(uri: string, restored: boolean, item?: QueueItem, paused: boolean = false, moment: number = -1): Promise<void> {
    await this.checkpoint()
    await this.releaseEngine()
    if (this.waitingFinish) {
      this.waitingFinish = false
      this.finishOnExpiry = false
    }
    this.current = item
    if (item) {
      await this.playlist.consumeNext?.(item.id).catch(() => {})
    }
    this.pendingOffset = moment
    this.pausedStart = paused
    this.counted = false
    this.lastSave = Date.now()
    const last = this.data
    this.data = new Snapshot()
    this.data.uri = uri
    this.data.entry = item?.id || 0
    this.data.trackId = item?.trackId || 0
    this.data.autoStart = last.autoStart
    this.data.preload = last.preload
    this.data.fade = last.fade
    this.data.fadeSeconds = last.fadeSeconds
    this.data.transportFade = last.transportFade
    this.data.palette = last.palette
    this.data.liked = item ? await this.playlist.liked?.(item.trackId, false).catch(() => false) || false : false
    this.data.mode = last.mode
    this.data.speed = last.speed
    this.data.remaining = last.remaining
    this.data.revision = last.revision + 1
    this.data.finishCurrent = this.finishOnExpiry
    this.data.originKind = item?.originKind || 0
    this.data.originName = item?.originName || ''
    this.data.originList = item?.originList || 0
    this.data.originAlbum = item?.originAlbum || 0
    this.data.originFolder = item?.originFolder || ''
    this.data.state = 'loading'
    this.data.artist = item?.artist || ''
    this.data.album = item?.album || ''
    this.data.title = item?.title || filename(uri)
    this.data.index = item?.position || 0
    this.data.count = item?.count || 0
    this.copyTuning()
    this.emit()
    this.lyricLines = []
    this.lyricOffset = 0
    this.lyricIndex = -2
    this.lyricTicket++
    // Publish the new title and artist immediately while the engine opens. The
    // session stays active, so system controls never disappear between tracks.
    await this.sync()
    this.loadLyrics(uri)
    if (item?.saved) {
      try {
        await this.source.activate(item.root)
      } catch {
        item.saved = false
      }
    }
    const engine = this.createEngine(uri, restored)
    this.engine = engine
    await engine.open(uri)
  }

  private standby?: Engine
  private pendingItem?: QueueItem
  private preparedDuration: number = 0
  private attempted: boolean = false

  private async resetStandby(): Promise<void> {
    const old = this.standby
    this.standby = undefined
    this.pendingItem = undefined
    this.preparedDuration = 0
    this.attempted = false
    await old?.close().catch(() => {})
  }

  private async preloadNext(active: Engine): Promise<void> {
    const entry = this.current
    if (active !== this.engine || !entry || !this.data.preload || this.waitingFinish || this.standby) { return }
    try {
      const forced = await this.playlist.marked?.(entry.id).catch(() => 0) || 0
      let pos = 0
      if (forced > 0 && forced !== entry.position) {
        pos = forced
      } else {
        pos = nextPosition(this.data.mode, entry.position, entry.count, 1, true, Math.random())
        if (this.data.mode === Mode.Shuffle && this.playlist.neighbor) {
          pos = await this.playlist.neighbor(entry.id, 1)
        }
      }
      if (!pos || pos === entry.position || pos > entry.count) { return }
      const item = await this.playlist.at(pos)
      if (item.saved) { await this.source.activate(item.root).catch(() => {}) }
      const engine = this.createEngine(item.uri, false)
      this.standby = engine
      this.pendingItem = item
      await engine.open(item.uri)
    } catch {
      await this.resetStandby()
      this.attempted = true
    }
  }

  private async handoff(): Promise<boolean> {
    const next = this.standby
    const item = this.pendingItem
    if (!next || !item || !this.preparedDuration || !this.data.preload) { return false }
    try {
      next.setSpeed(this.data.speed)
      if (this.data.fade) { next.volume(0) }
      await next.play()
    } catch {
      await this.resetStandby()
      return false
    }
    this.stopEdgeTimer()
    const old = this.engine
    this.engine = next
    this.standby = undefined
    this.current = item
    await this.playlist.consumeNext?.(item.id).catch(() => {})
    this.data.duration = this.preparedDuration
    this.data.position = 0
    this.data.fading = false
    this.data.entry = item.id
    this.data.index = item.position
    this.data.trackId = item.trackId
    this.data.originKind = item.originKind
    this.data.originName = item.originName
    this.data.originList = item.originList
    this.data.originAlbum = item.originAlbum
    this.data.originFolder = item.originFolder
    this.data.uri = item.uri
    this.data.title = item.title || filename(item.uri)
    this.data.artist = item.artist
    this.data.album = item.album
    this.data.saved = item.saved
    this.data.state = 'loading'
    this.data.revision++
    this.data.liked = false
    this.lyricLines = []
    this.lyricIndex = -2
    this.lyricTicket++
    this.emit()
    this.applyTuning(next)
    this.loadLyrics(item.uri)
    await this.resetStandby()
    await old?.close().catch(() => {})
    this.data.liked = await this.playlist.liked?.(item.trackId, false).catch(() => false) || false
    await this.checkpoint()
    return true
  }

  private createEngine(uri: string, restored: boolean): Engine {
    const engine: Engine = new Engine((state, duration) => {
      this.run(async () => {
        if (this.engine === engine) {
          await this.transition(engine, state, duration, uri, restored)
        } else if (this.standby === engine) {
          try {
            if (state === 'initialized') { await engine.prepare() }
            if (state === 'prepared') { this.preparedDuration = duration }
            if (state === 'error' || state === 'stopped') { throw new Error('Preload unavailable') }
          } catch {
            await this.resetStandby()
            this.attempted = true
          }
        }
      })
    }, (ms) => {
      if (this.engine !== engine) {
        return
      }
      if (this.data.state === 'completed') {
        return
      }
      if (this.current && Date.now() - this.lastSave >= 5000) {
        this.lastSave = Date.now()
        this.run(async () => {
          if (this.engine === engine) {
            await this.checkpoint()
          }
        })
      }
      if (this.data.preload && !this.attempted && this.data.state === 'playing' &&
        this.data.duration > ms && this.data.duration - ms < 8000) {
        this.attempted = true
        this.run(() => this.preloadNext(engine))
      }
      this.data.position = ms
      if (this.data.fade || this.ramping) { this.updateVolume() }
      this.emit()
      this.applyLyric()
    }, () => this.control(false, engine, true))
    engine.outputChanged = devices => {
      this.run(async () => {
        if (this.engine !== engine) { return }
        this.system.updateRoute(devices)
        this.emit()
      })
    }
    return engine
  }

  private async transition(engine: IAudioEngine, state: media.AVPlayerState, duration: number,
    uri: string, restored: boolean): Promise<void> {
    if (state === 'initialized') {
      await engine.prepare()
    } else if (state === 'prepared') {
      this.data.duration = Math.max(0, duration)
      const item = this.current
      this.data.saved = item ? item.saved : restored || await this.source.remember(uri)
      if (item) {
        const offset = this.pendingOffset >= 0 ? momentOffset(this.pendingOffset, 0, this.data.duration) :
          resumeAt(item.elapsed, this.data.duration)
        this.pendingOffset = -1
        this.data.position = offset > 0 ? await this.seekEngine(engine, offset) : 0
        await this.checkpoint()
      }
      try {
        await this.system.connect(() => this.control(true), () => this.control(false),
          () => this.move(1), () => this.move(-1), (ms: number) => this.seek(ms))
      } catch {
        console.warn('System playback failed')
        this.data.limited = true
      }
      await this.sync()
      if (engine.setSpeed) {
        try {
          engine.setSpeed(this.data.speed)
        } catch {
          this.data.speed = 1
        }
      }
      // Gain is best-effort: a pending system call must not hold the command queue or delay play().
      this.applyTuning(engine)
      if (this.pausedStart) {
        this.pausedStart = false
        this.data.state = 'paused'
        this.emit()
        await this.sync()
      } else {
        if (this.data.transportFade && (!this.data.fade || this.data.position > 0)) {
          await this.ramp(engine, true)
        } else {
          this.updateVolume()
          await engine.play()
        }
      }
    } else if (state === 'error' || state === 'stopped') {
      throw new Error('Playback interrupted')
    } else if (state === 'playing' || state === 'paused' || state === 'completed') {
      if (state === 'playing' && !this.counted && this.data.trackId) {
        this.counted = true
        this.playlist.played?.(this.data.trackId, this.current?.id || 0).catch(() => {})
      }
      if (state === 'completed') { this.counted = false }
      this.data.state = state
      let consumedFinish = false
      if (state === 'completed') {
        this.data.position = this.data.duration
        if (this.waitingFinish) {
          this.waitingFinish = false
          this.finishOnExpiry = false
          this.data.finishing = false
          this.data.finishCurrent = false
          consumedFinish = true
        }
      } else if (state === 'playing' && this.data.position >= this.data.duration) {
        this.data.position = 0
      }
      this.updateVolume()
      if (state === 'completed' && !consumedFinish && await this.handoff()) { return }
      this.emit()
      this.applyLyric()
      await this.sync()
      await this.checkpoint()
      if (state === 'completed' && !consumedFinish) {
        this.move(1, engine, true)
      }
    }
  }

  private edgeTimer: number = -1
  private edgeAnchor: number = 0

  private stopEdgeTimer(): void {
    if (this.edgeTimer !== -1) { clearInterval(this.edgeTimer); this.edgeTimer = -1 }
  }

  private transportLevel: number = 1
  private ramping: boolean = false

  private updateVolume(): void {
    const engine = this.engine
    const span = this.data.fadeSeconds * 1000
    const track = this.data.fade ? fadeVolume(this.data.position, this.data.duration, span) : 1
    const edge = this.data.state === 'playing' && track < 1
    this.data.fading = this.ramping || edge
    engine?.volume?.(track * this.transportLevel)
    this.edgeAnchor = Date.now()
    if (!engine || !edge || this.ramping) {
      this.stopEdgeTimer()
    } else if (this.edgeTimer === -1) {
      // Smooth sparse timeUpdate events without changing the actual playback position.
      this.edgeTimer = setInterval(() => {
        if (this.engine !== engine || this.disposed || this.data.state !== 'playing') {
          this.stopEdgeTimer()
          return
        }
        const estimate = this.data.position + Math.max(0, Date.now() - this.edgeAnchor) * this.data.speed
        const gain = fadeVolume(estimate, this.data.duration, this.data.fadeSeconds * 1000)
        engine.volume?.(gain)
        if (gain >= 1 || estimate >= this.data.duration) { this.stopEdgeTimer() }
      }, 32)
    }
  }

  // Run the short envelope inside the serial command, never against a successor engine.
  private async ramp(engine: IAudioEngine, play: boolean): Promise<void> {
    this.ramping = true
    this.transportLevel = play ? 0 : 1
    this.updateVolume()
    this.emit()
    try {
      if (play) { await engine.play() }
      for (let step = 1; step <= 12; step++) {
        await new Promise<void>(resolve => { setTimeout(resolve, 20) })
        if (this.disposed || this.engine !== engine) { return }
        this.transportLevel = play ? step / 12 : 1 - step / 12
        this.updateVolume()
      }
      if (!play) { await engine.pause() }
    } finally {
      this.transportLevel = 1
      this.ramping = false
      if (this.engine === engine && !this.disposed) {
        this.updateVolume()
        this.emit()
      }
    }
  }

  control(play: boolean, expected: IAudioEngine | undefined = this.engine, interrupted: boolean = false): void {
    this.run(async () => {
      if (!expected || expected !== this.engine) { return }
      const change = play ? this.data.state === 'paused' || this.data.state === 'completed' : this.data.state === 'playing'
      if (play && this.data.state === 'completed') { this.data.position = 0 }
      if (change && this.data.transportFade && !interrupted) {
        await this.ramp(expected, play)
      } else if (play) {
        this.updateVolume()
        await expected.play()
      } else {
        await expected.pause()
      }
    })
  }

  private async releaseEngine(): Promise<void> {
    await this.resetStandby()
    this.stopEdgeTimer()
    this.data.fading = false
    const old = this.engine
    this.engine = undefined
    try {
      await old?.close()
    } catch {
      console.warn('Player cleanup failed')
    }
  }

  private async release(): Promise<void> {
    await this.releaseEngine()
    try {
      await this.system.close()
    } catch {
      console.warn('Session cleanup failed')
    }
  }

  tagsChanged(id: number, title: string, artist: string, album: string = ''): void {
    this.run(async () => {
      this.data.revision++
      if (this.pendingItem?.trackId === id) { await this.resetStandby() }
      if (this.current && this.current.trackId === id) {
        this.current.artist = artist
        this.data.artist = artist
        this.current.album = album
        this.data.album = album
        this.current.title = title
        this.data.title = title
        await this.sync()
      }
      this.emit()
    })
  }

  replaceLibrary(restore: () => Promise<void>): Promise<void> {
    const result = this.queue.then(async () => {
      if (this.disposed) {
        throw new Error('Closed')
      }
      this.timer(0, false)
      await this.checkpoint()
      await this.release()
      this.current = undefined
      const next = new Snapshot()
      next.autoStart = this.data.autoStart
      next.preload = this.data.preload
      next.fade = this.data.fade
      next.fadeSeconds = this.data.fadeSeconds
      next.transportFade = this.data.transportFade
      next.palette = this.data.palette
      next.mode = this.data.mode
      next.speed = this.data.speed
      next.canRestore = this.data.canRestore
      next.revision = this.data.revision + 1
      this.data = next
      this.copyTuning()
      try {
        await restore()
      } finally {
        this.emit()
        next.canResume = (await this.playlist.last()) !== undefined
        this.emit()
      }
    })
    this.queue = result.then(() => {}, () => {})
    return result
  }

  destroy(): Promise<void> {
    this.disposed = true
    this.listeners.clear()
    this.timer(0, false)
    this.lyricTicket++
    return this.queue.then(async () => {
      await this.checkpoint()
      await this.release()
    })
  }
}
