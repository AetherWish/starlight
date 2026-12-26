# Build an isolated ArkUI viewport probe. No device install or production data access.
param([switch]$DarkLarge, [switch]$EnglishLight, [ValidateSet('1.3','1.5','2')][string]$FontScale='1.3', [switch]$Features, [switch]$SessionProbe, [switch]$ImportProbe, [switch]$Playlists, [switch]$SongGroups, [switch]$QueueDrag, [ValidatePattern('^[a-z0-9]*$')][string]$Suffix='')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$dir = Join-Path $root 'entry/build/viewport-probe'
New-Item -ItemType Directory -Force "$dir/entry" | Out-Null
foreach ($item in @('AppScope','hvigor','hvigorfile.ts','oh-package.json5','oh-package-lock.json5','entry/src','entry/build-profile.json5','entry/hvigorfile.ts','entry/oh-package.json5')) {
  $dest = Split-Path (Join-Path $dir $item) -Parent
  Copy-Item -LiteralPath (Join-Path $root $item) -Destination $dest -Recurse -Force
}
# The emulator fixture has its own bundle name. Never copy personal signing credentials.
$profile = Get-Content -LiteralPath 'build-profile.json5' -Raw | ConvertFrom-Json
$profile.app | Add-Member -NotePropertyName signingConfigs -NotePropertyValue @() -Force
foreach ($product in $profile.app.products) {
  $product.PSObject.Properties.Remove('signingConfig')
}
$profile | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $dir 'build-profile.json5')
Push-Location $dir
try {
  $app = 'AppScope/app.json5'
  (Get-Content $app -Raw).Replace('com.aetherwish.starlight',('com.aetherwish.starlight.viewportprobe' + $Suffix)) | Set-Content $app
  $src = 'entry/src/main/ets'
  # Keep backups inside this fixture. Exercise the real database export and
  # staged restore without opening system share targets or personal files.
  $local = "$src/music_library/LocalFile.ets"
  $source = Get-Content $local -Raw
  $start = $source.IndexOf('  async shareBackup(')
  $end = $source.IndexOf('  private async shareFile(')
  if ($start -lt 0 -or $end -le $start) { throw 'Missing backup adapter' }
  $adapter = @'
  private fixtureBackup: string = ''
  async shareBackup(path: string): Promise<void> {
    this.fixtureBackup = path
  }
  async pickBackup(): Promise<string> {
    return this.fixtureBackup
  }

'@
  ($source.Substring(0, $start) + $adapter + $source.Substring($end)) | Set-Content $local
  # The maintenance fixture has no document grants. Accept only the 48
  # generated sandbox tracks in this isolated copy, never arbitrary paths.
  $store = "$src/database/Store.ets"
  $check = @'
        "WHERE uri NOT IN (WITH RECURSIVE fixture(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM fixture WHERE i<48) " +
        "SELECT ? || '/probe' || i || '.mp3' FROM fixture) LIMIT 1", [this.context.filesDir])
'@
  $storeCode = Get-Content $store -Raw
  $guard = '        "WHERE uri NOT LIKE ''file://docs/%'' AND uri NOT LIKE ''file://media/%'' LIMIT 1")'
  if (!$storeCode.Contains($guard)) { throw 'Missing snapshot location check' }
  $storeCode.Replace($guard, $check) | Set-Content $store
  if ($DarkLarge -or $EnglishLight) {
    $ability = "$src/application/EntryAbility.ets"
    $config = @'
  onCreate(): void {
    const application = this.context.getApplicationContext()
    application.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK)
    try { application.setFontSizeScale(1.3) } catch { throw new Error('Font scale unavailable') }
'@
    if ($EnglishLight) {
      $config = $config.Replace('COLOR_MODE_DARK','COLOR_MODE_LIGHT').Replace('    try { application.setFontSizeScale', "    application.setLanguage('en-US')`n    try { application.setFontSizeScale")
    }
    $config = $config.Replace('setFontSizeScale(1.3)', "setFontSizeScale($FontScale)")
    (Get-Content $ability -Raw).Replace('import { UIAbility }','import { UIAbility, ConfigurationConstant }').Replace('  onCreate(): void {',$config) | Set-Content $ability
  }
  $page = "$src/pages/Index.ets"
  $code = (Get-Content $page -Raw).Replace('@Entry','').Replace("@StorageProp('windowInsets')", 'private')
  $code = $code.Replace('struct Index {','struct ContentPane {')
  # Moving @Entry to the viewport wrapper must preserve the app's Back callback.
  $code = $code.Replace('  aboutToAppear(): void {', "  aboutToAppear(): void {`n    probeBack = () => this.onBackPress()")
  $code = $code.Replace('  aboutToDisappear(): void {', "  aboutToDisappear(): void {`n    probeBack = () => false")
  $code + @'

let probeBack: () => boolean = () => false

@Entry
@Component
struct Index {
  onBackPress(): boolean { return probeBack() }
  @State step: number = 0
  @State available: number = 340
  @State usableHeight: number = 700
  private widths: number[] = [374,440,440,326,711,939,740,374,280,360,480,720,800,1200]
  private heights: number[] = [827,744,707,326,798,664,359,827,280,800,800,780,360,800]

  private ratio(): number {
    return Math.min(1, this.available / this.widths[this.step], this.usableHeight / this.heights[this.step])
  }

  build() {
    Column() {
      Button(this.widths[this.step] + ' x ' + this.heights[this.step]).id('cycle')
        .onClick(() => { this.step = (this.step + 1) % this.widths.length })
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
          ContentPane()
        }.width(this.widths[this.step]).height(this.heights[this.step])
          .scale({ x: this.ratio(), y: this.ratio(), centerX: 0, centerY: 0 })
      }.width('100%').layoutWeight(1).onAreaChange((_old: Area, area: Area) => {
        this.available = Number(area.width)
        this.usableHeight = Number(area.height)
      })
    }.padding({ top: 48, bottom: 32 }).height('100%').width('100%')
  }
}
'@ | Set-Content $page
  if ($SessionProbe) {
    # Only the session owned by this synthetic test bundle is addressed.
    $sessionFile = "$src/media_session/SystemPlayback.ets"
    $check = @'
      setTimeout(async () => {
        try {
          if (!s || this.session !== s || this.asset !== '1') { return }
          const controller = await s.getController()
          const meta = await controller.getAVMetadata()
          if (meta.assetId !== '1') { throw new Error('fixture mismatch') }
          await controller.sendControlCommand({ command: 'setLoopMode', parameter: avSession.LoopMode.LOOP_MODE_SINGLE })
          await controller.sendControlCommand({ command: 'toggleFavorite', parameter: meta.assetId })
          setTimeout(async () => {
            try {
              const state = await controller.getAVPlaybackState()
              const ok = state.isFavorite && state.loopMode === avSession.LoopMode.LOOP_MODE_SINGLE
              AppStorage.setOrCreate('sessionResult', ok ? 'SYNC PASS' : 'SYNC FAIL')
            } catch { AppStorage.setOrCreate('sessionResult', 'READ FAIL') }
          }, 1800)
        } catch { AppStorage.setOrCreate('sessionResult', 'COMMAND FAIL') }
      }, 1600)
'@
    (Get-Content $sessionFile -Raw).Replace('      this.session = s', "      this.session = s`n$check") | Set-Content $sessionFile
    (Get-Content $page -Raw).Replace('  @State step:', "  @StorageProp('sessionResult') sessionResult: string = 'WAIT'`n  @State step:").Replace('      Button(this.widths', "      Text(this.sessionResult).id('sessionResult')`n      Button(this.widths") | Set-Content $page
  }
  $services = "$src/application/Services.ets"
  $seed = @'
    this.db.run<void>(async db => {
      const dir = context.filesDir
      const sample = context.resourceManager.getRawFileContentSync('probe.mp3')
      for (let i = 1; i <= 48; i++) {
        const path = dir + '/probe' + i + '.mp3'
        const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY)
        try {
          fileIo.writeSync(file.fd, sample.buffer)
        } finally {
          fileIo.closeSync(file)
        }
        const stat = fileIo.statSync(path)
        await db.executeSql("INSERT OR IGNORE INTO sources(id,root_uri,persistent) VALUES(?,?,0)", [i, path])
        await db.executeSql("INSERT OR IGNORE INTO tracks(id,source_id,uri,title,title_key,artist,duration_ms,size,mtime) VALUES(?,?,?,?,?,'Probe',120000,?,?)",
          [i, i, path, 'Sample ' + String(i).padStart(2, '0'), 'sample' + String(i).padStart(2, '0'), stat.size, i === 1 ? 0 : stat.mtime])
      }
    })
'@
  if ($Features) {
    $seed = $seed.Replace("`r",'').Replace('i <= 48','i <= 64').Replace("const path = dir + '/probe' + i + '.mp3'", @'
const ext = i === 1 ? '.flac' : (i === 2 ? '.ogg' : (i === 3 ? '.opus' : (i === 4 ? '.m4b' : (i === 5 ? '.amr' : '.mp3'))))
        const path = dir + '/probe' + i + ext
        const bytes = i <= 5 ? context.resourceManager.getRawFileContentSync('probe' + ext) : sample
'@).Replace('file.fd, sample.buffer','file.fd, bytes.buffer').Replace("      }`n    })", @'
      }
      await db.executeSql("INSERT OR IGNORE INTO playlists(id,name) VALUES(1,'Orbit')")
      await db.executeSql("INSERT OR IGNORE INTO playlist_tracks(playlist_id,track_id,position) SELECT 1,id,id FROM tracks")
      await db.executeSql("INSERT OR IGNORE INTO lyric_files(audio,content,offset_ms) SELECT uri,?,0 FROM tracks WHERE id=1",
        ['<tt><body><p begin="0s"><span begin="0s">Morning </span><span begin="5s">light</span></p><p begin="10s">Across the sky</p></body></tt>'])
    })
'@)
  }
  if ($QueueDrag) {
    $seed = $seed.Replace('    })', @'
      await db.executeSql("INSERT OR IGNORE INTO albums(id,title,album_artist) VALUES(1,'Probe Album','Probe')")
      await db.executeSql("UPDATE tracks SET album_id=1,track_no=id,album_key='probealbum'")
      await db.executeSql("INSERT OR IGNORE INTO playlists(id,name) VALUES(1,'Probe List')")
      await db.executeSql("INSERT OR IGNORE INTO playlist_tracks(playlist_id,track_id,position) SELECT 1,id,id FROM tracks")
    })
'@)
  }
  if ($SongGroups) {
    $seed = $seed.Replace('i <= 48','i <= 64').Replace("'Probe',120000", "'Probe Long Artist Name for Marquee Testing 0123456789 ABCDEFGHIJKLMNOPQRSTUVWXYZ',120000")
  }
  if ($Playlists) {
    # Replace only the picker in this synthetic package. No album access.
    $cover = "$src/feature_playlist/PlaylistCover.ets"
    $code = Get-Content $cover -Raw
    $begin = $code.IndexOf('    const result = await new photoAccessHelper.PhotoViewPicker()')
    $end = $code.IndexOf('    const file = await fileIo.open(result.photoUris')
    if ($begin -lt 0 -or $end -lt $begin) { throw 'Missing cover picker' }
    ($code.Substring(0,$begin) + $code.Substring($end).Replace('result.photoUris[0]',"AppStorage.get<string>('probePhoto')!")) | Set-Content $cover
    New-Item -ItemType Directory -Force entry/src/main/resources/rawfile | Out-Null
    ffmpeg -y -loglevel error -f lavfi -i 'testsrc=size=960x640:rate=1' -frames:v 1 entry/src/main/resources/rawfile/crop.png
    if ($LASTEXITCODE) { throw 'Cannot generate fixture' }
    $seed = $seed.Replace('    })', @'
      const photoPath = dir + '/crop.png'
      const photo = fileIo.openSync(photoPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY)
      try {
        fileIo.writeSync(photo.fd, context.resourceManager.getRawFileContentSync('crop.png').buffer)
      } finally {
        fileIo.closeSync(photo)
      }
      AppStorage.setOrCreate('probePhoto', photoPath)
      await db.executeSql("INSERT OR IGNORE INTO playlists(id,name) VALUES(1,'Orbit'),(2,'Sky'),(3,'Moon')")
      await db.executeSql("INSERT OR IGNORE INTO playlist_tracks(playlist_id,track_id,position) SELECT 3,id,id FROM tracks")
      await db.executeSql("UPDATE tracks SET favorite=1 WHERE id<=3")
    })
'@)
  }
  if ($ImportProbe) {
    # Keep the production reader, importer, repository and UI. Replace only the picker
    # in the probe copy. 17 files exercise a full batch and the trailing commit.
    $local = "$src/music_library/LocalFile.ets"
    $pick = @'
  async pick(folder: boolean): Promise<string[]> {
    if (folder) { return [] }
    const sample = this.context.resourceManager.getRawFileContentSync('probe.mp3')
    const files: string[] = []
    for (let i = 1; i <= 17; i++) {
      const path = this.context.filesDir + '/ImportSample' + String(i).padStart(2, '0') + '.mp3'
      const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY)
      try {
        fileIo.writeSync(file.fd, sample.buffer)
      } finally {
        fileIo.closeSync(file)
      }
      files.push(path)
    }
    return files
  }
'@
    $code = Get-Content $local -Raw
    $start = $code.IndexOf('  async pick(folder:')
    $end = $code.IndexOf('  async activate(', $start)
    if ($start -lt 0 -or $end -le $start) { throw 'Picker fixture injection failed' }
    ($code.Substring(0, $start) + $pick + "`n" + $code.Substring($end)) | Set-Content $local
  } else {
    ("import { fileIo } from '@kit.CoreFileKit'`n" + (Get-Content $services -Raw).Replace('    const repo =', $seed + "`n    const repo =")) | Set-Content $services
  }
  New-Item -ItemType Directory -Force entry/src/main/resources/rawfile | Out-Null
  if (!$QueueDrag -or !(Test-Path entry/src/main/resources/rawfile/probe.mp3)) {
    ffmpeg -y -loglevel error -f lavfi -i anullsrc=r=22050:cl=mono -f lavfi -i 'color=c=0x9043ee:s=448x448:d=0.04' -map 0:a -map 1:v -t 120 -c:a libmp3lame -b:a 32k -c:v mjpeg -disposition:v attached_pic -id3v2_version 3 entry/src/main/resources/rawfile/probe.mp3
    if ($LASTEXITCODE) { throw 'Audio generation failed' }
  }
  if ($Features) {
    Push-Location entry/src/main/resources/rawfile
    try {
      ffmpeg -y -loglevel error -f lavfi -i anullsrc=r=96000:cl=stereo -f lavfi -i 'color=c=0x137D64:s=640x320:d=0.04' -map 0:a -map 1:v -t 24 -c:a flac -sample_fmt s32 -bits_per_raw_sample 24 -metadata REPLAYGAIN_TRACK_GAIN="-6.25 dB" -metadata REPLAYGAIN_ALBUM_GAIN="-4.80 dB" -c:v mjpeg -disposition:v attached_pic probe.flac
      if ($LASTEXITCODE) { throw 'FLAC failed' }
      ffmpeg -y -loglevel error -f lavfi -i anullsrc=r=48000:cl=mono -t 12 -c:a libvorbis probe.ogg -t 12 -c:a libopus probe.opus -t 12 -c:a aac -f mp4 probe.m4b -t 12 -ar 8000 -c:a libopencore_amrnb probe.amr
      if ($LASTEXITCODE) { throw 'Format fixtures failed' }
    } finally { Pop-Location }
  }
  ohpm install
  if ($LASTEXITCODE) { throw 'Install failed' }
  hvigorw --mode module -p module=entry@default -p product=default assembleHap --no-daemon *> probe.log
  if ($LASTEXITCODE) {
    Select-String -Path probe.log -Pattern 'Error Message:|hvigor ERROR' | Select-Object -First 8
    throw 'Probe build failed'
  }
  Get-Content probe.log -Tail 4
} finally {
  Pop-Location
}
