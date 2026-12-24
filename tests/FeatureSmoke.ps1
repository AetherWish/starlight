# Run from the project root after installing a fresh BuildViewportProbe.ps1 -Features bundle.
param([string]$Target='127.0.0.1:5555', [switch]$Screens)
. ./tests/ViewportSmoke.ps1 -Target $Target -Inspect
function Save-ProbeScreen([string]$n) {
if ('cycle' -notin $script:nodes.id -and 'queueBack' -notin $script:nodes.id -and 'moreInfo' -notin $script:nodes.id) {throw 'Check probe'}
New-Item -ItemType Directory -Force entry/build/screens | Out-Null
Invoke-ProbeShell snapshot_display -f /data/local/tmp/starlight-screen.jpeg | Out-Null
hdc -t $target file recv /data/local/tmp/starlight-screen.jpeg "entry/build/screens/$n.jpeg" | Out-Null
ffmpeg -loglevel error -y -i "entry/build/screens/$n.jpeg" -vf scale=300:-1 "entry/build/screens/$n.jpg"
}
function Swipe-Probe([string]$key,[double]$a,[double]$b,[double]$c,[double]$d) {
$x,$y,$r,$u=Get-ProbeRect $key
Invoke-ProbeShell uitest uiInput swipe ([int]($x+($r-$x)*$a)) ([int]($y+($u-$y)*$b)) ([int]($x+($r-$x)*$c)) ([int]($y+($u-$y)*$d)) 1050 | Out-Null
Read-Probe
}
function Show-Track { $script:nodes | Where-Object { $_.id -in 'title','elapsed','lyricTitle' -or $_.text -match 'kHz|Hi-Res|Morning|Across|重试' } | Select-Object id,text | Out-String | Write-Output }

if ((Get-ProbeNode cycle).text -ne '374 x 827' -or 'Sample 01' -notin $script:nodes.text) {throw 'Fresh -Features probe required'}
Press-Probe song-1
Press-Probe toggle
if (!($script:nodes.text -like '*Hi-Res*96 kHz*24 bit*')) {throw 'Missing FLAC quality'}
Swipe-Probe coverSwipe .5 .85 .5 .15
if ('Morning light' -notin $script:nodes.text) {throw 'Missing TTML'}
Swipe-Probe playerHeader .5 .5 .5 4
$null=Get-ProbeNode coverSwipe
Press-Probe playerBack-queue
Swipe-Probe moveQueue-2 .5 .5 .5 2.6
$tracks=@($script:nodes.text | Where-Object {$_ -match '^Sample [0-9]+$'})
if ([array]::IndexOf($tracks,'Sample 03') -ge [array]::IndexOf($tracks,'Sample 02')) {throw 'Queue move failed'}
Press-Probe removeQueue-2
if ('Sample 03' -in $script:nodes.text) {throw 'Queue removal failed'}
Press-Probe queueBack
if ((Get-ProbeNode title).text -ne 'Sample 01') {throw 'Active track changed'}
Press-Probe playerBack
Write-Output 'PASS Hi-Res, TTML, vertical gestures, queue edits'
foreach ($i in 1..7) {
  Press-Probe cycle
  $null=Get-ProbeNode navLibrary
  Write-Output (Get-ProbeNode cycle).text
  if ($Screens) { Save-ProbeScreen "final$i" }
}
Press-Probe song-5
Start-Sleep -Seconds 2
Read-Probe
Show-Track
if ((Get-ProbeNode elapsed).text -eq '0:00') { throw 'AMR did not advance' }
Press-Probe toggle
Press-Probe playerBack
Write-Output 'PASS AMR'
