import { sectionMotion } from '../common/SectionMotion'
import { SelectionBrush, paintIds } from '../common/SelectionBrush'
import { accent, accentText, onAccent, soft } from '../common/Palette'
import { AppIcon } from '../common/AppIcon'
import { GlassDepth, GlassModifier } from '../common/Immersive'
import { JournalViewModel } from './JournalViewModel'
import { JournalGroup, Moment } from './JournalModels'
import { clockText } from '../adaptive_layout/Layout'

@Component
export struct MomentList {
  @StorageProp('activePalette') activePalette: number = 0
  @ObjectLink vm: JournalViewModel
  @Prop glass: boolean = false
  @Prop still: boolean = false
  @Prop bottomClearance: number = 0
  @Prop listOnly: boolean = false
  onTravel: (dy: number) => void = () => {}
  private moods: string[] = ['😊', '🥰', '🥹', '😌', '😭', '😆', '😮', '😔']
  private moodNames: Resource[] = [$r('app.string.journal_face0'), $r('app.string.journal_face1'),
    $r('app.string.journal_face2'), $r('app.string.journal_face3'),
    $r('app.string.journal_face4'), $r('app.string.journal_face5'),
    $r('app.string.journal_face6'), $r('app.string.journal_face7')]
  private colorNames: Resource[] = [$r('app.string.journal_tint0'), $r('app.string.journal_tint1'), $r('app.string.journal_tint2'), $r('app.string.journal_tint3')]
  @Prop compact: boolean = false
  @Prop split: boolean = false
  private scroller: Scroller = new Scroller()
  private colors: string[] = ['#E5A42B', '#E56884', '#47AC95', '#8381DE']

  @Builder
  colorMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.journal_color_none') }).id('momentColor-none').constraintSize({ minHeight: 48 })
        .onClick(() => { this.vm.color = -1 })
      ForEach(this.colors, (color: string, index: number) => {
        MenuItem() {
          Row({ space: 10 }) {
            Row().width(18).height(18).borderRadius(9).backgroundColor(color)
            Text(this.colorNames[index]).fontSize(15).fontColor($r('app.color.ink')).layoutWeight(1)
            if (this.vm.color === index) {
              AppIcon({ glyph: $r('sys.symbol.checkmark'), iconSize: 15, tint: accentText(this.activePalette) })
            }
          }.width('100%').constraintSize({ minHeight: 44 }).padding({ top: 6, bottom: 6 })
        }.constraintSize({ minHeight: 48 }).id('momentColor-' + index).accessibilitySelected(this.vm.color === index).onClick(() => { this.vm.color = index })
      })
    }
  }

  @Builder
  editor(m: Moment) {
    Text(m.song + ' · ' + clockText(m.start)).fontColor($r('app.color.ink')).maxLines(2)
    Row({ space: 8 }) {
      Button() {
        Row({ space: 5 }) {
          Row().width(19).height(19).borderRadius(10)
            .backgroundColor(this.vm.color < 0 ? Color.Transparent : this.colors[this.vm.color])
            .border({ width: this.vm.color < 0 ? 1.5 : 0, color: $r('app.color.muted') })
          AppIcon({ glyph: $r('sys.symbol.chevron_down'), iconSize: 12, tint: $r('app.color.muted') })
        }
      }.width(62).height(44).padding(0).backgroundColor($r('app.color.plate')).id('momentColor')
        .accessibilityText(this.vm.color < 0 ? $r('app.string.journal_color_none') : this.colorNames[this.vm.color])
        .bindMenu(this.colorMenu())
      TextInput({ text: this.vm.title, placeholder: $r('app.string.journal_title') })
        .layoutWeight(1).maxLength(100).onChange(v => { this.vm.title = v })
    }.width('100%')
    TextArea({ text: this.vm.note, placeholder: $r('app.string.journal_note') })
      .id('momentNote').height(96).maxLength(4000).onChange(v => { this.vm.note = v })
    Text($r('app.string.journal_mood')).alignSelf(ItemAlign.Start).fontColor($r('app.color.muted')).fontSize(13)
    this.moodChoices()
  }

  @Builder
  moodChoices() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
      ForEach([0, 4], (start: number) => {
        Row() {
          ForEach(this.moods.slice(start, start + 4), (face: string, i: number) => {
            Button(face).id('momentMood-' + (start + i))
              .width(40).height(40).padding(0).fontSize(21)
              .backgroundColor(this.vm.mood === start + i + 1 ?
                soft(this.activePalette) : Color.Transparent)
              .border({ width: this.vm.mood === start + i + 1 ? 1.5 : 0,
                color: accentText(this.activePalette) })
              .accessibilityText(this.moodNames[start + i])
              .accessibilitySelected(this.vm.mood === start + i + 1)
              .onClick(() => {
                const mood = start + i + 1
                this.vm.mood = this.vm.mood === mood ? 0 : mood
              })
          })
        }
      })
    }.width('100%').padding({ top: 4, bottom: 4 }).borderRadius(18)
  }

  private confirmDelete(ids: number[], books: boolean): void {
    const version = this.vm.selectionVersion
    this.getUIContext().showAlertDialog({
      message: books ? $r('app.string.journal_book_confirm', ids.length) : $r('app.string.journal_delete_confirm', ids.length),
      primaryButton: { value: $r('app.string.journal_cancel'), action: () => {} },
      secondaryButton: {
        value: books ? $r('app.string.journal_remove') : $r('app.string.journal_delete'),
        action: () => {
          if (version === this.vm.selectionVersion) { this.vm.apply(ids, books ? 'books' : 'delete') }
        }
      }
    })
  }

  private switchSection(books: boolean): void {
    if (!this.listOnly || this.vm.picking || this.vm.batch || this.vm.busy || (books === this.vm.books && !this.vm.group)) { return }
    this.vm.section(books)
    this.scroller.scrollEdge(Edge.Top)
  }

  @Builder
  tabButton(books: boolean) {
    Button(books ? $r('app.string.journal_books') : $r('app.string.journal_moments'))
      .id(books ? 'journalBooks' : 'journalMoments').height(40).layoutWeight(1).fontSize(15)
      .fontColor(this.vm.books === books ? accentText(this.activePalette) : $r('app.color.muted'))
      .backgroundColor(this.vm.books === books ? soft(this.activePalette) : Color.Transparent)
      .animation({ duration: this.still ? 0 : 180, curve: Curve.EaseOut })
      .onClick(() => this.switchSection(books))
  }

  @Builder
  moreMenu() {
    Menu() {
      if (this.vm.picking || (!this.listOnly && this.vm.managing) || (!this.vm.local && this.vm.books)) {
        MenuItem({ content: $r('app.string.journal_create') }).id('journalCreate')
          .onClick(() => { this.vm.startBook(new JournalGroup()); this.scroller.scrollEdge(Edge.Top) })
      }
      if (!this.vm.picking && (this.listOnly || !this.vm.managing)) {
        MenuItem({ content: $r('app.string.journal_multi') }).id('journalMulti')
          .onClick(() => { this.vm.beginBatch() })
      }
    }
  }

  @Builder
  header() {
    Row({ space: 10 }) {
      if (this.vm.picking || (!this.listOnly && this.vm.managing)) {
        Button() {
          AppIcon({ glyph: $r('sys.symbol.chevron_left'), iconSize: 17, tint: $r('app.color.ink') })
        }.width(40).height(40).padding(0).backgroundColor(this.glass ? Color.Transparent : $r('app.color.plate'))
          .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass))
          .accessibilityText($r('app.string.journal_back')).onClick(() => { this.vm.leaveBooks(); this.scroller.scrollEdge(Edge.Top) })
        Text(this.vm.picking ? $r('app.string.journal_add') : $r('app.string.journal_books'))
          .layoutWeight(1).fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
      } else if (this.listOnly) {
        Text($r('app.string.journal_tab')).fontSize(this.compact ? 25 : 30).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink')).letterSpacing(-0.5).layoutWeight(1)
      } else {
        Text(this.vm.local && !this.vm.target ? this.vm.song : $r('app.string.journal_edit')).fontSize(19).fontWeight(FontWeight.Bold)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.ink')).layoutWeight(1)
      }
      if (this.vm.batch && !this.vm.picking) {
        Button($r('app.string.batch_done')).id('journalDone').fontSize(14).backgroundColor(accent(this.activePalette))
          .fontColor(onAccent(this.activePalette)).onClick(() => this.vm.endBatch())
      } else if (this.listOnly || this.vm.picking || this.vm.managing ||
        (this.vm.local && !this.vm.target && this.vm.hasTrack())) {
        if (this.listOnly && !this.vm.picking) {
          Button({ type: ButtonType.Circle }) {
            AppIcon({ glyph: this.vm.searching ? $r('sys.symbol.xmark') : $r('sys.symbol.magnifyingglass'), iconSize: 20 })
          }.id('journalSearch').width(40).height(40).padding(0)
            .backgroundColor(this.glass ? Color.Transparent : $r('app.color.plate'))
            .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass))
            .accessibilityText(this.vm.searching ? $r('app.string.cancel') : $r('app.string.search'))
            .onClick(() => {
              this.vm.searching = !this.vm.searching
              this.vm.creating = false
              this.vm.search('')
            })
        }
        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.ic_public_more')).width(22).height(22).fillColor($r('app.color.ink'))
        }.width(40).height(40).padding(0).id('journalMore')
          .backgroundColor(this.glass ? Color.Transparent : $r('app.color.plate'))
          .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass))
          .accessibilityText($r('app.string.more_ops')).bindMenu(this.moreMenu())
      } else if (!this.vm.local && this.vm.target?.id) {
        Button() {
          AppIcon({ glyph: $r('sys.symbol.book_pages'), iconSize: 18, tint: accentText(this.activePalette) })
        }.width(40).height(40).padding(0).backgroundColor(soft(this.activePalette))
          .accessibilityText($r('app.string.journal_books')).onClick(() => { this.vm.showBooks(); this.scroller.scrollEdge(Edge.Top) })
      }
      if (!this.listOnly && !this.vm.batch && !this.vm.picking && !this.vm.managing) {
        Button() {
          AppIcon({ glyph: $r('sys.symbol.xmark'), iconSize: 17, tint: $r('app.color.ink') })
        }.id('journalClose').width(40).height(40).padding(0).backgroundColor($r('app.color.plate'))
          .accessibilityText($r('app.string.close_panel')).onClick(() => { this.vm.close() })
      }
    }.width('100%').padding({ top: this.listOnly ? (this.compact ? 6 : (this.split ? 20 : 14)) : 0, bottom: 2 })
    if (this.listOnly && !this.vm.batch && !this.vm.picking) {
      Row({ space: 4 }) {
        this.tabButton(false)
        this.tabButton(true)
      }.width('100%').padding(4).borderRadius(24)
        .backgroundColor(this.glass ? Color.Transparent : $r('app.color.surface'))
        .attributeModifier(new GlassModifier(GlassDepth.Regular, false, undefined, this.glass))
    }
  }

  @Builder
  batchBar() {
    Row({ space: 6 }) {
      Button(this.vm.allChosen ? $r('app.string.unselect_all') : $r('app.string.select_all'))
        .id('journalSelectAll').fontSize(13).fontColor(accentText(this.activePalette)).backgroundColor(soft(this.activePalette))
        .onClick(() => { this.vm.selectAll() })
      Text($r('app.string.journal_selected', this.vm.chosen.length)).fontSize(13).layoutWeight(1).fontColor($r('app.color.ink'))
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.trash'), iconSize: 18, tint: '#E43955' })
      }.width(40).height(40).padding(0).backgroundColor($r('app.color.plate')).id('journalBatchDelete')
        .accessibilityText(!this.vm.local && this.vm.books ? $r('app.string.journal_remove') : $r('app.string.journal_delete'))
        .enabled(this.vm.chosen.length > 0)
        .onClick(() => this.confirmDelete(this.vm.chosen.slice(), !this.vm.local && this.vm.books))
    }.width('100%')
    if (!this.vm.local && !this.vm.books) {
      Flex({ wrap: FlexWrap.Wrap }) {
        Button($r('app.string.journal_add')).fontSize(13).id('journalBatchAdd')
          .backgroundColor(soft(this.activePalette)).fontColor(accentText(this.activePalette))
          .onClick(() => this.vm.showBooks())
        if (this.vm.group) {
          Button($r('app.string.journal_out')).fontSize(13).backgroundColor($r('app.color.plate'))
            .fontColor($r('app.color.ink')).onClick(() => { this.vm.apply(this.vm.chosen, 'out', this.vm.group) })
        }
      }.enabled(this.vm.chosen.length > 0)
    }
  }

  private brush: SelectionBrush = new SelectionBrush()

  private beginBrush(event: GestureEvent): void {
    const ids = this.vm.books && !this.vm.local ? this.vm.groups.slice(0, 50).map(g => g.id) :
      this.vm.rows.slice(0, 50).map(m => m.id)
    const ui = this.getUIContext()
    const viewport = ui.getFrameNodeById(this.listOnly ? 'journalScroll' : 'journalSheetScroll')
    if (!viewport || !this.vm.batch) { return }
    // Notes can wrap. Measure the visible page once, then track scroll offsets in vp.
    const origin = viewport.getPositionToWindow().y - this.scroller.currentOffset().yOffset
    const centers: number[] = []
    for (const id of ids) {
      const node = ui.getFrameNodeById('journalCheck-' + id)
      if (!node) { return }
      centers.push(node.getPositionToWindow().y + ui.px2vp(node.getMeasuredSize().height) / 2 - origin)
    }
    this.brush.begin(event, this.scroller, ids.length, 0, this.bottomClearance,
      (from: number, to: number, checked: boolean) => {
        if (!this.vm.batch || this.vm.busy || this.vm.picking) { this.brush.stop(); return }
        this.vm.allChosen = false
        this.vm.chosen = paintIds(this.vm.chosen, ids.slice(Math.min(from, to), Math.max(from, to) + 1), checked)
      }, (y: number): number => {
        const point = this.scroller.currentOffset().yOffset + y
        for (let i = 1; i < centers.length; i++) {
          if (point < (centers[i - 1] + centers[i]) / 2) { return i - 1 }
        }
        return centers.length - 1
      })
  }

  @Builder
  check(id: number, index: number) {
    Checkbox().id('journalCheck-' + id).onTouch((event: TouchEvent) => this.brush.arm(event, index, this.vm.chosen.includes(id)))
      .select(this.vm.chosen.includes(id)).selectedColor(accent(this.activePalette))
      .onChange((value: boolean) => {
        if (value !== this.vm.chosen.includes(id)) { this.vm.toggle(id) }
      })
  }

  @Builder
  notebookList() {
    if (!this.vm.creating && (this.vm.picking || this.vm.managing)) {
      Search({ value: this.vm.bookQuery, placeholder: $r('app.string.journal_search_books') })
        .maxLength(50).onChange(v => {
          this.vm.bookQuery = v
          this.vm.groups = []
          this.vm.groupPage = 0
          this.vm.refresh(this.vm.page)
        })
    } else if (this.vm.searching && !this.vm.batch && !this.vm.creating) {
      Search({ value: this.vm.query, placeholder: $r('app.string.journal_search_books') })
        .defaultFocus(true).maxLength(50).onChange(v => { this.vm.search(v) })
    }
    if (this.vm.creating) {
      Row({ space: 6 }) {
        TextInput({ text: this.vm.name, placeholder: $r('app.string.journal_groupname') })
          .layoutWeight(1).defaultFocus(true).maxLength(50).id('bookName').onChange(v => { this.vm.name = v })
        Button() {
            AppIcon({ glyph: $r('sys.symbol.xmark'), iconSize: 16, tint: $r('app.color.ink') })
          }.width(36).height(36).padding(0).backgroundColor($r('app.color.plate'))
            .accessibilityText($r('app.string.cancel')).onClick(() => {
              this.vm.creating = false
              this.vm.rename = new JournalGroup()
              this.vm.name = ''
            })
        Button(this.vm.rename.id ? $r('app.string.journal_save') : $r('app.string.journal_new_book'))
          .id('saveBook').fontSize(14).enabled(!!this.vm.name.trim())
          .backgroundColor(accent(this.activePalette)).fontColor(onAccent(this.activePalette))
          .onClick(() => { this.vm.change(this.vm.rename, 'save') })
      }.width('100%')
    }
    if (!this.vm.groups.length) {
      Text((this.vm.picking || this.vm.managing ? this.vm.bookQuery : this.vm.query) ?
        $r('app.string.journal_no_match') : $r('app.string.journal_empty_books')).fontColor($r('app.color.muted')).padding(20)
    }
    ForEach(this.vm.groups.slice(0, 50), (g: JournalGroup, index: number) => {
      Row({ space: 10 }) {
        if (this.vm.batch && !this.vm.picking) {
          this.check(g.id, index)
        } else {
          AppIcon({ glyph: (this.vm.managing || this.vm.picking) && g.member ? $r('sys.symbol.checkmark') : $r('sys.symbol.book_pages'),
            iconSize: 21, tint: accentText(this.activePalette) })
        }
        Column({ space: 3 }) {
          Text(g.name).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).maxLines(2)
          if (!this.vm.local) {
            Text($r('app.string.journal_count', g.count)).fontSize(12).fontColor($r('app.color.muted'))
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start).id('notebook-' + g.id).onClick(() => {
          if (this.vm.picking) { this.vm.apply(this.vm.chosen, 'add', g.id) }
          else if (this.vm.batch) { this.vm.toggle(g.id) }
          else if (this.vm.managing) { this.vm.change(g, 'member') }
          else { this.vm.filter(g); this.scroller.scrollEdge(Edge.Top) }
        })
        if (!this.vm.batch && !this.vm.managing && !this.vm.picking) {
          Button() {
            AppIcon({ glyph: $r('sys.symbol.ellipsis_circle'), iconSize: 18, tint: $r('app.color.ink') })
          }.width(40).height(40).padding(0).backgroundColor(Color.Transparent).accessibilityText($r('app.string.more_ops'))
            .bindMenu([
              { value: $r('app.string.journal_rename'), action: () => { this.vm.startBook(g); this.scroller.scrollEdge(Edge.Top) } },
              { value: $r('app.string.journal_pin'), action: () => { this.vm.change(g, 'pin') } },
              { value: $r('app.string.journal_remove'), action: () => this.confirmDelete([g.id], true) }
            ])
        }
      }.width('100%').padding(12).borderRadius(16).backgroundColor($r('app.color.surface'))
        .attributeModifier(new GlassModifier(GlassDepth.Thin, false, undefined, this.glass))
    })
    this.pagination(true)
  }

  @Builder
  pagination(books: boolean) {
    Row({ space: 8 }) {
      if ((books ? this.vm.groupPage : this.vm.page) > 0) {
        Button($r('app.string.journal_prev')).fontSize(14).fontColor(accentText(this.activePalette))
          .backgroundColor(soft(this.activePalette)).onClick(() => this.turnPage(books, -1))
      }
      if ((books ? this.vm.groups.length : this.vm.rows.length) > 50) {
        Button($r('app.string.journal_next')).fontSize(14).fontColor(accentText(this.activePalette))
          .backgroundColor(soft(this.activePalette)).onClick(() => this.turnPage(books, 1))
      }
    }
  }

  private turnPage(books: boolean, delta: number): void {
    if (books) { this.vm.groupPage += delta }
    this.vm.refresh(this.vm.page + (books ? 0 : delta))
    this.scroller.scrollEdge(Edge.Top)
  }

  @Builder
  filters() {
    if (this.vm.searching) {
      Search({ value: this.vm.query, placeholder: $r('app.string.journal_search') })
        .defaultFocus(true).maxLength(100).onChange(v => { this.vm.search(v) })
    }
    if (this.vm.group) {
      Row({ space: 8 }) {
        AppIcon({ glyph: $r('sys.symbol.book_pages'), iconSize: 19, tint: accentText(this.activePalette) })
        Text(this.vm.bookName).layoutWeight(1).maxLines(2).fontColor($r('app.color.ink'))
        Button($r('app.string.journal_clear')).fontSize(13).backgroundColor(soft(this.activePalette))
          .fontColor(accentText(this.activePalette)).onClick(() => this.vm.section(false))
      }.width('100%')
    }
    Row({ space: 6 }) {
      this.filterButton(true, this.vm.colorFilter)
      this.filterButton(false, this.vm.moodFilter)
      Button({ type: ButtonType.Circle }) {
        AppIcon({ glyph: $r('sys.symbol.xmark'), iconSize: 15, tint: $r('app.color.ink') })
      }.id('journalResetFilters').width(40).height(40).padding(0).backgroundColor($r('app.color.plate'))
        .accessibilityText($r('app.string.journal_clear')).enabled(this.filtered())
        .opacity(this.filtered() ? 1 : 0.45).onClick(() => this.vm.refine(-2, -1))
    }.width('100%')
  }

  private filtered(): boolean {
    return this.vm.colorFilter !== -2 || this.vm.moodFilter !== -1
  }

  private filterName(color: boolean, value: number, menu: boolean): Resource {
    if (color) {
      if (value === -2) { return menu ? $r('app.string.journal_all_colors') : $r('app.string.journal_color') }
      return value < 0 ? $r('app.string.journal_color_none') : this.colorNames[value]
    }
    if (value === -1) { return menu ? $r('app.string.journal_all_moods') : $r('app.string.journal_mood') }
    return value === 0 ? $r('app.string.journal_mood_none') : this.moodNames[value - 1]
  }

  @Builder
  filterLabel(color: boolean, value: number, menu: boolean) {
    if (color && value >= 0) {
      Row().width(14).height(14).borderRadius(7).backgroundColor(this.colors[value])
    } else if (!color && value > 0) {
      Text(this.moods[value - 1]).fontSize(17)
    }
    Text(this.filterName(color, value, menu)).fontSize(menu ? 15 : 13).fontColor($r('app.color.ink'))
      .maxLines(menu ? 2 : 1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
  }

  @Builder
  filterMenu(color: boolean) {
    Menu() {
      ForEach(color ? [-2, -1, 0, 1, 2, 3] : [-1, 0, 1, 2, 3, 4, 5, 6, 7, 8], (value: number) => {
        MenuItem() {
          Row({ space: 8 }) {
            this.filterLabel(color, value, true)
            if ((color ? this.vm.colorFilter : this.vm.moodFilter) === value) {
              AppIcon({ glyph: $r('sys.symbol.checkmark'), iconSize: 15, tint: accentText(this.activePalette) })
            }
          }.width('100%').constraintSize({ minHeight: 44 }).padding({ top: 6, bottom: 6 })
        }.constraintSize({ minHeight: 48 }).accessibilitySelected((color ? this.vm.colorFilter : this.vm.moodFilter) === value)
          .onClick(() => this.vm.refine(color ? value : this.vm.colorFilter, color ? this.vm.moodFilter : value))
      })
    }
  }

  @Builder
  filterButton(color: boolean, value: number) {
    Button() {
      Row({ space: 5 }) {
        this.filterLabel(color, value, false)
        AppIcon({ glyph: $r('sys.symbol.chevron_down'), iconSize: 12, tint: $r('app.color.muted') })
      }.width('100%')
    }.id(color ? 'journalColorFilter' : 'journalMoodFilter').height(40).layoutWeight(1)
      .padding({ left: 10, right: 10 })
      .backgroundColor(value === (color ? -2 : -1) ? $r('app.color.plate') : soft(this.activePalette))
      .bindMenu(this.filterMenu(color))
  }

  @Builder
  moments() {
    if (!this.vm.batch) {
      if (!this.vm.local) { this.filters() }
      Row({ space: 6 }) {
        Text($r('app.string.journal_lead')).layoutWeight(1).fontColor($r('app.color.ink')).fontSize(14)
        Button(this.vm.lead ? this.vm.lead + ' s' : $r('app.string.journal_here')).fontSize(14)
          .fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate')).bindMenu([
            { value: $r('app.string.journal_here'), action: () => { this.vm.lead = 0 } },
            { value: '3 s', action: () => { this.vm.lead = 3 } },
            { value: '5 s', action: () => { this.vm.lead = 5 } }
          ])
      }.width('100%')
    }
    if (!this.vm.rows.length) {
      Text(!this.vm.local && (this.vm.query || this.filtered()) ? $r('app.string.journal_no_match') :
        $r('app.string.journal_empty')).fontColor($r('app.color.muted'))
      if (!this.vm.local && (this.vm.query || this.filtered())) {
        Button($r('app.string.journal_clear')).fontSize(14).fontColor(accentText(this.activePalette))
          .backgroundColor(soft(this.activePalette)).onClick(() => { this.vm.query = ''; this.vm.refine(-2, -1) })
      } else {
        Text(!this.vm.local && this.vm.group ? $r('app.string.journal_empty_group') : $r('app.string.journal_hint'))
          .fontSize(13).fontColor($r('app.color.muted'))
      }
    }
    ForEach(this.vm.rows.slice(0, 50), (m: Moment, index: number) => {
      Row({ space: 8 }) {
        if (this.vm.batch) { this.check(m.id, index) }
        Button(clockText(m.start)).id('moment-' + m.id).fontSize(13).padding({ left: 8, right: 8 })
          .fontColor($r('app.color.ink')).backgroundColor($r('app.color.plate')).onClick(() => {
            if (this.vm.batch) { this.vm.toggle(m.id) } else { this.vm.listen(m) }
          })
        Column({ space: 4 }) {
          Row({ space: 5 }) {
            if (m.color >= 0) { Row().borderRadius(6).width(9).height(9).backgroundColor(this.colors[m.color]) }
            if (m.mood > 0) { Text(this.moods[m.mood - 1]).fontSize(17) }
            Text(m.title || m.song).fontColor($r('app.color.ink')).maxLines(2).layoutWeight(1)
          }.width('100%')
          if (m.title) { Text(m.song).fontSize(13).fontColor($r('app.color.muted')).maxLines(1) }
          if (!m.available) { Text($r('app.string.journal_unavailable')).fontColor($r('app.color.muted')) }
          if (m.note) { Text(m.note).fontSize(13).fontColor($r('app.color.muted')).maxLines(2) }
        }.alignItems(HorizontalAlign.Start).id('editMoment-' + m.id).layoutWeight(1).onClick(() => {
          if (this.vm.batch) { this.vm.toggle(m.id) } else { this.vm.edit(m) }
        })
        if (!this.vm.batch) {
          Button() {
            AppIcon({ glyph: $r('sys.symbol.ellipsis_circle'), iconSize: 18, tint: $r('app.color.ink') })
          }.width(40).height(40).padding(0).backgroundColor(Color.Transparent).id('momentMenu-' + m.id)
            .accessibilityText($r('app.string.more_ops')).bindMenu([
              { value: $r('app.string.journal_edit'), action: () => { this.vm.edit(m) } },
              { value: $r('app.string.journal_add'), action: () => { this.vm.addToBook(m); this.scroller.scrollEdge(Edge.Top) } },
              { value: $r('app.string.journal_delete'), action: () => this.confirmDelete([m.id], false) }
            ])
        }
      }.width('100%').padding(10).borderRadius(16)
        .backgroundColor((this.vm.batch ? this.vm.chosen.includes(m.id) : this.vm.selected === m.id) ?
          soft(this.activePalette) : $r('app.color.surface'))
        .attributeModifier(new GlassModifier(GlassDepth.Thin, false, undefined, this.glass))
    })
    this.pagination(false)
  }

  @Builder
  heading() {
    this.header()
    if (this.vm.failed && (!this.vm.local || this.vm.hasTrack())) {
      Text($r('app.string.journal_error')).fontColor($r('app.color.ink'))
    }
  }

  build() {
    Column() {
      Scroll(this.scroller) {
        Column({ space: this.compact ? 9 : 14 }) {
          if (this.vm.picking || (!this.listOnly && this.vm.managing)) {
            Column({ space: this.compact ? 9 : 14 }) {
              this.heading()
              this.notebookList()
            }.width('100%').transition(sectionMotion(32, this.still))
          } else {
            Column({ space: this.compact ? 9 : 14 }) {
              this.heading()
              if (this.vm.batch) { this.batchBar() }
              if (!this.listOnly && this.vm.target) {
                ForEach([this.vm.target], (m: Moment) => {
                  Column({ space: 12 }) { this.editor(m) }.width('100%')
                }, (m: Moment) => m.id.toString())
              } else if (this.vm.local && !this.vm.hasTrack()) {
                Text($r('app.string.journal_import')).fontColor($r('app.color.muted'))
              } else if (!this.vm.local && this.vm.books) {
                Column({ space: this.compact ? 9 : 14 }) {
                  this.notebookList()
                }.width('100%').transition(sectionMotion(16, this.still))
              } else {
                Column({ space: this.compact ? 9 : 14 }) {
                  this.moments()
                }.width('100%').transition(sectionMotion(-16, this.still))
              }
              if (this.listOnly && this.vm.total >= 0) {
                Text(this.vm.books ? $r('app.string.journal_total_books', this.vm.total) :
                  $r('app.string.journal_total_moments', this.vm.total))
                  .fontSize(13).fontColor($r('app.color.muted')).width('100%').textAlign(TextAlign.Center)
              }
            }.width('100%').transition(sectionMotion(-18, this.still))
          }
        }.width('100%').constraintSize({ maxWidth: 700 }).enabled(!this.vm.busy)
          .padding({ left: this.split ? 20 : 16, right: this.split ? 20 : 16, top: this.compact ? 4 : 8, bottom: (this.listOnly ? 96 : 16) + this.bottomClearance })
      }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .id(this.listOnly ? 'journalScroll' : 'journalSheetScroll')
        .onAreaChange((_old: Area, area: Area) => this.brush.resize(area))
        .onDisAppear(() => this.brush.stop())
        .onTouch((event: TouchEvent) => this.brush.release(event))
        .onGestureJudgeBegin((info: GestureInfo) => this.brush.judge(info))
        .priorityGesture(PanGesture({ direction: PanDirection.Vertical, distance: 5 }).tag('brush')
          .onActionStart((event: GestureEvent) => this.beginBrush(event))
          .onActionUpdate((event: GestureEvent) => this.brush.move(event))
          .onActionEnd(() => this.brush.stop())
          .onActionCancel(() => this.brush.stop()))
        .onAppear(() => {
          if (this.listOnly) { this.scroller.scrollTo({ xOffset: 0, yOffset: this.vm.scrollY }) }
        })
        .onDidScroll((x: number, y: number) => {
          if (this.listOnly) { this.onTravel(y) }
          if (this.listOnly && !this.vm.local) { this.vm.scrollY = this.scroller.currentOffset().yOffset }
        })
        .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 32 })
          .onActionEnd((event: GestureEvent) => {
            if (!this.vm.searching && !this.vm.creating && !this.vm.target && Math.abs(event.offsetX) > Math.max(72, Math.abs(event.offsetY) * 1.6)) {
              this.switchSection(event.offsetX < 0)
            }
          }))
      if (!this.listOnly && this.vm.target && !this.vm.managing) {
        Row() {
          Button($r('app.string.journal_save')).id('momentSave').fontSize(15).width('100%').height(44)
            .enabled(!this.vm.busy).backgroundColor(accent(this.activePalette)).fontColor(onAccent(this.activePalette))
            .attributeModifier(new GlassModifier(GlassDepth.Regular, true, undefined, this.glass))
            .onClick(() => { if (this.vm.target) { this.vm.save(this.vm.target) } })
        }.width('100%').constraintSize({ maxWidth: 700 }).padding({ left: 16, right: 16, top: 6, bottom: 12 })
      }
    }.width('100%').height('100%')
  }
}
