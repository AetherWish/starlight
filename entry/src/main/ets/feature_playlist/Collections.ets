import { Store, transaction } from '../database/Store'
import { exportEntry, PlaylistImport, PlaylistResult, creditKey, trackCredit } from './PlaylistTools'

export class FavoritePreview {
  count: number = 0
  uris: string[] = []
}

export class Playlist {
  id: number = 0
  name: string = ''
  count: number = 0
  contains: boolean = false
  description: string = ''
  durationMs: number = 0
  coverRevision: number = 0
  firstUri: string = ''
  firstTrackId: number = 0
}

export class Collections {
  private store: Store

  constructor(store: Store) {
    this.store = store
  }

  favorite(id: number, value: boolean): Promise<void> {
    return this.store.run<void>(db => db.executeSql('UPDATE tracks SET favorite=? WHERE id=?', [value ? 1 : 0, id]))
  }

  preview(): Promise<FavoritePreview> {
    return this.store.run<FavoritePreview>(async db => {
      const preview = new FavoritePreview()
      const rows = await db.querySql('SELECT uri,(SELECT COUNT(*) FROM tracks WHERE in_library=1 AND favorite=1) ' +
        'FROM tracks WHERE in_library=1 AND favorite=1 ORDER BY RANDOM() LIMIT 12')
      try {
        while (rows.goToNextRow()) {
          preview.count = rows.getLong(1)
          preview.uris.push(rows.getString(0))
        }
        return preview
      } finally {
        rows.close()
      }
    })
  }

  lists(track: number): Promise<Playlist[]> {
    return this.store.run<Playlist[]>(async db => {
      const rows = await db.querySql('SELECT p.id,p.name,COUNT(t.id),MAX(CASE WHEN t.id=? THEN 1 ELSE 0 END),' +
        'p.description,COALESCE(SUM(t.duration_ms),0),' +
        "(SELECT t2.uri FROM playlist_tracks m2 JOIN tracks t2 ON t2.id=m2.track_id AND t2.in_library=1 " +
        "WHERE m2.playlist_id=p.id ORDER BY m2.position LIMIT 1) " +
        ",(SELECT m2.track_id FROM playlist_tracks m2 JOIN tracks t2 ON t2.id=m2.track_id AND t2.in_library=1 " +
        "WHERE m2.playlist_id=p.id ORDER BY m2.position LIMIT 1) " +
        ',CASE WHEN p.cover IS NULL THEN 0 ELSE p.cover_revision END FROM playlists p LEFT JOIN playlist_tracks m ON m.playlist_id=p.id ' +
        'LEFT JOIN tracks t ON t.id=m.track_id AND t.in_library=1 GROUP BY p.id ORDER BY p.display_order,p.id DESC', [track])
      const lists: Playlist[] = []
      try {
        while (rows.goToNextRow()) {
          const list = new Playlist()
          list.id = rows.getLong(0)
          list.name = rows.getString(1)
          list.count = rows.getLong(2)
          list.contains = rows.getLong(3) === 1
          list.description = rows.getString(4)
          list.durationMs = rows.getLong(5)
          list.firstUri = rows.getString(6) || ''
          list.coverRevision = rows.getLong(8)
          list.firstTrackId = rows.getLong(7)
          lists.push(list)
        }
        return lists
      } finally {
        rows.close()
      }
    })
  }

  write(name: string, id: number, tracks: number[], description: string = '', cover?: Uint8Array): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      let target = id
      if (id > 0) {
        await db.executeSql('UPDATE playlists SET name=?,description=? WHERE id=?', [name, description, id])
      } else {
        const created = await db.insert('playlists', {
          name: name, created_at: Date.now(), description: description
        })
        target = created
        // A queue may contain the same track more than once. Keep its first selected position.
        const unique = Array.from(new Set<number>(tracks))
        for (let start = 0; start < unique.length; start += 200) {
          const batch = unique.slice(start, start + 200)
          const args: number[] = []
          batch.forEach((track: number, i: number) => { args.push(created, track, start + i + 1) })
          await db.executeSql('INSERT INTO playlist_tracks(playlist_id,track_id,position) VALUES ' +
            batch.map(() => '(?,?,?)').join(','), args)
        }
      }
      if (cover !== undefined) {
        await db.executeSql('UPDATE playlists SET cover=?,cover_revision=cover_revision+1 WHERE id=?',
          [cover.length ? cover : null, target])
      }
    }))
  }

  readCover(id: number): Promise<Uint8Array> {
    return this.store.run<Uint8Array>(async db => {
      const rows = await db.querySql('SELECT cover FROM playlists WHERE id=? AND cover IS NOT NULL', [id])
      try {
        return rows.goToFirstRow() ? rows.getBlob(0) : new Uint8Array(0)
      } finally {
        rows.close()
      }
    })
  }

  // Reassign only the visible page's slots. Hidden and off-page members keep their positions.
  orderMembers(list: number, ids: number[], positions: number[]): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      for (const id of ids) {
        await db.executeSql('UPDATE playlist_tracks SET position=-id WHERE playlist_id=? AND id=?', [list, id])
      }
      for (let i = 0; i < ids.length; i++) {
        await db.executeSql('UPDATE playlist_tracks SET position=? WHERE playlist_id=? AND id=?', [positions[i], list, ids[i]])
      }
    }))
  }

  removeFavorites(ids: number[]): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      for (const id of ids) {
        await db.executeSql('UPDATE tracks SET favorite=0 WHERE id=?', [id])
      }
    }))
  }

  reverseMembers(list: number): Promise<void> {
    return this.store.run<void>(async db => {
      const rows = await db.querySql('SELECT coalesce(MAX(position),0) FROM playlist_tracks WHERE playlist_id=?', [list])
      let last = 0
      try {
        if (rows.goToFirstRow()) { last = rows.getLong(0) }
      } finally {
        rows.close()
      }
      if (last < 2) { return }
      await transaction<void>(db, async () => {
        await db.executeSql('UPDATE playlist_tracks SET position=-position WHERE playlist_id=?', [list])
        await db.executeSql('UPDATE playlist_tracks SET position=?+position WHERE playlist_id=?', [last + 1, list])
      })
    })
  }

  removeMembers(list: number, ids: number[]): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      for (const id of ids) {
        await db.executeSql('DELETE FROM playlist_tracks WHERE playlist_id=? AND id=?', [list, id])
      }
    }))
  }

  move(list: number, track: number, up: boolean): Promise<void> {
    return this.store.run<void>(async db => {
      const sql = 'SELECT a.position,b.position FROM playlist_tracks a JOIN playlist_tracks b ' +
        'ON a.playlist_id=b.playlist_id JOIN tracks t ON b.track_id=t.id ' +
        'WHERE t.in_library=1 AND a.playlist_id=? AND a.track_id=? AND b.position' +
        (up ? '<a.position ORDER BY b.position DESC' : '>a.position ORDER BY b.position ASC') + ' LIMIT 1'
      const rows = await db.querySql(sql, [list, track])
      let from = 0
      let to = 0
      try {
        if (!rows.goToFirstRow()) {
          return
        }
        from = rows.getLong(0)
        to = rows.getLong(1)
      } finally {
        rows.close()
      }
      await transaction<void>(db, async () => {
        const change = 'UPDATE playlist_tracks SET position=? WHERE playlist_id=? AND position=?'
        await db.executeSql(change, [0, list, from])
        await db.executeSql(change, [from, list, to])
        await db.executeSql(change, [to, list, 0])
      })
    })
  }

  reorder(ids: number[]): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      for (let i = 0; i < ids.length; i++) {
        await db.executeSql('UPDATE playlists SET display_order=? WHERE id=?', [i + 1, ids[i]])
      }
    }))
  }

  deleteLists(ids: number[]): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      for (const id of ids) {
        await db.executeSql('DELETE FROM playlist_tracks WHERE playlist_id=?', [id])
        await db.executeSql('UPDATE playback_queue SET playlist_id=NULL WHERE playlist_id=?', [id])
        await db.executeSql('UPDATE play_history SET playlist_id=NULL WHERE playlist_id=?', [id])
        await db.executeSql('DELETE FROM playlists WHERE id=?', [id])
      }
    }))
  }

  membership(list: number, track: number, add: boolean): Promise<void> {
    return this.store.run<void>(db => add ?
      db.executeSql('INSERT INTO playlist_tracks(playlist_id,track_id,position) ' +
        'SELECT ?,?,(SELECT COALESCE(MAX(position),0)+1 FROM playlist_tracks WHERE playlist_id=?) ' +
        'WHERE NOT EXISTS(SELECT 1 FROM playlist_tracks WHERE playlist_id=? AND track_id=?)',
        [list, track, list, list, track]) :
      db.executeSql('DELETE FROM playlist_tracks WHERE playlist_id=? AND track_id=?', [list, track]))
  }

  addMany(list: number, tracks: number[]): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      for (const track of tracks) {
        await db.executeSql('INSERT INTO playlist_tracks(playlist_id,track_id,position) ' +
          'SELECT ?,?,(SELECT COALESCE(MAX(position),0)+1 FROM playlist_tracks WHERE playlist_id=?) ' +
          'WHERE NOT EXISTS(SELECT 1 FROM playlist_tracks WHERE playlist_id=? AND track_id=?)',
          [list, track, list, list, track])
      }
    }))
  }

  importPlaylist(input: PlaylistImport): Promise<PlaylistResult> {
    return this.store.run<PlaylistResult>(async db => {
      // Locations are opaque lookup keys. Never request access to files named in a playlist.
      const matches = new Map<string, number>()
      const keys = Array.from(new Set<string>(input.locations))
      for (let i = 0; i < keys.length; i += 200) {
        const batch = keys.slice(i, i + 200)
        const rows = await db.querySql('SELECT uri,id FROM tracks WHERE in_library=1 AND uri IN (' +
          batch.map(() => '?').join(',') + ')', batch)
        try {
          while (rows.goToNextRow()) { matches.set(rows.getString(0), rows.getLong(1)) }
        } finally {
          rows.close()
        }
      }
      const wanted = new Set<string>()
      for (let i = 0; i < input.locations.length; i++) {
        if (!matches.has(input.locations[i]) && input.labels[i]) { wanted.add(creditKey(input.labels[i])) }
      }
      const byCredit = new Map<string, number>()
      if (wanted.size) {
        let cursor = 0
        while (true) {
          const page = await db.querySql('SELECT id,title,artist FROM tracks WHERE in_library=1 AND id>? ORDER BY id LIMIT 500', [cursor])
          let count = 0
          try {
            while (page.goToNextRow()) {
              cursor = page.getLong(0)
              const key = trackCredit(page.getString(1), page.getString(2))
              // Zero marks an ambiguous credit, including two recordings of the same song.
              if (wanted.has(key)) { byCredit.set(key, byCredit.has(key) ? 0 : cursor) }
              count++
            }
          } finally {
            page.close()
          }
          if (count < 500) { break }
        }
      }
      const result = new PlaylistResult()
      const tracks: number[] = []
      for (let i = 0; i < input.locations.length; i++) {
        const uri = input.locations[i]
        const id = matches.get(uri) || byCredit.get(creditKey(input.labels[i])) || 0
        if (id) { tracks.push(id) }
        else { result.missing.push(input.labels[i] || uri.slice(uri.lastIndexOf('/') + 1) || '—') }
      }
      result.added = tracks.length
      if (!tracks.length) { return result }
      return transaction<PlaylistResult>(db, async () => {
        const list = await db.insert('playlists', { name: input.name, created_at: Date.now(), description: '' })
        for (let start = 0; start < tracks.length; start += 100) {
          const batch = tracks.slice(start, start + 100)
          const args: number[] = []
          for (let j = 0; j < batch.length; j++) { args.push(list, batch[j], start + j + 1) }
          await db.executeSql('INSERT INTO playlist_tracks(playlist_id,track_id,position) VALUES ' +
            batch.map(() => '(?,?,?)').join(','), args)
        }
        return result
      })
    })
  }

  exportLines(list: number, plain: boolean): Promise<string[]> {
    return this.store.run<string[]>(async db => {
      const lines: string[] = []
      let position = -1
      while (true) {
        const rows = await db.querySql('SELECT t.uri,t.title,t.artist,t.duration_ms,m.position FROM playlist_tracks m ' +
          'JOIN tracks t ON t.id=m.track_id WHERE m.playlist_id=? AND t.in_library=1 AND m.position>? ' +
          'ORDER BY m.position LIMIT 200', [list, position])
        let count = 0
        try {
          while (rows.goToNextRow()) {
            lines.push(exportEntry(rows.getString(1), rows.getString(2), rows.getLong(3), rows.getString(0), plain))
            position = rows.getLong(4)
            count++
          }
        } finally {
          rows.close()
        }
        if (count < 200) { return lines }
      }
    })
  }
}
