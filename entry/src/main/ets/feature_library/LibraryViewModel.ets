import { BrowseCache, BrowsePage } from './BrowseCache'
import { clearCoverCache } from '../media_session/CoverLoader'
import { parsePlaylist, playlistText, PlaylistResult } from '../feature_playlist/PlaylistTools'
import { Store } from '../database/Store'
import { Playback } from '../playback_service/Playback'
import { Mode } from '../playback_service/Policy'
import { Filter, LibraryGroup, supportsTitleIndex } from '../database/Schema'
import { Collections, FavoritePreview, Playlist } from '../feature_playlist/Collections'
import { Importer } from '../music_library/Importer'
import { FolderUnavailable, IMediaSource } from '../music_library/LocalFile'
import { BusinessError } from '@kit.BasicServicesKit'
import { periodStart } from '../feature_stats/Periods'
import { Repository } from '../music_library/Repository'
import { IndexBucket, Scan, Track } from '../music_library/Models'
import { originFor, PlayOriginInfo } from '../playback_service/Origin'
import { PlayOrigin } from '../playback_service/Policy'

import { Rows } from '../common/Rows'
import { LibraryStats, readStats } from '../feature_stats/LibraryStats'

export class PlayRank {
  label: string = '—'
  count: number = 0
}

class SongPick {
  id: number
  position: number

  constructor(id: number, position: number) {
    this.id = id
    this.position = position
  }
}

@Observed
export class LibraryViewModel {
  private parentSort: number = 0
  private parentReverse: boolean = false
  private parentPage: number = 1
  parentIndex: number = 0
  searchOpen: boolean = false
  position: number = 0
  private playingId: number = 0
  private locateTicket: number = 0

  async locate(id: number, force: boolean = false): Promise<void> {
    if (!force && id === this.playingId) { return }
    this.playingId = id
    const ticket = ++this.locateTicket
    this.position = 0
    if (!id || (this.filter.scope <= -2 && !this.filter.group)) { return }
    const result = await this.repo.locate(this.filter, id).catch(() => 0)
    if (ticket === this.locateTicket) { this.position = result }
  }

  groups: LibraryGroup[] = []
  filter: Filter = new Filter()
  total: number = 0
  indexes: IndexBucket[] = []
  favoriteRevision: number = 0
  preview(): Promise<FavoritePreview> { return this.collections.preview() }

  lists: Playlist[] = []
  selecting: boolean = false
  picks: SongPick[] = []

  endSelection(): void {
    this.selecting = false
    this.picks = []
  }

  async allIds(members: boolean): Promise<number[]> {
    if (this.busy) { throw new Error('Busy') }
    this.busy = true
    const ids: number[] = []
    try {
      const filter = this.filter
      let cursor = new Track()
      while (true) {
        const page = await this.repo.page(cursor, filter)
        for (const song of page.slice(0, 50)) {
          ids.push(members ? song.memberId : song.id)
        }
        if (page.length <= 50) { break }
        cursor = page[49]
      }
      return ids
    } finally {
      this.busy = false
    }
  }

  async toggleAll(): Promise<void> {
    if (this.picks.length === this.total) { this.picks = []; return }
    try {
      const ids = await this.allIds(false)
      if (this.selecting) { this.picks = ids.map((id, i) => new SongPick(id, i)) }
    } catch {
      this.status = 'error'
    }
  }

  togglePick(id: number, index: number): void {
    if (!this.selecting || this.busy) { return }
    this.paintPicks(index, index, !this.picks.some(item => item.id === id))
  }

  paintPicks(from: number, to: number, checked: boolean): void {
    if (!this.selecting || this.busy) { return }
    const picked = this.picks.slice()
    for (let i = Math.min(from, to); i <= Math.max(from, to); i++) {
      const song = this.rows.getData(i)
      if (!song) { continue }
      const at = picked.findIndex(item => item.id === song.id)
      if (checked && at < 0) { picked.push(new SongPick(song.id, (this.page - 1) * 50 + i)) }
      if (!checked && at >= 0) { picked.splice(at, 1) }
    }
    this.picks = picked.sort((a, b) => a.position - b.position)
  }

  selectionFilter(ids: number[]): Filter {
    const filter = new Filter()
    filter.scope = this.filter.scope
    filter.group = this.filter.group
    filter.sort = this.filter.sort
    filter.reverse = this.filter.reverse
    filter.text = this.filter.text
    filter.selectedIds = ids.slice()
    return filter
  }

  addSelection(list: number, ids: number[]): void {
    this.refresh(async () => {
      await this.collections.addMany(list, ids)
      this.manager = false
      this.endSelection()
    }, this.page)
  }

  selected: Track = new Track()
  manager: boolean = false
  managerSection: string = 'full'
  private collections: Collections
  rows: Rows<Track> = new Rows<Track>()
  busy: boolean = false
  restoring: boolean = false
  skipped: number = 0
  private db: Store
  private playback: Playback
  scanning: boolean = false
  folderUnavailable: boolean = false
  status: string = 'idle'
  processed: number = 0
  failures: number = 0
  duplicates: number = 0
  temporary: number = 0
  page: number = 1
  more: boolean = false
  count: number = 0
  stats: LibraryStats = new LibraryStats()
  statsLoading: boolean = false
  statsError: boolean = false
  exportStatus: string = 'idle'
  private cursors: Track[] = [new Track()]
  private source: IMediaSource
  private repo: Repository
  private importer: Importer
  private stopped: boolean = false
  private pending: Promise<void> = Promise.resolve()

  constructor(repo: Repository, source: IMediaSource, importer: Importer, collections: Collections,
    db: Store, playback: Playback) {
    this.db = db
    this.playback = playback
    this.collections = collections
    this.source = source
    this.repo = repo
    this.importer = importer
    playback.onHeart = () => { this.favoriteRevision++; this.cache.clear(); this.reload() }
  }

  private cache: BrowseCache = new BrowseCache()
  pageReady: boolean = false
  listsReady: boolean = false

  private invalidate(): void {
    this.cache.clear()
    this.pageReady = false
    this.listsReady = false
  }

  private remember(): void {
    const saved = new BrowsePage()
    saved.page = this.page
    saved.total = this.total
    saved.more = this.more
    saved.songs = this.rows.snapshot()
    saved.groups = this.groups
    saved.indexes = this.indexes
    saved.cursors = this.cursors.slice()
    this.cache.save(this.filter, saved)
    this.pageReady = true
  }

  private restorePage(saved: BrowsePage): void {
    this.page = saved.page
    this.more = saved.more
    this.total = saved.total
    this.groups = saved.groups
    this.indexes = saved.indexes
    this.cursors = saved.cursors.slice()
    this.count = saved.groups.length || saved.songs.length
    this.rows.replace(saved.songs)
    this.pageReady = true
    this.locate(this.playingId, true)
  }

  private async readLists(): Promise<void> {
    this.lists = await this.collections.lists(this.selected.id)
    this.listsReady = true
  }

  private async readPage(page: number): Promise<void> {
    this.locate(this.playingId, true)
    if (this.filter.scope <= -2 && !this.filter.group) {
      const groups = await this.repo.groups(this.filter, page)
      this.groups = groups.slice(0, 50)
      this.more = groups.length > 50
      this.page = page
      this.count = this.groups.length
      this.rows.replace([])
      if (this.more) {
        this.cursors[page] = new Track()
      }
      return
    }
    this.groups = []
    const cursor = this.cursors[page - 1]
    const rows = await this.repo.page(cursor || new Track(), this.filter, cursor ? 0 : (page - 1) * 50)
    this.more = rows.length > 50
    this.page = page
    this.count = Math.min(50, rows.length)
    this.rows.replace(rows.slice(0, 50))
    if (this.more) {
      this.cursors[page] = rows[49]
    }
  }

  private async refresh(work: () => Promise<void>, page: number = 1, navigating: boolean = false): Promise<void> {
    if (this.busy || this.stopped) {
      return
    }
    this.busy = true
    try {
      if (!navigating) { this.invalidate() }
      await work()
      const saved = this.cache.find(this.filter, page)
      if (saved) {
        this.restorePage(saved)
      } else {
        if (navigating) {
          this.rows.replace([])
          this.groups = []
          this.indexes = []
          this.count = 0
        }
        this.pageReady = false
        this.cursors = [new Track()]
        await this.readPage(page)
        await this.readIndex()
        this.remember()
      }
      if (!this.listsReady) { await this.readLists() }
      this.status = 'idle'
    } catch {
      this.status = 'error'
    } finally {
      this.busy = false
    }
  }

  async albumForTrack(trackId: number): Promise<LibraryGroup | undefined> {
    const id = await this.repo.albumForTrack(trackId)
    return id > 0 ? this.repo.albumGroup(id) : undefined
  }

  apply(scope: number, text: string, sort: number, reverse: boolean, group?: LibraryGroup): Promise<void> {
    if (this.busy || this.stopped) { return Promise.resolve() }
    const returning = this.filter.group && !group && scope === this.filter.scope
    if (group && scope !== this.filter.scope) {
      // A player shortcut has no parent listing in the current tab.
      this.parentPage = 1
      this.parentIndex = 0
      this.parentSort = 0
      this.parentReverse = false
    } else if (group && !this.filter.group) {
      this.parentPage = this.page
      this.parentSort = this.filter.sort
      this.parentReverse = this.filter.reverse
    }
    return this.refresh(async () => {
      this.endSelection()
      const next = new Filter()
      next.scope = scope
      next.group = scope === -3 && group && !group.count ? await this.repo.albumGroup(group.albumId) : group
      next.text = text.trim()
      next.sort = scope === -3 && !next.group && group ? 0 : sort
      next.reverse = reverse
      this.filter = next
      this.manager = false
    }, returning ? this.parentPage : 1, true)
  }

  // The playlist overview uses lists only. Defer loading songs until the library is visible.
  leavePlaylist(): void {
    this.filter = new Filter()
    this.pageReady = false
    this.manager = false
    this.locateTicket++
  }

  closeSearch(): void {
    this.searchOpen = false
    this.apply(this.filter.scope, '', this.filter.sort, this.filter.reverse, this.filter.group)
  }

  leaveGroup(): Promise<void> {
    return this.apply(this.filter.scope, this.filter.text, this.parentSort, this.parentReverse)
  }

  removeFavorites(ids: number[], active: number): void {
    this.refresh(async () => {
      await this.collections.removeFavorites(ids)
      this.endSelection()
      this.favoriteRevision++
      if (ids.includes(active)) { this.playback.heart(active, false) }
    })
  }

  favorite(song: Track): void {
    this.refresh(async () => {
      await this.collections.favorite(song.id, !song.favorite)
      this.favoriteRevision++
      this.playback.heart(song.id, false)
    })
  }

  async loadLists(track: number): Promise<void> {
    if (track <= 0) {
      return
    }
    try {
      this.lists = await this.collections.lists(track)
      this.listsReady = true
    } catch {
      this.status = 'error'
      this.listsReady = false
    }
  }

  async createWithTracks(name: string, tracks: number[]): Promise<boolean> {
    if (!name.trim() || !tracks.length || this.stopped || this.busy) { return false }
    let created = false
    await this.refresh(async () => {
      await this.collections.write(name.trim(), 0, tracks)
      created = true
    }, this.page)
    return created
  }

  async addTracksToPlaylist(list: number, tracks: number[]): Promise<boolean> {
    if (list <= 0 || tracks.length === 0) {
      return false
    }
    try {
      await this.collections.addMany(list, tracks)
      this.invalidate()
      await this.readLists()
      return true
    } catch {
      this.status = 'error'
      return false
    }
  }

  async managePlaying(current: () => number, section: string = 'full'): Promise<void> {
    const filter = new Filter()
    filter.trackId = current()
    if (filter.trackId <= 0) {
      return
    }
    try {
      const tracks = await this.repo.page(new Track(), filter)
      if (tracks.length && current() === filter.trackId) {
        await this.manage(tracks[0], current, section)
      }
    } catch {
      this.status = 'error'
    }
  }

  async manage(song: Track = new Track(), current?: () => number, section: string = 'full'): Promise<void> {
    try {
      const lists = await this.collections.lists(song.id)
      if (current && current() !== song.id) {
        return
      }
      if (section === 'batch' && (!this.selecting || !this.picks.length)) { return }
      this.selected = song
      this.lists = lists
      this.listsReady = true
      this.managerSection = section
      this.manager = true
    } catch {
      this.status = 'error'
    }
  }

  readCover(id: number): Promise<Uint8Array> { return this.collections.readCover(id) }

  async orderMembers(ids: number[], positions: number[]): Promise<void> {
    const list = this.filter.scope
    if (list <= 0 || this.filter.sort !== 4 || this.filter.text || this.filter.reverse) { return }
    await this.refresh(() => this.collections.orderMembers(list, ids, positions), this.page)
  }

  async reverseMembers(): Promise<void> {
    const list = this.filter.scope
    if (list <= 0 || this.filter.sort !== 4 || this.filter.text || this.filter.reverse) { return }
    await this.refresh(() => this.collections.reverseMembers(list))
  }

  async removeMembers(ids: number[]): Promise<void> {
    const list = this.filter.scope
    if (list <= 0 || !ids.length) { return }
    const page = Math.min(this.page, Math.max(1, Math.ceil((this.total - ids.length) / 50)))
    await this.refresh(() => this.collections.removeMembers(list, ids), page)
  }

  write(name: string, id: number, description: string = '', cover?: Uint8Array): void {
    if (name.trim()) {
      this.refresh(() => this.collections.write(name.trim(), id, [], description.trim(), cover))
    }
  }

  playList(list: Playlist, shuffled: boolean): void {
    if (list.firstTrackId <= 0) {
      return
    }
    const filter = new Filter()
    filter.scope = list.id
    filter.sort = 4
    this.playback.changeMode(shuffled ? Mode.Shuffle : Mode.Sequence)
    this.playback.start(list.firstTrackId, filter, PlayOrigin.Playlist, list.name)
  }

  playOrigin(filter: Filter = this.filter): PlayOriginInfo {
    const list = filter.scope > 0 ? this.lists.find(item => item.id === filter.scope) : undefined
    return originFor(filter, list ? list.name : '')
  }

  // Album play/shuffle follow the visible album ordering; mode change and new queue
  // are queued on the playback service so they run in order.
  playGroup(firstId: number, shuffled: boolean): void {
    if (firstId <= 0) {
      return
    }
    const origin = this.playOrigin(this.filter)
    this.playback.changeMode(shuffled ? Mode.Shuffle : Mode.Sequence)
    this.playback.start(firstId, this.filter, origin.kind, origin.name)
  }

  private async readIndex(): Promise<void> {
    this.total = this.more ? await this.repo.total(this.filter) : (this.page - 1) * 50 + this.count
    if (!supportsTitleIndex(this.filter)) {
      this.indexes = []
      return
    }
    try {
      this.indexes = await this.repo.titleIndex(this.filter)
    } catch {
      this.indexes = []
    }
  }

  // Loads the page containing a title index target and returns its 1-based position.
  async jumpIndex(key: string): Promise<number> {
    const target = this.indexes.find(item => item.key === key)
    if (!target || this.busy || this.stopped) {
      return 0
    }
    this.busy = true
    try {
      if (this.page !== Math.floor((target.position - 1) / 50) + 1 || this.count === 0) {
        await this.readPage(Math.floor((target.position - 1) / 50) + 1)
        this.remember()
      }
      return target.position
    } catch {
      this.status = 'error'
      return 0
    } finally {
      this.busy = false
    }
  }

  reload(): void {
    this.refresh(async () => {})
  }

  ranking: PlayRank[] = []
  rankingError: boolean = false
  private rankingTicket: number = 0

  rankingMore: boolean = false
  rankingPage: number = 0
  rankingStart: number = 0

  async rank(period: number, kind: number, offset: number = 0, page: number = 0): Promise<void> {
    const now = new Date()
    const start = periodStart(period, offset, now)
    const end = periodStart(period, offset + 1, now)
    const ticket = ++this.rankingTicket
    const label = ['t.title', 'coalesce(ar.name,t.artist)', 'a.title', 'p.name'][kind]
    const key = ['t.id', 'coalesce(ar.name,t.artist)', 't.album_id', 'p.id'][kind]
    const membership = kind === 3 ? ' JOIN playlists p ON p.id=h.playlist_id' :
      (kind === 1 ? ' LEFT JOIN track_artists ta ON ta.track_id=t.id LEFT JOIN artists ar ON ar.id=ta.artist_id' : '')
    try {
      const result = await this.db.run<PlayRank[]>(async db => {
        const rows = await db.querySql('SELECT ' + label + ',COUNT(*) FROM play_history h JOIN tracks t ON t.id=h.track_id LEFT JOIN albums a ON a.id=t.album_id' +
          membership + ' WHERE h.played_at>=? AND h.played_at<? GROUP BY ' + key +
          ' ORDER BY 2 DESC,1,' + key + ' LIMIT 21 OFFSET ?', [start, end, page * 20])
        const names: PlayRank[] = []
        try {
          while (rows.goToNextRow()) {
            const entry = new PlayRank()
            entry.label = rows.getString(0) || '—'
            entry.count = rows.getLong(1)
            names.push(entry)
          }
        } finally { rows.close() }
        return names
      })
      if (ticket === this.rankingTicket) {
        this.rankingError = false
        this.ranking = result.slice(0, 20)
        this.rankingPage = page
        this.rankingMore = result.length > 20
        this.rankingStart = start
      }
    } catch {
      if (ticket === this.rankingTicket) {
        this.ranking = []
        this.rankingError = true
        this.rankingPage = 0
        this.rankingMore = false
      }
    }
  }

  async loadStats(): Promise<void> {
    if (this.stopped || this.statsLoading) {
      return
    }
    this.statsLoading = true
    this.statsError = false
    try {
      this.stats = await readStats(this.db)
    } catch {
      this.statsError = true
    } finally {
      this.statsLoading = false
    }
  }

  async importPlaylist(): Promise<PlaylistResult | undefined> {
    if (this.stopped || this.busy || !this.source.pickPlaylist) { return undefined }
    this.busy = true
    try {
      const doc = await this.source.pickPlaylist()
      if (!doc || this.stopped) { return undefined }
      const input = parsePlaylist(doc.content, doc.name)
      const result = await this.collections.importPlaylist(input)
      if (result.added) { this.invalidate(); await this.readLists() }
      return result
    } finally {
      this.busy = false
    }
  }

  async exportList(list: Playlist, plain: boolean): Promise<void> {
    if (this.stopped || this.exportStatus === 'working') {
      return
    }
    this.exportStatus = 'working'
    try {
      const lines = await this.collections.exportLines(list.id, plain)
      if (!lines.length) {
        this.exportStatus = 'empty'
        return
      }
      if (this.stopped || !this.source.sharePlaylist) { throw new Error('Sharing unavailable') }
      await this.source.sharePlaylist(list.name, playlistText(list.name, lines, plain), plain)
      this.exportStatus = plain ? 'textSaved' : 'exported'
    } catch {
      this.exportStatus = 'error'
    }
  }

  move(up: boolean): void {
    const scope = this.filter.scope
    this.refresh(async () => {
      await this.collections.move(scope, this.selected.id, up)
      const filter = new Filter()
      filter.scope = scope
      filter.sort = 4
      this.filter = filter
      this.manager = false
    })
  }

  membership(list: Playlist): void {
    this.refresh(() => this.collections.membership(list.id, this.selected.id, !list.contains))
  }

  reorder(ids: number[]): void {
    this.refresh(() => this.collections.reorder(ids))
  }

  deleteLists(ids: number[]): void {
    this.refresh(async () => {
      await this.collections.deleteLists(ids)
      if (ids.includes(this.filter.scope)) {
        this.filter = new Filter()
      }
    })
  }

  async browse(page: number): Promise<void> {
    if (this.busy || this.stopped || page < 1 || page > Math.max(this.cursors.length, this.page, Math.ceil(this.position / 50))) {
      return
    }
    this.busy = true
    try {
      await this.readPage(page)
      this.remember()
    } catch {
      this.status = 'error'
    } finally {
      this.busy = false
    }
  }

  removeTracks(ids: number[]): void {
    this.refresh(async () => {
      await this.repo.removeTracks(ids)
      this.favoriteRevision++
      this.manager = false
      this.endSelection()
    })
  }

  saveTags(title: string, artist: string, album: string, owner: string): void {
    const id = this.selected.id
    this.refresh(async () => {
      await this.repo.editTags(id, title, artist, album, owner)
      this.playback.tagsChanged(id, title.trim(), artist.trim(), album.trim())
      this.manager = false
    })
  }

  async chooseBackup(): Promise<string> {
    if (this.busy || this.stopped || !this.source.pickBackup) { return '' }
    this.busy = true
    this.status = 'working'
    try {
      const uri = await this.source.pickBackup()
      const name = uri && !this.stopped ? await this.db.stageRestore(uri) : ''
      this.status = 'idle'
      return name
    } catch {
      this.status = 'invalidBackup'
      return ''
    } finally {
      this.busy = false
    }
  }

  discardBackup(name: string): void {
    this.db.discardRestore(name)
  }

  async snapshot(name: string = ''): Promise<void> {
    if (this.busy || this.stopped) {
      return
    }
    this.busy = true
    this.restoring = !!name
    this.status = 'working'
    try {
      if (name) {
        this.invalidate()
        clearCoverCache()
        await this.playback.replaceLibrary(() => this.db.restore(name))
        this.endSelection()
        this.favoriteRevision++
        this.searchOpen = false
        this.stats = new LibraryStats()
        this.ranking = []
        this.filter = new Filter()
        this.selected = new Track()
        this.manager = false
        this.cursors = [new Track()]
        await this.readPage(1)
        await this.readIndex()
        this.remember()
        await this.readLists()
        this.status = 'restored'
      } else {
        if (!this.source.shareBackup) { throw new Error('Sharing unavailable') }
        const path = await this.db.backup()
        if (!this.stopped) { await this.source.shareBackup(path) }
        this.status = 'backedUp'
      }
    } catch {
      this.status = 'backupFailed'
    } finally {
      if (name) { await this.db.discardRestore(name) }
      this.restoring = false
      this.busy = false
    }
  }

  pick(folder: boolean, incremental: boolean = false): void {
    if (!this.busy && !this.stopped) {
      this.pending = this.runImport(folder, incremental)
    }
  }

  private async runImport(folder: boolean, incremental: boolean): Promise<void> {
    this.busy = true
    try {
      let files: string[]
      try {
        files = incremental ? [] : await this.source.pick(folder)
      } catch (error) {
        if (!folder) {
          throw error as Error
        }
        this.folderUnavailable = error instanceof FolderUnavailable || (error as BusinessError).code === 801
        this.status = 'folderUnavailable'
        return
      }
      if ((!incremental && files.length === 0) || this.stopped) {
        return
      }
      if (!incremental) { this.filter = new Filter() }
      this.invalidate()
      this.scanning = true
      this.processed = 0
      this.failures = 0
      this.duplicates = 0
      this.temporary = 0
      this.status = 'running'
      await this.importer.importFiles(files, folder, (scan: Scan) => {
        this.processed = scan.state === 'running' ? scan.inspected : scan.processed
        this.failures = scan.failed
        this.duplicates = scan.duplicates
        this.temporary = scan.temporary
        this.skipped = scan.skipped
        this.status = incremental && scan.state === 'done' ? 'rescanned' : scan.state
      }, incremental)
      this.cursors = [new Track()]
      clearCoverCache()
      this.favoriteRevision++
      await this.readPage(1)
      await this.readIndex()
      this.remember()
      await this.readLists()
    } catch {
      this.status = 'error'
    } finally {
      this.scanning = false
      this.busy = false
    }
  }

  importComplete(): Promise<void> { return this.pending }

  cancel(): void {
    this.importer.cancel()
  }

  stop(): Promise<void> {
    this.stopped = true
    this.cancel()
    return this.scanning ? this.pending : Promise.resolve()
  }
}
