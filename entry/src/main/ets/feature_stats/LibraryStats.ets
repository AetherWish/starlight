import { Store } from '../database/Store'

export class NameStat {
  name: string = ''
  tracks: number = 0
  durationMs: number = 0
}

export class RecentTrack {
  id: number = 0
  title: string = ''
  artist: string = ''
  durationMs: number = 0
}

export class LibraryStats {
  tracks: number = 0
  favorites: number = 0
  artists: number = 0
  albums: number = 0
  playlists: number = 0
  durationMs: number = 0
  topArtists: NameStat[] = []
  recentlyAdded: RecentTrack[] = []
}

function countOf(value: number): number {
  return value > 0 ? value : 0
}

export async function readStats(store: Store): Promise<LibraryStats> {
  return store.run<LibraryStats>(async db => {
    const result = new LibraryStats()
    const totals = await db.querySql('SELECT COUNT(*),COALESCE(SUM(favorite),0),COALESCE(SUM(duration_ms),0),' +
      "(SELECT COUNT(DISTINCT coalesce(ar.name,t.artist)) FROM tracks t LEFT JOIN track_artists ta ON ta.track_id=t.id " +
      "LEFT JOIN artists ar ON ar.id=ta.artist_id WHERE t.in_library=1),COUNT(DISTINCT album_id) " +
      'FROM tracks WHERE in_library=1')
    try {
      if (totals.goToFirstRow()) {
        result.tracks = countOf(totals.getLong(0))
        result.favorites = countOf(totals.getLong(1))
        result.durationMs = countOf(totals.getLong(2))
        result.artists = countOf(totals.getLong(3))
        result.albums = countOf(totals.getLong(4))
      }
    } finally {
      totals.close()
    }
    const listCount = await db.querySql('SELECT COUNT(*) FROM playlists')
    try {
      if (listCount.goToFirstRow()) {
        result.playlists = countOf(listCount.getLong(0))
      }
    } finally {
      listCount.close()
    }
    const artists = await db.querySql("SELECT coalesce(ar.name,t.artist),COUNT(*),COALESCE(SUM(t.duration_ms),0) FROM tracks t " +
      "LEFT JOIN track_artists ta ON ta.track_id=t.id LEFT JOIN artists ar ON ar.id=ta.artist_id " +
      "WHERE t.in_library=1 GROUP BY 1 ORDER BY 2 DESC,1 COLLATE NOCASE ASC LIMIT 5")
    try {
      while (artists.goToNextRow()) {
        const item = new NameStat()
        item.name = artists.getString(0)
        item.tracks = countOf(artists.getLong(1))
        item.durationMs = countOf(artists.getLong(2))
        result.topArtists.push(item)
      }
    } finally {
      artists.close()
    }
    const recent = await db.querySql('SELECT id,title,artist,duration_ms FROM tracks WHERE in_library=1 ' +
      'ORDER BY COALESCE(added_at,0) DESC,id DESC LIMIT 6')
    try {
      while (recent.goToNextRow()) {
        const item = new RecentTrack()
        item.id = recent.getLong(0)
        item.title = recent.getString(1)
        item.artist = recent.getString(2)
        item.durationMs = countOf(recent.getLong(3))
        result.recentlyAdded.push(item)
      }
    } finally {
      recent.close()
    }
    return result
  })
}
