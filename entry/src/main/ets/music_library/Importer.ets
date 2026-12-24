import { IMetadataReader } from '../metadata/Reader'
import { audioFile, Candidate, Scan, Root } from './Models'
import { IMusicRepository } from './Repository'
import { IMediaSource } from './LocalFile'

export class Importer {
  private source: IMediaSource
  private repo: IMusicRepository
  private reader: IMetadataReader
  private cancelled: boolean = false

  constructor(source: IMediaSource, repo: IMusicRepository, reader: IMetadataReader) {
    this.source = source
    this.repo = repo
    this.reader = reader
  }

  cancel(): void {
    this.cancelled = true
  }

  // Delay requesting durable access until a validated batch is ready to commit.
  private async flush(scan: Scan, batch: Candidate[], grants: Map<string, boolean>): Promise<void> {
    for (const song of batch) {
      if (!song.failure) {
        if (!grants.has(song.root)) {
          grants.set(song.root, await this.source.persist(song.root))
        }
        song.persistent = grants.get(song.root) === true
      }
    }
    await this.repo.commit(scan, batch)
    batch.length = 0
  }

  async importFiles(roots: string[], folder: boolean, notify: (scan: Scan) => void,
    incremental: boolean = false): Promise<Scan> {
    this.cancelled = false
    const scan = new Scan()
    scan.id = await this.repo.begin()
    scan.state = 'running'
    const batch: Candidate[] = []
    const grants = new Map<string, boolean>()
    try {
      let after = 0
      let page: Root[] = roots.map(uri => {
        const source = new Root()
        source.uri = uri
        source.folder = folder
        return source
      })
      do {
        if (incremental) {
          page = await this.repo.roots(after)
        }
        for (const source of page) {
          const root = source.uri
          after = source.id
          if (this.cancelled) {
            break
          }
          if (incremental) {
            if (source.persistent) {
              try {
                await this.source.activate(root)
              } catch {
                // A grant may already be active. Actual read access is checked below.
              }
            }
            grants.set(root, source.persistent)
          }
          const seen = new Set<number>()
          let complete = true
          const maxId = incremental && source.folder ? source.maxId : 0
          const todo = [(source.folder ? 'D' : 'F') + root]
          while (todo.length && !this.cancelled) {
            const next = todo.pop()!
            const uri = next.substring(1)
            let song = new Candidate()
            song.uri = uri
            if (next[0] === 'D') {
              try {
                const entries = await this.reader.list(uri)
                for (const entry of entries) {
                  todo.push(entry)
                }
                continue
              } catch {
                complete = false
                song.failure = 'directory'
              }
            } else if (next[0] === 'E' || !audioFile(uri)) {
              complete = false
              song.failure = 'file'
            } else {
              const stamp = incremental ? await this.repo.fingerprint(uri) : [0, 0]
              if (stamp[2] > 0 && source.folder) {
                seen.add(stamp[2])
              }
              if (stamp[0] !== -1) {
                song = await this.reader.read(uri, stamp[0], stamp[1])
              }
              if (song.unchanged && source.folder && this.reader.sidecar && this.repo.attachMissing) {
                const text = await this.reader.sidecar(uri)
                if (text && !this.cancelled) { await this.repo.attachMissing(uri, text) }
              }
              if (stamp[0] === -1 || song.unchanged) {
                scan.skipped++
                scan.inspected++
                notify(scan)
                continue
              }
            }
            if (this.cancelled) {
              break
            }
            if (source.folder && !song.failure && !song.embedded && this.reader.sidecar) {
              song.sidecar = await this.reader.sidecar(uri)
            }
            song.root = root
            scan.inspected++
            batch.push(song)
            if (batch.length === 16 && !this.cancelled) {
              await this.flush(scan, batch, grants)
            }
            notify(scan)
          }
          // Only a complete traversal proves that a previously indexed URI is absent.
          let cursor = 0
          while (complete && cursor < maxId && !this.cancelled) {
            const old = await this.repo.sourceTracks(source.id, cursor)
            if (!old.length) {
              break
            }
            for (const row of old) {
              cursor = row.id
              if (cursor <= maxId && !seen.has(cursor) && !this.cancelled) {
                const missing = new Candidate()
                missing.uri = row.uri
                missing.failure = 'missing'
                batch.push(missing)
                scan.inspected++
                if (batch.length === 16) {
                  await this.flush(scan, batch, grants)
                }
                notify(scan)
              }
            }
          }
        }
      } while (incremental && page.length === 64 && !this.cancelled)
      if (batch.length && !this.cancelled) {
        await this.flush(scan, batch, grants)
      }
      scan.state = this.cancelled ? 'cancelled' : 'done'
    } catch {
      scan.state = 'error'
    }
    await this.repo.finish(scan)
    notify(scan)
    return scan
  }
}
