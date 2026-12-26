// Host-side SQL consistency check. HarmonyOS integration is exercised separately.
import { DatabaseSync } from 'node:sqlite'
import { stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'

const source = readFileSync(new URL('../entry/src/main/ets/database/Schema.ets', import.meta.url), 'utf8')
const { V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14, V15, V16, V17, V18, V19, MOMENT_ENTRY, RESOLVE_ALBUM, GROUP_COUNT_SORT, UPSERT_TRACK, UPDATE_TAGS, SCAN_ROOTS, Filter, supportsTitleIndex, resultCount, selection, titleIndex, ITEM, RECORD_PLAY, CHECKPOINT } = await import('data:text/javascript,' +
  encodeURIComponent(stripTypeScriptTypes(source)))
for (const sort of [0, 1, 2, 3, 4, 5]) {
  for (const reverse of [false, true]) {
    const view = new Filter()
    view.sort = sort
    view.reverse = reverse
    assert.equal(supportsTitleIndex(view), sort === 0 && !reverse)
  }
}

// V14 has no album-artist provenance. Re-read ambiguous tags without overriding edits.
{
  const db = new DatabaseSync(':memory:')
  for (const migration of [V1,V2,V3,V4,V5,V6,V7,V8,V9,V10,V11,V12,V13,V14]) {
    for (const sql of migration) db.exec(sql)
  }
  db.exec("INSERT INTO sources VALUES(1,'test',1); INSERT INTO albums VALUES(1,'Quartet','Guest / Lead'),(2,'Quartet','Explicit')")
  db.exec("INSERT INTO artists(id,name) VALUES(1,'Guest'),(2,'Lead')")
  for (const id of [1,2,3]) {
    db.prepare("INSERT INTO tracks(id,source_id,uri,title,artist,album_id,duration_ms,mtime,album_key,edited) VALUES(?,1,?,'Song','Guest / Lead',?,100,123,'quartet',?)")
      .run(id, String(id), id === 3 ? 2 : 1, id === 2 ? 1 : 0)
    db.prepare('INSERT INTO track_artists VALUES(?,1,0),(?,2,1)').run(id,id)
  }
  for (const sql of V15) db.exec(sql)
  assert.deepEqual(db.prepare('SELECT mtime FROM tracks ORDER BY id').all().map(x=>x.mtime), [null,123,123])
  db.close()
}

// Exercise the same insert and conflict paths as a non-edited file import.
{
  const db = new DatabaseSync(':memory:')
  for (const sql of [...V1, ...V2, ...V3, ...V4, ...V5, ...V6, ...V7, ...V8, ...V9, ...V10, ...V11, ...V12, ...V13, ...V14, ...V15, ...V16, ...V17, ...V18, ...V19]) db.exec(sql)
  db.exec("INSERT INTO sources VALUES(1,'single',0),(2,'directory',1); INSERT INTO albums VALUES(1,'Album','Owner')")
  assert.ok(db.prepare('PRAGMA table_info(play_history)').all().some(c => c.name === 'playlist_id'))
  const write = db.prepare(UPSERT_TRACK)
  write.run('single', 'single', 'Title', 'title', 'Artist', 'Album', 'Owner', 2, 3, 9000, 80, 456, 123, 0, 0)
  const read = db.prepare('SELECT source_id,title_key,album_id,disc_no,track_no,duration_ms,size,mtime,added_at FROM tracks')
  assert.deepEqual(Object.values(read.get()), [1, 'title', 1, 2, 3, 9000, 80, 456, 123])
  write.run('directory', 'single', 'New', 'new', '', '', '', 0, 0, 7500, 90, 789, 999, 0, 1)
  assert.deepEqual(read.all().map(Object.values), [[2, 'new', null, 0, 0, 7500, 90, 789, 123]])
  db.exec("INSERT INTO playlists(id,name) VALUES(1,'One'),(2,'Two')")
  db.exec("INSERT INTO playlist_tracks(playlist_id,track_id,position) VALUES(1,1,1),(2,1,1)")
  db.exec("INSERT INTO playback_queue(track_id,position,playlist_id) VALUES(1,1,1),(1,2,NULL)")
  db.exec("INSERT INTO albums VALUES(2,'Quartet','Guest'),(3,'Quartet','Lead'),(4,'Quartet','Explicit')")
  db.exec("INSERT INTO artists(id,name) VALUES(1,'Guest'),(2,'Lead')")
  for (const [uri, owner, inferred] of [['duet','Guest',1],['tagged','Explicit',0]]) {
    write.run('single', uri, uri, uri, 'Guest / Lead', 'Quartet', owner, 1, 12, 100, 1, 1, 1, inferred, 0)
    db.prepare("INSERT INTO track_artists SELECT id,1,0 FROM tracks WHERE uri=? UNION ALL SELECT id,2,1 FROM tracks WHERE uri=?").run(uri,uri)
  }
  const resolve = db.prepare(RESOLVE_ALBUM)
  resolve.run('Quartet','Quartet')
  assert.equal(db.prepare("SELECT album_id FROM tracks WHERE uri='duet'").get().album_id, 2)
  write.run('single','solo','solo','solo','Lead','Quartet','Lead',1,1,100,1,1,1,0,0)
  resolve.run('Quartet','Quartet')
  assert.deepEqual(db.prepare("SELECT album_id FROM tracks WHERE uri IN ('duet','tagged') ORDER BY uri").all().map(x=>x.album_id), [3,4])
  const record = db.prepare(RECORD_PLAY)
  record.run(1, 1000, 1, 1)
  record.run(1, 2000, 2, 1)
  db.exec('DELETE FROM playlist_tracks WHERE playlist_id=1')
  assert.deepEqual(db.prepare('SELECT playlist_id FROM play_history ORDER BY id').all().map(r => r.playlist_id), [1, null])
  db.close()
  console.log('PASS import and reimport')
}

for (const count of [100, 1000, 5000, 10000, 30000]) {
  const db = new DatabaseSync(':memory:')
  db.exec('BEGIN')
  for (const sql of [...V1, ...V2, ...V3, ...V4]) db.exec(sql)
  db.exec("INSERT INTO sources VALUES(1,'test',1)")
  const insert = db.prepare('INSERT INTO tracks(source_id,uri,title,artist,duration_ms) VALUES(1,?,?,?,?)')
  for (let i = 0; i < count; i++) insert.run('file-' + i, (i % 2 ? 'a' : 'A') + (i % 19), '', 60000)
  db.exec('COMMIT')
  for (const sql of V5) db.exec(sql)
  db.exec("INSERT INTO playlists(id,name,created_at) VALUES(1,'Legacy',1)")
  for (const sql of V6) db.exec(sql)
  assert.equal(db.prepare('SELECT description FROM playlists WHERE id=1').get().description, '')
  db.prepare("UPDATE playlists SET description=? WHERE id=1").run('Notes')
  assert.equal(db.prepare('SELECT description FROM playlists WHERE id=1').get().description, 'Notes')
  for (const sql of V7) db.exec(sql)
  for (const sql of V8) db.exec(sql)
  db.exec('UPDATE tracks SET mtime=123 WHERE id=1')
  for (const sql of V9) db.exec(sql)
  assert.equal(db.prepare('SELECT mtime FROM tracks WHERE id=1').get().mtime, null)
  assert.ok(db.prepare('SELECT COUNT(*) AS n FROM tracks WHERE mtime IS NOT NULL').get().n === 0)
  for (const sql of [...V10, ...V11, ...V12, ...V13, ...V14, ...V15, ...V16, ...V17, ...V18, ...V19]) db.exec(sql)
  db.exec("INSERT INTO playlists(id,name) VALUES(2,'Second')")
  assert.equal(db.prepare('SELECT cover FROM playlists WHERE id=1').get().cover, null)
  db.prepare('UPDATE playlists SET cover=?,cover_revision=cover_revision+1 WHERE id=1').run(new Uint8Array([1,2,3]))
  assert.equal(db.prepare('SELECT length(cover) AS n FROM playlists WHERE id=1').get().n, 3)
  const listOrder = () => db.prepare('SELECT id FROM playlists ORDER BY display_order,id DESC').all().map(row => row.id)
  assert.deepEqual(listOrder(), [2,1])
  db.exec('UPDATE playlists SET display_order=id')
  db.exec("INSERT INTO playlists(id,name) VALUES(3,'New')")
  assert.deepEqual(listOrder(), [3,1,2])
  db.exec('DELETE FROM playlists WHERE id>1')
  assert.ok(db.prepare('PRAGMA table_info(tracks)').all().some(column => column.name === 'title_key'))
  assert.ok(db.prepare("SELECT name FROM sqlite_master WHERE type='index' AND name='library_title_key'").get())
  // Host cannot load the device ICU transliterator: fill the same lowercase keys it yields.
  db.exec('UPDATE tracks SET title_key=lower(title)')
  const queueColumns = db.prepare('PRAGMA table_info(playback_queue)').all().map(column => column.name)
  assert.ok(queueColumns.includes('next_mark'))
  const stateColumns = db.prepare('PRAGMA table_info(playback_state)').all().map(column => column.name)
  assert.ok(stateColumns.includes('origin_kind') && stateColumns.includes('origin_name'))
  db.prepare('INSERT INTO lyric_unlinked(audio) VALUES(?)').run('file-0')
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM lyric_unlinked WHERE audio=?').get('file-0').n, 1)
  assert.throws(() => db.prepare('INSERT INTO lyric_unlinked(audio) VALUES(?)').run('file-0'))
  db.prepare('DELETE FROM lyric_unlinked WHERE audio=?').run('file-0')
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM lyric_unlinked').get().n, 0)
  assert.equal(db.prepare(SCAN_ROOTS).all(0).length, 1)
  assert.equal(db.prepare(SCAN_ROOTS).all(1).length, 0)
  assert.throws(() => insert.run('file-1', 'duplicate', '', 1))
  const filter = new Filter()
  for (const [scope, expected] of [[0, count], [-2, 1], [-3, 1], [-4, 0]]) {
    const view = new Filter()
    view.scope = scope
    const q = resultCount(view)
    assert.equal(db.prepare(q.sql).get(...q.args)['COUNT(*)'], expected)
  }
  const page = db.prepare(selection(filter, false, 'a', 1).sql)
  const ids = []
  let last = { title: '', id: 0 }
  while (true) {
    const rows = page.all(last.title, last.id)
    assert.ok(rows.length <= 51)
    if (!rows.length) break
    const tracks = rows.slice(0, 50)
    ids.push(...tracks.map(track => track.id))
    last = tracks.at(-1)
  }
  assert.equal(new Set(ids).size, count)
  const selected = new Filter()
  selected.selectedIds = [ids.at(-1), ids[50], ids[0]]
  const picked = selection(selected, true)
  db.prepare(picked.sql).run(...picked.args)
  assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY position').all().map(row => row.track_id),
    [ids[0], ids[50], ids.at(-1)])
  db.exec('DELETE FROM playback_queue')
  selected.selectedIds = [-1]
  assert.throws(() => selection(selected, true))

  // Check both text and numeric duplicate keys across a page boundary.
  db.exec('UPDATE tracks SET added_at = id % 7')
  for (const sort of [0, 1, 2, 3]) {
    for (const reverse of [false, true]) {
      const f = new Filter()
      f.sort = sort
      f.reverse = reverse
      const firstPage = db.prepare(selection(f, false).sql).all()
      const boundary = firstPage[49]
      const locate = selection(f, false, '', 0, firstPage[50].id)
      assert.equal(db.prepare(locate.sql).get(...locate.args).n, 51)
      const key = [Object.values(boundary)[6], boundary.artist, Number(boundary.id) % 7, boundary.duration_ms][sort]
      const next = selection(f, false, key, boundary.id)
      const nextPage = db.prepare(next.sql).all(...next.args)
      assert.equal(nextPage[0].id, firstPage[50].id)
      assert.equal(new Set([...firstPage.slice(0,50), ...nextPage].map(r => r.id)).size, 50 + nextPage.length)
    }
  }
  // Album order key: disc first, then track; missing disc acts as 1, missing track sorts last.
  db.exec('UPDATE tracks SET disc_no = CASE WHEN id % 3 = 0 THEN NULL ELSE (id % 2) + 1 END, ' +
    'track_no = CASE WHEN id % 7 = 0 THEN NULL ELSE (id % 13) + 1 END')
  for (const reverse of [false, true]) {
    const f = new Filter()
    f.sort = 5
    f.reverse = reverse
    const dir = reverse ? 'DESC' : 'ASC'
    const expectedIds = db.prepare('SELECT id FROM tracks WHERE in_library=1 ORDER BY ' +
      '(coalesce(nullif(disc_no,0),1) * 1000000 + coalesce(nullif(track_no,0),999999)) ' + dir + ', id ' + dir).all()
      .map(row => row.id)
    const seen = []
    let afterKey = ''
    let afterId = 0
    while (true) {
      const q = selection(f, false, afterKey, afterId)
      const rows = db.prepare(q.sql).all(...q.args)
      if (!rows.length) break
      const pageRows = rows.slice(0, 50)
      seen.push(...pageRows.map(row => row.id))
      const tail = pageRows.at(-1)
      afterKey = Number(Object.values(tail)[6])
      afterId = tail.id
    }
    assert.deepEqual(seen, expectedIds)
    db.exec('DELETE FROM playback_queue')
    const fill = selection(f, true)
    db.prepare(fill.sql).run(...fill.args)
    assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY position').all().map(row => row.track_id),
      expectedIds)
  }
  db.exec('DELETE FROM playback_queue')
  db.exec(selection(filter, true).sql)
  assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY position').all().map(x => x.track_id), ids)
  db.exec('UPDATE playback_queue SET shuffle_rank=random()')
  const order = db.prepare('SELECT id,position FROM playback_queue ORDER BY shuffle_rank,id').all()
  assert.equal(db.prepare('SELECT position FROM playback_queue WHERE (coalesce(shuffle_rank,id),id) > (SELECT coalesce(shuffle_rank,id),id FROM playback_queue WHERE id=?) ORDER BY coalesce(shuffle_rank,id),id LIMIT 1').get(order[0].id).position, order[1].position)
  db.prepare('INSERT INTO playlist_tracks(playlist_id,track_id,position) VALUES(1,?,1)').run(ids[0])
  const byName = new Filter()
  byName.text = 'Legacy'
  const matches = selection(byName, false)
  assert.deepEqual(db.prepare(matches.sql).all(...matches.args).map(row => row.id), [ids[0]])
  byName.scope = -1
  const missing = selection(byName, false, '', 0, ids[0])
  assert.equal(db.prepare(missing.sql).get(...missing.args), undefined)
  db.exec('DELETE FROM playlist_tracks')
  // ITEM exposes both the queue entry id (column 0) and the track id (column 7).
  // Alias the first one explicitly so the host row object does not collapse duplicates.
  const ENTRY = ITEM.replace('SELECT q.id,', 'SELECT q.id AS queue_id,')
  const first = db.prepare(ENTRY + 'q.position=?').get(1)
  assert.equal(first.uri, 'file-' + (ids[0] - 1))
  db.prepare(CHECKPOINT).run(first.queue_id, 3456, 2, 'Fixture Artist')
  const origin = db.prepare('SELECT origin_kind,origin_name FROM playback_state WHERE slot=1').get()
  assert.equal(origin.origin_kind, 2)
  assert.equal(origin.origin_name, 'Fixture Artist')
  db.prepare('UPDATE playback_queue SET next_mark=1 WHERE id=?').run(first.queue_id)
  assert.equal(db.prepare('SELECT next_mark FROM playback_queue WHERE id=?').get(first.queue_id).next_mark, 1)
  const queueItem = db.prepare(ENTRY + 'q.id=?').get(first.queue_id)
  assert.equal(queueItem.origin_kind, 2)
  assert.equal(queueItem.origin_name, 'Fixture Artist')
  db.prepare('UPDATE playback_queue SET next_mark=0 WHERE id=?').run(first.id)
  db.exec('BEGIN; DELETE FROM playback_state; DELETE FROM playback_queue; ROLLBACK')
  assert.equal(db.prepare('SELECT position_ms FROM playback_state').get().position_ms, 3456)
  db.prepare('UPDATE tracks SET in_library=0 WHERE id=?').run(ids[0])
  assert.equal(page.all('', 0)[0].id, ids[1])
  assert.equal(db.prepare(ENTRY + 'q.position=?').get(1).queue_id, first.queue_id)
  db.exec("INSERT INTO playlist_tracks(playlist_id,track_id,position) VALUES(1,5,1),(1,3,2)")
  db.exec("UPDATE tracks SET favorite=1,artist='A%_Z' WHERE id IN (3,5)")
  filter.scope = -1
  filter.text = '%_'
  let query = selection(filter,false)
  assert.deepEqual(db.prepare(query.sql).all(...query.args).map(row => row.id),[3,5])
  filter.scope = 1
  filter.sort = 4
  query = selection(filter,false)
  assert.deepEqual(db.prepare(query.sql).all(...query.args).map(row => row.id),[5,3])
  const members = db.prepare(query.sql).all(...query.args).map(row => row.member_id)
  assert.equal(new Set(members).size, 2)
  db.exec('SAVEPOINT rearrange')
  db.exec('UPDATE playlist_tracks SET position=-id WHERE playlist_id=1')
  const assign = db.prepare('UPDATE playlist_tracks SET position=? WHERE playlist_id=1 AND id=?')
  assign.run(1, members[1])
  assign.run(2, members[0])
  assert.deepEqual(db.prepare(query.sql).all(...query.args).map(row => row.id), [3,5])
  db.exec('ROLLBACK TO rearrange; RELEASE rearrange')
  filter.reverse = true
  db.exec('DELETE FROM playback_state; DELETE FROM playback_queue')
  query = selection(filter,true)
  db.prepare(query.sql).run(...query.args)
  assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY position').all().map(r => r.track_id),[3,5])
  db.exec("INSERT INTO albums VALUES(1,'Album','Owner')")
  db.prepare(UPDATE_TAGS).run("O'Neil", "o'neil", 'Artist', 'Album', 'Owner', 3)
  const edited = db.prepare('SELECT * FROM tracks WHERE id=3').get()
  assert.equal(edited.edited, 1)
  assert.equal(edited.favorite, 1)
  assert.equal(edited.album_id, 1)
  assert.equal(edited.uri, 'file-2')
  assert.equal(edited.title_key, "o'neil")
  assert.equal(db.prepare(ITEM + 'q.position=?').get(1).title, "O'Neil")
  assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(), [])
  db.exec("INSERT INTO albums VALUES(2,'Album','Other'); UPDATE tracks SET album_id=2 WHERE id=5")
  db.exec("UPDATE tracks SET artist='Artist' WHERE id IN (5,7); UPDATE tracks SET in_library=0 WHERE id=7")
  const directory = new Filter()
  const results = (offset = 0) => {
    const q = selection(directory, false, '', offset)
    return db.prepare(q.sql).all(...q.args)
  }
  directory.scope = -3
  directory.text = 'Album'
  assert.equal(results().length, 2)
  assert.throws(() => selection(directory, true))
  directory.group = { albumId: 1 }
  assert.deepEqual(results().map(r => r.id), [3])
  directory.text = ''
  directory.group = { albumId: 0 }
  assert.ok(results().every(r => r.id !== 3 && r.id !== 5 && r.id !== 7))
  directory.scope = -2
  directory.group = undefined
  directory.text = 'Artist'
  assert.equal(results()[0]['COUNT(*)'], 2)
  directory.group = { name: 'Artist' }
  directory.reverse = true
  const expected = results().map(r => r.id)
  assert.equal(expected.length, 2)
  db.exec('DELETE FROM playback_queue')
  const fill = selection(directory, true)
  db.prepare(fill.sql).run(...fill.args)
  assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY position').all().map(r => r.track_id), expected)
  db.exec("UPDATE tracks SET artist='Group ' || id WHERE id <= 80")
  directory.group = undefined
  directory.text = 'Group '
  assert.equal(results().length, 51)
  assert.equal(results()[50].artist, results(50)[0].artist)
  if (count === 100) {
    db.exec("UPDATE tracks SET in_library=1,artist='Alpha / Zoe' WHERE id=1; UPDATE tracks SET in_library=1,artist='Alpha' WHERE id=2")
    db.exec("INSERT INTO artists(name,sort_key) VALUES('Alpha','alpha'),('Zoe','zoe'); INSERT INTO track_artists VALUES(1,1,0),(1,2,1),(2,1,0)")
    directory.text = ''
    directory.reverse = false
    assert.equal(results().find(row => row.artist === 'Alpha')['COUNT(*)'], 2)
    const index = titleIndex(directory)
    const z = db.prepare(index.sql).all(...index.args).find(row => row.bucket === 'Z')
    assert.ok(z['MIN(n)'] > 50)
    assert.equal(results(z['MIN(n)'] - 1)[0].artist, 'Zoe')
    for (const scope of [-2, -3]) {
      directory.scope = scope
      assert.ok(supportsTitleIndex(directory))
      directory.sort = GROUP_COUNT_SORT
      assert.ok(!supportsTitleIndex(directory))
      for (const reverse of [true, false]) {
        directory.reverse = reverse
        const counts = results().map(row => row['COUNT(*)'])
        assert.deepEqual(counts, [...counts].sort((a,b) => reverse ? b-a : a-b))
      }
      directory.sort = 0
      directory.reverse = true
      assert.ok(!supportsTitleIndex(directory))
      directory.reverse = false
    }
    directory.scope = -2
    directory.group = {name: 'Alpha'}
    assert.deepEqual(results().map(row => row.id).sort(), [1,2])
    const duet = selection(directory, true)
    db.exec('DELETE FROM playback_queue')
    db.prepare(duet.sql).run(...duet.args)
    assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY position').all().map(row => row.track_id), results().map(row => row.id))
    directory.group = undefined
  }
  db.exec("INSERT INTO sources VALUES(2,'file://docs/Music',1)")
  db.exec("UPDATE tracks SET in_library=1,source_id=2,uri='file://docs/Music/Live/song.mp3' WHERE id=1")
  db.exec("UPDATE tracks SET in_library=1,source_id=2,uri='file://docs/Music/Studio/song.mp3' WHERE id=2")
  db.exec("UPDATE tracks SET in_library=1,source_id=2,uri='file://docs/Music2/song.mp3' WHERE id=3")
  directory.scope = -4
  directory.text = ''
  assert.equal(results().length, 2, JSON.stringify(results()))
  db.exec("INSERT INTO sources VALUES(3,'single.mp3',1); UPDATE tracks SET source_id=3,uri='single.mp3',in_library=1 WHERE id=4")
  assert.equal(results().length, 3)
  directory.group = {folder: ''}
  assert.deepEqual(results().map(x => x.id), [4])
  db.exec('DELETE FROM playback_queue')
  const manual = selection(directory, true)
  db.prepare(manual.sql).run(...manual.args)
  assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue').all().map(x => x.track_id), [4])
  directory.group = {folder: 'file://docs/Music/Studio/'}
  assert.deepEqual(results().map(x => x.id), [2])
  db.exec('DELETE FROM playback_queue')
  const queue = selection(directory, true)
  db.prepare(queue.sql).run(...queue.args)
  assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue').all().map(x=>x.track_id), [2])
  if (count === 100) {
    // Album group summaries: track count, total duration and whether order numbers exist.
    const summary = new Filter()
    summary.scope = -3
    const groupQuery = selection(summary, false, '', 0)
    const groupRows = db.prepare(groupQuery.sql).all(...groupQuery.args)
    assert.ok(groupRows.length > 0)
    for (const row of groupRows) {
      const values = Object.values(row)
      const albumId = values[2]
      const expected = db.prepare('SELECT count(*) c, coalesce(sum(duration_ms),0) d, ' +
        'max(case when track_no>0 then 1 else 0 end) n FROM tracks WHERE in_library=1 AND coalesce(album_id,0)=?').get(albumId)
      assert.equal(Number(values[3]), Number(expected.c))
      assert.equal(Number(values[5]), Number(expected.d))
      assert.equal(Number(values[6]), Number(expected.n))
    }
    // Queue invariants: original-order edits never touch shuffle_rank or pending-next markers.
    db.exec('DELETE FROM playback_queue')
    db.exec('INSERT INTO playback_queue(track_id,position,shuffle_rank,next_mark) VALUES ' +
      '(1,1,50,0),(2,2,10,1),(3,3,30,0),(4,4,20,0),(5,5,40,0)')
    const queueIds = () => db.prepare('SELECT id,track_id FROM playback_queue ORDER BY position').all()
    const moved = queueIds()[1].id
    const order = queueIds().map(row => row.id)
    order.splice(1, 1)
    order.splice(3, 0, moved)
    db.exec('BEGIN')
    db.exec('UPDATE playback_queue SET position=-position')
    const reposition = db.prepare('UPDATE playback_queue SET position=? WHERE id=?')
    order.forEach((id, index) => reposition.run(index + 1, id))
    db.exec('COMMIT')
    assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY position').all().map(row => row.track_id),
      [1, 3, 4, 2, 5])
    assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY shuffle_rank,id').all().map(row => row.track_id),
      [2, 4, 3, 5, 1])
    assert.equal(db.prepare('SELECT next_mark FROM playback_queue WHERE track_id=2').get().next_mark, 1)
    const removed = db.prepare('SELECT id FROM playback_queue WHERE track_id IN (3,4)').all()
      .map(row => row.id)
    const remaining = queueIds().map(row => row.id).filter(id => !removed.includes(id))
    db.exec('BEGIN')
    db.prepare('DELETE FROM playback_queue WHERE id IN (?,?)').run(...removed)
    db.exec('UPDATE playback_queue SET position=-position')
    remaining.forEach((id, index) => reposition.run(index + 1, id))
    db.exec('COMMIT')
    assert.deepEqual(db.prepare('SELECT position,track_id FROM playback_queue ORDER BY position').all().map(row => row.position),
      [1, 2, 3])
    assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY position').all().map(row => row.track_id),
      [1, 2, 5])
    assert.deepEqual(db.prepare('SELECT track_id FROM playback_queue ORDER BY shuffle_rank,id').all().map(row => row.track_id),
      [2, 5, 1])
    assert.equal(db.prepare('SELECT next_mark FROM playback_queue WHERE track_id=2').get().next_mark, 1)

    // Title quick-jump buckets: '#' for digits/punctuation, A-Z for transliterated initials.
    db.exec('UPDATE tracks SET in_library=1 WHERE id BETWEEN 1 AND 10')
    const fixtures = [
      [1, '10 Balls', '10balls'], [2, '3 A.M.', '3a.m.'], [3, 'Apple', 'apple'], [4, 'apricot', 'apricot'],
      [5, 'Banana', 'banana'], [6, 'band', 'band'], [7, 'Zebra', 'zebra'], [8, '中文歌曲', 'zhongwengequ'],
      [9, '_under', '_under'], [10, '[bracket]', '[bracket]']
    ]
    for (const [id, title, key] of fixtures) {
      db.prepare('UPDATE tracks SET title=?, title_key=?, favorite=1 WHERE id=?').run(title, key, id)
    }
    db.exec('UPDATE tracks SET favorite=0 WHERE id NOT BETWEEN 1 AND 10')
    for (const reverse of [false, true]) {
      const f = new Filter()
      f.scope = -1
      f.sort = 0
      f.reverse = reverse
      const dir = reverse ? 'DESC' : 'ASC'
      const ordered = db.prepare('SELECT title_key FROM tracks WHERE in_library=1 AND favorite=1 ORDER BY title_key COLLATE NOCASE ' +
        dir + ', id ' + dir).all()
      const expected = new Map()
      ordered.forEach((row, index) => {
        const first = row.title_key.slice(0, 1)
        const bucket = /^[a-z]$/.test(first) ? first.toUpperCase() : '#'
        if (!expected.has(bucket)) expected.set(bucket, index + 1)
      })
      assert.deepEqual([...expected.keys()].sort(), ['#', 'A', 'B', 'Z'])
      const q = titleIndex(f)
      const rows = db.prepare(q.sql).all(...q.args)
      assert.equal(rows.length, expected.size)
      const bucketMap = new Map(rows.map(row => [Object.values(row)[0], Number(Object.values(row)[1])]))
      assert.deepEqual([...bucketMap.keys()].sort(), [...expected.keys()].sort())
      for (const [key, position] of expected) assert.equal(bucketMap.get(key), position)
    }
  }
  db.close()
  console.log('PASS', count)
}

{
  const db = new DatabaseSync(':memory:')
  for (const sql of [V1,V2,V3,V4,V5,V6,V7,V8,V9,V10,V11,V12,V13,V14,V15,V16,V17,V18].flat()) db.exec(sql)
  db.exec("INSERT INTO sources VALUES(1,'test',1); INSERT INTO tracks(id,source_id,uri,title,artist,duration_ms) VALUES(1,1,'test','Test','',30000)")
  db.exec("INSERT INTO moments VALUES(1,1,42,NULL,'','old',0,1,1)")
  for (const sql of V19) db.exec(sql)
  assert.deepEqual({...db.prepare('SELECT color,has_color,mood FROM moments').get()}, {color:0,has_color:1,mood:0})
  assert.throws(() => db.exec('UPDATE moments SET mood=9'))
  db.close()
}

for(let version=0; version<=19; version++) {
  const db=new DatabaseSync(':memory:')
  const steps=[V1,V2,V3,V4,V5,V6,V7,V8,V9,V10,V11,V12,V13,V14,V15,V16,V17,V18,V19]
  for(const part of [steps.slice(0,version),steps.slice(version)]) for(const sql of part.flat()) db.exec(sql)
  assert.equal(db.prepare('SELECT count(*) n FROM moments').get().n,0)
  db.close()
}

{
  const db = new DatabaseSync(':memory:')
  for(const sql of [V1,V2,V3,V4,V5,V6,V7,V8,V9,V10,V11,V12,V13,V14,V15,V16,V17,V18,V19].flat()) db.exec(sql)
  db.exec("INSERT INTO sources VALUES(1,'test',1); INSERT INTO tracks(id,source_id,uri,title,artist,duration_ms) VALUES(9,1,'test','Test','',20000)")
  db.exec("WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<10000) INSERT INTO moments(id,track_id,start_ms,end_ms,title,note,color,created,modified) SELECT i,9,i,NULL,'','note '||i,0,1,1 FROM n")
  const start=performance.now()
  const sql='SELECT id FROM moments WHERE track_id=? AND instr(lower(note),lower(?)) ORDER BY start_ms,id LIMIT 51 OFFSET ?'
  assert.equal(db.prepare(sql).all(9,'NOTE',9950).length,50)
  assert.equal(db.prepare(sql).all(9,"' OR 1=1",0).length,0)
  assert.match(db.prepare('EXPLAIN QUERY PLAN '+sql).all(9,'',0)[0].detail,/moment_time/)
  console.log('PASS journal 10000 search, page, plan (ms)',performance.now()-start)
  db.exec("INSERT INTO journal_groups VALUES(7,0,'Book',1),(8,1,'Tag',2); INSERT OR IGNORE INTO moment_groups VALUES(7,1),(7,1),(8,1)")
  assert.equal(db.prepare('SELECT count(*) n FROM moment_groups').get().n,2)
  db.exec('INSERT INTO moment_links VALUES(1,2)')
  assert.throws(()=>db.exec('INSERT INTO moment_links VALUES(2,1)'))
  assert.throws(()=>db.exec('INSERT INTO moment_links VALUES(1,1)'))
  assert.throws(()=>db.exec('INSERT INTO moment_links VALUES(1,2)'))
  db.exec('DELETE FROM moment_links WHERE a=1 AND b=2')
  db.exec('INSERT INTO playback_queue(id,track_id,position) VALUES(55,9,1),(66,9,3),(77,9,5)')
  const pick=db.prepare(MOMENT_ENTRY)
  assert.equal(pick.get(9,66,3).id,66)
  assert.equal(pick.get(9,88,2).id,66)
  assert.equal(pick.get(9,88,6).id,55)
  db.exec('DELETE FROM journal_groups WHERE id=7')
  assert.equal(db.prepare('SELECT moment_id FROM moment_groups').get().moment_id,1)
  assert.equal(db.prepare('SELECT count(*) n FROM moments').get().n,10000)
  db.close()
}
