import { momentOffset } from '../main/ets/playback_service/Policy'
import { Moment, bucket } from '../main/ets/feature_journal/JournalModels'
import { BrowseCache, BrowsePage } from '../main/ets/feature_library/BrowseCache'
import { Filter, LibraryGroup } from '../main/ets/database/Schema'
import { cropBounds, dragOrder, moveSelected, exportEntry, playlistText, parsePlaylist, creditKey, trackCredit } from '../main/ets/feature_playlist/PlaylistTools'
import { describe, it, expect } from '@ohos/hypium'
import importTests from './Import.test'
import phaseTwo from './PhaseTwo.test'
import { allowsFolders, fileOnlyImage } from '../main/ets/music_library/ImportPolicy'
import { DockScroll, allowGlass, bottomChromeClearance, coverSide, glassSurfaceEnabled, Insets, Layout, layoutFor, clockText, isSplit, libraryWidth, firstVisible } from '../main/ets/adaptive_layout/Layout'
import { sameFile, audioFile, filename, resumeAt } from '../main/ets/music_library/Models'
import { swipeDirection, slideResistance, slideExit, slideEnter, SLIDE_LIMIT } from '../main/ets/feature_player/SwipeMotion'
import { clampBand, clampGain, effectiveGainDb, parseTuning, serializeTuning, presetBands, signedDb, bandLabel, eqTrimDb, TuningState } from '../main/ets/audio_engine/Tuning'
import { parseTimerMinutes } from '../main/ets/playback_service/Policy'

export default function testsuite(): void {
  describe('Journal', () => {
    it('independentJournalAnnotations', 0, () => {
      const m = new Moment(1, 42, 100)
      expect(m.color).assertEqual(-1)
      expect(m.mood).assertEqual(0)
      m.mood = 2
      m.color = 0
      m.color = -1
      expect(m.mood).assertEqual(2)
      expect(m.valid()).assertTrue()
    })
    it('freezesPosition', 0, () => {
      let position = 42
      const m = new Moment(1, position, 100)
      position = 90
      expect(m.start).assertEqual(42)
      expect(m.valid()).assertTrue()
    })
    it('bounds', 0, () => {
      const m = new Moment(1, 5, 10)
      m.end = 5
      expect(m.valid()).assertFalse()
      m.end = 10
      expect(m.valid()).assertTrue()
      expect(new Moment(1, 10, 10).valid()).assertFalse()
    })
    it('leadInAndTail', 0, () => {
      expect(momentOffset(4000, 5, 9000)).assertEqual(0)
      expect(momentOffset(4000, 3, 9000)).assertEqual(1000)
      expect(momentOffset(10000, 0, 9000)).assertEqual(8999)
    })
    it('clusters', 0, () => {
      expect(bucket(1, 10000, 64)).assertEqual(bucket(10, 10000, 64))
      expect(bucket(10000, 10000, 64)).assertEqual(63)
    })
  })
  importTests()
  phaseTwo()
  describe('BrowseCache', () => {
    it('keepsAlbumPageWhenOpeningDetail', 0, () => {
      const cache = new BrowseCache()
      const root = new Filter()
      root.scope = -3
      const albums = new BrowsePage()
      albums.page = 3
      albums.total = 121
      albums.groups = [new LibraryGroup()]
      cache.save(root, albums)
      const detail = new Filter()
      detail.scope = -3
      detail.group = new LibraryGroup()
      cache.save(detail, new BrowsePage())
      expect(cache.find(root, 3)?.total).assertEqual(121)
      expect(cache.find(root, 3)?.groups.length).assertEqual(1)
      expect(cache.find(root, 1) === undefined).assertTrue()
      root.reverse = true
      expect(cache.find(root, 3) === undefined).assertTrue()
      root.reverse = false
      root.text = 'search'
      expect(cache.find(root, 3) === undefined).assertTrue()
    })
    it('keepsEmptySongsAndBoundsPlaylistPagesUntilInvalidated', 0, () => {
      const cache = new BrowseCache()
      const songs = new Filter()
      cache.save(songs, new BrowsePage())
      const list = new Filter()
      list.scope = 21
      cache.save(list, new BrowsePage())
      list.scope = 22
      cache.save(list, new BrowsePage())
      expect(cache.find(list, 1) !== undefined).assertTrue()
      list.scope = 21
      expect(cache.find(list, 1) === undefined).assertTrue()
      expect(cache.find(songs, 1)?.songs.length).assertEqual(0)
      cache.clear()
      expect(cache.find(songs, 1) === undefined).assertTrue()
    })
  })
  describe('PlaylistTools', () => {
    it('cropsPortraitLandscapeAndEdges', 0, () => {
      expect(cropBounds(1000, 500, 1, 50, 50).join()).assertEqual('250,0,500')
      expect(cropBounds(501, 1000, 2, 100, 100).join()).assertEqual('251,750,250')
      expect(cropBounds(1, 2, 3, 0, 0).join()).assertEqual('0,0,1')
    })
    it('dragsSelectedMembersAsAnOrderedBlock', 0, () => {
      expect(dragOrder([9, 7, 1, 6], [7, 6], 1, 0).join()).assertEqual('7,6,9,1')
      expect(dragOrder([9, 7, 1, 6], [7, 6], 0, 3).join()).assertEqual('7,1,6,9')
      expect(dragOrder([9, 7, 1, 6], [7, 6], 3, 3).join()).assertEqual('9,7,1,6')
    })
    it('movesGroupsWithoutReversingOrWrapping', 0, () => {
      const ids = [1, 2, 3, 4, 5]
      expect(moveSelected(ids, [2, 3, 5], true).join()).assertEqual('2,3,1,5,4')
      expect(moveSelected(ids, [2, 3, 5], false).join()).assertEqual('1,4,2,3,5')
      expect(ids.join()).assertEqual('1,2,3,4,5')
    })
    it('keepsLocationsOutOfText', 0, () => {
      expect(exportEntry(' 星\n光 ', '乐手', 5500, 'private', true)).assertEqual('星 光 — 乐手')
      expect(exportEntry('Solo', '', 0, 'private', true)).assertEqual('Solo')
    })
    it('roundTripsOrderAndDuplicateLocations', 0, () => {
      const first = exportEntry('One', '', 800, 'file:///test/a%20b', false)
      const second = exportEntry('Two', '', 900, 'file:///test/c', false)
      const doc = playlistText('夜航', [first, second, first], false)
      const parsed = parsePlaylist('\uFEFF' + doc.replace(/\n/g, '\r\n'), 'fallback')
      expect(parsed.name).assertEqual('夜航')
      expect(parsed.labels.length).assertEqual(3)
      expect(creditKey(parsed.labels[0])).assertEqual(trackCredit('ONE', ''))
      expect(creditKey('A - B   - C')).assertEqual(trackCredit('B - C', 'a'))
      expect(parsed.locations.join('|')).assertEqual('file:///test/a%20b|file:///test/c|file:///test/a%20b')
    })
    it('acceptsLegacyPlaylistsWithoutNames', 0, () => {
      const parsed = parsePlaylist('#EXTM3U\n#EXTINF:4,Song\nfile:///test/old\n', 'Legacy')
      expect(parsed.name).assertEqual('Legacy')
      expect(parsed.locations.length).assertEqual(1)
    })
    it('keepsM3uRecordsOnTwoLines', 0, () => {
      expect(exportEntry('Song', 'A\rB', 5500, 'test\npath', false)).assertEqual('#EXTINF:6,A B - Song\ntest%0Apath')
    })
  })
  describe('DockScroll', () => {
    it('foldsAfterTravelAndIgnoresJitter', 0, () => {
      const scroll = new DockScroll()
      expect(scroll.update(35, false)).assertFalse()
      expect(scroll.update(-2, false)).assertFalse()
      expect(scroll.update(12, false)).assertFalse()
      expect(scroll.update(30, false)).assertTrue()
      expect(scroll.update(-10, true)).assertTrue()
      expect(scroll.update(-8, true)).assertFalse()
    })
  })
  describe('SwipeMotion', () => {
    it('onlySwitchesPastThresholdAndUsesPhysicalDirection', 0, () => {
      expect(swipeDirection(-35)).assertEqual(0)
      expect(swipeDirection(-36)).assertEqual(1)
      expect(swipeDirection(-120)).assertEqual(1)
      expect(swipeDirection(0)).assertEqual(0)
      expect(swipeDirection(35)).assertEqual(0)
      expect(swipeDirection(36)).assertEqual(-1)
      expect(swipeDirection(120)).assertEqual(-1)
      expect(swipeDirection(Number.NaN)).assertEqual(0)
    })
    it('followsFingerWithinBounds', 0, () => {
      expect(slideResistance(0)).assertEqual(0)
      expect(slideResistance(100)).assertEqual(45)
      expect(slideResistance(-100)).assertEqual(-45)
      expect(slideResistance(1000)).assertEqual(SLIDE_LIMIT)
      expect(slideResistance(-1000)).assertEqual(-SLIDE_LIMIT)
      expect(slideResistance(Number.POSITIVE_INFINITY)).assertEqual(0)
      expect(slideResistance(Number.NaN)).assertEqual(0)
    })
    it('entersFromTravelSideAndExitsOpposite', 0, () => {
      expect(slideExit(1)).assertEqual(-SLIDE_LIMIT)
      expect(slideExit(-1)).assertEqual(SLIDE_LIMIT)
      expect(slideEnter(1)).assertEqual(SLIDE_LIMIT)
      expect(slideEnter(-1)).assertEqual(-SLIDE_LIMIT)
      expect(slideEnter(1)).assertEqual(-slideExit(1))
    })
  })
  describe('Tuning', () => {
    it('clampsBandsGainAndPresets', 0, () => {
      expect(clampBand(7)).assertEqual(6)
      expect(clampBand(-9)).assertEqual(-6)
      expect(clampBand(Number.NaN)).assertEqual(0)
      expect(clampGain(3.3)).assertEqual(3.5)
      expect(clampGain(99)).assertEqual(12)
      expect(clampGain(-99)).assertEqual(-12)
      expect(clampGain(Number.NaN)).assertEqual(0)
      expect(presetBands(0).join(',')).assertEqual('0,0,0,0,0')
      expect(presetBands(1).join(',')).assertEqual('6,4,0,-1,-2')
      expect(presetBands(2).join(',')).assertEqual('-2,0,4,3,1')
      expect(presetBands(3).join(',')).assertEqual('-2,-1,0,3,6')
      expect(presetBands(99).join(',')).assertEqual('0,0,0,0,0')
      const copy = presetBands(0)
      copy[0] = 6
      expect(presetBands(0)[0]).assertEqual(0)
    })
    it('foldsBandsIntoBoundedSystemGain', 0, () => {
      expect(eqTrimDb([0, 0, 0, 0, 0])).assertEqual(0)
      expect(eqTrimDb([6, 4, 0, -1, -2])).assertEqual(1.4)
      expect(eqTrimDb([6, 6, 6, 6, 6])).assertEqual(6)
      expect(eqTrimDb([-6, -6, -6, -6, -6])).assertEqual(-6)
      expect(effectiveGainDb(3, [0, 0, 0, 0, 0])).assertEqual(3)
      expect(effectiveGainDb(3.3, [6, 4, 0, -1, -2])).assertEqual(4.9)
      expect(effectiveGainDb(-12, [-6, -6, -6, -6, -6])).assertEqual(-18)
      expect(effectiveGainDb(99, [9, 9, 9, 9, 9])).assertEqual(18)
    })
    it('roundTripsPersistedTuningAndRejectsGarbage', 0, () => {
      const state = new TuningState()
      state.preset = 4
      state.bands = [6, -3, 0, 2, 5]
      state.gainDb = 2.5
      const raw = serializeTuning(state)
      expect(raw).assertEqual('4;6,-3,0,2,5;2.5')
      const parsed = parseTuning(raw)
      expect(parsed.preset).assertEqual(4)
      expect(parsed.bands.join(',')).assertEqual('6,-3,0,2,5')
      expect(parsed.gainDb).assertEqual(2.5)
      for (const bad of ['garbage', '0;1,2;3', 'x;1,2,3,4,5;0', '0;1,2,3,4,5;foo']) {
        const fallback = parseTuning(bad)
        expect(fallback.preset).assertEqual(0)
        expect(fallback.bands.join(',')).assertEqual('0,0,0,0,0')
        expect(fallback.gainDb).assertEqual(0)
      }
      const clamped = parseTuning('9;9,-9,0,1,2;30')
      expect(clamped.preset).assertEqual(4)
      expect(clamped.bands.join(',')).assertEqual('6,-6,0,1,2')
      expect(clamped.gainDb).assertEqual(12)
      expect(parseTuning('').bands.join(',')).assertEqual('0,0,0,0,0')
    })
    it('formatsSignedDecibelsAndBands', 0, () => {
      expect(signedDb(0)).assertEqual('0 dB')
      expect(signedDb(2.5)).assertEqual('+2.5 dB')
      expect(signedDb(-2.5)).assertEqual('-2.5 dB')
      expect(bandLabel(60)).assertEqual('60 Hz')
      expect(bandLabel(3600)).assertEqual('3.6 kHz')
      expect(bandLabel(14000)).assertEqual('14 kHz')
    })
  })
  describe('TimerInput', () => {
    it('acceptsWholeMinutesWithinOneDay', 0, () => {
      expect(parseTimerMinutes('5')).assertEqual(5)
      expect(parseTimerMinutes(' 12 ')).assertEqual(12)
      expect(parseTimerMinutes('007')).assertEqual(7)
      expect(parseTimerMinutes('1440')).assertEqual(1440)
    })
    it('rejectsEmptyFractionalAndOutOfRange', 0, () => {
      expect(parseTimerMinutes('')).assertEqual(0)
      expect(parseTimerMinutes('0')).assertEqual(0)
      expect(parseTimerMinutes('1441')).assertEqual(0)
      expect(parseTimerMinutes('5.5')).assertEqual(0)
      expect(parseTimerMinutes('-3')).assertEqual(0)
      expect(parseTimerMinutes('+5')).assertEqual(0)
      expect(parseTimerMinutes('1e2')).assertEqual(0)
      expect(parseTimerMinutes('abc')).assertEqual(0)
    })
  })
  describe('Fingerprint', () => {
    it('requiresBothFieldsAndKnownTime', 0, () => {
      expect(sameFile(42, 7, 42, 7)).assertTrue()
      expect(sameFile(42, 8, 42, 7)).assertFalse()
      expect(sameFile(41, 7, 42, 7)).assertFalse()
      expect(sameFile(42, 0, 42, 0)).assertFalse()
    })
  })
  describe('AdaptiveWindows', () => {
    it('immersiveFallback', 0, () => {
      expect(allowGlass(22, false, false)).assertFalse()
      expect(allowGlass(25, false, false)).assertFalse()
      expect(allowGlass(26, false, false)).assertTrue()
      expect(allowGlass(26, true, false)).assertFalse()
      expect(allowGlass(26, false, true)).assertFalse()
    })
    it('immersiveMaterialSupport', 0, () => {
      expect(glassSurfaceEnabled(22, true, false, false)).assertFalse()
      expect(glassSurfaceEnabled(25, true, false, false)).assertFalse()
      expect(glassSurfaceEnabled(26, false, false, false)).assertFalse()
      expect(glassSurfaceEnabled(26, true, true, false)).assertFalse()
      expect(glassSurfaceEnabled(26, true, false, true)).assertFalse()
      expect(glassSurfaceEnabled(26, true, false, false)).assertTrue()
      expect(glassSurfaceEnabled(27, true, false, false)).assertTrue()
    })
    it('artworkBudget', 0, () => {
      expect(coverSide(Layout.SquareMini, 326)).assertEqual(0)
      expect(coverSide(Layout.DualPane, 359)).assertEqual(0)
      expect(coverSide(Layout.WideCompact, 707) < coverSide(Layout.Standard, 707)).assertTrue()
      expect(coverSide(Layout.Desktop, 1600)).assertEqual(440)
    })
    it('avoidAreasOverlap', 0, () => {
      const edges = new Insets()
      edges.merge(120, 0, 0, 0)
      edges.merge(86, 0, 20, 0)
      edges.merge(0, 72, 0, 35)
      expect(edges.top).assertEqual(120)
      expect(edges.bottom).assertEqual(72)
      expect(edges.left).assertEqual(20)
      expect(edges.right).assertEqual(35)
    })
    it('narrowSplitAndShortLandscape', 0, () => {
      expect(layoutFor(280, 720)).assertEqual(Layout.SquareMini)
      expect(layoutFor(510, 300)).assertEqual(Layout.SquareMini)
      expect(layoutFor(590, 620)).assertEqual(Layout.WideCompact)
      expect(layoutFor(640, 720)).assertEqual(Layout.WideCompact)
      expect(layoutFor(640, 360)).assertEqual(Layout.DualPane)
    })
    it('splitWidths', 0, () => {
      for (const w of [620, 660, 711, 740, 899, 939, 1280, 1920]) {
        const mode = layoutFor(w, w === 620 ? 310 : 625)
        const left = libraryWidth(mode, w)
        expect(isSplit(mode)).assertTrue()
        expect(left >= 310 && left <= 620 && w - left >= 310).assertTrue()
      }
    })
    it('foldSequence', 0, () => {
      for (const w of [374, 711, 939, 711, 374]) {
        const mode = layoutFor(w, 760)
        expect(isSplit(mode)).assertEqual(w > 374)
        expect(firstVisible(27, 50)).assertEqual(27)
      }
    })
    it('shortenedPageAnchors', 0, () => {
      expect(firstVisible(49, 5)).assertEqual(4)
      expect(firstVisible(15, 0)).assertEqual(0)
      expect(firstVisible(-1, 10)).assertEqual(0)
    })
    it('bottomChromeClearance', 0, () => {
      expect(bottomChromeClearance(false, false, false, false, false)).assertEqual(138)
      expect(bottomChromeClearance(false, true, false, false, false)).assertEqual(58)
      expect(bottomChromeClearance(true, false, false, false, false)).assertEqual(116)
      expect(bottomChromeClearance(true, true, false, false, false)).assertEqual(54)
      expect(bottomChromeClearance(false, false, true, false, false)).assertEqual(64)
      expect(bottomChromeClearance(true, false, true, false, false)).assertEqual(54)
      expect(bottomChromeClearance(false, false, false, true, false)).assertEqual(74)
      expect(bottomChromeClearance(true, false, false, true, false)).assertEqual(62)
      expect(bottomChromeClearance(false, false, false, false, true)).assertEqual(0)
    })
  })
  describe('Library', () => {
    it('api26PhoneImageCannotConfirmFolders', 0, () => {
      expect(fileOnlyImage(26, 'emulator', 'x86_64')).assertTrue()
      expect(fileOnlyImage(26, 'EMULATOR', 'x86_64,arm64-v8a')).assertTrue()
      expect(fileOnlyImage(26, 'phone', 'arm64-v8a')).assertFalse()
      expect(fileOnlyImage(26, 'phone', 'x86_64')).assertFalse()
      expect(fileOnlyImage(27, 'emulator', 'x86_64')).assertFalse()
    })
    it('fileOnlyThroughApi25', 0, () => {
      for (const version of [22, 23, 24, 25]) {
        expect(allowsFolders(version, true, true)).assertFalse()
      }
    })
    it('folderNeedsBothCapabilities', 0, () => {
      expect(allowsFolders(26, true, true)).assertTrue()
      expect(allowsFolders(27, true, true)).assertTrue()
      expect(allowsFolders(26, true, false)).assertFalse()
      expect(allowsFolders(26, false, true)).assertFalse()
      expect(allowsFolders(26, false, false)).assertFalse()
    })
    it('formats', 0, () => {
      for (const name of ['a.MP3', 'b.fLaC', 'A.AaC', 'x.m4a', '声.WAV']) {
        expect(audioFile(name)).assertTrue()
      }
      expect(audioFile('a.mp3.txt')).assertFalse()
      expect(audioFile('mp3')).assertFalse()
    })
    it('filename', 0, () => {
      expect(filename('file://docs/test/A%20B%23.wav')).assertEqual('A B#.wav')
      expect(filename('file://docs/%GG.mp3')).assertEqual('%GG.mp3')
    })
    it('resumeBounds', 0, () => {
      expect(resumeAt(-1, 8000)).assertEqual(0)
      expect(resumeAt(2345, 8000)).assertEqual(2345)
      expect(resumeAt(7100, 8000)).assertEqual(0)
      expect(resumeAt(10000, 8000)).assertEqual(0)
    })
  })
  describe('PhaseZero', () => {
    it('standard', 0, () => {
      expect(layoutFor(374, 827)).assertEqual(Layout.Standard)
      expect(layoutFor(359, 740)).assertEqual(Layout.Standard)
    })
    it('wide', 0, () => {
      expect(layoutFor(440, 744)).assertEqual(Layout.WideCompact)
      expect(layoutFor(440, 707)).assertEqual(Layout.WideCompact)
    })
    it('square', 0, () => {
      expect(layoutFor(326, 326)).assertEqual(Layout.SquareMini)
    })
    it('twoColumns', 0, () => {
      expect(layoutFor(711, 798)).assertEqual(Layout.DualPane)
      expect(layoutFor(740, 359)).assertEqual(Layout.DualPane)
    })
    it('desktop', 0, () => {
      expect(layoutFor(939, 664)).assertEqual(Layout.Desktop)
    })
    it('time', 0, () => {
      expect(clockText(-1)).assertEqual('0:00')
      expect(clockText(59999)).assertEqual('0:59')
      expect(clockText(60000)).assertEqual('1:00')
      expect(clockText(3661000)).assertEqual('61:01')
    })
  })
}
