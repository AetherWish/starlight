// Statements are also exercised by tests/schema.mjs with SQLite.
export const V1: string[] = [
  'CREATE TABLE sources(id INTEGER PRIMARY KEY AUTOINCREMENT, root_uri TEXT NOT NULL UNIQUE, persistent INTEGER NOT NULL)',
  'CREATE TABLE artists(id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE)',
  'CREATE TABLE albums(id INTEGER PRIMARY KEY, title TEXT NOT NULL, album_artist TEXT NOT NULL, UNIQUE(title,album_artist))',
  'CREATE TABLE album_artists(album_id INTEGER REFERENCES albums, artist_id INTEGER REFERENCES artists, ordinal INTEGER, PRIMARY KEY(album_id,artist_id))',
  'CREATE TABLE tracks(id INTEGER PRIMARY KEY AUTOINCREMENT, source_id INTEGER NOT NULL REFERENCES sources, uri TEXT NOT NULL UNIQUE, title TEXT NOT NULL, artist TEXT NOT NULL, album_id INTEGER REFERENCES albums, disc_no INTEGER, track_no INTEGER, duration_ms INTEGER NOT NULL, size INTEGER, mtime INTEGER, added_at INTEGER, favorite INTEGER DEFAULT 0)',
  'CREATE TABLE track_artists(track_id INTEGER REFERENCES tracks, artist_id INTEGER REFERENCES artists, ordinal INTEGER, PRIMARY KEY(track_id,artist_id))',
  'CREATE TABLE playlists(id INTEGER PRIMARY KEY, name TEXT NOT NULL, created_at INTEGER)',
  'CREATE TABLE playlist_tracks(id INTEGER PRIMARY KEY, playlist_id INTEGER REFERENCES playlists, track_id INTEGER REFERENCES tracks, position INTEGER, UNIQUE(playlist_id,position))',
  'CREATE TABLE lyrics(id INTEGER PRIMARY KEY, track_id INTEGER REFERENCES tracks, kind TEXT, language TEXT, uri TEXT, content TEXT, offset_ms INTEGER DEFAULT 0)',
  'CREATE TABLE play_history(id INTEGER PRIMARY KEY, track_id INTEGER REFERENCES tracks, played_at INTEGER, position_ms INTEGER)',
  'CREATE TABLE playback_queue(id INTEGER PRIMARY KEY AUTOINCREMENT, track_id INTEGER NOT NULL REFERENCES tracks, position INTEGER UNIQUE, shuffle_rank INTEGER)',
  'CREATE TABLE playback_state(slot INTEGER PRIMARY KEY CHECK(slot=1), entry_id INTEGER REFERENCES playback_queue, position_ms INTEGER NOT NULL)',
  'CREATE TABLE scan_tasks(id INTEGER PRIMARY KEY AUTOINCREMENT, started INTEGER, state TEXT, processed INTEGER DEFAULT 0, duplicates INTEGER DEFAULT 0, failed INTEGER DEFAULT 0)',
  'CREATE TABLE scan_errors(id INTEGER PRIMARY KEY, task_id INTEGER REFERENCES scan_tasks, uri TEXT, reason TEXT)',
  'CREATE INDEX tracks_title ON tracks(title COLLATE NOCASE,id)',
  'CREATE INDEX tracks_album ON tracks(album_id,disc_no,track_no)',
  'CREATE INDEX tracks_recent ON tracks(added_at,id)',
  'CREATE INDEX tracks_source ON tracks(source_id,id)',
  'CREATE INDEX artists_tracks ON track_artists(artist_id,track_id)',
  'CREATE INDEX history_recent ON play_history(played_at,id)',
  'CREATE INDEX scan_failures ON scan_errors(task_id)',
  'CREATE INDEX queue_track ON playback_queue(track_id)'
]

export const V2: string[] = [
  'UPDATE tracks SET source_id=(SELECT id FROM sources WHERE root_uri=tracks.uri) ' +
    'WHERE source_id=0 AND EXISTS(SELECT 1 FROM sources WHERE root_uri=tracks.uri)',
  'CREATE INDEX IF NOT EXISTS scan_state ON scan_tasks(state)',
  'ALTER TABLE scan_tasks ADD COLUMN temporary INTEGER NOT NULL DEFAULT 0'
]

export const V3: string[] = [
  'ALTER TABLE tracks ADD COLUMN in_library INTEGER NOT NULL DEFAULT 1',
  'CREATE INDEX library_page ON tracks(in_library,title COLLATE NOCASE,id)'
]

export const V4: string[] = [
  'CREATE INDEX favorite_title ON tracks(in_library,favorite,title COLLATE NOCASE,id)',
  'CREATE INDEX artist_title ON tracks(in_library,artist COLLATE NOCASE,id)',
  'CREATE INDEX playlist_members ON playlist_tracks(playlist_id,track_id)',
  'CREATE INDEX lyrics_track ON lyrics(track_id,kind)',
  'CREATE TABLE lyric_files(audio TEXT PRIMARY KEY, content TEXT NOT NULL, offset_ms INTEGER DEFAULT 0)',
  'CREATE INDEX library_added ON tracks(in_library,added_at,id)',
  'CREATE INDEX library_duration ON tracks(in_library,duration_ms,id)'
]

export const V5: string[] = [
  'ALTER TABLE tracks ADD COLUMN edited INTEGER NOT NULL DEFAULT 0',
  'CREATE TABLE excluded_files(uri TEXT PRIMARY KEY)',
  'INSERT INTO excluded_files SELECT uri FROM tracks WHERE in_library=0'
]

// V6: playlist descriptions edited in the playlist page.
export const V6: string[] = [
  "ALTER TABLE playlists ADD COLUMN description TEXT NOT NULL DEFAULT ''"
]

// V7: manually remove the lyric association until the user binds a replacement.
export const V7: string[] = [
  'CREATE TABLE lyric_unlinked(audio TEXT PRIMARY KEY)'
]

// V8: pending "play next" markers and the playback context shown at the top of the player.
export const V8: string[] = [
  'ALTER TABLE playback_queue ADD COLUMN next_mark INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE playback_state ADD COLUMN origin_kind INTEGER NOT NULL DEFAULT 0',
  "ALTER TABLE playback_state ADD COLUMN origin_name TEXT NOT NULL DEFAULT ''"
]

// V9: album order numbers come from file metadata. Clear stored fingerprints so the
// next incremental scan re-reads existing library songs once and fills disc_no/track_no.
export const V9: string[] = [
  'UPDATE tracks SET mtime=NULL WHERE in_library=1 AND mtime IS NOT NULL'
]

// V10: locale-independent title collation key used by paging, the queue and the A-Z rail.
export const V10: string[] = [
  "ALTER TABLE tracks ADD COLUMN title_key TEXT NOT NULL DEFAULT ''",
  'CREATE INDEX library_title_key ON tracks(in_library,title_key,id)'
]

// A NULL album_key marks a track whose group memberships still need rebuilding.
export const V11: string[] = [
  'ALTER TABLE artists ADD COLUMN sort_key TEXT',
  'ALTER TABLE tracks ADD COLUMN album_key TEXT'
]

export const V12: string[] = [
  'ALTER TABLE playlists ADD COLUMN display_order INTEGER NOT NULL DEFAULT 0'
]

export const V13: string[] = [
  'ALTER TABLE playlists ADD COLUMN cover BLOB',
  'ALTER TABLE playlists ADD COLUMN cover_revision INTEGER NOT NULL DEFAULT 0'
]

export const V14: string[] = [
  'ALTER TABLE playback_queue ADD COLUMN playlist_id INTEGER REFERENCES playlists(id) ON DELETE SET NULL',
  'ALTER TABLE playback_queue ADD COLUMN origin_kind INTEGER',
  'ALTER TABLE playback_queue ADD COLUMN origin_name TEXT',
  'ALTER TABLE playback_queue ADD COLUMN origin_album INTEGER',
  'ALTER TABLE playback_queue ADD COLUMN origin_folder TEXT',
  'ALTER TABLE play_history ADD COLUMN playlist_id INTEGER REFERENCES playlists(id) ON DELETE SET NULL',
  'CREATE INDEX history_playlist ON play_history(playlist_id,played_at)'
]

export const V15: string[] = [
  'ALTER TABLE tracks ADD COLUMN inferred_credit INTEGER NOT NULL DEFAULT 0',
  // Older rows cannot distinguish an explicit album artist from the old fallback.
  'UPDATE tracks SET mtime=NULL WHERE in_library=1 AND edited=0 AND EXISTS ' +
  '(SELECT 1 FROM albums WHERE id=tracks.album_id AND album_artist=tracks.artist) AND ' +
  '(album_key IS NULL OR EXISTS (SELECT 1 FROM track_artists WHERE track_id=tracks.id AND ordinal>0))'
]

// Revisit earlier batches when a solo credit arrives after the collaboration.
// Compare only credited artists with the same album title. Break ties by credit order.
export const RESOLVE_ALBUM = 'UPDATE tracks SET album_id=coalesce((' +
  'SELECT a.id FROM track_artists c JOIN artists r ON r.id=c.artist_id ' +
  'JOIN albums a ON a.album_artist=r.name AND a.title=? WHERE c.track_id=tracks.id ' +
  'ORDER BY EXISTS(SELECT 1 FROM tracks s WHERE s.album_id=a.id AND s.in_library=1 AND s.artist=r.name) DESC,' +
  'c.ordinal LIMIT 1),album_id) WHERE in_library=1 AND edited=0 AND inferred_credit=1 ' +
  'AND album_id IN (SELECT id FROM albums WHERE title=?)'

export const GROUP_COUNT_SORT: number = 6

export const UPSERT_TRACK = 'INSERT INTO tracks(source_id,uri,title,title_key,artist,album_id,disc_no,track_no,duration_ms,size,mtime,added_at,inferred_credit) ' +
  'VALUES((SELECT id FROM sources WHERE root_uri=?),?,?,?,?,(SELECT id FROM albums WHERE title=? AND album_artist=?),?,?,?,?,?,?,?) ' +
  'ON CONFLICT(uri) DO UPDATE SET in_library=1,title=excluded.title,title_key=excluded.title_key,artist=excluded.artist,album_id=excluded.album_id,inferred_credit=excluded.inferred_credit,' +
  'disc_no=excluded.disc_no,track_no=excluded.track_no,duration_ms=excluded.duration_ms,size=excluded.size,mtime=excluded.mtime,' +
  'source_id=CASE WHEN ?=1 THEN excluded.source_id ELSE tracks.source_id END'

export const UPDATE_TAGS = 'UPDATE tracks SET title=?,title_key=?,artist=?,album_id=(SELECT id FROM albums WHERE title=? AND album_artist=?),edited=1,inferred_credit=0 WHERE id=? AND in_library=1'
export const SCAN_ROOTS = 'SELECT s.id,s.root_uri,s.persistent,EXISTS(SELECT 1 FROM tracks t WHERE t.source_id=s.id AND t.uri<>s.root_uri),(SELECT MAX(t.id) FROM tracks t WHERE t.source_id=s.id AND t.in_library=1) FROM sources s WHERE s.id>? AND EXISTS(SELECT 1 FROM tracks t WHERE t.source_id=s.id AND t.in_library=1) ORDER BY s.id LIMIT 64'

export class LibraryGroup {
  coverUri: string = ''
  folder: string = ''
  name: string = ''
  owner: string = ''
  albumId: number = 0
  count: number = 0
  duration: number = 0
  numbered: boolean = false
}

export class Filter {
  group?: LibraryGroup
  selectedIds: number[] = []
  trackId: number = 0
  scope: number = 0
  text: string = ''
  sort: number = 0
  reverse: boolean = false
}

export class Query {
  sql: string = ''
  args: (string | number)[] = []
  numeric: boolean = false
}

const ARTIST = 'coalesce(ar.name,t.artist)'
const FOLDER = "CASE WHEN src.root_uri=t.uri THEN '' ELSE rtrim(t.uri,replace(t.uri,'/','')) END"

export function namedGroups(filter: Filter): boolean {
  return !filter.group && (filter.scope === -2 || filter.scope === -3)
}

// FROM/WHERE shared by song paging, playback queue creation and the title jump index.
function source(filter: Filter): Query {
  const q = new Query()
  let from = ' FROM tracks t LEFT JOIN albums a ON a.id=t.album_id'
  if (filter.scope === -2) {
    from += ' LEFT JOIN track_artists ta ON ta.track_id=t.id LEFT JOIN artists ar ON ar.id=ta.artist_id'
  } else if (filter.scope === -4) {
    from += ' JOIN sources src ON src.id=t.source_id'
  }
  if (filter.scope > 0) {
    from += ' JOIN playlist_tracks p ON p.track_id=t.id AND p.playlist_id=?'
    q.args.push(filter.scope)
  }
  from += ' WHERE t.in_library=1'
  if (filter.scope === -4) {
    from += " AND (src.root_uri=t.uri OR substr(t.uri,1,length(rtrim(src.root_uri,'/'))+1)=rtrim(src.root_uri,'/') || '/')"
    if (filter.group) {
      from += ' AND ' + FOLDER + '=?'
      q.args.push(filter.group.folder)
    }
  }
  if (filter.selectedIds.length) {
    // Numeric database IDs only. Cross-page selections may exceed the bind variable limit.
    if (!filter.selectedIds.every(id => Number.isSafeInteger(id) && id > 0)) {
      throw new Error('Invalid track selection')
    }
    from += ' AND t.id IN (' + filter.selectedIds.join(',') + ')'
  }
  if (filter.trackId > 0) {
    from += ' AND t.id=?'
    q.args.push(filter.trackId)
  }
  if (filter.scope === -1) {
    from += ' AND t.favorite=1'
  }
  if (filter.group && filter.scope === -2) {
    from += ' AND ' + ARTIST + '=?'
    q.args.push(filter.group.name)
  } else if (filter.group && filter.scope === -3) {
    from += ' AND coalesce(t.album_id,0)=?'
    q.args.push(filter.group.albumId)
  }
  if (filter.text) {
    from += " AND (instr(lower(t.title || char(10) || t.artist || char(10) || coalesce(a.title,'')),lower(?))>0"
    q.args.push(filter.text)
    if (filter.scope === 0) {
      from += ' OR EXISTS(SELECT 1 FROM playlist_tracks pm JOIN playlists pl ON pl.id=pm.playlist_id ' +
        'WHERE pm.track_id=t.id AND instr(lower(pl.name),lower(?))>0)'
      q.args.push(filter.text)
    }
    from += ')'
  }
  q.sql = from
  return q
}

// Scope -4 = authorized parent directories, -3 = albums, -2 = artists, -1 = favorites, 0 = library, positive = playlist. Only known SQL fragments are interpolated.
export function resultCount(filter: Filter): Query {
  const q = source(filter)
  if (filter.scope <= -2 && !filter.group) {
    const field = filter.scope === -4 ? FOLDER : (filter.scope === -3 ? 't.album_id' : ARTIST)
    q.sql = 'SELECT COUNT(*) FROM (SELECT 1' + q.sql + ' GROUP BY ' + field + ')'
  } else {
    q.sql = 'SELECT COUNT(*)' + q.sql
  }
  return q
}

// Both the paged list and the rail rank the same aggregate rows, including ties.
function groupRows(filter: Filter, from: string): string {
  const album = filter.scope === -3
  const fields = album ? "coalesce(a.title,''),coalesce(a.album_artist,''),coalesce(t.album_id,0)" :
    ARTIST + " AS artist,'',0"
  const key = album ? "coalesce(t.album_key,lower(a.title),'')" : "coalesce(ar.sort_key,lower(" + ARTIST + "))"
  return 'SELECT ' + fields + ',COUNT(*),MIN(t.uri),coalesce(sum(t.duration_ms),0),' +
    'max(case when t.track_no>0 then 1 else 0 end),' + key + ' AS group_key' + from +
    ' GROUP BY ' + (album ? 't.album_id' : ARTIST)
}

function groupOrder(filter: Filter): string {
  const direction = filter.reverse ? ' DESC' : ' ASC'
  const count = filter.sort === GROUP_COUNT_SORT
  return (count ? '4' + direction + ',' : '') + 'group_key COLLATE NOCASE' + (count ? ' ASC' : direction) + ',1,2,3'
}

export function albumSummary(id: number): Query {
  const filter = new Filter()
  filter.scope = -3
  filter.group = new LibraryGroup()
  filter.group.albumId = id
  const q = source(filter)
  q.sql = groupRows(filter, q.sql)
  return q
}

export function selection(filter: Filter, fill: boolean, cursor: string | number = '', id: number = 0, locate: number = 0): Query {
  const q = new Query()
  const keys = ['t.title_key COLLATE NOCASE', 't.artist COLLATE NOCASE', 't.added_at', 't.duration_ms', 'p.position',
    '(coalesce(nullif(t.disc_no,0),1) * 1000000 + coalesce(nullif(t.track_no,0),999999))']
  const sort = filter.sort === 4 && filter.scope <= 0 ? 0 : filter.sort
  const key = keys[sort] || keys[0]
  q.numeric = sort >= 2
  const dir = filter.reverse ? ' DESC' : ' ASC'
  const order = ' ORDER BY ' + key + dir + ',t.id' + dir
  const base = source(filter)
  let from = base.sql
  q.args = base.args
  const stats = ',coalesce(sum(t.duration_ms),0),max(case when t.track_no>0 then 1 else 0 end)'
  if (filter.scope <= -2 && !filter.group) {
    if (fill) {
      throw new Error('Select a collection before playing')
    }
    if (filter.scope === -4) {
      q.sql = 'SELECT ' + FOLDER + ",'',0,COUNT(*),MIN(t.uri)" + stats + from +
        ' GROUP BY 1 ORDER BY 1 COLLATE NOCASE,1 LIMIT 51 OFFSET ?'
      q.args.push(id)
      return q
    }
    q.sql = groupRows(filter, from) + ' ORDER BY ' + groupOrder(filter) + ' LIMIT 51 OFFSET ?'
    q.args.push(id)
    return q
  }
  if (locate > 0) {
    q.sql = 'SELECT n FROM (SELECT t.id,ROW_NUMBER() OVER (' + order + ') AS n' + from + ') WHERE id=? LIMIT 1'
    q.args.push(locate)
  } else if (fill) {
    q.sql = 'INSERT INTO playback_queue(track_id,position) SELECT t.id,ROW_NUMBER() OVER (' + order + ')' + from
  } else {
    if (id > 0) {
      from += ' AND (' + key + ',t.id)' + (filter.reverse ? '<' : '>') + '(?,?)'
      q.args.push(cursor, id)
    }
    q.sql = "SELECT t.id,t.title,t.artist,t.duration_ms,t.favorite,coalesce(a.title,'')," + key + ",coalesce(a.album_artist,''),t.uri," +
      "coalesce(t.added_at,0),coalesce(t.track_no,0),coalesce(t.disc_no,0)," + (filter.scope > 0 ? "p.id" : "0") + " AS member_id" + from + order + ' LIMIT 51'
  }
  return q
}

export function supportsTitleIndex(filter: Filter): boolean {
  return filter.sort === 0 && !filter.reverse && !filter.group && filter.scope >= -3
}

// Title quick-jump targets. Each returned position is the 1-based global row of the
// first track in a bucket ('#' for anything outside A-Z, A-Z for Latin initials after
// transliteration) under the same filter and title order as the visible list.
export function titleIndex(filter: Filter): Query {
  const q = new Query()
  const base = source(filter)
  const dir = filter.reverse ? ' DESC' : ' ASC'
  const grouped = namedGroups(filter)
  const first = grouped ? 'substr(group_key,1,1)' : 'substr(t.title_key,1,1)'
  const bucket = "CASE WHEN " + first + ">='a' AND " + first + "<='z' THEN upper(" + first + ") ELSE '#' END"
  q.numeric = true
  if (grouped) {
    q.sql = 'SELECT bucket,MIN(n) FROM (SELECT ' + bucket + ' AS bucket,ROW_NUMBER() OVER (ORDER BY ' +
      'group_key COLLATE NOCASE' + dir + ') AS n FROM (' + groupRows(filter, base.sql) + ')) GROUP BY bucket ORDER BY MIN(n)'
    q.args = base.args.slice()
    return q
  }
  q.sql = 'SELECT bucket,MIN(n) FROM (SELECT ' + bucket + ' AS bucket,ROW_NUMBER() OVER (ORDER BY t.title_key COLLATE NOCASE' +
    dir + ',t.id' + dir + ') AS n' + base.sql + ') GROUP BY bucket ORDER BY MIN(n)'
  q.args = base.args.slice()
  return q
}

export const RECORD_PLAY = 'INSERT INTO play_history(track_id,played_at,position_ms,playlist_id) VALUES(?,?,0,' +
  '(SELECT playlist_id FROM playback_queue WHERE id=? AND track_id=?))'

export const ITEM = 'SELECT q.id,q.position,t.uri,t.title,s.root_uri,s.persistent,(SELECT COUNT(*) FROM playback_queue),t.id,t.artist,' +
  'coalesce(q.origin_kind,(SELECT origin_kind FROM playback_state WHERE slot=1)) AS origin_kind,' +
  'coalesce(q.origin_name,(SELECT origin_name FROM playback_state WHERE slot=1)) AS origin_name,' +
  "(SELECT COUNT(*) FROM playback_queue WHERE next_mark=1) AS next_count,coalesce(a.title,'') AS album,coalesce(q.playlist_id,0),coalesce(q.origin_album,t.album_id,0),coalesce(q.origin_folder,'') " +
  'FROM playback_queue q JOIN tracks t ON t.id=q.track_id ' +
  'JOIN sources s ON s.id=t.source_id LEFT JOIN albums a ON a.id=t.album_id WHERE '
export const CHECKPOINT = 'INSERT OR REPLACE INTO playback_state(slot,entry_id,position_ms,origin_kind,origin_name) VALUES(1,?,?,?,?)'

export const V16: string[] = [
  'CREATE TABLE moments(id INTEGER PRIMARY KEY AUTOINCREMENT, track_id INTEGER NOT NULL REFERENCES tracks(id), ' +
  'start_ms INTEGER NOT NULL CHECK(start_ms>=0), end_ms INTEGER CHECK(end_ms>start_ms), ' +
  'title TEXT NOT NULL, note TEXT NOT NULL, color INTEGER NOT NULL CHECK(color BETWEEN 0 AND 3), ' +
  'created INTEGER NOT NULL, modified INTEGER NOT NULL)',
  'CREATE INDEX moment_time ON moments(track_id,start_ms,id)'
]

export const V17: string[] = [
  'CREATE TABLE journal_groups(id INTEGER PRIMARY KEY AUTOINCREMENT, kind INTEGER NOT NULL CHECK(kind IN (0,1)), ' +
  'name TEXT NOT NULL COLLATE NOCASE, rank INTEGER NOT NULL, UNIQUE(kind,name))',
  'CREATE TABLE moment_groups(group_id INTEGER NOT NULL REFERENCES journal_groups(id) ON DELETE CASCADE, ' +
  'moment_id INTEGER NOT NULL REFERENCES moments(id) ON DELETE CASCADE, PRIMARY KEY(group_id,moment_id))',
  'CREATE INDEX by_moment ON moment_groups(moment_id,group_id)',
  'CREATE INDEX recent_moments ON moments(created,id)',
  'CREATE INDEX updated_moments ON moments(modified,id)'
]

export const V18: string[] = [
  'CREATE TABLE moment_links(a INTEGER NOT NULL REFERENCES moments(id) ON DELETE CASCADE, ' +
  'b INTEGER NOT NULL REFERENCES moments(id) ON DELETE CASCADE, CHECK(a<b), PRIMARY KEY(a,b))',
  'CREATE INDEX reverse_link ON moment_links(b,a)'
]

export const MOMENT_ENTRY = 'SELECT id FROM playback_queue WHERE track_id=? ORDER BY ' +
  'CASE WHEN id=? THEN 0 WHEN position>? THEN 1 ELSE 2 END,position,id LIMIT 1'

export const V19: string[] = [
  'ALTER TABLE moments ADD COLUMN has_color INTEGER NOT NULL DEFAULT 1 CHECK(has_color IN (0,1))',
  'ALTER TABLE moments ADD COLUMN mood INTEGER NOT NULL DEFAULT 0 CHECK(mood BETWEEN 0 AND 8)'
]
