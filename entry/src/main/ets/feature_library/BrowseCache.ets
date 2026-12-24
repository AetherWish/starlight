import { Filter, LibraryGroup } from '../database/Schema'
import { IndexBucket, Track } from '../music_library/Models'

export class BrowsePage {
  page: number = 1
  total: number = 0
  more: boolean = false
  songs: Track[] = []
  groups: LibraryGroup[] = []
  indexes: IndexBucket[] = []
  cursors: Track[] = []
  key: string = ''
}

// One page per library tab plus the most recent collection. Never retain a page per playlist.
export class BrowseCache {
  private pages: Map<number, BrowsePage> = new Map<number, BrowsePage>()

  private slot(filter: Filter): number {
    return filter.group || filter.scope > 0 ? 1 : filter.scope
  }

  save(filter: Filter, page: BrowsePage): void {
    page.key = JSON.stringify(filter)
    this.pages.set(this.slot(filter), page)
  }

  find(filter: Filter, page: number): BrowsePage | undefined {
    const saved = this.pages.get(this.slot(filter))
    return saved && saved.page === page && saved.key === JSON.stringify(filter) ? saved : undefined
  }

  clear(): void { this.pages.clear() }
}
