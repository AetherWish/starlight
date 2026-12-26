import { Playback, Snapshot } from '../playback_service/Playback'
import { JournalRepository } from './JournalRepository'
import { Moment, JournalGroup } from './JournalModels'

@Observed
export class JournalViewModel {
  open: boolean = false
  target?: Moment
  title: string = ''
  note: string = ''
  color: number = -1
  mood: number = 0
  home: boolean = false
  local: boolean = false
  direct: boolean = false
  books: boolean = false
  bookName: string = ''
  batch: boolean = false
  picking: boolean = false
  chosen: number[] = []
  allChosen: boolean = false
  searching: boolean = false
  selectionVersion: number = 0
  song: string = ''
  notice?: Moment
  private epoch: number = 0
  private generation: number = 0
  // The song sheet temporarily owns the paged list. Keep the tab cursor separate.
  private homePage: number = 0
  private homeGroupPage: number = 0
  private homeScroll: number = 0
  private timer: number = -1
  colorFilter: number = -2
  moodFilter: number = -1
  total: number = -1
  creating: boolean = false
  bookQuery: string = ''
  failed: boolean = false
  busy: boolean = false
  ticks: number[] = []
  rows: Moment[] = []
  page: number = 0
  scrollY: number = 0
  lead: number = 0
  selected: number = 0
  group: number = 0
  query: string = ''
  groups: JournalGroup[] = []
  groupPage: number = 0
  managing: boolean = false
  name: string = ''
  rename: JournalGroup = new JournalGroup()

  reset(): void {
    this.generation++
    this.endBatch()
    this.books = false
    this.bookName = ''
    this.searching = false
    this.epoch++
    this.dismiss()
    this.direct = false
    this.local = false
    this.open = false
    this.selected = 0
    this.clearEditor()
    this.colorFilter = -2
    this.moodFilter = -1
    this.bookQuery = ''
    this.ticks = []
    this.scrollY = 0
    this.page = 0
    this.failed = false
    this.groups = []
    this.rows = []
    this.query = ''
    this.group = 0
    this.groupPage = 0
    this.tickRequest++
    this.request++
  }

  clearEditor(): void {
    this.target = undefined
    this.title = ''
    this.note = ''
    this.color = -1
    this.mood = 0
    this.managing = false
    this.creating = false
    this.name = ''
    this.rename = new JournalGroup()
  }

  section(books: boolean): void {
    this.endBatch()
    this.books = books
    this.groups = []
    this.query = ''
    this.searching = false
    this.failed = false
    this.groupPage = 0
    this.filter()
  }

  filter(book?: JournalGroup): void {
    this.scrollY = 0
    this.clearEditor()
    this.colorFilter = -2
    this.moodFilter = -1
    this.group = book?.id || 0
    this.bookName = book?.name || ''
    if (book) {
      this.books = false
      this.searching = false
      this.query = ''
    }
    this.rows = []
    this.refresh(0)
  }

  search(value: string): void {
    this.query = value
    this.scrollY = 0
    if (this.books) { this.groupPage = 0; this.groups = [] } else { this.rows = [] }
    this.refresh(0)
  }

  refine(color: number, mood: number): void {
    this.clearEditor()
    this.colorFilter = color
    this.moodFilter = mood
    this.rows = []
    this.scrollY = 0
    this.refresh(0)
  }

  beginBatch(): void {
    this.clearEditor()
    this.dismiss()
    this.batch = true
    this.chosen = []
    this.allChosen = false
    this.selectionVersion++
  }

  endBatch(): void {
    this.selectionVersion++
    this.batch = false
    if (this.picking) {
      this.name = ''
      this.creating = false
      this.bookQuery = ''
      this.rename = new JournalGroup()
    }
    this.picking = false
    this.allChosen = false
    this.chosen = []
  }

  toggle(id: number): void {
    if (!this.batch || this.busy) { return }
    this.allChosen = false
    this.chosen = this.chosen.includes(id) ? this.chosen.filter((item: number) => item !== id) : this.chosen.concat([id])
  }

  async selectAll(): Promise<void> {
    if (!this.batch || this.busy) { return }
    if (this.allChosen) {
      this.chosen = []
      this.allChosen = false
      return
    }
    const token = this.selectionVersion
    this.busy = true
    try {
      const ids = await this.repo.matchingIds(!this.local && this.books,
        this.local ? this.track : -1, this.local ? 0 : this.group, this.local ? '' : this.query.trim(),
        this.local ? -2 : this.colorFilter, this.local ? -1 : this.moodFilter)
      if (token === this.selectionVersion) {
        this.chosen = ids
        this.allChosen = ids.length > 0
      }
    } catch { this.failed = true } finally { this.busy = false }
  }

  async apply(ids: number[], action: string, book: number = 0): Promise<void> {
    if (!ids.length || this.busy || (this.local && ((action !== 'delete' && action !== 'add') || !this.track))) { return }
    const token = this.selectionVersion
    const generation = this.generation
    this.busy = true
    this.failed = false
    try {
      await this.repo.batch(ids, action, book, this.local ? this.track : 0)
      if (generation !== this.generation) { return }
      if (action === 'delete') {
        if (ids.includes(this.selected)) { this.selected = 0 }
        if (this.notice && ids.includes(this.notice.id)) { this.dismiss() }
        this.timeline()
      }
      if (token === this.selectionVersion) {
        this.endBatch()
        if (action === 'books') { this.name = ''; this.rename = new JournalGroup() }
        if (action === 'delete' && this.target && ids.includes(this.target.id)) { this.finish(); return }
      }
      this.refresh(this.page)
    } catch { this.failed = true } finally { this.busy = false }
  }

  addToBook(m: Moment): void {
    if (this.local && !this.owns(m)) { return }
    this.clearEditor()
    this.chosen = [m.id]
    this.showBooks()
  }

  leaveBooks(): void {
    this.picking = false
    this.managing = false
    this.creating = false
    this.rename = new JournalGroup()
    this.name = ''
    this.bookQuery = ''
    if (!this.batch) { this.chosen = [] }
    this.refresh(this.page)
  }

  startBook(g: JournalGroup): void {
    this.creating = true
    this.rename = g
    this.name = g.name
  }

  showBooks(): void {
    this.bookQuery = ''
    this.groupPage = 0
    this.groups = []
    this.managing = !!this.target
    this.picking = !this.target
    this.refresh(this.page)
  }

  async change(g: JournalGroup, action: string): Promise<void> {
    if (this.busy) { return }
    this.busy = true
    this.failed = false
    try {
      await this.repo.change(g, action, this.name.trim(), this.target?.id || 0)
      if (action === 'save') {
        this.creating = false
        if (this.picking || this.managing) { this.bookQuery = '' } else { this.query = '' }
        this.rename = new JournalGroup()
        this.name = ''
        this.groupPage = 0
      }
      this.refresh(this.page)
    } catch { this.failed = true } finally { this.busy = false }
  }

  private track: number = 0
  private duration: number = 0
  private tickRequest: number = 0
  private request: number = 0
  private repo: JournalRepository
  private service: Playback

  constructor(repo: JournalRepository, service: Playback) {
    this.repo = repo
    this.service = service
  }

  observe(s: Snapshot): void {
    if (this.track === s.trackId && this.duration === s.duration) {
      if (this.song !== s.title) { this.song = s.title }
      return
    }
    if (this.track !== s.trackId) {
      this.epoch++
      this.dismiss()
      if (this.local) { this.close() }
    }
    this.song = s.title
    this.track = s.trackId
    this.duration = s.duration
    this.ticks = []
    this.timeline()
    if (this.local) { this.refresh(this.page) }
  }

  private timeline(): void {
    const token = ++this.tickRequest
    if (this.track && this.duration > 0) {
      this.repo.timeline(this.track, this.duration).then(ticks => {
        if (token === this.tickRequest) { this.ticks = ticks }
      }).catch(() => { if (token === this.tickRequest) { this.failed = true } })
    }
  }

  private updateTotal(token: number, page: number, length: number): void {
    if (length <= 50) {
      this.total = page * 50 + length
      return
    }
    this.repo.total(this.books, this.group, this.query.trim(), this.colorFilter, this.moodFilter).then(count => {
      if (token === this.request) { this.total = count }
    }).catch(() => { if (token === this.request) { this.failed = true } })
  }

  refresh(page: number): void {
    this.total = -1
    const token = ++this.request
    if (page !== this.page) { this.scrollY = 0 }
    this.page = page
    if (this.open || this.home) {
      if ((!this.local && this.books) || this.managing || this.picking) {
        const memberId = this.picking && this.chosen.length === 1 ? this.chosen[0] : this.target?.id || 0
        this.repo.groups(memberId, this.groupPage,
          this.picking || this.managing ? this.bookQuery.trim() : this.query.trim()).then(groups => {
          if (token !== this.request) { return }
          if (!groups.length && this.groupPage > 0) {
            this.groupPage--
            this.refresh(this.page)
            return
          }
          this.groups = groups
          if (this.books && !this.local && !this.picking && !this.managing) {
            this.updateTotal(token, this.groupPage, groups.length)
          }
        }).catch(() => { if (token === this.request) { this.failed = true } })
      }
      if ((!this.local && this.books) || this.picking) { return }
      const result = this.local ? this.repo.page(this.track, page, 0, '') :
        this.repo.page(-1, page, this.group, this.query.trim(), this.colorFilter, this.moodFilter)
      result.then(rows => {
        if (token !== this.request) { return }
        if (!rows.length && page > 0) { this.refresh(page - 1); return }
        this.rows = rows
        if (!this.local) { this.updateTotal(token, page, rows.length) }
      }).catch(() => { if (token === this.request) { this.failed = true } })
    }
  }

  dismiss(): void {
    clearTimeout(this.timer)
    this.notice = undefined
  }

  hasTrack(): boolean { return this.track > 0 }

  owns(m: Moment): boolean { return m.track === this.track }

  showTrack(direct: boolean = false): void {
    this.dismiss()
    this.failed = false
    if (!this.local) {
      this.homePage = this.page
      this.homeGroupPage = this.groupPage
      this.homeScroll = this.scrollY
    }
    this.clearEditor()
    this.endBatch()
    this.local = true
    this.direct = direct
    this.open = true
    this.rows = []
    this.scrollY = 0
    this.refresh(0)
  }

  close(): void {
    this.clearEditor()
    this.endBatch()
    this.open = false
    this.direct = false
    if (this.local) {
      this.local = false
      this.rows = []
      this.page = this.homePage
      this.groupPage = this.homeGroupPage
      this.scrollY = this.homeScroll
    }
    this.refresh(this.page)
  }

  finish(): void {
    if (this.local && this.direct) { this.close(); return }
    this.clearEditor()
    this.refresh(this.page)
  }

  edit(m: Moment): void {
    if (this.local && m.track !== this.track) { return }
    this.clearEditor()
    this.dismiss()
    this.mood = m.mood
    this.title = m.title
    this.note = m.note
    this.color = m.color
    this.target = m
    this.groupPage = 0
  }

  mark(s: Snapshot, edit: boolean, at: number = s.position): void {
    const m = new Moment(s.trackId, at, s.duration)
    m.song = s.title
    if (!m.valid() || (s.state !== 'paused' && s.state !== 'playing')) {
      this.showTrack()
      this.failed = true
      return
    }
    if (edit) {
      this.showTrack(true)
      this.edit(m)
    } else {
      this.save(m)
    }
  }

  async save(m: Moment): Promise<void> {
    if (this.busy || (this.local && !this.owns(m))) { return }
    this.busy = true
    this.failed = false
    const epoch = this.epoch
    const generation = this.generation
    const editing = this.target === m
    const record = new Moment(m.track, m.start, m.duration)
    record.id = m.id
    record.end = m.end
    record.song = m.song
    record.mood = editing ? this.mood : m.mood
    record.title = editing ? this.title.trim() : m.title
    record.note = editing ? this.note : m.note
    record.color = editing ? this.color : m.color
    try {
      const id = await this.repo.save(record)
      if (generation !== this.generation) { return }
      if (!editing && !m.id && epoch === this.epoch && !this.open) {
        this.dismiss()
        record.id = id
        this.notice = record
        this.timer = setTimeout(() => {
          if (this.notice?.id === id) { this.notice = undefined }
        }, 5000)
      }
      this.timeline()
      if (editing && this.target === m) { this.finish() } else { this.refresh(this.page) }
    } catch {
      if (generation !== this.generation || (!editing && epoch !== this.epoch)) { return }
      if (!editing) { this.showTrack() }
      this.failed = true
    } finally { this.busy = false }
  }

  async remove(id: number): Promise<void> {
    if (this.local || this.busy || !id || id !== this.notice?.id) { return }
    const epoch = this.epoch
    await this.apply([id], 'delete')
    if (this.failed && epoch === this.epoch) { this.showTrack(); this.failed = true }
  }

  async listen(m: Moment): Promise<void> {
    if (this.local && !this.owns(m)) { return }
    this.selected = m.id
    this.failed = false
    if (!m.available || !await this.service.playMoment(m.track, m.start, this.lead)) {
      if (this.selected === m.id) { this.failed = true }
    }
  }
}
