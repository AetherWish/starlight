import { JournalRepository } from '../feature_journal/JournalRepository'
import { registerCoverAccess } from '../media_session/CoverLoader'
import { ViewportMemory } from '../adaptive_layout/Layout'
import { Collections } from '../feature_playlist/Collections'
import { LyricsStore } from '../lyrics/LyricsStore'
import { common } from '@kit.AbilityKit'
import { Store } from '../database/Store'
import { Settings } from '../settings/Settings'
import { Repository } from '../music_library/Repository'
import { LocalFile } from '../music_library/LocalFile'
import { Importer } from '../music_library/Importer'
import { Reader } from '../metadata/Reader'
import { LibraryViewModel } from '../feature_library/LibraryViewModel'
import { PlayerViewModel } from '../feature_player/PlayerViewModel'
import { Playback } from '../playback_service/Playback'

export class Services {
  viewport: ViewportMemory = new ViewportMemory()
  library: LibraryViewModel
  player: PlayerViewModel
  private db: Store
  private playback: Playback
  private releaseCoverAccess: () => void
  orientationChanged?: (mode: number) => Promise<void>
  private bars?: (dark: boolean) => void

  setSystemBarMode(dark: boolean): void {
    this.bars?.(dark)
  }

  setSystemBarHandler(handler?: (dark: boolean) => void): void {
    this.bars = handler
  }

  constructor(context: common.UIAbilityContext) {
    this.db = new Store(context)
    const repo = new Repository(this.db)
    const settings = new Settings(context)
    const source = new LocalFile(context, repo, settings)
    this.releaseCoverAccess = registerCoverAccess(async (uri: string) => {
      const root = await repo.coverRoot(uri)
      if (!root) { throw new Error('No saved cover grant') }
      await source.activate(root)
    })
    const lyrics = new LyricsStore(context, this.db)
    this.playback = new Playback(context, source, repo, settings, lyrics)
    this.player = new PlayerViewModel(this.playback, lyrics, new JournalRepository(this.db))
    this.db.onRestored = () => { this.player.journal.reset() }
    this.library = new LibraryViewModel(repo, source, new Importer(source, repo, new Reader()), new Collections(this.db), this.db, this.playback)
  }

  async destroy(): Promise<void> {
    try {
      await Promise.all([this.library.stop(), this.playback.destroy()])
    } finally {
      this.releaseCoverAccess()
      await this.db.close()
    }
  }
}
