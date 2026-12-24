# Run with the isolated -QueueDrag build at the initial viewport.
param([Parameter(Mandatory)][ValidatePattern('^[a-z0-9]+$')][string]$Suffix,
  [string]$Target='127.0.0.1:5555', [string]$Hdc='hdc')
. "$PSScriptRoot/ViewportSmoke.ps1" -Suffix $Suffix -Target $Target -Hdc $Hdc -Inspect
function Move-ProbeRow([int]$from,[int]$to,[int]$speed) {
  $a=Get-ProbeRect "queue-row-$from"
  $b=Get-ProbeRect "queue-row-$to"
  $x=[int](($a[0]+$a[2])/2)
  Invoke-ProbeShell uitest uiInput drag $x ([int](($a[1]+$a[3])/2)) $x ([int](($b[1]+$b[3])/2)) $speed | Out-Null
  Read-Probe
}

function Get-QueueOrder {
  $matchRows=$false
  $order=foreach($n in $script:nodes){
    if ($n.id -like 'queue-row-*') {$matchRows=$true}
    if ($matchRows -and $n.text -match '^Sample (\d+)$') { [int]$Matches[1] }
  }
  ($order | Select-Object -First 4) -join ','
}

function Get-QueueIdentities {
  $result = @{}
  $row = $null
  foreach ($node in $script:nodes) {
    if ($node.id -like 'queue-row-*') { $row = $node }
    if ($row -and $node.text -match '^Sample (\d+)$') {
      $result[$node.text] = $row.hashcode
      $row = $null
    }
  }
  return $result
}
if ((Get-ProbeNode cycle).text -ne '374 x 827') { throw 'Wrong viewport' }
Press-Probe navLibrary
Press-Probe scope-0
if ('Sample 01' -notin $nodes.text) { throw 'Expected synthetic fixture' }
Press-Probe song-1
Press-Probe playerBack
Press-Probe miniQueue
$initial = Get-QueueOrder
$before = Get-QueueIdentities
if ($initial -ne '1,2,3,4') { throw 'Unexpected starting queue' }
# The emulator sometimes consumes the first long press without a drop.
# Only retry an unchanged list, using fresh layout bounds each time.
foreach ($speed in @(700,420,900)) {
  Move-ProbeRow 1 4 $speed
  $moved = Get-QueueOrder
  if ($moved -ne $initial) { break }
}
if ($moved -eq $initial) { throw 'Drag did not move the first row' }
if ($moved -notin @('2,1,3,4','2,3,1,4','2,3,4,1')) { throw 'Unexpected drag order' }
$after = Get-QueueIdentities
foreach ($title in @('Sample 01','Sample 02','Sample 03','Sample 04')) {
  if (!$before[$title] -or $before[$title] -ne $after[$title]) { throw 'Queue row remounted' }
}
Press-Probe queueClose
Press-Probe miniQueue
if ((Get-QueueOrder) -ne $moved) { throw 'Order changed after reopening queue' }
Press-Probe queueClose
Write-Output "PASS queue drag $initial -> $moved, retained four nodes and persisted order"
