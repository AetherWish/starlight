import { sectionMotion } from '../common/SectionMotion'
import { localDay } from './Periods'
import { onAccent, accent, accentText, soft } from '../common/Palette'
import { clockText } from '../adaptive_layout/Layout'
import { AppIcon } from '../common/AppIcon'
import { GlassDepth, glassEnabled, GlassModifier } from '../common/Immersive'
import { LibraryViewModel, PlayRank } from '../feature_library/LibraryViewModel'
import { NameStat, RecentTrack } from './LibraryStats'

@Component
export struct StatsPage {
  @StorageProp('activePalette') activePalette: number = 0
  onTravel: (dy: number) => void = () => {}
  onJournal: () => void = () => {}
  @ObjectLink model: LibraryViewModel
  @Prop compact: boolean = false
  @Prop split: boolean = false
  @Prop reduced: boolean = false
  @Prop saving: boolean = false
  @Prop bottomClearance: number = 0

  @State libraryTab: boolean = false

  private switchStats(library: boolean): void {
    if (library === this.libraryTab) { return }
    this.libraryTab = library
    if (library) { this.model.loadStats() } else { this.model.rank(this.period, this.kind, this.periodOffset) }
  }

  @Builder
  tabButton(library: boolean) {
    Button(library ? $r('app.string.stats_library') : $r('app.string.stats_play'))
      .id(library ? 'libraryStats' : 'playStats').height(40).layoutWeight(1).fontSize(15)
      .fontColor(this.libraryTab === library ? accentText(this.activePalette) : $r('app.color.muted'))
      .backgroundColor(this.libraryTab === library ? soft(this.activePalette) : Color.Transparent)
      .animation({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut })
      .onClick(() => this.switchStats(library))
  }

  @State periodOffset: number = 0
  @State period: number = 0
  @State kind: number = 0
  private periodLabel(): ResourceStr {
    const start = this.model.rankingStart
    if (!start) { return '' }
    if (this.period === 0) { return localDay(start) }
    const date = new Date(start)
    if (this.period === 1) {
      // The Thursday determines the ISO week year, even for a Monday in December.
      date.setDate(date.getDate() + 3)
      const year = date.getFullYear()
      const days = (Date.UTC(year, date.getMonth(), date.getDate()) - Date.UTC(year, 0, 1)) / 86400000
      return $r('app.string.calendar_week', year, Math.floor(days / 7) + 1)
    }
    if (this.period === 2) { return $r('app.string.calendar_month', date.getFullYear(), date.getMonth() + 1) }
    return $r('app.string.calendar_year', date.getFullYear())
  }

  private periods: Resource[] = [$r('app.string.p_day'), $r('app.string.p_week'), $r('app.string.p_month'), $r('app.string.p_year')]
  private kinds: Resource[] = [$r('app.string.stat_tracks'), $r('app.string.artists_tab'), $r('app.string.albums_tab'), $r('app.string.playlists')]

  @Builder
  choices(options: Resource[], time: boolean) {
    Scroll() {
      Row({ space: 6 }) {
        ForEach(options, (label: Resource, index: number) => {
          Button(label).id((time ? 'period-' : 'kind-') + index).fontSize(13).height(36)
            .backgroundColor((time ? this.period : this.kind) === index ? accent(this.activePalette) : $r('app.color.plate'))
            .fontColor((time ? this.period : this.kind) === index ? onAccent(this.activePalette) : $r('app.color.ink'))
            .onClick(() => {
              const nextPeriod = time ? index : this.period
              const nextKind = time ? this.kind : index
              const nextOffset = time ? 0 : this.periodOffset
              this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut }, () => {
                this.period = nextPeriod
                this.kind = nextKind
                this.periodOffset = nextOffset
              })
              this.model.rank(nextPeriod, nextKind, nextOffset)
            })
        })
      }
    }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
  }

  private glass(): boolean {
    return glassEnabled(this.reduced, this.saving)
  }

  aboutToAppear(): void {
    this.model.rank(this.period, this.kind, this.periodOffset)
    this.model.loadStats()
  }

  private artistMax(): number {
    return this.model.stats.topArtists.length > 0 ? Math.max(1, this.model.stats.topArtists[0].tracks) : 1
  }

  private rankMax(): number {
    return this.model.ranking.length > 0 ? Math.max(1, this.model.ranking[0].count) : 1
  }

  @Builder
  statCardContent(icon: Resource, label: Resource, value: string) {
    Stack() {
      AppIcon({ glyph: icon, iconSize: 16, tint: accentText(this.activePalette) })
    }
    .width(30).height(30).borderRadius(10).backgroundColor(soft(this.activePalette))
    Text(value).fontSize(this.compact ? 17 : 21).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
      .maxLines(1)
    Text(label).fontSize(this.compact ? 10 : 11).fontColor($r('app.color.muted')).maxLines(1)
  }

  @Builder
  statCard(icon: Resource, label: Resource, value: string, testId: string) {
    if (this.glass()) {
      Column({ space: 4 }) {
        this.statCardContent(icon, label, value)
      }
      .id(testId)
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 10, right: 8, top: this.compact ? 8 : 12, bottom: this.compact ? 8 : 12 })
      .borderRadius(this.compact ? 16 : 20)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint')))
    } else {
      Column({ space: 4 }) {
        this.statCardContent(icon, label, value)
      }
      .id(testId)
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 10, right: 8, top: this.compact ? 8 : 12, bottom: this.compact ? 8 : 12 })
      .backgroundColor($r('app.color.surface'))
      .borderRadius(this.compact ? 16 : 20)
      .border({ width: 1, color: $r('app.color.line') })
    }
  }

  @Builder
  artistRow(item: NameStat, index: number) {
    Row({ space: 10 }) {
      Text((index + 1).toString().padStart(2, '0'))
        .fontSize(11).fontWeight(FontWeight.Medium).fontColor(index === 0 ? accentText(this.activePalette) : $r('app.color.muted'))
        .width(22).textAlign(TextAlign.Center)
      Column({ space: 5 }) {
        Row() {
          Text(item.name).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          Text($r('app.string.num_songs', item.tracks)).fontSize(11).fontColor($r('app.color.muted'))
        }.width('100%')
        Progress({ value: item.tracks, total: this.artistMax(), type: ProgressType.Linear })
          .width('100%').height(6)
          .color(accent(this.activePalette))
          .backgroundColor($r('app.color.plate'))
          .style({ strokeWidth: 6 })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }
    .width('100%').padding({ left: 6, right: 6, top: 5, bottom: 5 })
  }

  @Builder
  recentRow(track: RecentTrack, index: number) {
    Row({ space: 10 }) {
      Stack() {
        AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 16, tint: accentText(this.activePalette) })
      }
      .width(34).height(34).borderRadius(11).backgroundColor(soft(this.activePalette))
      Column({ space: 2 }) {
        Text(track.title).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(track.artist || $r('app.string.unknown_artist')).fontSize(11).fontColor($r('app.color.muted'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Text(clockText(track.durationMs)).fontSize(11).fontColor($r('app.color.muted'))
    }
    .width('100%').padding({ left: 8, right: 8, top: 6, bottom: 6 })
  }

  @Builder
  heroContent() {
        Column().width(this.compact ? 110 : 150).height(this.compact ? 110 : 150).borderRadius(80)
          .backgroundColor(onAccent(this.activePalette)).opacity(0.08).position({ x: '72%', y: '35%' })
        Column().width(this.compact ? 70 : 96).height(this.compact ? 70 : 96).borderRadius(50)
          .backgroundColor(onAccent(this.activePalette)).opacity(0.08).position({ x: '78%', y: '-28%' })
        Column({ space: this.compact ? 5 : 7 }) {
          Row({ space: 7 }) {
            AppIcon({ glyph: $r('sys.symbol.clock_arrow_2_circlepath'), iconSize: 16, tint: onAccent(this.activePalette) })
            Text($r('app.string.total_duration')).fontSize(12).fontWeight(FontWeight.Medium)
              .fontColor(onAccent(this.activePalette)).opacity(0.78)
          }
          Text(clockText(this.model.stats.durationMs)).id('totalDuration')
            .fontSize(this.compact ? 30 : 38).fontWeight(FontWeight.Bold)
            .fontColor(onAccent(this.activePalette)).letterSpacing(-1)
          Text($r('app.string.total_duration_hint')).fontSize(11).fontColor(onAccent(this.activePalette)).opacity(0.74)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).width('100%')
  }

  @Builder
  heroCard() {
    if (this.glass()) {
      Stack({ alignContent: Alignment.Start }) {
        this.heroContent()
      }
      .width('100%').padding({ left: 18, right: 18, top: this.compact ? 12 : 18, bottom: this.compact ? 12 : 18 })
      .borderRadius(this.compact ? 22 : 28)
      .clip(true)
      .attributeModifier(new GlassModifier(GlassDepth.Thick, false, accent(this.activePalette)))
    } else {
      Stack({ alignContent: Alignment.Start }) {
        this.heroContent()
      }
      .width('100%').padding({ left: 18, right: 18, top: this.compact ? 12 : 18, bottom: this.compact ? 12 : 18 })
      .backgroundColor(accent(this.activePalette)).borderRadius(this.compact ? 22 : 28)
      .clip(true)
    }
  }

  @Builder
  summaryContent() {
        AppIcon({ glyph: $r('sys.symbol.music_note_list'), iconSize: 15, tint: accentText(this.activePalette) })
        Text($r('app.string.stat_artists')).fontSize(13).fontColor($r('app.color.ink')).layoutWeight(1)
        Text(this.model.stats.artists.toString()).fontSize(14).fontWeight(FontWeight.Bold).fontColor(accentText(this.activePalette))
        Text('·').fontSize(13).fontColor($r('app.color.muted'))
        Text($r('app.string.stat_albums')).fontSize(13).fontColor($r('app.color.ink'))
        Text(this.model.stats.albums.toString()).fontSize(14).fontWeight(FontWeight.Bold).fontColor(accentText(this.activePalette))
  }

  @Builder
  summaryRow() {
    if (this.glass()) {
      Row({ space: 8 }) {
        this.summaryContent()
      }
      .width('100%').padding({ left: 12, right: 12, top: this.compact ? 8 : 11, bottom: this.compact ? 8 : 11 })
      .borderRadius(16)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint')))
    } else {
      Row({ space: 8 }) {
        this.summaryContent()
      }
      .width('100%').padding({ left: 12, right: 12, top: this.compact ? 8 : 11, bottom: this.compact ? 8 : 11 })
      .backgroundColor($r('app.color.surface')).borderRadius(16)
      .border({ width: 1, color: $r('app.color.line') })
    }
  }

  @Builder
  topArtistsContent() {
        Row({ space: 8 }) {
          Text($r('app.string.top_artists')).fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            .layoutWeight(1)
          Text($r('app.string.top_artists_hint')).fontSize(11).fontColor($r('app.color.muted'))
        }.width('100%').padding({ left: 4, right: 4, bottom: 4 })
        if (this.model.stats.topArtists.length === 0) {
          Text($r('app.string.stats_empty')).fontSize(12).fontColor($r('app.color.muted')).padding(12)
        } else {
          ForEach(this.model.stats.topArtists, (item: NameStat, index: number) => {
            this.artistRow(item, index)
          }, (item: NameStat, index: number) => item.name + index.toString())
        }
  }

  @Builder
  topArtistsCard() {
    if (this.glass()) {
      Column({ space: 4 }) {
        this.topArtistsContent()
      }
      .width('100%').padding({ left: 8, right: 8, top: 10, bottom: 10 })
      .borderRadius(20)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint')))
    } else {
      Column({ space: 4 }) {
        this.topArtistsContent()
      }
      .width('100%').padding({ left: 8, right: 8, top: 10, bottom: 10 })
      .backgroundColor($r('app.color.surface')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.line') })
    }
  }

  @Builder
  recentContent() {
        Row({ space: 8 }) {
          Text($r('app.string.recently_added')).fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            .layoutWeight(1)
          AppIcon({ glyph: $r('sys.symbol.clock_arrow_2_circlepath'), iconSize: 15, tint: $r('app.color.muted') })
        }.width('100%').padding({ left: 4, right: 4, top: 3, bottom: 4 })
        if (this.model.stats.recentlyAdded.length === 0) {
          Text($r('app.string.stats_empty')).fontSize(12).fontColor($r('app.color.muted')).padding(12)
        } else {
          ForEach(this.model.stats.recentlyAdded, (track: RecentTrack, index: number) => {
            this.recentRow(track, index)
          }, (track: RecentTrack) => track.id.toString() + track.title)
        }
  }

  @Builder
  recentCard() {
    Column({ space: 3 }) {
      this.recentContent()
    }
    .width('100%').padding({ left: 6, right: 6, top: 8, bottom: 8 })
    .backgroundColor($r('app.color.surface')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.line') })
  }

  @Builder
  rankingContent() {
    Row({ space: 8 }) {
      AppIcon({ glyph: $r('sys.symbol.play_fill'), iconSize: 16, tint: accentText(this.activePalette) })
      Text($r('app.string.play_counts')).fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        .layoutWeight(1)
      Text(this.periodLabel()).fontSize(11).fontColor($r('app.color.muted'))
    }.width('100%').padding({ left: 4, right: 4, top: 3, bottom: 4 })

    if (this.model.rankingError) {
      Column({ space: 8 }) {
        Text($r('app.string.library_error')).fontSize(12).fontColor($r('app.color.muted')).textAlign(TextAlign.Center)
        Button($r('app.string.retry'), { type: ButtonType.Capsule }).id('retryRanking').height(34).fontSize(12)
          .backgroundColor(soft(this.activePalette)).fontColor(accentText(this.activePalette))
          .onClick(() => this.model.rank(this.period, this.kind, this.periodOffset, this.model.rankingPage))
      }.width('100%').padding({ top: 10, bottom: 10 })
    } else if (this.model.ranking.length === 0) {
      Column({ space: 6 }) {
        AppIcon({ glyph: $r('sys.symbol.play_fill'), iconSize: 26, tint: accentText(this.activePalette) })
        Text($r('app.string.stats_empty')).fontSize(12).fontColor($r('app.color.muted')).textAlign(TextAlign.Center)
      }.width('100%').padding({ top: 12, bottom: 12 })
    } else {
      ForEach(this.model.ranking, (item: PlayRank, index: number) => {
        Row({ space: 10 }) {
          Text((index + 1).toString().padStart(2, '0'))
            .fontSize(11).fontWeight(index < 3 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(index < 3 ? accentText(this.activePalette) : $r('app.color.muted'))
            .width(22).textAlign(TextAlign.Center)
          Column({ space: 5 }) {
            Text(item.label).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Progress({ value: item.count, total: this.rankMax(), type: ProgressType.Linear })
              .width('100%').height(5)
              .color(accent(this.activePalette))
              .backgroundColor($r('app.color.plate'))
              .style({ strokeWidth: 5 })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Text(item.count.toString()).fontSize(13).fontWeight(FontWeight.Bold)
            .fontColor(accentText(this.activePalette)).constraintSize({ minWidth: 28 }).textAlign(TextAlign.End)
        }.width('100%').padding({ left: 6, right: 6, top: 5, bottom: 5 })
      }, (item: PlayRank, index: number) => index.toString() + item.label + ':' + item.count.toString())

      if (this.model.rankingPage > 0 || this.model.rankingMore) {
        Row({ space: 8 }) {
          Button($r('app.string.back_page'), { type: ButtonType.Capsule }).id('earlierRankPage').height(36).fontSize(12)
            .layoutWeight(1).enabled(this.model.rankingPage > 0)
            .backgroundColor(soft(this.activePalette)).fontColor(accentText(this.activePalette))
            .opacity(this.model.rankingPage > 0 ? 1 : 0.4)
            .onClick(() => this.model.rank(this.period, this.kind, this.periodOffset, this.model.rankingPage - 1))
          Button($r('app.string.forward_page'), { type: ButtonType.Capsule }).id('laterRankPage').height(36).fontSize(12)
            .layoutWeight(1).enabled(this.model.rankingMore)
            .backgroundColor(soft(this.activePalette)).fontColor(accentText(this.activePalette))
            .opacity(this.model.rankingMore ? 1 : 0.4)
            .onClick(() => this.model.rank(this.period, this.kind, this.periodOffset, this.model.rankingPage + 1))
        }.width('100%').padding({ top: 4 })
      }
    }
  }

  @Builder
  rankingCard() {
    if (this.kind !== 0 && this.glass()) {
      Column({ space: 2 }) {
        this.rankingContent()
      }
      .width('100%').padding({ left: 8, right: 8, top: 10, bottom: 10 })
      .borderRadius(20)
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, $r('app.color.glass_tint')))
    } else {
      Column({ space: 2 }) {
        this.rankingContent()
      }
      .width('100%').padding({ left: 8, right: 8, top: 10, bottom: 10 })
      .backgroundColor($r('app.color.surface')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.line') })
    }
  }

  build() {
    Scroll() {
      Column({ space: this.compact ? 9 : 14 }) {
        Column({ space: 3 }) {
          Text($r('app.string.insights')).fontSize(this.compact ? 25 : 30).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink')).letterSpacing(-0.5)
        }
        .width('100%').alignItems(HorizontalAlign.Start)
        .padding({ top: this.compact ? 6 : (this.split ? 20 : 14), bottom: 2 })

        Row({ space: 4 }) {
          this.tabButton(false)
          this.tabButton(true)
        }.width('100%').padding(4).borderRadius(24)
          .backgroundColor(this.glass() ? Color.Transparent : $r('app.color.surface'))
          .attributeModifier(new GlassModifier(GlassDepth.Regular, false, undefined, this.glass()))
        ForEach([this.libraryTab], (library: boolean) => {
          Column({ space: this.compact ? 9 : 14 }) {
            if (library && this.model.statsError && this.model.stats.tracks === 0) {
              Column({ space: 10 }) {
                AppIcon({ glyph: $r('sys.symbol.play_fill'), iconSize: 30, tint: accentText(this.activePalette) })
                Text($r('app.string.library_error')).fontSize(13).fontColor($r('app.color.ink')).textAlign(TextAlign.Center)
                Button($r('app.string.retry'), { type: ButtonType.Capsule }).id('retryStats').height(36).fontSize(12)
                  .fontColor(onAccent(this.activePalette)).backgroundColor(accent(this.activePalette))
                  .onClick(() => { this.model.loadStats() })
              }.width('100%').padding(24).backgroundColor($r('app.color.surface')).borderRadius(22)
            } else if (!library) {
              this.choices(this.periods, true)
              this.choices(this.kinds, false)
              Row() {
                Button('‹').id('earlierPeriod').width(40).height(36).padding(0).fontSize(24)
                  .backgroundColor(soft(this.activePalette)).fontColor(accentText(this.activePalette))
                  .onClick(() => {
                    const next = this.periodOffset - 1
                    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut }, () => {
                      this.periodOffset = next
                    })
                    this.model.rank(this.period, this.kind, next)
                  })
                Text(this.periodLabel()).layoutWeight(1).textAlign(TextAlign.Center)
                  .fontColor($r('app.color.ink')).fontSize(14)
                  .onClick(() => {
                    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut }, () => {
                      this.periodOffset = 0
                    })
                    this.model.rank(this.period, this.kind)
                  })
                Button('›').id('laterPeriod').width(40).height(36).padding(0).fontSize(24)
                  .backgroundColor(soft(this.activePalette)).fontColor(accentText(this.activePalette))
                  .enabled(this.periodOffset < 0).opacity(this.periodOffset < 0 ? 1 : 0.35)
                  .onClick(() => {
                    const next = Math.min(0, this.periodOffset + 1)
                    this.getUIContext().animateTo({ duration: this.reduced || this.saving ? 0 : 180, curve: Curve.EaseOut }, () => {
                      this.periodOffset = next
                    })
                    this.model.rank(this.period, this.kind, next)
                  })
              }.width('100%')
              this.rankingCard()
              Text($r('app.string.stats_note')).fontSize(12).fontColor($r('app.color.muted')).lineHeight(18)
            } else {
              this.heroCard()
              Button($r('app.string.journal_name')).id('statsJournal').width('100%')
                .backgroundColor($r('app.color.surface')).fontColor($r('app.color.ink'))
                .onClick(() => { this.onJournal() })

              Row({ space: 8 }) {
                this.statCard($r('sys.symbol.music_note_list'), $r('app.string.stat_tracks'),
                  this.model.stats.tracks.toString(), 'statTracks')
                this.statCard($r('sys.symbol.heart_fill'), $r('app.string.favorites'),
                  this.model.stats.favorites.toString(), 'statFavorites')
                this.statCard($r('sys.symbol.list_bullet'), $r('app.string.playlists'),
                  this.model.stats.playlists.toString(), 'statPlaylists')
              }.width('100%')

              this.summaryRow()

              this.topArtistsCard()

              this.recentCard()


            }
          }.width('100%').transition(sectionMotion(library ? 16 : -16, this.reduced || this.saving))
        }, (library: boolean) => library.toString())
      }
      .width('100%').constraintSize({ maxWidth: 700 })
      .padding({ left: this.split ? 20 : 16, right: this.split ? 20 : 16, top: this.compact ? 4 : 8,
        bottom: 8 + this.bottomClearance })
    }
    .width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
    .onDidScroll((dy: number) => this.onTravel(dy)).edgeEffect(EdgeEffect.Spring)
    .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 32 })
      .onActionEnd((event: GestureEvent) => {
        if (Math.abs(event.offsetX) > Math.max(72, Math.abs(event.offsetY) * 1.6)) {
          this.switchStats(event.offsetX < 0)
        }
      }))
    .onAppear(() => {
      if (!this.model.statsLoading) {
        this.model.loadStats()
      }
    })
  }
}
