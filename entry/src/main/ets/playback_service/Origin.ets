import { Filter } from '../database/Schema'
import { PlayOrigin } from './Policy'

export class PlayOriginInfo {
  kind: number = PlayOrigin.All
  name: string = ''
  playlistId: number = 0
  albumId: number = 0
  folder: string = ''
}

function folderName(uri: string): string {
  const parts = uri.split('/').filter(part => part.length > 0)
  const last = parts.length > 0 ? parts[parts.length - 1] : ''
  try {
    return decodeURIComponent(last)
  } catch {
    return last
  }
}

// Derive the display context from the same filter that created the playback queue.
export function originFor(filter: Filter, playlistName: string = ''): PlayOriginInfo {
  const origin = new PlayOriginInfo()
  if (filter.scope === -1) {
    origin.kind = PlayOrigin.Favorites
  } else if (filter.scope === -2) {
    origin.kind = PlayOrigin.Artist
    origin.name = filter.group ? filter.group.name : ''
  } else if (filter.scope === -3) {
    origin.albumId = filter.group?.albumId || 0
    origin.kind = PlayOrigin.Album
    origin.name = filter.group ? filter.group.name : ''
  } else if (filter.scope === -4) {
    origin.folder = filter.group?.folder || ''
    origin.kind = PlayOrigin.Folder
    origin.name = filter.group && filter.group.folder ? folderName(filter.group.folder) : ''
  } else if (filter.scope > 0) {
    origin.playlistId = filter.scope
    origin.kind = PlayOrigin.Playlist
    origin.name = playlistName
  }
  return origin
}
