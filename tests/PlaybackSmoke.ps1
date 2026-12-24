# Requires a running emulator with a paused or playing test fixture.
param([string]$Target = '127.0.0.1:5555', [string]$Hdc = 'hdc',
  [ValidateSet('StarlightProbe.wav','Azure','Beacon')][string]$Fixture = 'StarlightProbe.wav')
$ErrorActionPreference = 'Stop'
if ($Target -notmatch '^127\.0\.0\.1:\d+$') { throw 'Use a local emulator.' }
function Invoke-StarlightShell {
  & $Hdc -t $Target shell @args
  if ($LASTEXITCODE) { throw 'HDC failed' }
}
function Find-StarlightNodes($Node) {
  if ($Node.attributes.id -in @('title','elapsed','toggle')) { $Node.attributes }
  foreach ($child in $Node.children) { Find-StarlightNodes $child }
}
function Read-StarlightPlayer {
  Start-Sleep -Milliseconds 750
  $path = '/data/local/tmp/starlight.json'
  Invoke-StarlightShell uitest dumpLayout -b com.aetherwish.starlight -p $path | Out-Null
  $nodes = Find-StarlightNodes (Invoke-StarlightShell cat $path | ConvertFrom-Json)
  $title = $nodes | Where-Object id -eq title
  if ($title.text -ne $Fixture) { throw 'Open the selected test fixture first.' }
  $toggle = $nodes | Where-Object id -eq toggle
  $elapsed = $nodes | Where-Object id -eq elapsed
  if (!$toggle -or !$elapsed) { throw 'Transport missing' }
  [PSCustomObject]@{ Time = $elapsed.text; Label = $toggle.text; Bounds = $toggle.bounds }
}
function Switch-StarlightPlayback($Player) {
  if ($Player.Bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') { throw 'Invalid button bounds' }
  $x = [int](([int]$Matches[1] + [int]$Matches[3]) / 2)
  $y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
  Invoke-StarlightShell uitest uiInput click $x $y | Out-Null
}
$player = Read-StarlightPlayer
if ($player.Label -in @('暂停','Pause')) {
  Switch-StarlightPlayback $player
  $player = Read-StarlightPlayer
}
Start-Sleep -Seconds 1
if ($player.Label -notin @('播放','Play') -or (Read-StarlightPlayer).Time -ne $player.Time) {
  throw 'Pause failed'
}
Switch-StarlightPlayback $player
Start-Sleep -Seconds 2
$playing = Read-StarlightPlayer
if ($playing.Label -notin @('暂停','Pause') -or $playing.Time -eq $player.Time) { throw 'Resume failed' }
Switch-StarlightPlayback $playing
"PASS $($player.Time) -> $($playing.Time)"
