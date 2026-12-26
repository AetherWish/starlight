import { DatabaseSync } from 'node:sqlite'
// Exercise production command and editor logic without a device or media decoder.
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import assert from 'node:assert/strict'

const source = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
const playback = source('playback_service/Playback')
const policy = source('playback_service/Policy')
const code = [
  source('feature_journal/JournalModels'),
  source('feature_journal/JournalViewModel').split('@Observed')[1],
  policy.slice(policy.indexOf('export function momentOffset')),
  playback.slice(playback.indexOf('export class Snapshot'))
].join('\n')
const { Playback, JournalViewModel } = await import('data:text/javascript,' + encodeURIComponent(stripTypeScriptTypes(code)))
const noop = () => {}
const seeks = []
const engine = { confirmedSeek: async ms => { seeks.push(ms); return ms + 2 } }
const player = Object.assign(Object.create(Playback.prototype), {
  queue: Promise.resolve(), engine, momentRequest: 0, emit: noop, updateVolume: noop,
  checkpoint: noop, sync: noop, applyLyric: noop, playlist: {},
  data: { trackId: 7, entry: 41, duration: 30000, state: 'playing', position: 9000 }
})
await Promise.all([player.playMoment(7, 6000, 0), player.playMoment(7, 10000, 3)])
assert.deepEqual(seeks, [7000])
assert.equal(player.data.position, 7002)
const next = { confirmedSeek: async ms => ms }
engine.confirmedSeek = async () => { player.engine = next; return 1 }
assert.equal(await player.playMoment(7, 5000, 0), false)
assert.equal(player.data.position, 7002)
player.playlist.momentEntry = async () => { throw Error('missing') }
assert.equal(await player.playMoment(8, 6000, 0), false)
assert.equal(player.engine, next)
player.playlist.momentEntry = async (id, entry) => {
  assert.equal(entry, 41)
  return { id: 52, trackId: id, uri: 'fixture' }
}
let loaded
player.load = async (...args) => { loaded = args }
assert.equal(await player.playMoment(8, 6000, 5), true)
assert.equal(loaded[2].id, 52)
assert.equal(loaded[4], 1000)

let saved
let reads = 0
const vm = new JournalViewModel({
  save: async m => { saved = m; return 33 },
  latest: async () => undefined,
  timeline: async () => { reads++; return [] },
  page: async () => [], groups: async () => []
}, player)
vm.observe(player.data)
vm.mark(player.data, true)
vm.note = 'fixture'
await vm.save(vm.target)
vm.mark(player.data, true)
vm.note = 'discard me'
player.data.trackId = 10
vm.observe(player.data)
const before = reads
for (let i=0;i<1000;i++) vm.observe({...player.data,position:i})
assert.equal(reads, before)
assert.equal(vm.target, undefined)
assert.equal(vm.note, '')
assert.equal(saved.start, 7002)
assert.equal(saved.track, 7)
assert.equal(saved.note, 'fixture')
vm.reset()
assert.equal(vm.notice, undefined)
console.log('PASS journal requests, engine identity, unavailable track, cross-track offset, editor close and progress')

// Drive the actual JournalRepository SQL through a small RDB result-set adapter.
const db = new DatabaseSync(':memory:')
const schema = await import('data:text/javascript,' + encodeURIComponent(stripTypeScriptTypes(source('database/Schema'))))
for (let i = 1; i <= 19; i++) for (const sql of schema['V'+i]) db.exec(sql)
db.exec("INSERT INTO sources VALUES(1,'fixture',1); INSERT INTO tracks(id,source_id,uri,title,artist,duration_ms) VALUES(5,1,'a','A','',30000),(7,1,'b','B','',30000)")
const adapter = {
  async querySql(sql, args) {
    const stmt = db.prepare(sql)
    stmt.setReturnArrays(true)
    const rows = stmt.all(...args)
    let index = -1
    return {
      goToFirstRow: () => (index = 0) < rows.length, goToNextRow: () => ++index < rows.length,
      getLong: i => rows[index][i], getString: i => rows[index][i], close: noop
    }
  },
  async executeSql(sql, args) { db.prepare(sql).run(...args) },
  async insert(table, values) {
    const keys = Object.keys(values)
    return db.prepare('INSERT INTO '+table+'('+keys.join()+') VALUES('+keys.map(()=>'?').join()+')')
      .run(...Object.values(values)).lastInsertRowid
  }
}
const repoCode = source('feature_journal/JournalModels') +
  '\nconst transaction = (_db, job) => job()\n' +
  source('feature_journal/JournalRepository').replace(/^import .*$/gm,'')
const { Moment, JournalGroup, JournalRepository } = await import('data:text/javascript,' +
  encodeURIComponent(stripTypeScriptTypes(repoCode)))
const repo = new JournalRepository({run: job => job(adapter)})
const first = new Moment(5, 3000, 30000)
first.id = await repo.save(first)
for (const [color, mood] of [[-1,0],[0,0],[3,8],[-1,8],[-1,0]]) {
  Object.assign(first,{color,mood})
  await repo.save(first)
  for (const item of [await repo.latest(5),(await repo.page(5,0,0,''))[0]]) {
    assert.deepEqual([item.color,item.mood],[color,mood])
  }
}
first.color = 0
first.mood = 3
first.note = '100% _exact'
await repo.save(first)
const second = await repo.save(new Moment(7, 5000, 30000))
assert.equal((await repo.latest(5)).note, first.note)
assert.deepEqual(await repo.matchingIds(false,-1,0,'',-1,0),[second])
assert.equal(await repo.total(false,0,'',0,3),1)
assert.equal(await repo.total(false,0,'',-1,3),0)
assert.deepEqual(await repo.matchingIds(false,-1,0,'B'),[second])
assert.deepEqual(await repo.matchingIds(false,-1,0,'',0,-1),[first.id])
assert.deepEqual(await repo.matchingIds(false,-1,0,'',-2,3),[first.id])
assert.equal((await repo.page(-1,0,0,'',-2,2)).length,0)
assert.equal((await repo.page(-1,0,0,'',0))[0].id,first.id)
assert.deepEqual(await repo.timeline(5, 30000), [6])
assert.equal((await repo.page(-1,0,0,'% _EXACT')).length, 1)
db.exec("INSERT INTO journal_groups(kind,name,rank) VALUES(1,'legacy',1)")
for (const name of ['Fixture A', 'Fixture B']) await repo.change(new JournalGroup(),'save',name,0)
const groups = await repo.groups(first.id,0)
assert.equal(groups.length,2)
assert.equal((await repo.groups(0,0,'fixture b')).length,1)
assert.equal((await repo.matchingIds(true,-1,0,'fixture b')).length,1)
assert.deepEqual(await repo.matchingIds(true,-1,0,''), groups.map(g=>g.id).sort((a,b)=>a-b))
await repo.batch([first.id,second],'add',groups[0].id)
await repo.batch([first.id,second],'add',groups[0].id)
assert.deepEqual(await repo.matchingIds(false,5,groups[0].id,'_exact'),[first.id])
assert.equal((await repo.page(-1,0,groups[0].id,'')).length,2)
await repo.batch([first.id],'out',groups[0].id)
assert.deepEqual(await repo.matchingIds(false,-1,groups[0].id,''),[second])
await repo.batch(groups.map(g=>g.id),'books')
assert.equal((await repo.groups(first.id,0)).length,0)
assert.equal((await repo.page(-1,0,0,'')).length,2)
assert.equal(db.prepare('SELECT count(*) n FROM journal_groups WHERE kind=1').get().n,1)
db.exec('UPDATE tracks SET in_library=0 WHERE id=5')
assert.equal((await repo.latest(5)).available,false)
await repo.remove(first.id)
assert.equal(await repo.latest(5), undefined)
assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(),[])

console.log('PASS journal repository CRUD, search, notebooks, selection and soft removal')

const snap = {trackId:5,title:'Fixture',position:500,duration:30000,state:'playing'}
const journal = new JournalViewModel(repo,player)
journal.observe(snap)
await journal.save(new Moment(5,500,30000))
const previous = journal.notice.id
await journal.save(new Moment(5,500,30000))
const current = journal.notice.id
assert.notEqual(previous,current)
await journal.remove(current)
assert.equal(journal.notice,undefined)
assert.equal((await repo.latest(5)).id,previous)
journal.query = 'no-match'
journal.group = 77
journal.page = 3
journal.showTrack()
await new Promise(resolve => setImmediate(resolve))
assert.deepEqual(journal.rows.map(m=>m.id),[previous])
journal.edit(journal.rows[0])
journal.note = 'unsaved'
journal.close()
assert.deepEqual([journal.page,journal.query,journal.group],[3,'no-match',77])
await journal.save(new Moment(5,500,30000))
const marked = journal.notice
journal.showTrack(true)
journal.edit(marked)
assert.equal(journal.target.id,marked.id)
assert.equal(journal.note,'')
journal.observe({...snap,trackId:7})
assert.equal(journal.open,false)
assert.equal(journal.target,undefined)
const late = journal.save(new Moment(7,500,30000))
journal.observe(snap)
await late
assert.equal(journal.notice,undefined)
journal.reset()
console.log('PASS same-time undo, track scope, discard on close and late save')
db.close()
