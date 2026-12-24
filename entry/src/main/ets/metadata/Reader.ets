import { matchSidecarName } from '../lyrics/LyricsMatch'
import { Lrc } from '../lyrics/Lrc'
import { createExtractor } from './Extractor'
import { taskpool, util } from '@kit.ArkTS'
import { supportsFolders } from '../music_library/FolderSupport'
import { fileIo } from '@kit.CoreFileKit'
import { Candidate, filename, sameFile } from '../music_library/Models'
import { flacFields, id3Order, parseOrder, tagValues } from './Tags'

@Concurrent
async function extract(uri: string, size: number, modified: number): Promise<string[]> {
  try {
    const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
    try {
      const stat = fileIo.statSync(file.fd)
      if (stat.size <= 0) {
        throw new Error('Empty file')
      }
      if (sameFile(stat.size, stat.mtime, size, modified)) {
        return []
      }
      const extractor = await createExtractor()
      try {
        extractor.fdSrc = { fd: file.fd, offset: 0, length: stat.size }
        const tags = await extractor.fetchMetadata()
        if (tags.hasAudio === 'no' || tags.hasAudio === 'false' || !(Number(tags.duration) > 0)) {
          throw new Error('No playable audio')
        }
        // Use the same key normalization and size guard as live playback so imported and
        // live metadata recognize SYNCEDLYRICS, TXXX:..., and vendor-prefixed lyric fields alike.
        const values = tags.customInfo ? tagValues(tags.customInfo) : ['', '', '', '', '']
        const embedded = values[2]
        // Album order numbers are not exposed as fixed fields by AVMetadataExtractor.
        // Read native FLAC Vorbis comments and ID3v2 TRCK/TPOS frames directly; other
        // containers rely on the system customInfo aliases handled by tagValues().
        const order: number[] = [0, 0]
        const credits: string[] = []
        try {
          const native = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
          try {
            const total = fileIo.statSync(native.fd).size
            const head = new ArrayBuffer(Math.min(total, 524288))
            const length = fileIo.readSync(native.fd, head)
            const bytes = new Uint8Array(head, 0, length)
            if (length >= 4 && bytes[0] === 102 && bytes[1] === 76 && bytes[2] === 97 && bytes[3] === 67) {
              const vorbis: Record<string, string> = {}
              for (const field of flacFields(bytes)) {
                const text = util.TextDecoder.create('utf-8').decodeToString(field)
                const split = text.indexOf('=')
                if (split > 0 && split < 64) {
                  const key = text.slice(0, split)
                  const value = text.slice(split + 1)
                  vorbis[key] = value
                  if (key.toUpperCase() === 'ARTIST' && value.trim()) { credits.push(value.trim()) }
                }
              }
              const nativeValues = tagValues(vorbis)
              order[0] = parseOrder(nativeValues[4])
              order[1] = parseOrder(nativeValues[3])
            } else if (length >= 10 && bytes[0] === 73 && bytes[1] === 68 && bytes[2] === 51) {
              const id3 = id3Order(bytes)
              order[0] = id3[0]
              order[1] = id3[1]
            }
          } finally {
            fileIo.closeSync(native)
          }
        } catch {
          order[0] = 0
          order[1] = 0
        }
        const trackNo = order[0] > 0 ? order[0] : parseOrder(values[4])
        const discNo = order[1] > 0 ? order[1] : parseOrder(values[3])
        // FLAC allows one ARTIST comment per performer. The system may return only one.
        const artist = credits.length > 1 ? credits.join('; ') : (tags.artist || credits[0] || '')
        return [tags.title || '', artist, tags.album || '', tags.albumArtist || '',
          tags.duration || '0', String(stat.size), String(stat.mtime), embedded, String(trackNo), String(discNo)]
      } finally {
        await extractor.release()
      }
    } finally {
      fileIo.closeSync(file)
    }
  } catch {
    throw new Error('Audio metadata unavailable')
  }
}

// Enumerate only one authorized directory per task. Never follow symbolic links.
@Concurrent
function children(root: string): string[] {
  if (!root.startsWith('file://docs/') || root.includes('?') || root.includes('#')) {
    throw new Error('Unsupported provider')
  }
  const path = decodeURIComponent(root.substring('file://docs'.length))
  if (path.split('/').includes('..')) {
    throw new Error('Unsafe path')
  }
  const result: string[] = []
  let names: string[]
  try {
    names = fileIo.listFileSync(path)
  } catch {
    throw new Error('Directory listing failed')
  }
  for (const name of names) {
    if (!name || name === '.' || name === '..' || name.includes('/')) {
      continue
    }
    const uri = root + '/' + encodeURIComponent(name)
    try {
      const stat = fileIo.lstatSync(path + '/' + name)
      if (!stat.isSymbolicLink()) {
        if (stat.isDirectory()) {
          result.push('D' + uri)
        } else if (stat.isFile() && /\.(mp3|flac|aac|m4a|wav|ogg|opus|m4b|amr)$/i.test(name)) {
          result.push('F' + uri)
        } else if (stat.isFile() && /\.lrc$/i.test(name)) {
          result.push('L' + uri)
        }
      }
    } catch {
      result.push('E' + uri)
    }
  }
  const lyrics = new Map<string, string[]>()
  for (const item of result) {
    if (item[0] !== 'L') { continue }
    const name = decodeURIComponent(item.slice(root.length + 2))
    const key = name.slice(0, -4).toLowerCase()
    const list = lyrics.get(key) || []
    list.push(name)
    lyrics.set(key, list)
  }
  const entries: string[] = []
  for (const item of result) {
    if (item[0] === 'L') { continue }
    if (item[0] === 'F') {
      const audio = decodeURIComponent(item.slice(root.length + 2))
      const candidates = lyrics.get(audio.slice(0, audio.lastIndexOf('.')).toLowerCase())
      if (candidates) {
        const match = matchSidecarName(audio, candidates)
        if (match) { entries.push('L' + root + '/' + encodeURIComponent(match)) }
      }
    }
    entries.push(item)
  }
  return entries
}

@Concurrent
function scanLrc(uri: string): string {
  try {
    const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
    try {
      const size = fileIo.statSync(file.fd).size
      if (size < 1 || size > 131072) { return '' }
      const bytes = new ArrayBuffer(size)
      const length = fileIo.readSync(file.fd, bytes)
      const text = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(bytes, 0, length))
      return new Lrc().parse(text).length ? text : ''
    } finally { fileIo.closeSync(file) }
  } catch { return '' }
}

export interface IMetadataReader {
  sidecar?(uri: string): Promise<string>
  list(uri: string): Promise<string[]>
  read(uri: string, size?: number, modified?: number): Promise<Candidate>
}

export class Reader implements IMetadataReader {
  private matches: Map<string, string> = new Map<string, string>()

  async sidecar(uri: string): Promise<string> {
    const path = this.matches.get(uri)
    if (!path) { return '' }
    this.matches.delete(uri)
    try { return await taskpool.execute(scanLrc, path) as string } catch { return '' }
  }

  async list(uri: string): Promise<string[]> {
    if (!supportsFolders()) {
      throw new Error('Folder scanning unavailable')
    }
    try {
      const root = uri.replace(/\/+$/, '')
      const entries = await taskpool.execute(children, root) as string[]
      const files: string[] = []
      let path = ''
      for (const item of entries) {
        if (item[0] === 'L') {
          path = item.slice(1)
          continue
        }
        const audio = item.slice(1)
        this.matches.delete(audio)
        if (path) { this.matches.set(audio, path) }
        path = ''
        files.push(item)
      }
      return files
    } catch {
      throw new Error('Directory scan incomplete')
    }
  }

  async read(uri: string, size: number = 0, modified: number = 0): Promise<Candidate> {
    const result = new Candidate()
    result.uri = uri
    try {
      const data = await taskpool.execute(extract, uri, size, modified) as string[]
      if (data.length === 0) {
        result.unchanged = true
        return result
      }
      result.title = data[0].trim() || filename(uri)
      result.artist = data[1].trim()
      result.album = data[2].trim()
      result.albumArtist = data[3].trim()
      result.duration = Number(data[4])
      result.size = Number(data[5])
      result.mtime = Number(data[6])
      result.embedded = data[7]
      result.trackNo = Number(data[8]) || 0
      result.discNo = Number(data[9]) || 0
    } catch {
      result.failure = 'metadata'
    }
    return result
  }
}
