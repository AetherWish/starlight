import { createExtractor } from '../metadata/Extractor'
import { image } from '@kit.ImageKit'
import { fileIo } from '@kit.CoreFileKit'

export class CoverInfo {
  artist: string = ''
  album: string = ''
  cover?: image.PixelMap = undefined
}

// Reads the embedded cover of an authorized audio file. Decoded covers are retained in
// a small LRU cache (original PixelMaps), while callers receive their own clone and must
// release it after replacing or closing the current track. This keeps re-mounted player
// artwork instant and lets the media session reuse the same decoded source.
let thumbnailWork: Promise<void> = Promise.resolve()
const CACHE_LIMIT: number = 6
const THUMB_LIMIT: number = 48

class CoverEntry {
  key: string = ''
  artist: string = ''
  album: string = ''
  cover?: image.PixelMap = undefined
}

const coverCache: Map<string, CoverEntry> = new Map<string, CoverEntry>()
const coverWork: Map<string, Promise<CoverEntry>> = new Map<string, Promise<CoverEntry>>()

function bucket(maxSide: number): number {
  return maxSide <= 112 ? 112 : (maxSide <= 512 ? 512 : 1024)
}

export function preloadPlayerCover(uri: string): void {
  if (uri) { coverEntry(uri, 1024).catch(() => {}) }
}

export function loadCover(uri: string, maxSide: number): Promise<CoverInfo> {
  return coverEntry(uri, maxSide).then(entry => cloneEntry(entry))
}

function coverEntry(uri: string, maxSide: number): Promise<CoverEntry> {
  const size = bucket(maxSide)
  const key = uri + '|' + size.toString()
  const cached = coverCache.get(key)
  if (cached) {
    touch(key)
    return Promise.resolve(cached)
  }
  const pending = coverWork.get(key)
  if (pending) {
    return pending
  }
  let decoded: Promise<CoverInfo>
  if (size <= 112) {
    decoded = thumbnailWork.then(() => decodeCover(uri, size))
    thumbnailWork = decoded.then(() => {}, () => {})
  } else {
    decoded = decodeCover(uri, size)
  }
  const task: Promise<CoverEntry> = decoded.then(result => {
    const entry = new CoverEntry()
    entry.key = key
    entry.artist = result.artist
    entry.album = result.album
    entry.cover = result.cover
    if (entry.cover) {
      if (coverWork.get(key) === task) {
        store(entry)
      } else {
        entry.cover.release().catch(() => {})
        entry.cover = undefined
      }
    }
    return entry
  })
  coverWork.set(key, task)
  const clear = (): void => {
    if (coverWork.get(key) === task) {
      coverWork.delete(key)
    }
  }
  task.then(clear, clear)
  return task
}

// Synchronous cache lookup for freshly mounted Artwork/backdrop components. The returned
// PixelMap is a clone owned by the caller, so this never flashes a loading placeholder
// when returning from lyrics or another page for an already decoded cover.
export function cachedCover(uri: string, maxSide: number): image.PixelMap | undefined {
  if (!uri) {
    return undefined
  }
  const key = uri + '|' + bucket(maxSide).toString()
  const entry = coverCache.get(key)
  if (!entry || !entry.cover) {
    return undefined
  }
  touch(key)
  try {
    return entry.cover.cloneSync()
  } catch {
    return undefined
  }
}

export function clearCoverCache(): void {
  coverWork.clear()
  coverCache.forEach((entry: CoverEntry) => {
    entry.cover?.release().catch(() => {})
  })
  coverCache.clear()
}

function touch(key: string): void {
  const entry = coverCache.get(key)
  if (!entry) {
    return
  }
  coverCache.delete(key)
  coverCache.set(key, entry)
}

function store(entry: CoverEntry): void {
  const old = coverCache.get(entry.key)
  if (old) {
    coverCache.delete(entry.key)
    if (old.cover && old.cover !== entry.cover) {
      old.cover.release().catch(() => {})
    }
  }
  coverCache.set(entry.key, entry)
  // Keep list thumbnails from evicting full player covers and vice versa.
  const small = entry.key.endsWith('|112')
  const limit = small ? THUMB_LIMIT : CACHE_LIMIT
  let first = ''
  let count = 0
  coverCache.forEach((_value: CoverEntry, key: string) => {
    if (key.endsWith('|112') === small) {
      if (!first) { first = key }
      count++
    }
  })
  if (count > limit) {
    const evicted = coverCache.get(first)
    coverCache.delete(first)
    evicted?.cover?.release().catch(() => {})
  }
}

function cloneEntry(entry: CoverEntry): CoverInfo {
  const result = new CoverInfo()
  result.artist = entry.artist
  result.album = entry.album
  if (entry.cover) {
    try {
      result.cover = entry.cover.cloneSync()
    } catch {
      result.cover = undefined
    }
  }
  return result
}

let restoreAccess: ((uri: string) => Promise<void>) | undefined = undefined

export function registerCoverAccess(restore: (uri: string) => Promise<void>): () => void {
  restoreAccess = restore
  return () => {
    if (restoreAccess === restore) {
      restoreAccess = undefined
      clearCoverCache()
    }
  }
}

async function openCoverFile(uri: string): Promise<fileIo.File> {
  try {
    return await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
  } catch {
    const restore = restoreAccess
    if (!restore) { throw new Error('Cover unavailable') }
    try {
      await restore(uri)
      return await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
    } catch {
      throw new Error('Cover access unavailable')
    }
  }
}

async function decodeCover(uri: string, maxSide: number): Promise<CoverInfo> {
  const result = new CoverInfo()
  try {
    const file = await openCoverFile(uri)
    try {
      const extractor = await createExtractor()
      try {
        extractor.fdSrc = { fd: file.fd, offset: 0, length: (await fileIo.stat(file.fd)).size }
        try {
          if (maxSide > 112) {
          const tags = await extractor.fetchMetadata()
          result.artist = tags.artist || ''
          result.album = tags.album || ''
          }
        } catch {
          // Artist tags are optional; a readable cover is still useful.
        }
        try {
          const art = await extractor.fetchAlbumCover()
          let owned = false
          try {
            const info = await art.getImageInfo()
            const side = Math.max(info.size.width, info.size.height)
            const factor = side > maxSide ? maxSide / side : 1
            if (factor < 1) {
              await art.scale(factor, factor)
            }
            result.cover = art
            owned = true
          } finally {
            if (!owned) {
              await art.release().catch(() => {})
            }
          }
        } catch {
          // The track may not embed artwork.
        }
      } finally {
        await extractor.release()
      }
    } finally {
      await fileIo.close(file)
    }
  } catch {
    // File access and metadata are optional. Keep any artwork already acquired.
    return result
  }
  return result
}
