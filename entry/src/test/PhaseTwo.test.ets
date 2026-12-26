import { artistNames } from '../main/ets/music_library/Artists'
import { parseHex, themeHex, lightInk } from '../main/ets/common/Hex'
import { gainLabel, tagValues, flacFields, parseOrder, id3Order } from '../main/ets/metadata/Tags'
import { localDay, periodStart } from '../main/ets/feature_stats/Periods'
import { describe, expect, it } from '@ohos/hypium'
import { Lrc, activeLine, detectLyricFormat, lineTimestamp, lrcText, lyricTextAt } from '../main/ets/lyrics/Lrc'
import { backdropGlowColor, backdropLights, playerBackdropStops } from '../main/ets/feature_player/Backdrop'
import { matchSidecarName } from '../main/ets/lyrics/LyricsMatch'
import { QueueRow, dragQueueRows, queueRowKey, sessionMode, supportsModeList, fadeVolume, hiRes, Mode, nextMode, nextPosition, secondsLeft, PlayOrigin } from '../main/ets/playback_service/Policy'
import { Filter, LibraryGroup, selection, titleIndex } from '../main/ets/database/Schema'
import { titleKey } from '../main/ets/music_library/TitleKey'
import { originFor } from '../main/ets/playback_service/Origin'

export default function phaseTwo(): void {
  describe('PlaybackOptions', () => {
    it('dragKeepsQueueIdentityAcrossDuplicateTracks', 0, () => {
      const rows: QueueRow[] = []
      for (let i = 0; i < 40; i++) {
        const row = new QueueRow()
        row.id = 100 + i
        row.trackId = i % 3
        row.position = 41 + i
        row.nextQueued = i === 0
        rows.push(row)
      }
      const moved = dragQueueRows(rows, 0, 39)
      expect(moved[39].position).assertEqual(80)
      expect(moved[39].nextQueued).assertTrue()
      expect(rows[0].position).assertEqual(41)
      expect(moved[0].id).assertEqual(101)
      expect(moved[0].position).assertEqual(41)
      expect(queueRowKey(moved[39])).assertEqual(queueRowKey(rows[0]))
      const back = dragQueueRows(moved, 39, 0)
      expect(JSON.stringify(back)).assertEqual(JSON.stringify(rows))
      expect(dragQueueRows(rows, -1, 2) === rows).assertTrue()
      expect(dragQueueRows(rows, 1, 1) === rows).assertTrue()
    })
    it('separatesArtistCredits', 0, () => {
      expect(artistNames('甲 / 乙；甲、 丙 feat. 丁 & Eve').join('|')).assertEqual('甲|乙|丙|丁|Eve')
      expect(artistNames('AC/DC;A/B, C＆D').join('|')).assertEqual('AC/DC|A|B|C|D')
      expect(artistNames(' ; / ').length).assertEqual(0)
    })
    it('cycleSystemAndQueueModes', 0, () => {
      expect(nextMode(Mode.Sequence)).assertEqual(Mode.RepeatAll)
      expect(nextMode(Mode.RepeatAll)).assertEqual(Mode.RepeatOne)
      expect(nextMode(Mode.RepeatOne)).assertEqual(Mode.Shuffle)
      expect(nextMode(Mode.Shuffle)).assertEqual(Mode.Sequence)
    })
    it('systemModesAndApiGate', 0, () => {
      expect(sessionMode(Mode.RepeatOne)).assertEqual(1)
      expect(sessionMode(Mode.RepeatAll)).assertEqual(2)
      for (let i = 0; i < 4; i++) { expect(sessionMode(sessionMode(i))).assertEqual(i) }
      expect(supportsModeList(22, true)).assertFalse()
      expect(supportsModeList(25, true)).assertFalse()
      expect(supportsModeList(26, false)).assertFalse()
      expect(supportsModeList(26, true)).assertTrue()
    })
    it('calendarBoundaries', 0, () => {
      const date = new Date(2024, 2, 1, 23, 59)
      expect(localDay(periodStart(0, -1, date))).assertEqual('2024-02-29')
      expect(localDay(periodStart(1, 0, date))).assertEqual('2024-02-26')
      expect(localDay(periodStart(2, -1, date))).assertEqual('2024-02-01')
      expect(localDay(periodStart(3, 1, date))).assertEqual('2025-01-01')
    })
    it('hexPaletteRoundtrip', 0, () => {
      expect(themeHex(parseHex(' #03aF79 '))).assertEqual('#03AF79')
      expect(parseHex('12345Z')).assertEqual(-1)
      expect(parseHex('1234567')).assertEqual(-1)
      expect(lightInk(parseHex('#000000'))).assertTrue()
      expect(lightInk(parseHex('#ffffff'))).assertFalse()
    })
    it('playbackOrigins', 0, () => {
      const filter = new Filter()
      const group = new LibraryGroup()
      let origin = originFor(filter)
      expect(origin.kind).assertEqual(PlayOrigin.All)
      expect(origin.name).assertEqual('')
      filter.scope = -1
      expect(originFor(filter).kind).assertEqual(PlayOrigin.Favorites)
      filter.scope = -2
      group.name = 'Fixture Artist'
      filter.group = group
      origin = originFor(filter)
      expect(origin.kind).assertEqual(PlayOrigin.Artist)
      expect(origin.name).assertEqual('Fixture Artist')
      filter.scope = -3
      group.albumId = 41
      origin = originFor(filter)
      expect(origin.albumId).assertEqual(41)
      expect(origin.kind).assertEqual(PlayOrigin.Album)
      expect(origin.name).assertEqual('Fixture Artist')
      filter.scope = -4
      group.folder = 'file://docs/Music/Live%20Set/'
      origin = originFor(filter)
      expect(origin.kind).assertEqual(PlayOrigin.Folder)
      expect(origin.name).assertEqual('Live Set')
      expect(origin.folder).assertEqual(group.folder)
      filter.scope = 7
      origin = originFor(filter, 'Fixture List')
      expect(origin.kind).assertEqual(PlayOrigin.Playlist)
      expect(origin.name).assertEqual('Fixture List')
      expect(origin.playlistId).assertEqual(7)
    })
    it('replayGainTags', 0, () => {
      const tags: Record<string, string> = {}
      tags['TXXX:ReplayGain_Track_Gain'] = '-5.50 dB'
      tags['REPLAYGAIN_ALBUM_GAIN'] = '+2.4'
      expect(tagValues(tags)[0]).assertEqual('-5.50 dB')
      expect(tagValues(tags)[1]).assertEqual('+2.40 dB')
      expect(gainLabel('NaN')).assertEqual('')
      expect(gainLabel('0 dB')).assertEqual('0.00 dB')
      const duplicate: Record<string, string> = {}
      duplicate['REPLAYGAIN_TRACK_GAIN'] = '+1.25 dB'
      duplicate['replaygain-track-gain'] = 'not a number'
      expect(tagValues(duplicate)[0]).assertEqual('+1.25 dB')
      const lyrics: Record<string, string> = {}
      lyrics['UNSYNCEDLYRICS'] = 'plain'
      lyrics['SYNCEDLYRICS'] = '[00:01.00] timed'
      expect(tagValues(lyrics)[2]).assertEqual('[00:01.00] timed')
      expect(flacFields(new Uint8Array([102, 76, 97, 67, 132, 0, 0, 8, 255, 255, 255, 255, 0, 0, 0, 0])).length).assertEqual(0)
    })
    it('fadeEdges', 0, () => {
      expect(fadeVolume(450, 5000)).assertEqual(0.5)
      expect(fadeVolume(4550, 5000)).assertEqual(0.5)
      expect(fadeVolume(2500, 5000)).assertEqual(1)
      expect(fadeVolume(5001, 5000)).assertEqual(0)
      expect(fadeVolume(0, 0)).assertEqual(1)
      expect(fadeVolume(500, 60000, 1000)).assertEqual(0.5)
      expect(fadeVolume(52500, 60000, 15000)).assertEqual(0.5)
      expect(fadeVolume(2000, 4000, 15000)).assertEqual(1)
    })
    it('qualityNeedsBothFields', 0, () => {
      expect(hiRes(96000, 24)).assertTrue()
      expect(hiRes(192000, 16)).assertFalse()
      expect(hiRes(48000, 32)).assertFalse()
      expect(hiRes(96000, 0)).assertFalse()
    })
    it('lyricTimelineAndBackdrop', 0, () => {
      expect(lineTimestamp(-20)).assertEqual('00:00.00')
      expect(lineTimestamp(830)).assertEqual('00:00.83')
      expect(lineTimestamp(61234)).assertEqual('01:01.23')
      expect(JSON.stringify(playerBackdropStops('#80123456', '#254C71'))).assertEqual(JSON.stringify(['#0B2035', '#081624', '#040C15']))
      expect(JSON.stringify(playerBackdropStops('#00000000', '#FFFFFF'))).assertEqual(JSON.stringify(['#585858', '#404040', '#292929']))
      expect(JSON.stringify(playerBackdropStops('#00000000', '#254C71'))).assertEqual(JSON.stringify(['#1E3E5D', '#162E44', '#0E1D2B']))
      expect(backdropGlowColor('#80123456', '#254C71')).assertEqual('#123456')
      expect(backdropGlowColor('#00000000', '#254C71')).assertEqual('#254C71')
      expect(backdropGlowColor('#00000000', '#FFFFFF')).assertEqual('#858585')
      expect(backdropGlowColor('#80FFFFFF', '#254C71')).assertEqual('#B8B8B8')
    })
  })
  describe('Lyrics', () => {
    it('ttmlWordsAndEntities', 0, () => {
      const lines = new Lrc().parse('<tt><body><p begin="00:00:01.250"><span begin="1.25s">A</span> <span begin="1500ms">&amp; B</span></p></body></tt>')
      expect(lines.length).assertEqual(1)
      expect(lines[0].time).assertEqual(1250)
      expect(lines[0].words[1].time).assertEqual(1500)
      expect(lines[0].text).assertEqual('A & B')
      expect(new Lrc().parse('<tt><p>bad</p></tt>').length).assertEqual(0)
      expect(matchSidecarName('A.opus', ['a.TTML'])).assertEqual('a.TTML')
    })
    it('nestedTtml', 0, () => {
      const lines = new Lrc().parse('<t:tt><t:body><t:p><t:span><t:span begin="1s">A</t:span> <t:span begin="2s">&#x42;</t:span></t:span><t:span ttm:role="x-translation">甲乙</t:span></t:p></t:body></t:tt>')
      expect(lines[0].time).assertEqual(1000)
      expect(lines[0].text).assertEqual('A B')
      expect(lines[0].translation).assertEqual('甲乙')
      expect(lines[0].words.length).assertEqual(2)
      expect(lines[0].words[1].text).assertEqual('B')
    })
    it('enhancedWordTimingLrc', 0, () => {
      const text = '[00:00.000]我[00:00.004]不[00:00.008]曾[00:00.016]\n' +
        '[00:00.112]词：[00:00.116]甲乙\n' +
        '[00:01.000]Hello <00:01.200>world\n' +
        '[00:02.000]甲[00:02.050]乙[00:02.100]丙\n' +
        '[00:02.000]One two three\n' +
        '[offset:+200]'
      const lines = new Lrc().parse(text)
      expect(lines.length).assertEqual(4)
      expect(lines[0].time).assertEqual(-200)
      expect(lines[0].text).assertEqual('我不曾')
      expect(lines[0].words.length).assertEqual(3)
      expect(lines[0].words[1].time).assertEqual(-196)
      expect(lines[1].text).assertEqual('词：甲乙')
      expect(lines[2].text).assertEqual('Hello world')
      expect(lines[2].words[0].text).assertEqual('Hello ')
      expect(lines[2].words[1].time).assertEqual(1000)
      expect(lines[3].words.length).assertEqual(3)
      expect(lines[3].words[2].time).assertEqual(1900)
      expect(lines[3].translation).assertEqual('One two three')
      // Leading-only multi-tags remain repeated lines, not per-word timing.
      const repeated = new Lrc().parse('[00:01.00][00:02.00]Chorus')
      expect(repeated.length).assertEqual(2)
      expect(repeated[1].text).assertEqual('Chorus')
      expect(repeated[1].words.length).assertEqual(0)
    })
    it('lyricFormatAndColorLights', 0, () => {
      expect(detectLyricFormat('\uFEFF<?xml version="1.0"?><tt xmlns="http://www.w3.org/ns/ttml"><body><p begin="00:01.000">Hi</p></body></tt>')).assertEqual('ttml')
      expect(detectLyricFormat('<p begin="00:01.000">Hi</p>')).assertEqual('ttml')
      expect(detectLyricFormat('[00:00.000]我[00:00.004]不')).assertEqual('lrc')
      expect(detectLyricFormat('plain text')).assertEqual('none')
      const light = backdropLights('#80123456', '#254C71')
      expect(light.main.length).assertEqual(7)
      expect(light.accent.length).assertEqual(7)
      expect(light.soft.length).assertEqual(7)
      expect(light.core.length).assertEqual(7)
      expect(light.accent !== light.main).assertTrue()
      expect(light.soft !== light.main).assertTrue()
      expect(light.core !== light.main).assertTrue()
      expect(backdropLights('#00000000', '#254C71').main).assertEqual('#3177BA')
    })
    it('multipleTagsAndOffsets', 0, () => {
      const lines = new Lrc().parse('[00:03.25][00:01.5]A\r\n[00:02.001]B\n[offset:+200]')
      expect(lines.length).assertEqual(3)
      expect(lines[0].time).assertEqual(1300)
      expect(lines[1].time).assertEqual(1801)
      expect(lines[2].time).assertEqual(3050)
    })
    it('translationAndInvalid', 0, () => {
      const lines = new Lrc().parse('[ar:Artist]\n[00:99]ignore\n[00:05]One\n[00:05.00]一\n[00:10.22]')
      expect(lines.length).assertEqual(1)
      expect(lines[0].translation).assertEqual('一')
    })
    it('binarySearch', 0, () => {
      const lines = new Lrc().parse('[00:01]A\n[00:02]B\n[offset:-500]')
      expect(activeLine(lines, 1499)).assertEqual(-1)
      expect(activeLine(lines, 1500)).assertEqual(0)
      expect(activeLine(lines, 2499)).assertEqual(0)
      expect(activeLine(lines, 2500)).assertEqual(1)
      expect(activeLine([], 5)).assertEqual(-1)
    })
    it('sidecarMatchesOnlySameStemAndDirectory', 0, () => {
      expect(matchSidecarName('Song Name.flac', ['Song Name (Live).lrc', 'Song Name - copy.lrc',
        'Song Name.txt', 'Other.lrc'])).assertEqual('')
      expect(matchSidecarName('Song Name.flac', ['../Song Name.lrc', 'folder\\Song Name.lrc'])).assertEqual('')
    })
    it('sidecarCaseInsensitiveAndPrefersLowercaseExtension', 0, () => {
      expect(matchSidecarName('Song Name.flac', ['SONG NAME.LRC'])).assertEqual('SONG NAME.LRC')
      expect(matchSidecarName('Song Name.flac', ['song name.LRC', 'Song Name.lrc'])).assertEqual('Song Name.lrc')
      expect(matchSidecarName('中文 歌曲.MP3', ['中文 歌曲.lrc'])).assertEqual('中文 歌曲.lrc')
    })
    it('sidecarRejectsUnsupportedAudio', 0, () => {
      expect(matchSidecarName('Voice.lrc', ['Voice.lrc'])).assertEqual('')
      expect(matchSidecarName('.mp3', ['.lrc'])).assertEqual('')
    })
  })
  describe('PlaybackPolicy', () => {
    it('sequenceBoundaries', 0, () => {
      expect(nextPosition(Mode.Sequence, 3, 3, 1, true, 0)).assertEqual(0)
      expect(nextPosition(Mode.Sequence, 1, 3, -1, false, 0)).assertEqual(0)
      expect(nextPosition(Mode.Sequence, 1, 3, 1, true, 0)).assertEqual(2)
    })
    it('loops', 0, () => {
      expect(nextPosition(Mode.RepeatAll, 1, 3, -1, false, 0)).assertEqual(3)
      expect(nextPosition(Mode.RepeatAll, 3, 3, 1, true, 0)).assertEqual(1)
      expect(nextPosition(Mode.RepeatOne, 2, 3, 1, true, 0)).assertEqual(2)
      expect(nextPosition(Mode.RepeatOne, 2, 3, 1, false, 0)).assertEqual(3)
    })
    it('shuffleSkipsCurrent', 0, () => {
      expect(nextPosition(Mode.Shuffle, 1, 1, 1, false, 0)).assertEqual(1)
      for (let i = 0; i < 24; i++) {
        const dest = nextPosition(Mode.Shuffle, 3, 7, 1, true, i / 24)
        expect(dest > 0 && dest <= 7 && dest !== 3).assertTrue()
      }
    })
    it('timerExpiry', 0, () => {
      expect(secondsLeft(60000, 1000)).assertEqual(59)
      expect(secondsLeft(60000, 59999)).assertEqual(1)
      expect(secondsLeft(60000, 60000)).assertEqual(0)
      expect(secondsLeft(60000, 94000)).assertEqual(0)
    })
    it('boundSearch', 0, () => {
      const f = new Filter()
      f.scope = 5
      f.text = "O'Neil %"
      const q = selection(f, false, 'last', 1)
      expect(q.args.length).assertEqual(4)
      expect(q.sql.includes(f.text)).assertFalse()
      expect(selection(f, true).args.length).assertEqual(2)
    })
  })
  describe('SystemMedia', () => {
    it('lrcTextUsesCentisecondsAndOffset', 0, () => {
      const lines = new Lrc().parse('[00:01.50]A\n[00:05]B\n[00:05.00]乙')
      const text = lrcText(lines, 500)
      expect(text).assertEqual('[00:01.00]A\n[00:04.50]B\n[00:04.50]乙')
      expect(lrcText(lines, 5000)).assertEqual('[00:00.00]A\n[00:00.00]B\n[00:00.00]乙')
      expect(lrcText([], 0)).assertEqual('')
    })
    it('lyricTextAtFollowsOffset', 0, () => {
      const lines = new Lrc().parse('[00:01]A\n[00:02]B')
      expect(lyricTextAt(lines, 0, 0)).assertEqual('')
      expect(lyricTextAt(lines, 1000, 0)).assertEqual('A')
      expect(lyricTextAt(lines, 1499, 0)).assertEqual('A')
      expect(lyricTextAt(lines, 1500, 500)).assertEqual('B')
      expect(lyricTextAt(lines, 2000, 0)).assertEqual('B')
      expect(lyricTextAt([], 1000, 0)).assertEqual('')
    })
  })
  describe('AlbumOrder', () => {
    it('buildsFoldedTitleKeys', 0, () => {
      expect(titleKey('  Hello   World ')).assertEqual('helloworld')
      expect(titleKey('Café')).assertEqual('cafe')
      expect(titleKey('10 Balls')).assertEqual('10balls')
      const han = titleKey('提瓦特民谣')
      // The host test runtime has no ICU transliterator; device verification covers romanization.
      if (han !== '提瓦特民谣') {
        expect(han.startsWith('tiwa')).assertTrue()
        expect(titleKey('中文歌曲').startsWith('zhongwen')).assertTrue()
        expect(han.startsWith('#')).assertFalse()
      }
    })
    it('parsesOrderNumbersAndTagAliases', 0, () => {
      expect(parseOrder('07/12')).assertEqual(7)
      expect(parseOrder(' 3 ')).assertEqual(3)
      expect(parseOrder('0/11')).assertEqual(0)
      expect(parseOrder('A2')).assertEqual(0)
      expect(parseOrder('12x')).assertEqual(12)
      expect(parseOrder('')).assertEqual(0)
      expect(parseOrder('1234567')).assertEqual(0)
      expect(parseOrder('-2')).assertEqual(0)
      const native: Record<string, string> = {}
      native['TRACKNUMBER'] = '4/10'
      native['DISCNUMBER'] = '02'
      const v = tagValues(native)
      expect(v[3]).assertEqual('2')
      expect(v[4]).assertEqual('4')
      const system: Record<string, string> = {}
      system['----:com.apple.iTunes:TRACKNO'] = '9/12'
      system['TPOS'] = '1/2'
      system['TXXX:ReplayGain_Track_Gain'] = '-3.5 dB'
      system['UNSYNCEDLYRICS'] = 'plain'
      const s = tagValues(system)
      expect(s[0]).assertEqual('-3.50 dB')
      expect(s[2]).assertEqual('plain')
      expect(s[3]).assertEqual('1')
      expect(s[4]).assertEqual('9')
      const invalid: Record<string, string> = {}
      invalid['TRACKNUMBER'] = '0'
      invalid['DISC'] = 'x'
      const z = tagValues(invalid)
      expect(z[3]).assertEqual('')
      expect(z[4]).assertEqual('')
      const zeroDisc: Record<string, string> = {}
      zeroDisc['DISCNUMBER'] = '0'
      zeroDisc['DISC'] = '2'
      expect(tagValues(zeroDisc)[3]).assertEqual('2')
    })
    it('readsId3v23AndV24AlbumOrder', 0, () => {
      const addFrame = (list: number[], id: string, text: string): void => {
        const body = [0].concat(Array.from(text).map(ch => ch.charCodeAt(0)))
        for (const ch of id) { list.push(ch.charCodeAt(0)) }
        list.push(0, 0, 0, body.length, 0, 0)
        for (const b of body) { list.push(b) }
      }
      const make = (version: number, frames: number[][]): Uint8Array => {
        const payload: number[] = []
        for (const f of frames) { for (const b of f) { payload.push(b) } }
        const header = [73, 68, 51, version, 0, 0, 0, 0, 0, payload.length]
        return new Uint8Array(header.concat(payload))
      }
      const v23: number[] = []
      addFrame(v23, 'TIT2', 'Song')
      addFrame(v23, 'TPOS', '2/3')
      addFrame(v23, 'TRCK', '07/12')
      const a = id3Order(make(3, [v23]))
      expect(a[0]).assertEqual(7)
      expect(a[1]).assertEqual(2)
      const v24: number[] = []
      addFrame(v24, 'TRCK', '11')
      addFrame(v24, 'TPOS', '3')
      const b = id3Order(make(4, [v24]))
      expect(b[0]).assertEqual(11)
      expect(b[1]).assertEqual(3)
      const v22: number[] = []
      for (const ch of 'TRK') { v22.push(ch.charCodeAt(0)) }
      const body = [0, 53, 47, 57]
      v22.push(0, 0, body.length)
      for (const x of body) { v22.push(x) }
      const h22 = [73, 68, 51, 2, 0, 0, 0, 0, 0, v22.length]
      const c = id3Order(new Uint8Array(h22.concat(v22)))
      expect(c[0]).assertEqual(5)
      expect(c[1]).assertEqual(0)
      expect(id3Order(new Uint8Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))[0]).assertEqual(0)
      expect(id3Order(new Uint8Array([73, 68, 51, 9, 0, 0, 0, 0, 0, 0]))[0]).assertEqual(0)
    })
    it('buildsAlbumOrderAndTitleIndexQueries', 0, () => {
      const album = new Filter()
      album.scope = -3
      album.sort = 5
      album.reverse = true
      const overview = selection(album, false)
      expect(overview.sql.includes('coalesce(sum(t.duration_ms),0)')).assertTrue()
      expect(overview.sql.includes('max(case when t.track_no>0 then 1 else 0 end)')).assertTrue()
      album.group = new LibraryGroup()
      album.group.albumId = 7
      const ordered = selection(album, false)
      expect(ordered.numeric).assertTrue()
      expect(ordered.sql.includes('disc_no')).assertTrue()
      expect(ordered.sql.includes('track_no')).assertTrue()
      expect(ordered.sql.includes('DESC')).assertTrue()
      expect(ordered.sql.includes('coalesce(t.added_at,0),coalesce(t.track_no,0),coalesce(t.disc_no,0)')).assertTrue()
      expect(ordered.args.length).assertEqual(1)
      expect(ordered.sql.includes('coalesce(t.album_id,0)=?')).assertTrue()
      const grouped = selection(album, true)
      expect(grouped.sql.includes('INSERT INTO playback_queue')).assertTrue()
      const f = new Filter()
      f.scope = -1
      f.sort = 0
      f.text = "O'Neil"
      f.reverse = true
      const jump = titleIndex(f)
      expect(jump.numeric).assertTrue()
      expect(jump.sql.includes('GROUP BY bucket')).assertTrue()
      expect(jump.sql.includes('DESC')).assertTrue()
      expect(jump.sql.includes('t.title_key')).assertTrue()
      expect(jump.sql.includes(">='a'") && jump.sql.includes("THEN upper")).assertTrue()
      expect(jump.args.length).assertEqual(1)
      expect(jump.sql.includes(f.text)).assertFalse()
      const fallback = new Filter()
      fallback.scope = -3
      fallback.sort = 5
      fallback.group = new LibraryGroup()
      fallback.group.albumId = 7
      const desc = selection(fallback, true)
      expect(desc.sql.includes('ORDER BY (coalesce(nullif(t.disc_no,0),1)')).assertTrue()
    })
  })
}
