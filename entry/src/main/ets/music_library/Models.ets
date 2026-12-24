export class Track {
  memberId: number = 0
  coverUri: string = ''
  favorite: boolean = false
  cursor: string | number = ''
  owner: string = ''
  albumName: string = ''
  id: number = 0
  title: string = ''
  artist: string = ''
  duration: number = 0
  addedAt: number = 0
  trackNo: number = 0
  discNo: number = 0
}

export class IndexBucket {
  key: string = ''
  position: number = 0
}

export class Candidate extends Track {
  uri: string = ''
  root: string = ''
  persistent: boolean = false
  album: string = ''
  albumArtist: string = ''
  size: number = 0
  mtime: number = 0
  unchanged: boolean = false
  embedded: string = ''
  sidecar: string = ''
  failure: string = ''
}

export class QueueItem {
  artist: string = ''
  album: string = ''
  trackId: number = 0
  id: number = 0
  position: number = 0
  count: number = 0
  uri: string = ''
  root: string = ''
  title: string = ''
  saved: boolean = false
  elapsed: number = 0
  originKind: number = 0
  originName: string = ''
  originList: number = 0
  originAlbum: number = 0
  originFolder: string = ''
  nextQueued: boolean = false
}

export class Scan {
  id: number = 0
  inspected: number = 0
  processed: number = 0
  skipped: number = 0
  duplicates: number = 0
  failed: number = 0
  temporary: number = 0
  state: string = 'idle'
}

export function filename(uri: string): string {
  const part = uri.substring(uri.lastIndexOf('/') + 1)
  try {
    return decodeURIComponent(part)
  } catch {
    return part
  }
}

export function audioFile(name: string): boolean {
  return /\.(mp3|flac|aac|m4a|wav|ogg|opus|m4b|amr)$/i.test(name)
}

export function resumeAt(value: number, duration: number): number {
  return value > 0 && value < duration - 1000 ? Math.floor(value) : 0
}

export class SourceTrack {
  id: number = 0
  uri: string = ''
}

export class Root {
  maxId: number = 0
  id: number = 0
  uri: string = ''
  folder: boolean = false
  persistent: boolean = false
}

export function sameFile(size: number, modified: number, oldSize: number, oldTime: number): boolean {
  return modified > 0 && size > 0 && size === oldSize && modified === oldTime
}
