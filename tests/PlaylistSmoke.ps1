# Run against a fresh BuildViewportProbe.ps1 -Playlists -Suffix ... package only.
param([Parameter(Mandatory)][ValidatePattern('^[a-z0-9]+$')][string]$Suffix,
  [string]$Target='127.0.0.1:5555', [string]$Hdc='hdc')
. "$PSScriptRoot/ViewportSmoke.ps1" -Target $Target -Hdc $Hdc -Suffix $Suffix -Inspect
if ((Get-ProbeNode cycle).text -ne '374 x 827') { throw 'Restart probe first' }
Press-Probe navPlaylists
if ('Moon' -notin $script:nodes.text -or 'Sky' -notin $script:nodes.text) { throw 'Missing playlist fixture' }
Press-Probe playlistMore
$null = Get-ProbeNode newList
$null = Get-ProbeNode batchLists
Press-Probe coversStyle
Press-Probe list-3
Press-Probe editPlaylist
Press-Probe pickPlaylistCover
$null = Get-ProbeNode cropPreview
Press-Probe saveList
$null = Get-ProbeNode closeLists
Press-Probe closeLists
$null = Get-ProbeNode savedCover-3
Press-Probe list-3
if (@($script:nodes | Where-Object id -eq savedCover-3).Count -ne 2) { throw 'Missing saved cover in detail' }
Press-Probe manageMembers
Press-Probe member-2
Press-Probe member-3
$a = Get-ProbeRect member-2
$b = Get-ProbeRect member-5
$x = [int](($a[0]+$a[2])/2)
Invoke-ProbeShell uitest uiInput drag $x ([int](($a[1]+$a[3])/2)) $x ([int](($b[1]+$b[3])/2)) 700 | Out-Null
Read-Probe
$order = ($script:nodes | Where-Object id -match '^member-' | Select-Object -First 6 -ExpandProperty id) -join ','
if ($order -ne 'member-1,member-4,member-5,member-6,member-2,member-3') { throw "Unexpected move $order" }
foreach ($i in 1..7) {
  Press-Probe cycle
  $null = Get-ProbeNode removeMembers
  $null = Get-ProbeNode member-1
  Write-Output (Get-ProbeNode cycle).text
}
