# Follows scores and results and keeps the records. betwatch.ps1 watches the bet box.
# Started by buyer.ps1 in the same window, and ends when it ends.
param([int]$Seconds = 0, [int]$ParentId = 0)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\screen.ps1"; . "$PSScriptRoot\game.ps1"; . "$PSScriptRoot\fights.ps1"; . "$PSScriptRoot\bets.ps1"
$cfg = Get-Content "$PSScriptRoot\settings.json" -Raw | ConvertFrom-Json;
$csv = "$PSScriptRoot\duels.csv"
function Say($m, $color = 'Gray') { $l = "$(Get-Date -Format 'HH:mm:ss')  $m"; Write-Host $l -ForegroundColor $color; try { Add-Content "$PSScriptRoot\fights-log.txt" $l -Encoding UTF8 } catch { } }
Import-Fights $csv; Save-Ratings "$PSScriptRoot\ratings.txt"
Say "Fight tracker on: $($script:fighters.Count) fighters on record from the last $(Get-FightDays) days. When a fight opens I'll beep and show your options." Cyan
$script:steps = @(); $script:due = $null; $credSeen = $null; $credLast = $null
try { (Get-Process -Id $PID).PriorityClass = 'BelowNormal' } catch { }   # the game goes first
$start = Get-Date; $seenRes = @{}; $live = @{}
function Add-Result($win, $lose) {
  $k = "$(Get-Key $win)>$(Get-Key $lose)"
  foreach ($q in @($script:seenRes.Keys)) { $n = $q -split '>'; if ((Test-Same $n[0] $win) -and (Test-Same $n[1] $lose)) { $k = $q; break } }   # same names read slightly differently
  $was = $script:seenRes[$k]; $script:seenRes[$k] = Get-Date
  if ($was -and ((Get-Date) - $was).TotalSeconds -lt 30) { return }   # same message still showing
  foreach ($q in @($script:live.Keys)) { $v = $script:live[$q]; if (((Test-Same $v.s.a $win) -and (Test-Same $v.s.b $lose)) -or ((Test-Same $v.s.a $lose) -and (Test-Same $v.s.b $win))) { $script:live.Remove($q) } }
  if (!(Add-Fight $win $lose)) { return }
  Save-Fight $csv $win $lose; Say "RESULT: $win beat $lose. Now $win $(Get-Rating (Get-Fighter $win)), $(Get-Record (Get-Fighter $win)); $lose $(Get-Rating (Get-Fighter $lose)), $(Get-Record (Get-Fighter $lose))." Green; Save-Ratings "$PSScriptRoot\ratings.txt"
  $bet = Complete-Bet $win $lose; if ($bet -eq 'won') { $q = @(Import-Csv $script:betResults -Encoding UTF8)[-1]; $script:due = @{ won=(Get-Date); pick=$q.pick; amount=[double]$q.amount } }
  if ($bet) { Say "Your bet $bet." $(if ($bet -eq 'won') { 'Green' } else { 'Yellow' }); $rest = Get-BreakLeft $cfg; if ($rest -gt 0) { Say "That's $($cfg.BreakAfterLosses) losses in a row. No bet offers for $([Math]::Ceiling($rest)) minutes." Magenta } }
}
while (!$Seconds -or ((Get-Date) - $start).TotalSeconds -lt $Seconds) {
  if ($ParentId -and !(Get-Process -Id $ParentId -ErrorAction SilentlyContinue)) { exit }
  if (Test-FightsOld) { Import-Fights $csv; Save-Ratings "$PSScriptRoot\ratings.txt" }
  $h = Get-GameWindow; $b = if ($h -and ![TR.Win]::IsIconic($h)) { [TR.Win]::Capture($h) }
  if (!$b) { Start-Sleep 3; continue }
  try { $W = $b.Width; $H1 = $b.Height; $words = @(Read-Words $b (New-Object System.Drawing.Rectangle 0, 0, $W, $H1) $(if ($W -lt 2400) { 2 } else { 1 }))
    # Scores and results are small and sit at the bottom middle, so read that part again up close.
    $near = @(Read-Words $b (New-Object System.Drawing.Rectangle ([int]($W*.28)), ([int]($H1*.72)), ([int]($W*.44)), ([int]($H1*.28))) $(if ($W -lt 2400) { 2.5 } else { 1.5 })) } finally { $b.Dispose() }
  $found = @(Read-Result (Get-TextLines $near) $W $H1); if (!$found.Count) { $found = @(Read-Result (Get-TextLines $words) $W $H1) }
  foreach ($r in $found) { Add-Result $r.winner $r.loser }
  $gm = Read-Game $words; if ($gm -and $gm.balance) { try { Set-Content $script:creditFile $gm.balance } catch { }
    # A credit change counts once two looks agree, so a misread can't fake a payout.
    if ($gm.balance -eq $credSeen) { if ($null -ne $credLast -and $credSeen -ne $credLast) { $script:steps = @($script:steps | Select-Object -Last 60) + [pscustomobject]@{ time=(Get-Date); change=$credSeen - $credLast } }; $credLast = $credSeen }
    $credSeen = $gm.balance }
  if ($script:due -and ((Get-Date) - $script:due.won).TotalSeconds -gt 14) { $q = $script:due; $script:due = $null; try { Say (Save-Payout $script:steps $q.won $q.pick $q.amount) Cyan } catch { } }
  $scores = @(Read-Score $near $W $H1); if (!$scores.Count) { $scores = @(Read-Score $words $W $H1) }
  foreach ($s in $scores) { $id = $null
    foreach ($j in $live.Keys) { if ((Test-Same $live[$j].s.a $s.a) -and (Test-Same $live[$j].s.b $s.b)) { $id = $j; break } }
    if (!$id) { $id = "$($s.a)|$($s.b)"; Say "Fight started: $($s.a) vs $($s.b)" }
    $live[$id] = @{ s=$s; at=(Get-Date) } }
  # Result message missed, but that scoreboard ended on 5
  foreach ($j in @($live.Keys)) { $v = $live[$j]; if (!$v -or ((Get-Date) - $v.at).TotalSeconds -le 10) { continue }
    $live.Remove($j); if ($v.s.sa -eq 5 -and $v.s.sb -lt 5) { Add-Result $v.s.a $v.s.b } elseif ($v.s.sb -eq 5 -and $v.s.sa -lt 5) { Add-Result $v.s.b $v.s.a } }
  Start-Sleep -Milliseconds 500
}
