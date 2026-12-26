import { artistNames } from '../music_library/Artists'
import { common } from '@kit.AbilityKit'
import { fileIo } from '@kit.CoreFileKit'
import { relationalStore as rdb } from '@kit.ArkData'
import { V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14, V15, V16, V17, V18, V19 } from './Schema'
import { titleKey } from '../music_library/TitleKey'

const MIGRATIONS: string[][] = [V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14, V15, V16, V17, V18, V19]

export async function transaction<T>(db: rdb.RdbStore, work: () => Promise<T>): Promise<T> {
  try {
    db.beginTransaction()
  } catch {
    throw new Error('Cannot start library transaction')
  }
  try {
    const value = await work()
    db.commit()
    return value
  } catch (error) {
    try {
      db.rollBack()
    } catch {
      throw new Error('Library rollback failed')
    }
    throw error as Error
  }
}

export async function indexGroups(db: rdb.RdbStore, uri: string, artist: string, album: string): Promise<void> {
  try {
    await db.executeSql('DELETE FROM track_artists WHERE track_id=(SELECT id FROM tracks WHERE uri=?)', [uri])
    const names = artistNames(artist)
    for (let i = 0; i < names.length; i++) {
      await db.executeSql('INSERT INTO artists(name,sort_key) VALUES(?,?) ON CONFLICT(name) DO UPDATE SET sort_key=excluded.sort_key WHERE sort_key IS NULL',
        [names[i], titleKey(names[i])])
      await db.executeSql('INSERT INTO track_artists SELECT t.id,a.id,? FROM tracks t,artists a WHERE t.uri=? AND a.name=?',
        [i, uri, names[i]])
    }
    await db.executeSql('UPDATE tracks SET album_key=? WHERE uri=?', [titleKey(album), uri])
  } catch {
    throw new Error('Group indexing failed')
  }
}

// V10 adds title_key and V11 indexes album titles and artist credits. New writes fill it in Repository; this idempotent pass upgrades
// existing libraries and restored snapshots in bounded pages before any read is served.
async function backfillLibraryKeys(db: rdb.RdbStore): Promise<void> {
  let lastId = 0
  try {
    for (;;) {
      const rows = await db.querySql(
        "SELECT t.id,t.title,t.uri,t.artist,coalesce(a.title,''),t.album_key IS NULL FROM tracks t " +
        "LEFT JOIN albums a ON a.id=t.album_id WHERE t.id>? AND (t.title_key='' OR t.album_key IS NULL) ORDER BY t.id LIMIT 256", [lastId])
      const groups: string[][] = []
      const ids: number[] = []
      const keys: string[] = []
      try {
        while (rows.goToNextRow()) {
          lastId = rows.getLong(0)
          if (rows.getLong(5) === 1) {
            groups.push([rows.getString(2), rows.getString(3), rows.getString(4)])
          }
          ids.push(lastId)
          keys.push(titleKey(rows.getString(1)))
        }
      } finally {
        rows.close()
      }
      if (ids.length === 0) {
        return
      }
      await transaction<void>(db, async () => {
        for (const group of groups) {
          await indexGroups(db, group[0], group[1], group[2])
        }
        for (let index = 0; index < ids.length; index++) {
          await db.executeSql('UPDATE tracks SET title_key=? WHERE id=?', [keys[index], ids[index]])
        }
      })
      if (ids.length < 256) {
        return
      }
    }
  } catch {
    throw new Error('Title index backfill failed')
  }
}

export class Store {
  private connection?: rdb.RdbStore
  private context: common.UIAbilityContext
  private tail: Promise<void> = Promise.resolve()
  private closed: boolean = false

  constructor(context: common.UIAbilityContext) {
    this.context = context
  }

  private async migrate(db: rdb.RdbStore): Promise<void> {
    const current = db.version
    if (current > MIGRATIONS.length) {
      throw new Error('Unsupported schema')
    }
    for (let index = current; index < MIGRATIONS.length; index++) {
      await transaction<void>(db, async () => {
        for (const sql of MIGRATIONS[index]) {
          await db.executeSql(sql)
        }
        db.version = index + 1
      })
    }
  }

  private async open(): Promise<rdb.RdbStore> {
    if (this.connection) {
      return this.connection
    }
    let db: rdb.RdbStore
    try {
      db = await rdb.getRdbStore(this.context, { name: 'library.db', securityLevel: rdb.SecurityLevel.S2 })
    } catch {
      throw new Error('Library open failed')
    }
    try {
      await this.migrate(db)
      await backfillLibraryKeys(db)
      await db.executeSql("UPDATE scan_tasks SET state='interrupted' WHERE state='running'")
      this.connection = db
      return db
    } catch (error) {
      try {
        await db.close()
      } catch {
        // Preserve the original migration error.
        console.warn('Library cleanup failed')
      }
      throw error as Error
    }
  }

  // Do not interleave a queue checkpoint with an import transaction.
  run<T>(work: (db: rdb.RdbStore) => Promise<T>): Promise<T> {
    if (this.closed) {
      return Promise.reject(new Error('Closed'))
    }
    const result = this.tail.then(async () => work(await this.open()))
    this.tail = result.then(() => {}, () => {})
    return result
  }

  onRestored?: () => void
  private staged: string = ''

  private backupPath(name: string): string {
    return this.context.databaseDir + '/rdb/' + name
  }

  async backup(): Promise<string> {
    return this.run<string>(async db => {
      const name = 'Starlight-' + Date.now() + '.db'
      const target = this.context.tempDir + '/' + name
      try {
        await db.backup(name)
        await fileIo.copyFile(this.backupPath(name), target)
        return target
      } finally {
        await fileIo.unlink(this.backupPath(name)).catch(() => {})
      }
    })
  }

  private async checkSnapshot(db: rdb.RdbStore): Promise<void> {
    try {
      if (db.version < 1 || db.version > MIGRATIONS.length) { throw new Error('Incompatible backup') }
      const rows = await db.querySql('PRAGMA quick_check')
      try {
        if (!rows.goToFirstRow() || rows.getString(0) !== 'ok') { throw new Error('Invalid backup') }
      } finally {
        rows.close()
      }
      const refs = await db.querySql('PRAGMA foreign_key_check')
      try {
        if (refs.goToFirstRow()) { throw new Error('Invalid backup references') }
      } finally {
        refs.close()
      }
      const unsafe = await db.querySql("SELECT 1 FROM sqlite_master WHERE type IN ('trigger','view') " +
        "OR upper(sql) LIKE 'CREATE VIRTUAL TABLE%' LIMIT 1")
      try {
        if (unsafe.goToFirstRow()) { throw new Error('Unexpected database objects') }
      } finally {
        unsafe.close()
      }
      // Only accept user file URIs. An imported database cannot grant access to sandbox paths.
      const invalid = await db.querySql("SELECT 1 FROM (SELECT uri FROM tracks UNION ALL SELECT root_uri FROM sources) " +
        "WHERE uri NOT LIKE 'file://docs/%' AND uri NOT LIKE 'file://media/%' LIMIT 1")
      try {
        if (invalid.goToFirstRow()) { throw new Error('Unexpected media location') }
      } finally {
        invalid.close()
      }
    } catch (error) {
      throw error as Error
    }
  }

  private async schema(db: rdb.RdbStore): Promise<string> {
    try {
      const rows = await db.querySql("SELECT name,sql FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' " +
        "AND name NOT LIKE 'naturalbase_%' ORDER BY name")
      const entries: string[] = []
      try {
        while (rows.goToNextRow()) { entries.push(rows.getString(0), rows.getString(1)) }
        return JSON.stringify(entries)
      } finally {
        rows.close()
      }
    } catch (error) {
      throw error as Error
    }
  }

  stageRestore(uri: string): Promise<string> {
    return this.run<string>(async current => {
      await this.discardRestore(this.staged)
      const name = 'incoming-' + Date.now() + '.db'
      try {
        const source = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
        try {
          const dest = await fileIo.open(this.backupPath(name),
            fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC)
          try {
            await fileIo.copyFile(source.fd, dest.fd)
          } finally {
            await fileIo.close(dest)
          }
        } finally {
          await fileIo.close(source)
        }
        const probe = await rdb.getRdbStore(this.context, {
          name: name, securityLevel: rdb.SecurityLevel.S2, isReadOnly: true
        })
        try {
          await this.checkSnapshot(probe)
          if (probe.version === MIGRATIONS.length && await this.schema(probe) !== await this.schema(current)) {
            throw new Error('Unexpected schema')
          }
        } finally {
          await probe.close()
        }
        this.staged = name
        return name
      } catch (error) {
        await rdb.deleteRdbStore(this.context, name).catch(() => {})
        throw error as Error
      }
    })
  }

  async discardRestore(name: string): Promise<void> {
    if (!name || name !== this.staged) { return }
    this.staged = ''
    await rdb.deleteRdbStore(this.context, name).catch(() => {})
  }

  restore(name: string): Promise<void> {
    return this.run<void>(async db => {
      if (!name || name !== this.staged) { throw new Error('Backup unavailable') }
      const expected = await this.schema(db)
      await db.backup('rollback.db')
      try {
        await db.restore(name)
        await this.migrate(db)
        if (await this.schema(db) !== expected) { throw new Error('Unexpected schema') }
        await backfillLibraryKeys(db)
        await this.checkSnapshot(db)
        await db.executeSql("UPDATE scan_tasks SET state='interrupted' WHERE state='running'")
        this.onRestored?.()
      } catch (error) {
        await db.restore('rollback.db')
        throw error as Error
      }
    })
  }

  async close(): Promise<void> {
    this.closed = true
    await this.tail
    await this.discardRestore(this.staged)
    try {
      await this.connection?.close()
      this.connection = undefined
    } catch {
      throw new Error('Library close failed')
    }
  }
}
