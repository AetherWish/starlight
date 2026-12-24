import { extraTags } from '../metadata/ExtraTags'
import { createExtractor } from '../metadata/Extractor'
import { common } from '@kit.AbilityKit'
import { taskpool, util } from '@kit.ArkTS'
import { fileIo, picker } from '@kit.CoreFileKit'
import { Store } from '../database/Store'
import { detectLyricFormat, Lrc, LyricLine } from './Lrc'
import { matchSidecarName } from './LyricsMatch'

export class LyricsInfo {
  lines: LyricLine[] = []
  source: string = 'none'
  embedded: boolean = false
  format: string = 'none'
}

@Concurrent
function readLrc(uri: string): string {
  try {
    const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
    try {
      const size = fileIo.statSync(file.fd).size
      if (size <= 0 || size > 524288) {
        throw new Error('Invalid lyric length')
      }
      const bytes = new ArrayBuffer(size)
      const length = fileIo.readSync(file.fd, bytes)
      return util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(bytes, 0, length))
    } finally {
      fileIo.closeSync(file)
    }
  } catch {
    throw new Error('Lyric file unreadable')
  }
}

// Directory enumeration follows only the parent of the authorized audio URI.
// Only a sibling with the same stem is opened; the task returns lyric text, never its path.
@Concurrent
function readFolderSidecar(audioUri: string): string {
  if (!audioUri.startsWith('file://docs/') || audioUri.includes('?') || audioUri.includes('#')) {
    throw new Error('Unsupported sidecar source')
  }
  const last = audioUri.lastIndexOf('/')
  if (last <= 'file://docs'.length) {
    throw new Error('Invalid sidecar source')
  }
  try {
    const directory = decodeURIComponent(audioUri.substring('file://docs'.length, last))
    if (directory.split('/').includes('..')) {
      throw new Error('Unsafe path')
    }
    const audioName = decodeURIComponent(audioUri.substring(last + 1))
    const name = matchSidecarName(audioName, fileIo.listFileSync(directory))
    if (!name) {
      return ''
    }
    if (fileIo.lstatSync(directory + '/' + name).isSymbolicLink()) { return '' }
    const file = fileIo.openSync(directory + '/' + name, fileIo.OpenMode.READ_ONLY)
    try {
      const stat = fileIo.statSync(file.fd)
      if (!stat.isFile() || stat.size <= 0 || stat.size > 524288) {
        throw new Error('Invalid lyric length')
      }
      const bytes = new ArrayBuffer(stat.size)
      const length = fileIo.readSync(file.fd, bytes)
      return util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(bytes, 0, length))
    } finally {
      fileIo.closeSync(file)
    }
  } catch {
    throw new Error('Lyric file unreadable')
  }
}

export class LyricsStore {
  private context: common.UIAbilityContext
  private db: Store
  private parser: Lrc = new Lrc()

  constructor(context: common.UIAbilityContext, db: Store) {
    this.context = context
    this.db = db
  }

  private text(uri: string, kind: string): Promise<string> {
    return this.db.run<string>(async db => {
      const rows = kind === 'manual' ?
        await db.querySql('SELECT content FROM lyric_files WHERE audio=? AND length(content)>0 LIMIT 1', [uri]) :
        await db.querySql('SELECT l.content FROM lyrics l JOIN tracks t ON t.id=l.track_id WHERE t.uri=? AND l.kind=? LIMIT 1', [uri, kind])
      try { return rows.goToFirstRow() ? rows.getString(0) : '' } finally { rows.close() }
    })
  }

  private async embedded(uri: string): Promise<string> {
    try {
      const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
      try {
        const extractor = await createExtractor()
        try {
          extractor.fdSrc = { fd: file.fd, offset: 0, length: (await fileIo.stat(file.fd)).size }
          const tags = await extractor.fetchMetadata()
          return (await extraTags(uri, tags.customInfo))[2]
        } finally { await extractor.release() }
      } finally { await fileIo.close(file) }
    } catch { return '' }
  }

  private reading: Map<string, Promise<LyricsInfo>> = new Map<string, Promise<LyricsInfo>>()

  // True only when the audio is inside a folder that was imported and authorized.
  // A lone file grant may allow the chosen song but does not authorize sibling enumeration.
  private folderAuthorized(uri: string): Promise<boolean> {
    return this.db.run<boolean>(async db => {
      const rows = await db.querySql('SELECT 1 FROM sources s JOIN tracks t ON t.source_id=s.id ' +
        'WHERE t.uri=? AND s.root_uri<>t.uri AND length(s.root_uri)>1 ' +
        'AND substr(?,1,length(s.root_uri)+1)=s.root_uri || \'/\' LIMIT 1', [uri, uri])
      try {
        return rows.goToFirstRow()
      } finally {
        rows.close()
      }
    })
  }

  offset(uri: string): Promise<number> {
    return this.db.run<number>(async db => {
      const rows = await db.querySql('SELECT offset_ms FROM lyric_files WHERE audio=?', [uri])
      try {
        return rows.goToFirstRow() ? rows.getLong(0) : 0
      } finally {
        rows.close()
      }
    })
  }

  private unlinked(uri: string): Promise<boolean> {
    return this.db.run<boolean>(async db => {
      const rows = await db.querySql('SELECT 1 FROM lyric_unlinked WHERE audio=? LIMIT 1', [uri])
      try {
        return rows.goToFirstRow()
      } finally {
        rows.close()
      }
    })
  }

  adjust(uri: string, offset: number): Promise<void> {
    return this.db.run<void>(db => db.executeSql("INSERT INTO lyric_files(audio,content,offset_ms) VALUES(?,'',?) " +
      'ON CONFLICT(audio) DO UPDATE SET offset_ms=excluded.offset_ms', [uri, offset]))
  }

  // Removes the saved binding and suppresses embedded/sidecar fallbacks until the user binds again.
  detach(uri: string): Promise<void> {
    return this.db.run<void>(async db => {
      await db.executeSql('DELETE FROM lyric_files WHERE audio=?', [uri])
      await db.executeSql('INSERT OR REPLACE INTO lyric_unlinked(audio) VALUES(?)', [uri])
    })
  }

  async loadInfo(uri: string): Promise<LyricsInfo> {
    const pending = this.reading.get(uri)
    if (pending) { return pending }
    const work = this.resolveLyrics(uri)
    this.reading.set(uri, work)
    try { return await work } finally { this.reading.delete(uri) }
  }

  async load(uri: string): Promise<LyricLine[]> {
    return (await this.loadInfo(uri)).lines
  }

  private parseText(text: string): LyricLine[] {
    if (!text) { return [] }
    try { return this.parser.parse(text) } catch { return [] }
  }

  // Re-enables automatic matching after an explicit detach, then returns the embed
  // through the same manual -> live -> imported -> sidecar priority as normal loading.
  async relinkEmbedded(uri: string): Promise<LyricsInfo> {
    await this.db.run<void>(db => db.executeSql('DELETE FROM lyric_unlinked WHERE audio=?', [uri]))
    return await this.loadInfo(uri)
  }

  private async resolveLyrics(uri: string): Promise<LyricsInfo> {
    const info = new LyricsInfo()
    if (await this.unlinked(uri)) {
      // The association is suppressed, but probe embedded text so the link menu can
      // offer a one-tap way back without touching files outside the track metadata.
      info.embedded = this.parseText(await this.embedded(uri)).length > 0
      return info
    }
    const manualText = await this.text(uri, 'manual')
    const manual = this.parseText(manualText)
    if (manual.length) {
      info.lines = manual
      info.source = 'external'
      info.format = detectLyricFormat(manualText)
      return info
    }
    const liveText = await this.embedded(uri)
    const live = this.parseText(liveText)
    if (live.length) {
      info.lines = live
      info.source = 'embedded'
      info.embedded = true
      info.format = detectLyricFormat(liveText)
      return info
    }
    const importedText = await this.text(uri, 'embedded')
    const imported = this.parseText(importedText)
    if (imported.length) {
      info.lines = imported
      info.source = 'embedded'
      info.embedded = true
      info.format = detectLyricFormat(importedText)
      return info
    }
    if (uri.startsWith('file://docs/') && /\.(mp3|flac|aac|m4a|wav|ogg|opus|m4b|amr)$/i.test(uri)) {
      try {
        if (await this.folderAuthorized(uri)) {
          const text = await taskpool.execute(readFolderSidecar, uri) as string
          const lines = this.parseText(text)
          if (lines.length) {
            info.lines = lines
            info.source = 'external'
            info.format = detectLyricFormat(text)
            return info
          }
        }
      } catch {
        // Recheck an empty/unreadable directory when the next preview refreshes.
      }
    }
    const cached = await this.text(uri, 'sidecar')
    const cachedLines = this.parseText(cached)
    if (cachedLines.length) {
      info.lines = cachedLines
      info.source = 'external'
      info.format = detectLyricFormat(cached)
    }
    return info
  }

  async choose(uri: string): Promise<LyricsInfo | undefined> {
    const options = new picker.DocumentSelectOptions()
    options.maxSelectNumber = 1
    options.fileSuffixFilters = ['.lrc,.ttml']
    const files = await new picker.DocumentViewPicker(this.context).select(options)
    if (!files.length) {
      return undefined
    }
    let text: string
    try {
      text = await taskpool.execute(readLrc, files[0]) as string
    } catch {
      throw new Error('Lyric import failed')
    }
    const lines = this.parser.parse(text)
    if (!lines.length) {
      throw new Error('Missing time tags')
    }
    const info = new LyricsInfo()
    info.lines = lines
    info.source = 'external'
    info.format = detectLyricFormat(text)
    await this.db.run<void>(async db => {
      await db.executeSql(
        'INSERT OR REPLACE INTO lyric_files(audio,content,offset_ms) VALUES(?,?,0)', [uri, text])
      await db.executeSql('DELETE FROM lyric_unlinked WHERE audio=?', [uri])
    })
    return info
  }
}
