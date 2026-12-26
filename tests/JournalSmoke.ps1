# Fresh Chinese or English viewport fixture only. All taps resolve live, bundle-scoped UI nodes.
param([string]$Target='127.0.0.1:5555',[string]$Hdc='hdc',[ValidatePattern('^[a-z0-9]+$')][string]$Suffix='journalten')
. "$PSScriptRoot/ViewportSmoke.ps1" -Target $Target -Hdc $Hdc -Suffix $Suffix -Inspect
if ((Get-ProbeNode cycle).text -ne '374 x 827' -or 'Sample 01' -notin $nodes.text) { throw 'Fresh probe required' }
Press-Probe navLibrary
Press-Probe song-1
if ((Get-ProbeNode title).text -ne 'Sample 01') { throw 'Unexpected fixture' }
Press-Probe markMoment
Press-Probe next
if ((Get-ProbeNode title).text -ne 'Sample 02') { throw 'Unexpected second track' }
Press-Probe markMoment
$null = Get-ProbeNode momentWrite
Press-Probe markMoment
Press-Probe momentUndo
Press-Probe more
Press-Probe moreJournal
$null = Get-ProbeNode moment-2
if ('moment-3' -in $nodes.id -or 'moment-1' -in $nodes.id -or 'journalColorFilter' -in $nodes.id -or 'journalUndo' -in $nodes.id) { throw 'Scope leaked' }
Press-Probe journalClose
Press-Probe playerBack
Press-Probe navJournal
$null = Get-ProbeNode journalColorFilter
Press-Probe journalMore
Press-Probe journalMulti
Press-Probe journalSelectAll
Press-Probe journalBatchAdd
Press-Probe journalMore
Press-Probe journalCreate
Press-Probe bookName
Invoke-ProbeShell uitest uiInput text JournalBook | Out-Null
Read-Probe
Invoke-ProbeShell uitest uiInput keyEvent Back | Out-Null
Read-Probe
Press-Probe saveBook
Press-Probe notebook-1
Press-Probe journalBooks
Press-Probe notebook-1
$null = Get-ProbeNode moment-2
Press-Probe moment-1
Press-Probe miniPlayer
if ((Get-ProbeNode title).text -ne 'Sample 01') { throw 'Cross-track playback failed' }
Press-Probe toggle
Press-Probe playerBack
foreach ($mode in @(1,1,2,3,4,3,0,2,0,1,3,3,4)) {
  Press-Probe cycle
  $null = Get-ProbeNode "workspace-$mode"
  $label = (Get-ProbeNode cycle).text
  $null = Get-ProbeNode journalWorkspace
  Write-Output "$label mode=$mode"
}
Press-Probe miniPlayer
$x1,$y1,$x2,$y2 = Get-ProbeRect markMoment
Invoke-ProbeShell uitest uiInput longClick ([int](($x1+$x2)/2)) ([int](($y1+$y2)/2)) | Out-Null
Read-Probe
Press-Probe momentNote
Invoke-ProbeShell uitest uiInput text JournalTest | Out-Null
Read-Probe
if ((Get-ProbeNode momentNote).text -ne 'JournalTest') { throw 'Input failed' }
Invoke-ProbeShell uitest uiInput keyEvent Back | Out-Null
Read-Probe
Press-Probe journalClose
Press-Probe next
if ((Get-ProbeNode title).text -ne 'Sample 02') { throw 'Switch failed' }
Press-Probe playerBack
Press-Probe cycle
Press-Probe journalMoments
$null = Get-ProbeNode journalColorFilter
if ('resumeMoment' -in $nodes.id -or 'JournalTest' -in $nodes.text) { throw 'Unsaved edit retained' }
Press-Probe miniPlayer
Press-Probe markMoment
Press-Probe momentWrite
Press-Probe momentColor
Press-Probe momentColor-2
Press-Probe momentMood-1
Press-Probe momentSave
Press-Probe more
Press-Probe moreJournal
# ID 3 was undone. Closing the long-press editor did not insert a moment.
Press-Probe editMoment-4
if ((Get-ProbeNode momentMood-1).selected -ne 'true') { throw 'Missing mood' }
Press-Probe momentColor
if ((Get-ProbeNode momentColor-2).selected -ne 'true') { throw 'Missing color' }
Press-Probe momentColor-none
Press-Probe momentSave
Press-Probe editMoment-4
if ((Get-ProbeNode momentMood-1).selected -ne 'true') { throw 'Independent clearing failed' }
Press-Probe momentColor
if ((Get-ProbeNode momentColor-2).selected -eq 'true') { throw 'Color not cleared' }
Write-Output 'PASS moments, multi-select, notebooks, playback, viewports, discard, undo and annotations'
