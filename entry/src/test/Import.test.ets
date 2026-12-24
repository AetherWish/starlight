import { describe, it, expect } from '@ohos/hypium'
import { Candidate, Root, SourceTrack, Scan, Track } from '../main/ets/music_library/Models'
import { Importer } from '../main/ets/music_library/Importer'
import { IMediaSource } from '../main/ets/music_library/LocalFile'
import { IMusicRepository } from '../main/ets/music_library/Repository'
import { IMetadataReader } from '../main/ets/metadata/Reader'

class Fixture implements IMediaSource, IMusicRepository, IMetadataReader {
  missing: boolean = false
  writes: string[] = []
  grants: string[] = []
  batches: number[] = []
  finished: string = ''
  async pick(folder: boolean): Promise<string[]> { return [] }
  async persist(uri: string): Promise<boolean> {
    this.grants.push(uri)
    return true
  }
  async activate(uri: string): Promise<void> {}
  async last(): Promise<string> { return '' }
  async remember(uri: string): Promise<boolean> { return false }
  async select(): Promise<string> { return '' }
  async restore(): Promise<string> { return '' }
  async page(after: Track): Promise<Track[]> { return [] }
  async retained(uri: string): Promise<boolean> { return false }
  async remove(id: number): Promise<void> {}
  async roots(after: number): Promise<Root[]> {
    const root = new Root()
    root.maxId = this.missing ? 3 : 0
    root.uri = 'root'
    root.folder = true
    return [root]
  }
  async sourceTracks(id: number, after: number): Promise<SourceTrack[]> {
    const row = new SourceTrack()
    row.id = 3
    row.uri = 'root/old.wav'
    return [row]
  }
  async fingerprint(uri: string): Promise<number[]> {
    return uri.endsWith('first.mp3') ? [42, 123] : [0, 0]
  }
  async begin(): Promise<number> { return 1 }
  async finish(scan: Scan): Promise<void> { this.finished = scan.state }

  async commit(scan: Scan, batch: Candidate[]): Promise<void> {
    this.batches.push(batch.length)
    for (const item of batch) {
      if (item.failure) {
        scan.failed++
      } else {
        this.writes.push(item.uri)
      }
    }
    scan.processed += batch.length
  }

  async list(uri: string): Promise<string[]> {
    if (uri === 'root') {
      if (this.missing) {
        return []
      }
      return ['Droot/sub', 'Froot/first.mp3', 'Eroot/bad']
    }
    return ['Froot/sub/second.FLAC']
  }

  attached: string = ''
  async sidecar(uri: string): Promise<string> {
    return uri.endsWith('first.mp3') ? '[00:01]fixture' : ''
  }
  async attachMissing(uri: string, text: string): Promise<void> { this.attached = uri }

  async read(uri: string, size: number = 0): Promise<Candidate> {
    const song = new Candidate()
    song.uri = uri
    song.unchanged = size === 42
    return song
  }
}

export default function importTests(): void {
  describe('Import', () => {
    it('incrementalKeepsUnchangedAndReadsNewFiles', 0, async () => {
      const f = new Fixture()
      const result = await new Importer(f, f, f).importFiles([], false, () => {}, true)
      expect(result.skipped).assertEqual(1)
      expect(f.attached).assertEqual('root/first.mp3')
      expect(result.failed).assertEqual(1)
      expect(f.writes.join()).assertEqual('root/sub/second.FLAC')
      expect(f.grants.length).assertEqual(0)
    })
    it('reportsAbsentTrackAfterCompleteWalk', 0, async () => {
      const f = new Fixture()
      f.missing = true
      const result = await new Importer(f, f, f).importFiles([], false, () => {}, true)
      expect(result.failed).assertEqual(1)
      expect(f.writes.length).assertEqual(0)
    })
    it('walksSubfolders', 0, async () => {
      const f = new Fixture()
      const result = await new Importer(f, f, f).importFiles(['root'], true, () => {})
      expect(result.failed).assertEqual(1)
      expect(f.writes.length).assertEqual(2)
      expect(f.writes[1]).assertEqual('root/sub/second.FLAC')
      expect(f.grants.length).assertEqual(1)
      expect(f.grants[0]).assertEqual('root')
    })
    it('batches', 0, async () => {
      const f = new Fixture()
      const files: string[] = []
      for (let i = 0; i < 35; i++) {
        files.push(i + '.wav')
      }
      files.push('invalid.txt')
      const result = await new Importer(f, f, f).importFiles(files, false, () => {})
      expect(f.batches.join(',')).assertEqual('16,16,4')
      expect(result.processed).assertEqual(36)
      expect(result.failed).assertEqual(1)
      expect(f.grants.length).assertEqual(35)
    })
    it('cancelDropsPendingBatch', 0, async () => {
      const f = new Fixture()
      const importer = new Importer(f, f, f)
      const files: string[] = []
      for (let i = 0; i < 24; i++) {
        files.push(i + '.aac')
      }
      await importer.importFiles(files, false, (scan: Scan) => {
        if (scan.inspected === 17) {
          importer.cancel()
        }
      })
      expect(f.writes.length).assertEqual(16)
      expect(f.grants.length).assertEqual(16)
      expect(f.finished).assertEqual('cancelled')
    })
  })
}
