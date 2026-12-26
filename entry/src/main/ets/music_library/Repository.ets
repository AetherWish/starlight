import { MOMENT_ENTRY } from '../database/Schema'
import { PlayOriginInfo } from '../playback_service/Origin'
import { periodStart } from '../feature_stats/Periods'
import { relationalStore as rdb } from '@kit.ArkData'
import { Edit, QueueRow } from '../playback_service/Policy'
import { Store, transaction, indexGroups } from '../database/Store'
import { artistNames } from './Artists'
import { RESOLVE_ALBUM, CHECKPOINT, RECORD_PLAY, albumSummary, LibraryGroup, Filter, ITEM, UPSERT_TRACK, UPDATE_TAGS, SCAN_ROOTS, resultCount, selection, titleIndex as titleIndexQuery } from '../database/Schema'
import { Candidate, IndexBucket, QueueItem, Scan, Track, Root, SourceTrack } from './Models'
import { titleKey } from './TitleKey'

export interface IMusicRepository {
  attachMissing?(uri: string, text: string): Promise<void>
  page(after: Track, filter: Filter): Promise<Track[]>
  roots(after: number): Promise<Root[]>
  fingerprint(uri: string): Promise<number[]>
  sourceTracks(id: number, after: number): Promise<SourceTrack[]>
  begin(): Promise<number>
  remove(id: number): Promise<void>
  commit(scan: Scan, batch: Candidate[]): Promise<void>
  finish(scan: Scan): Promise<void>
  retained(root: string): Promise<boolean>
}

export interface IPlaybackQueue {
  neighbor?(id: number, delta: number): Promise<number>
  marked?(current: number): Promise<number>
  liked?(id: number, toggle: boolean): Promise<boolean>
  played?(id: number, entry?: number): Promise<void>
  totals?(id: number): Promise<number[]>
  start(track: number, filter: Filter, originKind?: number, originName?: string): Promise<QueueItem>
  at(position: number): Promise<QueueItem>
  entries(page: number, shuffled?: boolean): Promise<QueueRow[]>
  edit(action: Edit, target: number, current: number, rest?: number[], origin?: PlayOriginInfo): Promise<QueueItem>
  shuffle?(): Promise<void>
  reorder?(entry: number, position: number, current: number): Promise<QueueItem>
  removeMany?(entries: number[], current: number): Promise<QueueItem | undefined>
  momentEntry?(track: number, current: number, verify: (root: string, uri: string) => Promise<boolean>): Promise<QueueItem>
  byId?(entry: number): Promise<QueueItem>
  clear?(): Promise<void>
  consumeNext?(entry: number): Promise<void>
  last(): Promise<QueueItem | undefined>
  save(entry: number, ms: number, originKind?: number, originName?: string): Promise<void>
}

async function scalar(db: rdb.RdbStore, sql: string, args: rdb.ValueType[]): Promise<number> {
  try {
    const rows = await db.querySql(sql, args)
    try {
      return rows.goToFirstRow() ? rows.getLong(0) : 0
    } finally {
      rows.close()
    }
  } catch {
    throw new Error('Library lookup failed')
  }
}

async function readItem(db: rdb.RdbStore, where: string, value: number): Promise<QueueItem> {
  try {
    const rows = await db.querySql(ITEM + where, [value])
    try {
      if (!rows.goToFirstRow()) {
        console.error('Queue lookup missed')
        throw new Error('Queue entry unavailable')
      }
      const entry = new QueueItem()
      entry.id = rows.getLong(0)
      entry.position = rows.getLong(1)
      entry.uri = rows.getString(2)
      entry.title = rows.getString(3)
      entry.root = rows.getString(4)
      entry.saved = rows.getLong(5) === 1
      entry.count = rows.getLong(6)
      entry.artist = rows.getString(8)
      entry.trackId = rows.getLong(7)
      entry.originKind = rows.getLong(9)
      entry.originName = rows.getString(10)
      entry.nextQueued = rows.getLong(11) > 0
      entry.album = rows.getString(12)
      entry.originList = rows.getLong(13)
      entry.originAlbum = rows.getLong(14)
      entry.originFolder = rows.getString(15)
      return entry
    } finally {
      rows.close()
    }
  } catch {
    throw new Error('Queue item lookup failed')
  }
}


export class Repository implements IMusicRepository, IPlaybackQueue {
  private store: Store

  constructor(store: Store) {
    this.store = store
  }

  attachMissing(uri: string, text: string): Promise<void> {
    return this.store.run<void>(db => db.executeSql(
      "INSERT INTO lyrics(track_id,kind,content) SELECT id,'sidecar',? FROM tracks WHERE uri=? AND in_library=1 " +
      "AND NOT EXISTS(SELECT 1 FROM lyrics WHERE track_id=tracks.id) " +
      "AND NOT EXISTS(SELECT 1 FROM lyric_files WHERE audio=tracks.uri AND length(content)>0) " +
      "AND NOT EXISTS(SELECT 1 FROM lyric_unlinked WHERE audio=tracks.uri)", [text, uri]))
  }

  liked(id: number, toggle: boolean): Promise<boolean> {
    return this.store.run<boolean>(async db => {
      if (toggle) {
        await db.executeSql('UPDATE tracks SET favorite=1-favorite WHERE id=? AND in_library=1', [id])
      }
      return await scalar(db, 'SELECT favorite FROM tracks WHERE id=?', [id]) === 1
    })
  }

  played(id: number, entry: number = 0): Promise<void> {
    return this.store.run<void>(db => db.executeSql(RECORD_PLAY, [id, Date.now(), entry, id]))
  }

  totals(id: number): Promise<number[]> {
    return this.store.run<number[]>(async db => {
      const values: number[] = []
      const now = new Date()
      for (let i = 0; i < 4; i++) {
        const start = periodStart(i, 0, now)
        values.push(await scalar(db, 'SELECT COUNT(*) FROM play_history WHERE track_id=? AND played_at>=? AND played_at<?', [id, start, periodStart(i, 1, now)]))
      }
      return values
    })
  }

  albumForTrack(trackId: number): Promise<number> {
    return this.store.run<number>(db => scalar(db,
      'SELECT coalesce(album_id,0) FROM tracks WHERE id=? AND in_library=1', [trackId]))
  }

  albumGroup(id: number): Promise<LibraryGroup | undefined> {
    const filter = new Filter()
    filter.scope = -3
    return this.groups(filter, 1, id).then(groups => groups[0])
  }

  groups(filter: Filter, page: number, albumId: number = -1): Promise<LibraryGroup[]> {
    return this.store.run<LibraryGroup[]>(async (db) => {
      const q = albumId >= 0 ? albumSummary(albumId) : selection(filter, false, '', (page - 1) * 50)
      const rows = await db.querySql(q.sql, q.args)
      const list: LibraryGroup[] = []
      try {
        while (rows.goToNextRow()) {
          const group = new LibraryGroup()
          group.name = rows.getString(0)
          if (filter.scope === -4) {
            group.folder = group.name
            const parts = group.folder.split('/').filter(part => part.length > 0)
            const name = parts[parts.length - 1] || ''
            try {
              group.name = decodeURIComponent(name)
              if (parts.length > 3) { group.owner = decodeURIComponent(parts[parts.length - 2]) }
            } catch { group.name = name }
          } else {
            group.owner = rows.getString(1)
          }
          group.albumId = rows.getLong(2)
          group.count = rows.getLong(3)
          group.coverUri = rows.getString(4)
          group.duration = rows.getLong(5)
          group.numbered = rows.getLong(6) > 0
          list.push(group)
        }
        return list
      } finally {
        rows.close()
      }
    })
  }

  locate(filter: Filter, id: number): Promise<number> {
    const q = selection(filter, false, '', 0, id)
    return this.store.run<number>(db => scalar(db, q.sql, q.args))
  }

  total(filter: Filter): Promise<number> {
    return this.store.run<number>(async db => {
      const q = resultCount(filter)
      const rows = await db.querySql(q.sql, q.args)
      try {
        return rows.goToNextRow() ? rows.getLong(0) : 0
      } finally {
        rows.close()
      }
    })
  }

  titleIndex(filter: Filter): Promise<IndexBucket[]> {
    return this.store.run<IndexBucket[]>(async (db) => {
      const q = titleIndexQuery(filter)
      const rows = await db.querySql(q.sql, q.args)
      const list: IndexBucket[] = []
      try {
        while (rows.goToNextRow()) {
          const item = new IndexBucket()
          item.key = rows.getString(0)
          item.position = rows.getLong(1)
          list.push(item)
        }
      } finally {
        rows.close()
      }
      // The jump bar always reads '#' followed by A-Z, regardless of list direction.
      list.sort((left: IndexBucket, right: IndexBucket) => {
        if (left.key === right.key) { return 0 }
        if (left.key === '#') { return -1 }
        if (right.key === '#') { return 1 }
        return left.key < right.key ? -1 : 1
      })
      return list
    })
  }

  page(after: Track, filter: Filter, offset: number = 0): Promise<Track[]> {
    return this.store.run<Track[]>(async (db) => {
      const q = selection(filter, false, after.cursor, after.id)
      if (offset > 0) {
        q.sql += ' OFFSET ?'
        q.args.push(offset)
      }
      const rows = await db.querySql(q.sql, q.args)
      const list: Track[] = []
      try {
        while (rows.goToNextRow()) {
          const item = new Track()
          item.id = rows.getLong(0)
          item.title = rows.getString(1)
          item.artist = rows.getString(2)
          item.duration = rows.getLong(3)
          item.favorite = rows.getLong(4) === 1
          item.albumName = rows.getString(5)
          item.coverUri = rows.getString(8)
          item.owner = rows.getString(7)
          item.cursor = q.numeric ? rows.getLong(6) : rows.getString(6)
          item.addedAt = rows.getLong(9)
          item.trackNo = rows.getLong(10)
          item.discNo = rows.getLong(11)
          item.memberId = rows.getLong(12)
          list.push(item)
        }
        return list
      } finally {
        rows.close()
      }
    })
  }

  remove(id: number): Promise<void> {
    return this.removeTracks([id])
  }

  removeTracks(ids: number[]): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      for (const id of ids) {
        await db.executeSql('INSERT OR IGNORE INTO excluded_files SELECT uri FROM tracks WHERE id=?', [id])
        // Preserve queue snapshots and any personal data still referencing this track.
        await db.executeSql('UPDATE tracks SET in_library=0 WHERE id=?', [id])
        const removable = 'SELECT id FROM tracks WHERE id=? AND favorite=0 AND edited=0 ' +
          'AND NOT EXISTS(SELECT 1 FROM playback_queue WHERE track_id=tracks.id) ' +
          'AND NOT EXISTS(SELECT 1 FROM playlist_tracks WHERE track_id=tracks.id) ' +
          'AND NOT EXISTS(SELECT 1 FROM play_history WHERE track_id=tracks.id) ' +
          'AND NOT EXISTS(SELECT 1 FROM moments WHERE track_id=tracks.id) ' +
          'AND NOT EXISTS(SELECT 1 FROM lyrics WHERE track_id=tracks.id)'
        await db.executeSql('DELETE FROM track_artists WHERE track_id IN (' + removable + ')', [id])
        await db.executeSql('DELETE FROM tracks WHERE id IN (' + removable + ')', [id])
      }
    }))
  }

  coverRoot(uri: string): Promise<string> {
    return this.store.run<string>(async db => {
      const rows = await db.querySql('SELECT s.root_uri FROM tracks t JOIN sources s ON s.id=t.source_id ' +
        'WHERE t.uri=? AND t.in_library=1 AND s.persistent=1 LIMIT 1', [uri])
      try {
        return rows.goToFirstRow() ? rows.getString(0) : ''
      } finally {
        rows.close()
      }
    })
  }

  retained(root: string): Promise<boolean> {
    return this.store.run<boolean>(async db =>
      (await scalar(db, 'SELECT id FROM sources WHERE root_uri=?', [root])) > 0)
  }

  begin(): Promise<number> {
    return this.store.run<number>(db => db.insert('scan_tasks', { started: Date.now(), state: 'running' }))
  }

  finish(scan: Scan): Promise<void> {
    return this.store.run<void>(db => db.executeSql('UPDATE scan_tasks SET state=? WHERE id=?', [scan.state, scan.id]))
  }

  roots(after: number): Promise<Root[]> {
    return this.store.run<Root[]>(async db => {
      const rows = await db.querySql(SCAN_ROOTS, [after])
      const page: Root[] = []
      try {
        while (rows.goToNextRow()) {
          const root = new Root()
          root.id = rows.getLong(0)
          root.uri = rows.getString(1)
          root.persistent = rows.getLong(2) === 1
          root.maxId = rows.getLong(4)
          root.folder = rows.getLong(3) === 1
          page.push(root)
        }
        return page
      } finally {
        rows.close()
      }
    })
  }

  sourceTracks(id: number, after: number): Promise<SourceTrack[]> {
    return this.store.run<SourceTrack[]>(async db => {
      const rows = await db.querySql('SELECT id,uri FROM tracks WHERE source_id=? AND in_library=1 AND id>? ORDER BY id LIMIT 128', [id, after])
      const page: SourceTrack[] = []
      try {
        while (rows.goToNextRow()) {
          const row = new SourceTrack()
          row.id = rows.getLong(0)
          row.uri = rows.getString(1)
          page.push(row)
        }
        return page
      } finally {
        rows.close()
      }
    })
  }

  fingerprint(uri: string): Promise<number[]> {
    return this.store.run<number[]>(async db => {
      const rows = await db.querySql('SELECT -1,0,0 FROM excluded_files WHERE uri=? UNION ALL SELECT size,mtime,id FROM tracks WHERE uri=? LIMIT 1', [uri, uri])
      try {
        return rows.goToFirstRow() ? [rows.getLong(0), rows.getLong(1), rows.getLong(2)] : [0, 0, 0]
      } finally {
        rows.close()
      }
    })
  }

  editTags(id: number, title: string, artist: string, album: string, owner: string): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      const rows = await db.querySql('SELECT uri FROM tracks WHERE id=? AND in_library=1', [id])
      const song = new Candidate()
      try {
        if (!title.trim() || !rows.goToFirstRow()) {
          throw new Error('Invalid edit')
        }
        song.uri = rows.getString(0)
      } finally {
        rows.close()
      }
      song.artist = artist.trim()
      song.album = album.trim()
      song.albumArtist = owner.trim() || song.artist
      await this.album(db, song, song.albumArtist)
      await db.executeSql(UPDATE_TAGS, [title.trim(), titleKey(title.trim()), song.artist, song.album, song.albumArtist, id])
      await indexGroups(db, song.uri, song.artist, song.album)
    }))
  }

  private async album(db: rdb.RdbStore, song: Candidate, owner: string): Promise<void> {
    try {
      if (song.album) {
        await db.executeSql('INSERT OR IGNORE INTO albums(title,album_artist) VALUES(?,?)', [song.album, owner])
        if (owner) {
          await db.executeSql('INSERT OR IGNORE INTO artists(name) VALUES(?)', [owner])
          await db.executeSql('INSERT OR IGNORE INTO album_artists SELECT a.id,r.id,0 FROM albums a,artists r ' +
            'WHERE a.title=? AND a.album_artist=? AND r.name=?', [song.album, owner, owner])
        }
      }
    } catch {
      throw new Error('Album indexing failed')
    }
  }

  private async upsert(db: rdb.RdbStore, song: Candidate): Promise<boolean> {
    try {
      const duplicate = await scalar(db, 'SELECT id FROM tracks WHERE uri=? AND in_library=1', [song.uri]) > 0
      await db.executeSql('INSERT OR IGNORE INTO sources(root_uri,persistent) VALUES(?,?)',
        [song.root, song.persistent ? 1 : 0])
      if (song.persistent) {
        await db.executeSql('UPDATE sources SET persistent=1 WHERE root_uri=?', [song.root])
      }
      await db.executeSql('DELETE FROM excluded_files WHERE uri=?', [song.uri])
      const edited = await scalar(db, 'SELECT edited FROM tracks WHERE uri=?', [song.uri]) === 1
      if (edited) {
        await db.executeSql('UPDATE tracks SET in_library=1,duration_ms=?,size=?,mtime=?,track_no=?,disc_no=?,source_id=CASE WHEN ?=1 THEN (SELECT id FROM sources WHERE root_uri=?) ELSE source_id END WHERE uri=?',
          [song.duration, song.size, song.mtime, song.trackNo, song.discNo, song.persistent ? 1 : 0, song.root, song.uri])
      } else {
        const credits = song.album && !song.albumArtist ? artistNames(song.artist) : []
        const owner = song.albumArtist || credits[0] || song.artist
        await this.album(db, song, owner)
        await db.executeSql(UPSERT_TRACK,
          [song.root, song.uri, song.title, titleKey(song.title), song.artist, song.album, owner, song.discNo, song.trackNo, song.duration, song.size, song.mtime,
            Date.now(), credits.length > 1 ? 1 : 0, song.persistent ? 1 : 0])
        await indexGroups(db, song.uri, song.artist, song.album)
      }
      await db.executeSql("DELETE FROM lyrics WHERE kind='embedded' AND track_id=(SELECT id FROM tracks WHERE uri=?)", [song.uri])
      if (song.sidecar && !song.embedded) {
        await db.executeSql("INSERT INTO lyrics(track_id,kind,content) SELECT id,'sidecar',? FROM tracks WHERE uri=? " +
          "AND NOT EXISTS(SELECT 1 FROM lyrics WHERE track_id=tracks.id) AND NOT EXISTS(SELECT 1 FROM lyric_unlinked WHERE audio=tracks.uri)",
          [song.sidecar, song.uri])
      }
      if (song.embedded) {
        await db.executeSql("DELETE FROM lyrics WHERE kind='sidecar' AND track_id=(SELECT id FROM tracks WHERE uri=?)", [song.uri])
        await db.executeSql("INSERT INTO lyrics(track_id,kind,content) SELECT id,'embedded',? FROM tracks WHERE uri=?",
          [song.embedded, song.uri])
      }
      return duplicate
    } catch {
      throw new Error('Track indexing failed')
    }
  }

  commit(scan: Scan, batch: Candidate[]): Promise<void> {
    return this.store.run<void>(async db => {
      let failures = 0
      let repeats = 0
      let temporary = 0
      await transaction<void>(db, async () => {
        const albums = new Set<string>()
        for (const song of batch) {
          if (song.failure) {
            failures++
            await db.insert('scan_errors', { task_id: scan.id, uri: song.uri, reason: song.failure })
          } else {
            if (song.album) { albums.add(song.album) }
            if (await this.upsert(db, song)) {
              repeats++
            }
            if (!song.persistent) {
              temporary++
            }
          }
        }
        for (const title of albums) {
          await db.executeSql(RESOLVE_ALBUM, [title, title])
        }
        await db.executeSql('UPDATE scan_tasks SET processed=?,failed=?,duplicates=?,temporary=? WHERE id=?',
          [scan.processed + batch.length, scan.failed + failures, scan.duplicates + repeats, scan.temporary + temporary, scan.id])
      })
      scan.processed += batch.length
      scan.failed += failures
      scan.duplicates += repeats
      scan.temporary += temporary
    })
  }

  momentEntry(track: number, current: number, verify: (root: string, uri: string) => Promise<boolean>): Promise<QueueItem> {
    return this.store.run<QueueItem>(async db => {
      const rows = await db.querySql('SELECT s.root_uri,t.uri FROM tracks t JOIN sources s ON t.source_id=s.id ' +
        'WHERE t.id=? AND t.in_library=1', [track])
      let root = ''
      let uri = ''
      try {
        if (!rows.goToFirstRow()) { throw new Error('Missing track') }
        root = rows.getString(0)
        uri = rows.getString(1)
      } finally { rows.close() }
      if (!await verify(root, uri)) { throw new Error('Unavailable') }
      const pos = await scalar(db, 'SELECT position FROM playback_queue WHERE id=?', [current])
      const found = await scalar(db, MOMENT_ENTRY, [track, current, pos])
      if (found) { return readItem(db, 'q.id=?', found) }
      await transaction<void>(db, async () => {
        await db.executeSql('UPDATE playback_queue SET position=-position WHERE position>?', [pos])
        await db.executeSql('UPDATE playback_queue SET position=1-position WHERE position<0')
        await db.executeSql('INSERT INTO playback_queue(track_id,position,shuffle_rank) VALUES(?,?,random())',
          [track, pos + 1])
      })
      return readItem(db, 'q.position=?', pos + 1)
    })
  }

  start(track: number, filter: Filter, originKind: number = 0, originName: string = ''): Promise<QueueItem> {
    return this.store.run<QueueItem>(async db => {
      if (!await scalar(db, 'SELECT id FROM tracks WHERE id=? AND in_library=1', [track])) {
        throw new Error('Track unavailable')
      }
      await transaction<void>(db, async () => {
        await db.executeSql('DELETE FROM playback_state')
        await db.executeSql('DELETE FROM playback_queue')
        const q = selection(filter, true)
        await db.executeSql(q.sql, q.args)
        await db.executeSql('UPDATE playback_queue SET shuffle_rank=random(),playlist_id=?,origin_folder=?,origin_kind=?,origin_name=?,origin_album=?',
          [filter.scope > 0 ? filter.scope : null, filter.group?.folder || '', originKind, originName, filter.group?.albumId || 0])
        await db.executeSql('INSERT INTO playback_state(slot,entry_id,position_ms,origin_kind,origin_name) ' +
          'SELECT 1,id,0,?,? FROM playback_queue WHERE track_id=?', [originKind, originName, track])
      })
      return readItem(db, 'q.track_id=?', track)
    })
  }

  neighbor(id: number, delta: number): Promise<number> {
    return this.store.run<number>(async db => {
      const order = delta < 0 ? ' DESC' : ' ASC'
      const cmp = delta < 0 ? '<' : '>'
      const sort = ' ORDER BY coalesce(shuffle_rank,id)' + order + ',id' + order + ' LIMIT 1'
      const pos = await scalar(db, 'SELECT position FROM playback_queue WHERE (coalesce(shuffle_rank,id),id)' +
        cmp + '(SELECT coalesce(shuffle_rank,id),id FROM playback_queue WHERE id=?)' + sort, [id])
      return pos || await scalar(db, 'SELECT position FROM playback_queue' + sort, [])
    })
  }

  entries(page: number, shuffled?: boolean): Promise<QueueRow[]> {
    return this.store.run<QueueRow[]>(async db => {
      const rows = await db.querySql('SELECT q.id,q.position,t.title,q.track_id,q.next_mark FROM playback_queue q JOIN tracks t ' +
        'ON q.track_id=t.id ORDER BY ' + (shuffled ? 'coalesce(q.shuffle_rank,q.id),q.id' : 'q.position') +
        ' LIMIT 40 OFFSET ?', [(page - 1) * 40])
      const result: QueueRow[] = []
      try {
        while (rows.goToNextRow()) {
          const row = new QueueRow()
          row.id = rows.getLong(0)
          row.position = rows.getLong(1)
          row.title = rows.getString(2)
          row.trackId = rows.getLong(3)
          row.nextQueued = rows.getLong(4) === 1
          result.push(row)
        }
        return result
      } finally {
        rows.close()
      }
    })
  }

  edit(action: Edit, target: number, current: number, rest: number[] = [], origin: PlayOriginInfo = new PlayOriginInfo()): Promise<QueueItem> {
    return this.store.run<QueueItem>(async db => {
      const active = await readItem(db, 'q.id=?', current)
      const adding = action === Edit.Next || action === Edit.Append
      const pos = adding ? 0 : await scalar(db, 'SELECT position FROM playback_queue WHERE id=?', [target])
      await transaction<void>(db, async () => {
        if (action === Edit.KeepCurrent) {
          await db.executeSql('DELETE FROM playback_queue WHERE id<>?', [current])
          await db.executeSql('UPDATE playback_queue SET position=1 WHERE id=?', [current])
          await db.executeSql('UPDATE playback_queue SET next_mark=0 WHERE id=?', [current])
        } else if (adding) {
          const insert = action === Edit.Next ? active.position + 1 : active.count + 1
          if (action === Edit.Next) {
            await db.executeSql('UPDATE playback_queue SET next_mark=0')
          }
          // Negative positions keep the UNIQUE constraint valid during the shift.
          await db.executeSql('UPDATE playback_queue SET position=-position WHERE position>=?', [insert])
          const tracks = [target].concat(rest)
          await db.executeSql('UPDATE playback_queue SET position=?-position WHERE position<0', [tracks.length])
          for (let i = 0; i < tracks.length; i++) {
            await db.executeSql('INSERT INTO playback_queue(track_id,position,shuffle_rank,next_mark,origin_kind,' +
              'origin_name,playlist_id,origin_album,origin_folder) VALUES(?,?,random(),?,?,?,?,?,?)',
              [tracks[i], insert + i, action === Edit.Next ? 1 : 0, origin.kind, origin.name,
                origin.playlistId || null, origin.albumId, origin.folder])
          }
        } else if (pos && action === Edit.Remove && target !== current) {
          await db.executeSql('DELETE FROM playback_queue WHERE id=?', [target])
          await db.executeSql('UPDATE playback_queue SET position=-position WHERE position>?', [pos])
          await db.executeSql('UPDATE playback_queue SET position=-position-1 WHERE position<0')
        } else if (pos && (action === Edit.Up || action === Edit.Down)) {
          const neighbor = pos + (action === Edit.Up ? -1 : 1)
          if (neighbor >= 1 && neighbor <= active.count) {
            await db.executeSql('UPDATE playback_queue SET position=0 WHERE id=?', [target])
            await db.executeSql('UPDATE playback_queue SET position=? WHERE position=?', [pos, neighbor])
            await db.executeSql('UPDATE playback_queue SET position=? WHERE id=?', [neighbor, target])
          }
        }
      })
      return readItem(db, 'q.id=?', current)
    })
  }

  at(position: number): Promise<QueueItem> {
    return this.store.run<QueueItem>(db => readItem(db, 'q.position=?', position))
  }

  marked(current: number): Promise<number> {
    return this.store.run<number>(db => scalar(db,
      'SELECT position FROM playback_queue WHERE next_mark=1 AND id<>? ORDER BY position LIMIT 1', [current]))
  }

  shuffle(): Promise<void> {
    return this.store.run<void>(async db => {
      await db.executeSql('UPDATE playback_queue SET shuffle_rank=random()')
    })
  }

  reorder(entry: number, position: number, current: number): Promise<QueueItem> {
    return this.store.run<QueueItem>(async db => {
      const active = await readItem(db, 'q.id=?', current)
      if (position < 1 || position > active.count) {
        return active
      }
      const ids: number[] = []
      try {
        const rows = await db.querySql('SELECT id FROM playback_queue ORDER BY position')
        while (rows.goToNextRow()) {
          ids.push(rows.getLong(0))
        }
        rows.close()
      } catch {
        throw new Error('Queue lookup failed')
      }
      const from = ids.indexOf(entry)
      if (from < 0 || from === position - 1) {
        return active
      }
      ids.splice(from, 1)
      ids.splice(position - 1, 0, entry)
      await transaction<void>(db, async () => {
        // Positions only: shuffle_rank and pending next markers stay bound to their entries.
        await db.executeSql('UPDATE playback_queue SET position=-position')
        for (let i = 0; i < ids.length; i++) {
          await db.executeSql('UPDATE playback_queue SET position=? WHERE id=?', [i + 1, ids[i]])
        }
      })
      return readItem(db, 'q.id=?', current)
    })
  }

  byId(entry: number): Promise<QueueItem> {
    return this.store.run<QueueItem>(db => readItem(db, 'q.id=?', entry))
  }

  clear(): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      await db.executeSql('DELETE FROM playback_queue')
      await db.executeSql('DELETE FROM playback_state')
    }))
  }

  removeMany(entries: number[], current: number): Promise<QueueItem | undefined> {
    return this.store.run<QueueItem | undefined>(async db => {
      const ids = entries.filter((id, index) => id > 0 && entries.indexOf(id) === index)
      if (ids.length === 0) {
        return readItem(db, 'q.id=?', current)
      }
      const ordered: number[] = []
      try {
        const rows = await db.querySql('SELECT id FROM playback_queue ORDER BY position')
        while (rows.goToNextRow()) {
          ordered.push(rows.getLong(0))
        }
        rows.close()
      } catch {
        throw new Error('Queue lookup failed')
      }
      const keep = ordered.filter(id => !ids.includes(id))
      const removingCurrent = ids.includes(current)
      await transaction<void>(db, async () => {
        const marks = ids.map(() => '?').join(',')
        await db.executeSql('DELETE FROM playback_queue WHERE id IN (' + marks + ')', ids)
        if (removingCurrent) {
          await db.executeSql('DELETE FROM playback_state')
        }
        // Compact positions in a second phase so UNIQUE(position) never collides while rows move.
        await db.executeSql('UPDATE playback_queue SET position=-position')
        for (let i = 0; i < keep.length; i++) {
          await db.executeSql('UPDATE playback_queue SET position=? WHERE id=?', [i + 1, keep[i]])
        }
      })
      if (removingCurrent) {
        return undefined
      }
      return readItem(db, 'q.id=?', current)
    })
  }

  consumeNext(entry: number): Promise<void> {
    return this.store.run<void>(async db => {
      await db.executeSql('UPDATE playback_queue SET next_mark=0 WHERE id=?', [entry])
    })
  }

  last(): Promise<QueueItem | undefined> {
    return this.store.run<QueueItem | undefined>(async db => {
      await db.executeSql('UPDATE playback_queue SET shuffle_rank=random() WHERE shuffle_rank IS NULL')
      const id = await scalar(db, 'SELECT entry_id FROM playback_state WHERE slot=1', [])
      if (!id) {
        return undefined
      }
      const item = await readItem(db, 'q.id=?', id)
      item.elapsed = await scalar(db, 'SELECT position_ms FROM playback_state WHERE slot=1', [])
      return item
    })
  }

  save(entry: number, ms: number, originKind: number = 0, originName: string = ''): Promise<void> {
    return this.store.run<void>(db => db.executeSql(CHECKPOINT,
      [entry, Math.max(0, Math.floor(ms)), originKind, originName]))
  }
}
