# Fight bets. betwatch.ps1 writes an offer; NOTHING is bet unless you press F6 (random fighter) or F7 (best guess) for that exact offer.
$script:offerFile = "$PSScriptRoot\bet-offer.json"; $script:betLog = "$PSScriptRoot\bets.csv"; $script:betResults = "$PSScriptRoot\bet-results.csv"; $script:creditFile = "$PSScriptRoot\credits.txt"; $script:recordFile = "$PSScriptRoot\duels.csv"; $script:poolFile = "$PSScriptRoot\fight-pools.csv"; $script:payFile = "$PSScriptRoot\bet-payouts.csv"
# The last pools seen before a fight's bets closed. placed = your own bet on it, if any.
function Save-Pools($c) {
  if (!$c -or !$c.pools) { return }
  try { [pscustomobject]@{ time=(Get-Date).ToString('o'); a=$c.box.a; b=$c.box.b; poolA=$c.pools[0]; poolB=$c.pools[1]; placed=[bool]$c.placed } | Export-Csv $script:poolFile -Append -NoTypeInformation -Encoding UTF8 } catch { }
}
# What usually ends up on one side, from the last 40 fights you didn't bet on. 2000 until there are 10 of those.
function Get-UsualPool {
  if (!(Test-Path $script:poolFile)) { return 2000 }
  $r = @(Import-Csv $script:poolFile -Encoding UTF8 | Where-Object { $_.placed -ne 'True' } | Select-Object -Last 40); if ($r.Count -lt 10) { return 2000 }
  $v = @($r | ForEach-Object { [double]$_.poolA; [double]$_.poolB }); [Math]::Round(($v | Measure-Object -Average).Average)
}
# Compares what a won bet really paid with what splitting the pool would pay. $steps = credit changes as they were seen.
function Save-Payout($steps, [datetime]$won, [string]$pick, [double]$amount) {
  $up = @($steps | Where-Object { $_.time -ge $won.AddSeconds(-8) -and $_.time -le $won.AddSeconds(14) -and $_.change -gt 0 -and $_.change -ne 450 }); $got = [double]($up | Measure-Object change -Sum).Sum
  $f = if (Test-Path $script:poolFile) { Import-Csv $script:poolFile -Encoding UTF8 | Where-Object { [datetime]$_.time -gt $won.AddMinutes(-30) -and [datetime]$_.time -le $won -and ((Test-Same $_.a $pick) -or (Test-Same $_.b $pick)) } | Select-Object -Last 1 }
  $mine = $null; $other = $null; $split = $null
  if ($f) { if (Test-Same $f.a $pick) { $mine = [double]$f.poolA; $other = [double]$f.poolB } else { $mine = [double]$f.poolB; $other = [double]$f.poolA }
    $split = [Math]::Round($amount + $other * $amount / [Math]::Max($mine, $amount)) }
  if ($got -gt 450 -and $null -ne $split -and [Math]::Abs($got - 450 - $split) -le 2) { $got -= 450 }   # the regular +450 landed at the same moment
  [pscustomobject]@{ time=$won.ToString('o'); pick=$pick; bet=$amount; creditsBack=$got; yourSide=$mine; otherSide=$other; ifPoolSplit=$split } | Export-Csv $script:payFile -Append -NoTypeInformation -Encoding UTF8
  if (!$got) { "I didn't see your credits go up after that win." }
  else { "That win gave back $got on a $amount bet ($([Math]::Round($got / $amount, 2))x)." + $(if ($null -ne $split) { " Pools: $mine on your side, $other on the other. Splitting the pool would give $split" + $(if ([Math]::Abs($got - $split) -le 2) { ', so it matches.' } else { ", so it does NOT match." }) } else { '' }) }
}
function Save-Offer($o) { $t = "$($script:offerFile).$PID.tmp"; $o | ConvertTo-Json | Set-Content $t -Encoding UTF8; Move-Item $t $script:offerFile -Force }
function Read-Offer { try { Get-Content $script:offerFile -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { } }
# Only removes the offer you answered, never one for a newer fight that appeared meanwhile.
function Remove-Offer($o) { $n = Read-Offer; if ($n -and $n.time -eq $o.time) { Remove-Item $script:offerFile -ErrorAction SilentlyContinue } }
function Get-Stake([double]$chance, $cfg) { if ($chance -gt 90) { [int]$cfg.BetOver90 } elseif ($chance -ge 75) { [int]$cfg.BetOver75 } else { [int]$cfg.BetOver50 } }
# Suggested amount. Winners split the losers' pool by stake: a win pays  other pool * stake / (your side + stake).
# Picks the stake with the best long-run growth. The win chance is already pulled toward 50% for fighters we hardly know.
function Get-BestBet([double]$p, $mine, $theirs, $balance, [int]$max) {
  if ($null -eq $mine -or $null -eq $theirs -or $theirs -le 0 -or !$balance) { return 0 }
  $side = [Math]::Max([double]$mine, $theirs * .5)   # leave room for late bets on your side
  $best = 0; $top = 0; $w = [double]$balance
  for ($s = 50; $s -le [Math]::Min($max, $balance * .1); $s += 50) {
    $g = $p * [Math]::Log(1 + $theirs * $s / ($side + $s) / $w) + (1 - $p) * [Math]::Log(1 - $s / $w)
    if ($g -gt $top) { $top = $g; $best = $s } }
  $best
}
# Both keys for one fight: F6 = random fighter, F7 = higher rated fighter and a worked-out amount. $was = the offer already showing, so its picks don't jump around.
function Get-Offer([string]$na, [string]$nb, $cfg, $pa = $null, $pb = $null, $balance = $null, $was = $null) {
  $c = 100 * (Get-Chance (Get-Fighter $na) (Get-Fighter $nb)); $toss = [Math]::Abs($c - 50) -lt .5
  $first = if ($toss) { if ($was) { Test-Same $was.pick $na } else { (Get-Random 2) -eq 0 } } else { $c -gt 50 }
  $pick = $na; $other = $nb; $mine = $pa; $theirs = $pb; if (!$first) { $c = 100 - $c; $pick = $nb; $other = $na; $mine = $pb; $theirs = $pa }
  # Nobody on the other side yet (normal when a box opens): you can still bet, so guess what usually comes in against you.
  $guess = !($theirs -gt 0); $m2 = if ($null -eq $mine) { 0 } else { $mine }
  $best = Get-BestBet ($c / 100) $m2 $(if ($guess) { Get-UsualPool } else { $theirs }) $balance $cfg.SuggestedBetMax
  if ($guess) { $best = [Math]::Max($best, (Get-Stake $c $cfg)) }
  $poor = $best -le 0; $best = [Math]::Max($best, [int]$cfg.SuggestedBetMin)   # poor payout: F7 still works, but small
  if ($balance) { $best = [Math]::Min($best, [Math]::Max(50, [Math]::Floor($balance * .1 / 50) * 50)) }
  $rand = if ($was) { $was.random } else { $na, $nb | Get-Random }
  $t = (Get-Date).ToString('o')
  [pscustomobject]@{ pick=$pick; other=$other; best=[int]$best; chance=[Math]::Round($c); toss=$toss; guess=$guess; poor=$poor; random=$rand; amount=[int]$cfg.BetOver50; balance=$balance; theirs=$theirs; time=$t; bestTime=$t }
}
# After several losses in a row, stop offering for a while.
function Get-BreakLeft($cfg) {
  if (!(Test-Path $script:betResults) -or $cfg.BreakAfterLosses -lt 1) { return 0 }
  $r = @(Import-Csv $script:betResults -Encoding UTF8); $run = 0; for ($i = $r.Count - 1; $i -ge 0 -and $r[$i].result -eq 'lost'; $i--) { $run++ }
  if (!$run -or $run % [int]$cfg.BreakAfterLosses) { return 0 }
  [Math]::Max(0, $cfg.BreakMinutes - ((Get-Date) - [datetime]$r[-1].time).TotalMinutes)
}
function Complete-Bet([string]$winner, [string]$loser) {
  if (!(Test-Path $script:betLog)) { return }
  # You can have bets on several fights at once: settle the oldest open one on these two fighters.
  $done = @(if (Test-Path $script:betResults) { Import-Csv $script:betResults -Encoding UTF8 | ForEach-Object bet }); $res = $null
  foreach ($b in @(Import-Csv $script:betLog -Encoding UTF8)) {
    if ($done -contains $b.time -or ((Get-Date) - [datetime]$b.time).TotalMinutes -gt 30) { continue }
    if (Test-Two $b.pick $b.other $winner $loser) { $res = 'won'; break }
    if (Test-Two $b.pick $b.other $loser $winner) { $res = 'lost'; break } }
  if (!$res) { return }
  [pscustomobject]@{ time=(Get-Date).ToString('o'); bet=$b.time; pick=$b.pick; amount=$b.amount; result=$res } | Export-Csv $script:betResults -Append -NoTypeInformation -Encoding UTF8
  $res
}
# Shows exactly what each key does for this fight.
function Show-Offer($o, [bool]$first) {
  $why = if ($o.toss) { 'coin flip, they look equal' } elseif ($o.poor) { "$($o.chance)% to win, but the payout is poor" } else { "$($o.chance)% to win" }
  if (!$first) { Say "People are betting: [ F7 ] now bets $($o.best) on $($o.pick) ($why)" Green; return }
  Say '  +--------------- PRESS A KEY ---------------+' Green
  Say "  |  [ F7 ]  BEST GUESS: $($o.best) on $($o.pick)  ($why)" Green
  Say "  |  [ F6 ]  RANDOM: $($o.amount) on $($o.random)" Green
  Say '  |  Skip it?  Just press nothing' Green
  Say '  +-------------------------------------------+' Green
}
# Works out the options for the box on screen, saves them so the keys work, then shows them.
function New-Offer($x, $cfg) {
  $bal = try { [int](Get-Content $script:creditFile -ErrorAction Stop | Select-Object -First 1) } catch { $null }
  $stamp = try { (Get-Item $script:recordFile -ErrorAction Stop).LastWriteTime } catch { $null }
  if ($stamp -and ($stamp -ne $script:recordAt -or (Test-FightsOld))) { Import-Fights $script:recordFile; $script:recordAt = $stamp }
  $x = $x.psobject.Copy(); $x.a = Get-RealName $x.a; $x.b = Get-RealName $x.b
  $rest = Get-BreakLeft $cfg; $o = $null
  if ($x.placed) { $o = [pscustomobject]@{ kind='none'; time=(Get-Date).ToString('o'); why='you already have a bet on this fight.' } }
  elseif ($rest -gt 0) { $o = [pscustomobject]@{ kind='none'; time=(Get-Date).ToString('o'); why="taking a break after $($cfg.BreakAfterLosses) losses in a row, $([Math]::Ceiling($rest)) minutes left. Set BreakAfterLosses to 0 to turn that off." } }
  else { $o = Get-Offer $x.a $x.b $cfg $x.pa $x.pb $bal }
  Save-Offer $o
  Write-Host ''; Say 'FIGHT COMING UP, bets are open' Yellow
  if ($o.kind -eq 'none') { Say "   $($x.a) vs $($x.b): $($o.why)" Magenta } else { Show-Offer $o $true }
  Get-Summary $x.a $x.b | ForEach-Object { Say "   $_" White }; Say "   Pools right now: $($x.a) $($x.pa), $($x.b) $($x.pb)"
  $o
}
# One look at the bet box. A different pair of names is a new fight, even if the window never closed.
$script:cur = $null; $script:cand = $null; $script:boxAt = [datetime]::MinValue; $script:unplaced = 0; $script:lostAt = $null
# The same long name with a few letters misread ("no flnemaincnaracter" for "notthemaincharacter").
function Test-Near([string]$a, [string]$b) { [TR.Names]::Near($a, $b) }
# Same two fighters: one name must match properly, the other may be a bit misread.
# A name that couldn't be read this time may be anyone's, as long as the other one matches.
function Test-Maybe($x, $y) { $x -eq '(unreadable name)' -or $y -eq '(unreadable name)' -or (Test-Near $x $y) }
function Test-Two($a, $b, $c, $d) { ((Test-Same $a $c) -and (Test-Maybe $b $d)) -or ((Test-Same $b $d) -and (Test-Maybe $a $c)) }
function Test-Pair($x, $y) { $x -and $y -and (Test-Two $x.a $x.b $y.a $y.b) }
# A name nobody has seen that's nearly a known fighter's is a misread of it.
function Get-RealName([string]$n) {
  $f = Get-Fighter $n; if ($f.won + $f.lost) { return $n }
  $near = [TR.Names]::FindNear($script:fighters.Keys, $n); if ($near.Count -eq 1) { $script:fighters[$near[0]].name } else { $n }
}
function Step-Box($x, $cfg) {
  $now = Get-Date
  if (!$x) { $script:cand = $null
    if ($script:cur -and ($now - $script:boxAt).TotalSeconds -gt 2.5) { Save-Pools $script:cur; $script:cur = $null; Remove-Item $script:offerFile -ErrorAction SilentlyContinue }   # closed
    return 'none' }
  $no = '(unreadable name)'; $twice = (Test-Pair $x $script:cand) -and ($no -in $x.a, $x.b) -eq ($no -in $script:cand.a, $script:cand.b); $steady = $twice -and $x.pa -eq $script:cand.pa -and $x.pb -eq $script:cand.pb; $script:cand = $x
  $c = $script:cur; $same = $c -and (Test-Pair $x $c.box)
  # The name that was unreadable at first is readable now: show the options again, with that fighter's real record.
  if ($same -and !$c.placed -and '(unreadable name)' -in $c.box.a, $c.box.b -and '(unreadable name)' -notin $x.a, $x.b) { $same = $false }
  if ($same) { $script:boxAt = $now }
  if (!$twice) { return 'again' }   # names must read the same twice
  $script:boxAt = $now
  if ($same -and $steady -and $null -ne $x.pa -and $null -ne $x.pb -and !($c.placed -and !$x.placed)) { $c.pools = @($x.pa, $x.pb) }
  # Same two people again: your old bet is gone from the box, so it's a rematch.
  if ($same -and $c.placed -and !$x.placed) { $script:unplaced++ } else { $script:unplaced = 0 }
  if (!$same -or $script:unplaced -ge 4) {
    $script:unplaced = 0; $script:lostAt = $null; Save-Pools $c; $o = New-Offer $x $cfg
    $script:cur = @{ pools=$(if ($null -ne $x.pa -and $null -ne $x.pb) { @($x.pa, $x.pb) }); box=$x; placed=[bool]$x.placed; offer=$o }; [Console]::Beep(1000, 90); [Console]::Beep(1300, 90); return 'new' }
  if ($x.placed -and !$c.placed) { $c.placed = $true; $c.offer = [pscustomobject]@{ kind='none'; time=$now.ToString('o'); why='you already have a bet on this fight.' }; Save-Offer $c.offer; return 'placed' }
  if ($c.placed) { return 'same' }
  # The key press was used up but no bet showed: bets are still open, so make the keys work again.
  if (!(Test-Path $script:offerFile)) { if (!$script:lostAt) { $script:lostAt = $now } elseif (($now - $script:lostAt).TotalSeconds -gt 3) { $script:lostAt = $null; Save-Offer $c.offer; Say "Still open: $($x.a) vs $($x.b). Your keys work again for this fight." Yellow; return 'reopened' }; return 'same' }
  $script:lostAt = $null
  if ($steady -and !$c.offer.kind -and $null -ne $x.pa -and $null -ne $x.pb) {   # pools moved: refresh the suggested amount
    $n = Get-Offer (Get-RealName $x.a) (Get-RealName $x.b) $cfg $x.pa $x.pb $c.offer.balance $c.offer
    if ($n -and $n.pick -eq $c.offer.pick -and $n.best -ne $c.offer.best) { $n.time = $c.offer.time; $n | Add-Member was $c.offer.best; $c.offer = $n; Save-Offer $n; Show-Offer $n $false } }
  'same'
}
# Quick look at just the bottom right corner, where the bet box is (about 0.25 seconds). $wide = it was dragged elsewhere.
# The blinking text cursor can read as a 1 after the amount: a thin line, taller than the digits.
function Test-Cursor([System.Drawing.Bitmap]$b, $w) {
  $x0 = [Math]::Max(0, [int]($w.x - 2)); $x1 = [Math]::Min($b.Width - 1, [int]($w.x + $w.w + $w.h * .5)); $y0 = [Math]::Max(0, [int]($w.y - $w.h * .5)); $y1 = [Math]::Min($b.Height - 1, [int]($w.y + $w.h * 1.5))
  $groups = @(); $g = $null
  for ($x = $x0; $x -le $x1; $x++) { $top = -1; $low = -1
    for ($y = $y0; $y -le $y1; $y++) { $c = $b.GetPixel($x, $y); if ($c.R + $c.G + $c.B -lt 420) { if ($top -lt 0) { $top = $y }; $low = $y } }
    if ($top -ge 0) { if ($g) { $g.w++; $g.top = [Math]::Min($g.top, $top); $g.low = [Math]::Max($g.low, $low) } else { $g = @{ w=1; top=$top; low=$low } } } elseif ($g) { $groups += $g; $g = $null } }
  if ($g) { $groups += $g }; if ($groups.Count -lt 2) { return $false }
  $e = $groups[-1]; $d = ($groups[0..($groups.Count - 2)] | ForEach-Object { $_.low - $_.top + 1 } | Measure-Object -Maximum).Maximum
  $e.w -le [Math]::Max(3, $d * .2) -and ($e.low - $e.top + 1) -ge $d * 1.15
}
function Get-BetScreen([bool]$wide = $false) {
  $h = Get-GameWindow; if (!$h) { return }; $b = [TR.Win]::Capture($h); if (!$b) { return }; try { Read-BetScreen $b $wide } finally { $b.Dispose() }
}
function Read-BetScreen([System.Drawing.Bitmap]$b, [bool]$wide = $false) {
  $fx = if ($wide) { .4 } else { .7 }; $fy = if ($wide) { .4 } else { .6 }
    # Part of a bet box showing but not enough of it readable: look again closer.
    $x = $null; $x1 = $null; foreach ($zoom in $(if ($b.Width -lt 2400) { 2.5, 4 } else { 1.5, 2.5 })) {
      $w = @(Read-Words $b (New-Object System.Drawing.Rectangle ([int]($b.Width*$fx)), ([int]($b.Height*$fy)), ([int]($b.Width*(1-$fx))), ([int]($b.Height*(1-$fy)))) $zoom)
      $x = Read-BetBox $w $b.Width $b.Height $b; if (($x -and $x.button) -or !($w | Where-Object { $_.t -match '^(Duel|P[oO0]{2}[lIt1].*|bets?\))$' })) { break }
      if ($x -and !$x1) { $x1 = $x; $w1 = $w } }
    if (!$x -and $x1) { $x = $x1; $w = $w1 }; if (!$x) { return }; $script:boxUnread = $false
    if ($x.raw -match '^([\d,.]+)[1Il|!\]\[/]$') { $most = $Matches[1]; if (Test-Cursor $b $x.last) { $x.typed = ConvertTo-Number $most } }
    # The box says "Betting on NAME" once someone is picked. The card also turns blue (darker while the mouse is on it) and the Bet button green.
    $blue = { param($n) $c = $b.GetPixel([int]($n.x - $n.h * .8), [int]($n.y + $n.h / 2)); $c.B - $c.R -gt 15 }
    $all = Join-Words $w; $on = [regex]::Match($all, 'Betting on (.+?)[.,]? ?Enter').Groups[1].Value
    $x | Add-Member picked $(if ($on -and (Test-Same $on $x.a)) { $x.a } elseif ($on -and (Test-Same $on $x.b)) { $x.b } elseif (& $blue $x.atA) { $x.a } elseif (& $blue $x.atB) { $x.b })
    $x | Add-Member ready $(if ($x.button) { $c = $b.GetPixel([int]($x.button.x - $x.button.h), [int]($x.button.y + $x.button.h / 2)); $c.G -gt $c.R + 60 } else { $false })
    $m = [regex]::Match($all, 'Your bet:? ?([\d,.oO]+)')
    $x | Add-Member placed $(if ($m.Success) { ConvertTo-Number ($m.Groups[1].Value -replace '[oO]', '0') } elseif ($all -match 'Bet placed|already bet') { -1 })
    $x | Add-Member wide $wide -PassThru
}
function Find-BetScreen { $x = Get-BetScreen; if (!$x -or !$x.button) { $x = Get-BetScreen $true }; $x }
# Runs the moment you press F6 or F7, ahead of whatever else the bot is doing.
function Invoke-Bet($cfg) {
  if (!$script:betKey -or $script:betting) { return }
  $key = $script:betKey; $useBest = $script:betBest; $script:betKey = $null; $script:betBest = $false; $name = if ($useBest) { 'F7' } else { 'F6' }
  $o = Read-Offer
  if (!$o) { $x = Find-BetScreen   # look for yourself before saying there's nothing
    if (!$x -and $script:boxUnread) { try { $pic = [TR.Win]::Capture((Get-GameWindow)); Save-Small $pic "$PSScriptRoot\bet-problem.jpg"; $pic.Dispose() } catch { }; Say "${name}: I see the bet box but can't read both names, so nothing was bet. I saved a screenshot." Yellow; return }
    if (!$x) { Say "${name}: no open bet box right now. I'll beep and show your options when there is." Yellow; return }
    if (!(Read-Offer)) { [void](New-Offer $x $cfg) }
    Say "Those options only just came up, so nothing was bet yet. Press $name again to bet." Yellow; return }
  if ($o.kind -eq 'none') { Say "${name}: $($o.why)" Yellow; return }
  if ([datetime]$o.time -gt $key) { Say "A new fight just opened as you pressed $name, so nothing was bet. Check the options and press again." Yellow; return }
  if ($useBest) { if ([datetime]$o.bestTime -gt $key) { $o.best = [Math]::Min([double]$o.best, [double]$o.was) }   # it changed as you pressed: never bet more than you saw
    $o.amount = [int]$o.best }
  elseif (Test-Same $o.random $o.other) { $o.pick, $o.other = $o.other, $o.pick; $o.chance = 100 - $o.chance }
  if ($cfg.PracticeMode) { Say "PRACTICE: would have bet $($o.amount) on $($o.pick)." Cyan; return }
  if ($o.balance -and $o.amount -gt $o.balance - $cfg.KeepCredits) { Say "Not enough credits to bet $($o.amount), nothing was bet." Yellow; return }
  $script:betting = $true
  try { Say "Got it, betting $($o.amount) on $($o.pick)..." Cyan; Send-Bet $o } finally { $script:betting = $false; $script:betKey = $null }
}
# Keeps looking until the bet box shows what we want. The game can lag about half a second behind.
function Wait-Bet([scriptblock]$ok, $ms) {
  $e = [Environment]::TickCount + $ms
  do { $x = Find-BetScreen; if ($x -and (& $ok $x)) { return $x }; Pause-Ms 40 } while ([Environment]::TickCount -lt $e)
}
function Test-SameFight($x, $o) { (Test-Two $x.a $x.b $o.pick $o.other) -or (Test-Two $x.b $x.a $o.pick $o.other) }
function Set-BetAmount($box, [int]$n, [bool]$clear) {
  $was = $script:hands; $script:hands = $true
  try { if (!(Click-Word $box)) { return $false }; Pause-Ms 40
    if ([TR.Win]::GetForegroundWindow() -ne (Get-GameWindow)) { return $false }
    [TR.Win]::TypeFast($n, $clear); $script:mine = [TR.Win]::LastInput(); $true } finally { $script:hands = $was }
}
# Player first, then the amount, then Bet. Each step must show on screen before the next one.
function Send-Bet($o) {
  $script:diff = 0
  $x = Wait-Bet { param($q) if (!(Test-SameFight $q $o)) { $script:diff++ }; $q.button -and ((Test-SameFight $q $o) -or $script:diff -ge 2) } 1200
  if (!$x) { Remove-Offer $o; Say 'The bet box closed before I could bet, so nothing was bet.' Yellow; return }
  if (!(Test-SameFight $x $o)) { Remove-Offer $o; Say "That fight's bets closed and the box now shows $($x.a) vs $($x.b), so nothing was bet. Your options for it are coming up." Yellow; return }
  if ($x.placed) { Remove-Offer $o; Say 'You already have a bet on this fight, so I left it alone.' Yellow; return }
  $p = $x
  for ($i = 0; $i -lt 4 -and !($p -and $p.picked -and (Test-Near $p.picked $o.pick)); $i++) {
    if (!(Click-Word $(if (Test-Two $x.a $x.b $o.pick $o.other) { $x.atA } else { $x.atB }))) { return }
    $p = Wait-Bet { param($q) $q.picked -and (Test-Near $q.picked $o.pick) } 900 }
  if (!$p) { Say "Couldn't pick $($o.pick), so nothing was bet. Press the key again to retry." Red; return }
  $y = $null
  for ($i = 0; $i -lt 3 -and !$y; $i++) {
    if (!(Set-BetAmount $x.field $o.amount ($i -gt 0 -or $null -ne $p.typed))) { return }
    $y = Wait-Bet { param($q) $q.typed -eq $o.amount -and $q.ready -and $q.picked -and (Test-Near $q.picked $o.pick) -and (Test-SameFight $q $o) } 1800 }
  if (!$y) { $q = Get-BetScreen
    $what = if (!$q) { 'the bet box closed' } elseif (!(Test-SameFight $q $o)) { "the box shows $($q.a) vs $($q.b)" } elseif ($q.typed -ne $o.amount) { "the amount reads '$($q.raw)'" } elseif (!$q.picked) { "I can't tell who is picked" } elseif (!$q.ready) { "the Bet button isn't green" } else { 'it was too slow to show' }
    try { $pic = [TR.Win]::Capture((Get-GameWindow)); Save-Small $pic "$PSScriptRoot\bet-problem.jpg"; $pic.Dispose() } catch { }
    Say "Couldn't confirm the bet of $($o.amount) on $($o.pick) ($what), so I did NOT press Bet. Press the key again to retry." Red; return }
  Remove-Offer $o   # past this point your key press is used up
  $z = $null
  for ($i = 0; $i -lt 2 -and !$z; $i++) {   # only pressed again if the same amount is still sitting there unplaced
    if (!(Click-Word $y.button)) { return }
    $z = Wait-Bet { param($q) $q.placed } 2000
    if (!$z) { $y = Get-BetScreen; if (!$y -or $y.placed -or !$y.ready -or $y.typed -ne $o.amount -or !(Test-SameFight $y $o) -or !(Test-Near $y.picked $o.pick)) { $z = $y; break } } }
  $sure = $z -and $z.placed
  if (!$sure -and $z) { if (!(Test-SameFight $z $o)) { Say "Pressed Bet, but the box had already moved on to $($z.a) vs $($z.b), so it was probably too late." Yellow }
    else { Say "Pressed Bet, but the game never showed 'Your bet', so it probably didn't go through." Red }; return }
  if (!$sure -and $y) { Say 'The game is not taking the Bet button, so nothing was bet.' Red; return }
  [pscustomobject]@{ time=(Get-Date).ToString('o'); pick=$o.pick; other=$o.other; amount=$o.amount; chance=$o.chance } | Export-Csv $script:betLog -Append -NoTypeInformation -Encoding UTF8
  if ($sure) { Say "BET PLACED: $($o.amount) on $($o.pick)." Green; [Console]::Beep(1200, 200) } else { Say "Pressed Bet: $($o.amount) on $($o.pick), but the box closed before I could see it confirmed." Yellow }
}
