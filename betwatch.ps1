# Watches ONLY the bet box, several times a second, so a new fight is noticed right away. Never clicks and never bets.
# Started by buyer.ps1 in the same window, and ends when it ends.
param([int]$Seconds = 0, [int]$ParentId = 0)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\screen.ps1"; . "$PSScriptRoot\game.ps1"; . "$PSScriptRoot\fights.ps1"; . "$PSScriptRoot\bets.ps1"
$cfg = Get-Content "$PSScriptRoot\settings.json" -Raw | ConvertFrom-Json
function Say($m, $color = 'Gray') { $l = "$(Get-Date -Format 'HH:mm:ss')  $m"; Write-Host $l -ForegroundColor $color; try { Add-Content "$PSScriptRoot\fights-log.txt" $l -Encoding UTF8 } catch { } }
try { (Get-Process -Id $PID).PriorityClass = 'BelowNormal' } catch { }   # the game goes first
$start = Get-Date; $wideAt = [datetime]::MinValue
while (!$Seconds -or ((Get-Date) - $start).TotalSeconds -lt $Seconds) {
  if ($ParentId -and !(Get-Process -Id $ParentId -ErrorAction SilentlyContinue)) { exit }
  try {
    $x = Get-BetScreen
    # Not in its usual corner: look wider about once a second, in case it was dragged.
    if (!$x -and ((Get-Date) - $wideAt).TotalMilliseconds -gt 1200) { $x = Get-BetScreen $true; $wideAt = Get-Date }
    elseif (!$x -and $script:cur -and $script:cur.wide) { $x = Get-BetScreen $true }
    $r = Step-Box $x $cfg
  } catch { $r = ''; Say "Bet watcher hiccup: $($_.Exception.Message)" Red; Start-Sleep -Milliseconds 500 }
  if ($r -ne 'again') { Start-Sleep -Milliseconds $(if ($r -eq 'none') { 200 } else { 60 }) }   # new names: read them again at once to be sure
}
