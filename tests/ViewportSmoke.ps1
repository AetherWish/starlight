# Start the viewport probe at 374 x 827 on a local emulator before running.
param([string]$Target='127.0.0.1:5555', [string]$Hdc='hdc', [switch]$Maintenance,[switch]$JournalBackup,[switch]$SongActions,[switch]$Inspect, [ValidatePattern('^[a-z0-9]*$')][string]$Suffix='')
$ErrorActionPreference = 'Stop'
if ($Target -notmatch '^127\.0\.0\.1:\d+$') { throw 'Local emulator required' }
$bundle = 'com.aetherwish.starlight.viewportprobe' + $Suffix
function Invoke-ProbeShell {
  & $Hdc -t $Target shell @args
  if ($LASTEXITCODE) { throw 'HDC failed' }
}
function Find-ProbeNodes($node) {
  $a = $node.attributes
  if ($a.id -or $a.text) { $a }
  foreach ($child in $node.children) { Find-ProbeNodes $child }
}
function Read-Probe {
  Start-Sleep -Milliseconds 550
  $path = '/data/local/tmp/starlight-viewport.json'
  Invoke-ProbeShell uitest dumpLayout -b $bundle -p $path | Out-Null
  $script:probeTree = Invoke-ProbeShell cat $path | ConvertFrom-Json
  $script:nodes = @(Find-ProbeNodes $script:probeTree)
}
function Get-ProbeNode([string]$key) {
  $items = @($script:nodes | Where-Object id -eq $key)
  for ($retry = 0; $retry -lt 3 -and $items.Count -eq 0; $retry++) {
    Read-Probe
    $items = @($script:nodes | Where-Object id -eq $key)
  }
  if ($items.Count -ne 1) { throw "Expected one $key" }
  return $items[0]
}
function Get-ProbeRect([string]$key) {
  if ((Get-ProbeNode $key).bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') { throw "Missing bounds for $key" }
  return @([int]$Matches[1],[int]$Matches[2],[int]$Matches[3],[int]$Matches[4])
}
function Press-Probe([string]$key) {
  if ($key -like 'nav*' -and $key -notin $script:nodes.id -and 'expandNav' -in $script:nodes.id) {
    Press-Probe expandNav
  }
  $x1,$y1,$x2,$y2 = Get-ProbeRect $key
  Invoke-ProbeShell uitest uiInput click ([int](($x1+$x2)/2)) ([int](($y1+$y2)/2)) | Out-Null
  Read-Probe
}
function Open-Maintenance {
  Press-Probe navSettings
  $x1,$y1,$x2,$y2 = Get-ProbeRect settingsScroll
  $x = [int](($x1+$x2)/2)
  # Full-height lists extend behind the floating player and navigation.
  $startY = [int]($y1 + ($y2-$y1)*0.7)
  for ($i=0; $i -lt 6 -and 'backupStatus' -notin $script:nodes.id; $i++) {
    Invoke-ProbeShell uitest uiInput swipe $x $startY $x ($y1+100) 1500 | Out-Null
    Read-Probe
  }
  $null = Get-ProbeNode backupStatus
}
function First-Song {
  return ($script:nodes | Where-Object id -match '^song-\d+$' | Select-Object -First 1).id
}
Read-Probe
if ($Inspect) { return }
if ((Get-ProbeNode cycle).text -ne '374 x 827') { throw 'Restart probe first' }
Press-Probe navLibrary
if ($SongActions) {
  if ('Sample 01' -notin $nodes.text -or 'actions-1' -in $nodes.id) { throw 'Unexpected song row' }
  Press-Probe sort
  Press-Probe multiTracks
  Press-Probe song-4
  Press-Probe song-2
  Press-Probe selectionActions
  foreach ($key in @('managerPlay','append','playNext','managerAddPlaylist','removeFromLibrary')) {
    $null = Get-ProbeNode $key
  }
  if ('managerFav' -in $nodes.id -or 'managerEdit' -in $nodes.id) { throw 'Single action in selection mode' }
  Press-Probe managerPlay
  if ((Get-ProbeNode title).text -ne 'Sample 02') { throw 'Wrong selection order' }
  Press-Probe playerBack
  Press-Probe miniQueue
  if (@($nodes.id -like 'queue-row-*').Count -ne 2) { throw 'Wrong queue size' }
  Press-Probe queueClose
  Press-Probe artists
  Press-Probe group-0
  Press-Probe sort
  Press-Probe multiTracks
  Press-Probe song-5
  Press-Probe song-3
  Press-Probe selectionActions
  Press-Probe playNext
  Press-Probe miniQueue
  if (@($nodes.id -like 'queue-row-*').Count -ne 4) { throw 'Wrong next block size' }
  Press-Probe queueClose
  Press-Probe groupBack
  Press-Probe albums
  Press-Probe group-0
  Press-Probe sort
  Press-Probe multiTracks
  Press-Probe song-1
  Press-Probe song-2
  Press-Probe selectionActions
  Press-Probe append
  Press-Probe miniQueue
  if (@($nodes.id -like 'queue-row-*').Count -ne 6) { throw 'Wrong appended queue size' }
  Write-Output 'PASS multi-select, selected playback, artist next and album append'
  return
}
if ($Maintenance) {
  # Use a fresh, Chinese-language fixture bundle. This test never opens the system picker.
  if ('Sample 01' -notin $script:nodes.text) { throw 'Missing synthetic track' }
  $x1,$y1,$x2,$y2 = Get-ProbeRect song-1
  Invoke-ProbeShell uitest uiInput longClick ([int](($x1+$x2)/2)) ([int](($y1+$y2)/2)) | Out-Null
  Read-Probe
  Press-Probe managerEdit
  Press-Probe tag_artist
  Invoke-ProbeShell uitest uiInput text PhaseFour | Out-Null
  Read-Probe
  if ((Get-ProbeNode tag_artist).text -notlike '*PhaseFour*') { throw 'Edit input failed' }
  Invoke-ProbeShell uitest uiInput keyEvent Back | Out-Null
  Read-Probe
  if ('saveTags' -notin $script:nodes.id) {
    $x1,$y1,$x2,$y2 = Get-ProbeRect tag_artist
    $top = (Get-ProbeRect closeManager)[1]
    Invoke-ProbeShell uitest uiInput swipe $x1 $y1 $x1 $top 1300 | Out-Null
    Read-Probe
  }
  Press-Probe saveTags
  foreach ($expected in @('0,1,47,0','0,0,48,0')) {
    Open-Maintenance
    Press-Probe rescan
    for ($i=0; $i -lt 10 -and 'scanResult' -notin $script:nodes.id; $i++) { Read-Probe }
    $result = (Get-ProbeNode scanResult).text
    if (([regex]::Matches($result,'\d+').Value -join ',') -ne $expected) { throw 'Incorrect scan totals' }
    Press-Probe navLibrary
    if (!($script:nodes.text -like '*PhaseFour*')) { throw 'Edited tags lost' }
    Write-Output $result
  }
  if ($JournalBackup) {
    Press-Probe song-1
    if ((Get-ProbeNode title).text -ne 'Sample 01') { throw 'Unexpected fixture' }
    Press-Probe markMoment
    Press-Probe more
    Press-Probe moreJournal
    $null = Get-ProbeNode moment-1
    Press-Probe journalClose
    Press-Probe playerBack
  }
  Press-Probe like-1
  Open-Maintenance
  Press-Probe backupLibrary
  if ((Get-ProbeNode backupStatus).text -notlike '备份文件已生成*') { throw 'Backup failed' }
  Press-Probe navLibrary
  Press-Probe like-1
  if ($JournalBackup) {
    Press-Probe navJournal
    Press-Probe momentMenu-1
    $delete = @($nodes | Where-Object { $_.text -eq '删除时刻' -and $_.type -eq 'Text' })
    if ($delete.Count -ne 1) { throw 'Ambiguous test moment action' }
    $delete[0].id = 'deleteTestMoment'
    Press-Probe deleteTestMoment
    if (!($nodes.text -like '删除选中的 1 个时刻*')) { throw 'Wrong deletion count' }
    $confirmDelete = @($nodes | Where-Object { $_.text -eq '删除时刻' -and $_.type -eq 'Text' })
    if ($confirmDelete.Count -ne 1) { throw 'Ambiguous test moment confirmation' }
    $confirmDelete[0].id = 'confirmTestMoment'
    Press-Probe confirmTestMoment
    if ('moment-1' -in $nodes.id) { throw 'Moment not removed' }
  }
  Press-Probe navPlaylists
  Press-Probe scope--1
  if ('song-1' -in $script:nodes.id) { throw 'Favorite was not removed' }
  Press-Probe collectionBack
  Open-Maintenance
  Press-Probe restoreLibrary
  # With large text the dialog actions can stack. Require both labels in
  # the same action container, excluding the dialog title and settings row.
  function Find-RestoreActions($node) {
    $labels = @(Find-ProbeNodes $node)
    if ('取消' -notin $labels.text -or '导入并恢复曲库' -notin $labels.text) { return }
    $nested = @($node.children | ForEach-Object { Find-RestoreActions $_ })
    if ($nested.Count) { return $nested }
    $labels | Where-Object text -eq '导入并恢复曲库'
  }
  $confirm = @(Find-RestoreActions $script:probeTree)
  if ($confirm.Count -ne 1) { throw 'Ambiguous restore confirmation' }
  $confirm[0].id = 'probe-confirm'
  Press-Probe probe-confirm
  if ((Get-ProbeNode backupStatus).text -notlike '曲库已恢复*') { throw 'Restore failed' }
  Press-Probe navLibrary
  Press-Probe navPlaylists
  Press-Probe scope--1
  $null = Get-ProbeNode song-1
  if (!($script:nodes.text -like '*PhaseFour*')) { throw 'Restored metadata mismatch' }
  if ($JournalBackup) {
    Press-Probe song-1
    Press-Probe more
    Press-Probe moreJournal
    $null = Get-ProbeNode moment-1
    Write-Output 'PASS restored journal moment'
  }
  Write-Output 'PASS metadata, incremental scan, backup and favorite recovery'
  return
}
foreach ($tab in @('artists','albums')) {
  Press-Probe $tab
  Press-Probe group-0
  # Maintenance changes the first track's artist. Sample 02 stays in the Probe group.
  if ($tab -eq 'artists') {
    $null = Get-ProbeNode song-2
  } else {
    $null = Get-ProbeNode song-1
  }
  Press-Probe groupBack
  $null = Get-ProbeNode group-0
  if ($tab -eq 'albums') {
    Press-Probe group-0
    $before = (Get-ProbeNode albumHero).bounds
    $left,$top,$right,$bottom = Get-ProbeRect contentArea
    # 24 vp inside the 374 vp fixture, outside the OS edge and inside the former app gesture.
    $x = [int]($left + ($right-$left)*24/374)
    $y = [int](($top+$bottom)/2)
    Invoke-ProbeShell uitest uiInput swipe $x $y ([int](($left+$right)/2)) $y 1200 | Out-Null
    Read-Probe
    if ((Get-ProbeNode albumHero).bounds -ne $before) { throw 'Album moved during an in-app swipe' }
    Invoke-ProbeShell uitest uiInput keyEvent Back | Out-Null
    Read-Probe
    $null = Get-ProbeNode group-0
    Write-Output 'PASS album header back, inner swipe and system back'
  }
}
Press-Probe scope-0
Press-Probe navPlaylists
Press-Probe playlistMore
Press-Probe newList
$null = Get-ProbeNode playlistName
$null = Get-ProbeNode playlistDesc
Press-Probe cancelForm
Press-Probe navLibrary
Press-Probe song-1
Start-Sleep -Seconds 1
Read-Probe
if ((Get-ProbeNode title).text -ne 'Sample 01') { throw 'Fixture playback failed' }
$start = (Get-ProbeNode elapsed).text
$null = Get-ProbeNode embeddedArtwork
Press-Probe playerBack
$x1,$y1,$x2,$y2 = Get-ProbeRect songs
$x = [int]($x1+($x2-$x1)*0.3)
$startY = [int]($y1 + ($y2-$y1)*0.65)
Invoke-ProbeShell uitest uiInput swipe $x $startY $x ($y1+70) 1200 | Out-Null
Start-Sleep -Milliseconds 750
Read-Probe
if (!(First-Song) -or (First-Song) -eq 'song-1') { throw 'Fixture scroll failed' }
if ('expandNav' -in $script:nodes.id) { Press-Probe expandNav }
$null = Get-ProbeNode navLibrary
$null = Get-ProbeNode locatePlaying
$anchor = First-Song
foreach ($mode in @(1,1,2,3,4,3,0)) {
  Press-Probe cycle
  $null = Get-ProbeNode "workspace-$mode"
  $null = Get-ProbeNode libraryPane
  # Index.dual() keeps the side player only in portrait split layouts.
  if ((Get-ProbeNode cycle).text -eq '711 x 798') {
    $null = Get-ProbeNode playerPane
  } else {
    $null = Get-ProbeNode miniPlayer
  }
  if ((First-Song) -ne $anchor) { throw "List moved from $anchor to $(First-Song)" }
  Write-Output "$((Get-ProbeNode cycle).text) mode=$mode first=$(First-Song)"
}
Press-Probe miniPlayer
$end = (Get-ProbeNode elapsed).text
if ((Get-ProbeNode title).text -ne 'Sample 01' -or $start -eq $end) { throw 'Playback interrupted' }
Press-Probe toggle
Write-Output "PASS Sample 01 $start -> $end"
Press-Probe playerBack-queue
$null = Get-ProbeNode queueClose
Press-Probe queueClose
Press-Probe playerBack
