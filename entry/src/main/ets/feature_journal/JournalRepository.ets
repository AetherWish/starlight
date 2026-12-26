import { Store, transaction } from '../database/Store'
import { JournalGroup, Moment } from './JournalModels'

// Page, count and Select All share predicates. Color -2 and mood -1 mean unrestricted.
const MOMENT_FILTER = ' WHERE (?=-1 OR m.track_id=?) AND (?=0 OR m.id IN ' +
  '(SELECT moment_id FROM moment_groups WHERE group_id=?)) ' +
  'AND (instr(lower(m.title),lower(?)) OR instr(lower(m.note),lower(?)) OR instr(lower(t.title),lower(?))) ' +
  'AND (?=-2 OR CASE WHEN m.has_color=1 THEN m.color ELSE -1 END=?) ' +
  'AND (?=-1 OR m.mood=?) '
const BOOK_FILTER = ' WHERE g.kind=0 AND instr(lower(g.name),lower(?)) '

function momentArgs(track: number, group: number, query: string, color: number, mood: number): Array<number | string> {
  return [track, track, group, group, query, query, query, color, color, mood, mood]
}

export class JournalRepository {
  private store: Store
  constructor(store: Store) {
    this.store = store
  }

  save(m: Moment): Promise<number> {
    return this.store.run<number>(async db => {
      if (!m.id && !m.valid()) { throw new Error('Invalid moment') }
      const now = Date.now()
      if (m.id > 0) {
        await db.executeSql('UPDATE moments SET title=?,note=?,color=?,has_color=?,mood=?,modified=? WHERE id=? AND track_id=?',
          [m.title, m.note, Math.max(0, m.color), m.color >= 0 ? 1 : 0, m.mood, now, m.id, m.track])
        return m.id
      }
      return db.insert('moments', { track_id: m.track, start_ms: m.start, end_ms: m.end || null,
        title: m.title, note: m.note, color: Math.max(0, m.color), has_color: m.color >= 0 ? 1 : 0,
        mood: m.mood, created: now, modified: now })
    })
  }

  remove(id: number): Promise<void> {
    return this.batch([id], 'delete')
  }

  batch(ids: number[], action: string, book: number = 0, track: number = 0): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      // Keep even the double IN predicate below the SQLite bind limit.
      for (let i = 0; i < ids.length; i += 300) {
        const part = ids.slice(i, i + 300)
        const list = '(' + part.map(() => '?').join(',') + ')'
        if (action === 'books') {
          await db.executeSql('DELETE FROM moment_groups WHERE group_id IN ' +
            '(SELECT id FROM journal_groups WHERE kind=0 AND id IN ' + list + ')', part)
          await db.executeSql('DELETE FROM journal_groups WHERE kind=0 AND id IN ' + list, part)
        } else if (action === 'add') {
          await db.executeSql('INSERT OR IGNORE INTO moment_groups(group_id,moment_id) ' +
            'SELECT g.id,m.id FROM journal_groups g,moments m WHERE g.kind=0 AND g.id=? AND (?=0 OR m.track_id=?) AND m.id IN ' + list,
            [book, track, track].concat(part))
        } else if (action === 'out') {
          await db.executeSql('DELETE FROM moment_groups WHERE group_id=? AND moment_id IN ' + list, [book].concat(part))
        } else if (action === 'delete') {
          const targets = track ? '(SELECT id FROM moments WHERE track_id=? AND id IN ' + list + ')' : list
          const args = track ? [track].concat(part) : part
          await db.executeSql('DELETE FROM moment_links WHERE a IN ' + targets + ' OR b IN ' + targets, args.concat(args))
          await db.executeSql('DELETE FROM moment_groups WHERE moment_id IN ' + targets, args)
          await db.executeSql('DELETE FROM moments WHERE id IN ' + targets, args)
        }
      }
    }))
  }

  total(books: boolean, group: number, query: string, color: number, mood: number): Promise<number> {
    return this.store.run<number>(async db => {
      const rows = books ? await db.querySql('SELECT count(*) FROM journal_groups g' + BOOK_FILTER, [query]) :
        await db.querySql('SELECT count(*) FROM moments m JOIN tracks t ON t.id=m.track_id' + MOMENT_FILTER,
          momentArgs(-1, group, query, color, mood))
      try { return rows.goToFirstRow() ? rows.getLong(0) : 0 } finally { rows.close() }
    })
  }

  matchingIds(books: boolean, track: number, group: number, query: string, color: number = -2,
    mood: number = -1): Promise<number[]> {
    return this.store.run<number[]>(async db => {
      const ids: number[] = []
      let last = 0
      while (true) {
        const rows = books ?
          await db.querySql('SELECT g.id FROM journal_groups g' + BOOK_FILTER + 'AND g.id>? ORDER BY g.id LIMIT 500', [query, last]) :
          await db.querySql('SELECT m.id FROM moments m JOIN tracks t ON t.id=m.track_id' + MOMENT_FILTER +
            'AND m.id>? ORDER BY m.id LIMIT 500', momentArgs(track, group, query, color, mood).concat([last]))
        const before = ids.length
        try {
          while (rows.goToNextRow()) {
            last = rows.getLong(0)
            ids.push(last)
          }
        } finally { rows.close() }
        if (ids.length - before < 500) { break }
      }
      return ids
    })
  }

  latest(track: number): Promise<Moment | undefined> {
    return this.store.run<Moment | undefined>(async db => {
      const rows = await db.querySql('SELECT m.id,m.start_ms,m.title,m.note,' +
        'CASE WHEN m.has_color THEN m.color ELSE -1 END,t.title,t.duration_ms,t.in_library,m.mood ' +
        'FROM moments m JOIN tracks t ON m.track_id=t.id WHERE m.track_id=? ORDER BY m.created DESC,m.id DESC LIMIT 1',
        [track])
      try {
        if (!rows.goToFirstRow()) { return undefined }
        const m = new Moment(track, rows.getLong(1), rows.getLong(6))
        m.id = rows.getLong(0)
        m.title = rows.getString(2)
        m.note = rows.getString(3)
        m.color = rows.getLong(4)
        m.mood = rows.getLong(8)
        m.song = rows.getString(5)
        m.available = rows.getLong(7) === 1
        return m
      } finally { rows.close() }
    })
  }

  timeline(track: number, duration: number): Promise<number[]> {
    return this.store.run<number[]>(async db => {
      const rows = await db.querySql('SELECT DISTINCT CAST(start_ms*64/? AS INTEGER) b FROM moments ' +
        'WHERE track_id=? AND start_ms<? ORDER BY b LIMIT 64', [duration, track, duration])
      const ticks: number[] = []
      try {
        while (rows.goToNextRow()) { ticks.push(rows.getLong(0)) }
      } finally { rows.close() }
      return ticks
    })
  }

  groups(moment: number, page: number, query: string = ''): Promise<JournalGroup[]> {
    return this.store.run<JournalGroup[]>(async db => {
      const rows = await db.querySql('SELECT g.id,(SELECT count(*) FROM moment_groups WHERE group_id=g.id),name,EXISTS(SELECT 1 FROM moment_groups WHERE ' +
        'group_id=g.id AND moment_id=?) FROM journal_groups g' + BOOK_FILTER +
        'ORDER BY rank DESC,g.id DESC LIMIT 51 OFFSET ?', [moment, query, page * 50])
      const result: JournalGroup[] = []
      try {
        while (rows.goToNextRow()) {
          const g = new JournalGroup()
          g.id = rows.getLong(0)
          g.count = rows.getLong(1)
          g.name = rows.getString(2)
          g.member = rows.getLong(3) === 1
          result.push(g)
        }
      } finally { rows.close() }
      return result
    })
  }

  change(g: JournalGroup, action: string, name: string, moment: number): Promise<void> {
    return this.store.run<void>(db => transaction<void>(db, async () => {
      if (action === 'pin') {
        await db.executeSql('UPDATE journal_groups SET rank=? WHERE kind=0 AND id=?', [Date.now(), g.id])
      } else if (action === 'member') {
        await db.executeSql(g.member ? 'DELETE FROM moment_groups WHERE group_id=? AND moment_id=?' :
          'INSERT OR IGNORE INTO moment_groups VALUES(?,?)', [g.id, moment])
      } else if (name) {
        if (g.id) {
          await db.executeSql('UPDATE journal_groups SET name=? WHERE kind=0 AND id=?', [name, g.id])
        } else {
          await db.executeSql('INSERT INTO journal_groups(kind,name,rank) VALUES(0,?,?)', [name, Date.now()])
        }
      }
    }))
  }

  page(track: number, page: number, group: number, query: string, color: number = -2, mood: number = -1): Promise<Moment[]> {
    return this.store.run<Moment[]>(async db => {
      const order = track !== -1 ? 'm.start_ms,m.id' : 'm.created DESC,m.id DESC'
      const rows = await db.querySql('SELECT m.id,m.track_id,m.start_ms,coalesce(m.end_ms,0),m.title,m.note,' +
        'CASE WHEN m.has_color THEN m.color ELSE -1 END,' +
        't.title,t.in_library,t.duration_ms,m.mood FROM moments m JOIN tracks t ON t.id=m.track_id ' +
        MOMENT_FILTER + 'ORDER BY ' + order + ' LIMIT 51 OFFSET ?',
        momentArgs(track, group, query, color, mood).concat([page * 50]))
      const result: Moment[] = []
      try {
        while (rows.goToNextRow()) {
          const m = new Moment(rows.getLong(1), rows.getLong(2), rows.getLong(9))
          m.id = rows.getLong(0)
          m.end = rows.getLong(3)
          m.title = rows.getString(4)
          m.note = rows.getString(5)
          m.color = rows.getLong(6)
          m.mood = rows.getLong(10)
          m.song = rows.getString(7)
          m.available = rows.getLong(8) === 1
          result.push(m)
        }
      } finally { rows.close() }
      return result
    })
  }
}
