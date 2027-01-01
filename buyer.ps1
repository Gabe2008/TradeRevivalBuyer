param([switch]$Rehearse, [switch]$Away, [int]$WatchOnlySeconds = 0)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\screen.ps1"; . "$PSScriptRoot\game.ps1"
$cfg = Get-Content "$PSScriptRoot\settings.json" -Raw | ConvertFrom-Json
$script:sayFile = "$PSScriptRoot\log.txt"; $script:mine = 0
function Say($m, $color = 'Gray') { $l = "$(Get-Date -Format 'HH:mm:ss')  $m"; Write-Host $l -ForegroundColor $color; try { Add-Content $script:sayFile $l -Encoding UTF8 } catch { } }
. "$PSScriptRoot\session.ps1"; . "$PSScriptRoot\rejoin.ps1"; . "$PSScriptRoot\actions.ps1"; . "$PSScriptRoot\snipe.ps1"; . "$PSScriptRoot\swords.ps1"; . "$PSScriptRoot\fast.ps1"; . "$PSScriptRoot\fights.ps1"; . "$PSScriptRoot\bets.ps1"
if (!$Away) { [void][TR.Win]::GetAsyncKeyState(0x77) }; foreach ($k in 0x75, 0x76) { [void][TR.Win]::GetAsyncKeyState($k) }   # forget keys pressed before this started
if (!$WatchOnlySeconds) { try { Move-ToSecondMonitor } catch { } }
Start-Session

if ($Rehearse) {
  Say 'REHEARSAL: opens a cheap item, checks the confirm box, then presses Cancel. Nothing is bought. Hands off the mouse. F8 stops it.' Cyan
  $e = (Get-Date).AddSeconds(20); while (!$script:online -and (Get-Date) -lt $e) { [void](Wait-Back); Pause-Ms 400 }
  if (!$script:online) { Say "Can't see the Trade Revival menu. Is the game open?" Red; exit }
  Pause-Ms 1500; Open-Newest; $s = Wait-State { param($q) $q.cards.Count -ge 3 }
  if (!$s) { Say "Couldn't read the catalog. Is Trade Revival open on screen?" Red; exit }
  Say "Credits: $($s.balance). Items seen: $(($s.cards | ForEach-Object name) -join ', ')"
  $c = $null
  for ($i = 0; $i -lt 25; $i++) {
    if ($s) { $c = $s.cards | Where-Object { $_.inStock -and $_.cy -gt $s.newest.y + $s.u * .08 -and !(Get-Skip $_.price $s.balance $cfg) } | Select-Object -First 1; if ($c) { break } }
    if ($s -and $s.newest) { $g = [TR.Win]::Origin((Get-GameWindow)); $gx = [int]($g.X + $s.newest.x); $gy = [int]($g.Y + $s.newest.y + $s.u * .3)   # the wheel only scrolls what's under the mouse
      [void][TR.Win]::SetCursorPos($gx, $gy); [TR.Win]::mouse_nudge(); Pause-Ms 60 }
    [TR.Win]::Wheel(-240); Pause-Ms 400; $s = Get-State }
  if (!$c) { Say "Didn't find anything in stock that you can afford, so there was nothing to rehearse with." Yellow; exit }
  $r = Buy-Item $c $false
  if ($r -eq 'rehearsed') { Say "Rehearsal worked with $($c.name) ($($c.price)). It was in stock and it pressed Cancel. (Rehearsals use an older item on purpose; the real thing only buys new ones.)" Green } else { Say "Rehearsal ended early: $r" Yellow }
  exit
}

Say "Watching for drops. $(if ($cfg.PracticeMode) { 'PRACTICE MODE: nothing will be bought.' } else { 'REAL MODE: it will spend your credits.' }) Press F8 to stop." Cyan
Remove-Item "$PSScriptRoot\bet-offer.json" -ErrorAction SilentlyContinue
if ($cfg.TrackFights) { Start-Process powershell.exe -NoNewWindow -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\duels.ps1`" -ParentId $PID"
  Start-Process powershell.exe -NoNewWindow -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\betwatch.ps1`" -ParentId $PID" }
$script:betsOn = !$WatchOnlySeconds -and $cfg.TrackFights; if ($script:betsOn) { $script:whileReading = { Test-BetKey; Watch-Feed; Step-Flash } }
$known = @(); $front = @(); $handled = @(); $pending = @{}; $told = @{}; $post = $null; $postTry = $null; $fastUntil = Get-Date; $warmUntil = Get-Date; $saved = ''
$mem = "$PSScriptRoot\known.json"   # restarted within 10 minutes: remember what was already there, so a drop in between still counts as new
if ((Test-Path $mem) -and (Get-Item $mem).LastWriteTime -gt (Get-Date).AddMinutes($(if ($Away) { -360 } else { -10 }))) { try { $m = Get-Content $mem -Raw -Encoding UTF8 | ConvertFrom-Json; $known = @($m.known); $front = @($m.front); $handled = @($m.handled | Where-Object { $_ }); $script:swKnown = @($m.swords | Where-Object { $_ }); $script:swFront = @($m.swordFront | Where-Object { $_ }); Say "Picking up where it left off ($($known.Count) items already known)." } catch { $known = @(); $front = @() } }
$script:watchNews = !$WatchOnlySeconds; $scanAt = Get-Date; $topAt = [datetime]::MinValue; $lastRefresh = Get-Date; $blind = 0; $noDiscord = $false; $start = Get-Date; $lastJump = Get-Date
$script:flashOn = !$WatchOnlySeconds -and !$cfg.PracticeMode; if ($script:flashOn -and !$script:betsOn) { $script:whileReading = { Watch-Feed; Step-Flash } }
# Get going right away, even though you just touched the mouse to start this.
$fastUntil = (Get-Date).AddSeconds(20); $lastRefresh = [datetime]::MinValue; $busyAt = $null; $gh = Get-GameWindow; if (!$WatchOnlySeconds -and $gh -and [TR.Win]::IsIconic($gh)) { [void][TR.Win]::ShowWindow($gh, 9) }
while ($true) { try {
  $script:canAbort = $true; Test-Stop
  if ($WatchOnlySeconds -and ((Get-Date) - $start).TotalSeconds -gt $WatchOnlySeconds) { Say 'Watch test finished.'; break }
  if (!$script:online) {
    if (Wait-Back) { Say 'Back in the game. Opening the catalog and looking for new items.' Cyan; $fastUntil = (Get-Date).AddMinutes(3); $warmUntil = (Get-Date).AddMinutes(10); $lastRefresh = [datetime]::MinValue; $pending = @{}; $told = @{}; $blind = 0; $lastJump = Get-Date; $allNewAt = $null; $listAt = Get-Date; Reset-Rejoin; $script:noticeAt = $null; $script:tabNow = '' }
    else { $gone = ((Get-Date) - $script:offAt).TotalMinutes
      if ($Away) { Step-Rejoin; Pause-Ms 800; continue }
      if ($gone -gt 15) { Stop-Program "Couldn't get back into the game for 15 minutes." }
      if ($gone -gt 2 -and !$told['away']) { $told['away'] = 1; Say "Still not back in. If Roblox is waiting on you, or the Trade Revival menu is closed, take a look." Red; [Console]::Beep(500, 700) }
      Pause-Ms 800; continue } }
  # The News Feed announced something new: open it straight from there, without waiting for the catalog.
  if (!$script:feedDrop -and $script:after.Count) { $script:feedDrop = $script:after[0]; $script:after.RemoveAt(0) }
  if ($script:feedDrop) { $f = $script:feedDrop; $script:feedDrop = $null; $k = Get-Key $f.name; $script:newsTried[$k] = $f.name
    if (!$f.flash) { Say "NEW DROP (News Feed): $($f.name), $(if ($f.price) { $f.price } else { 'unknown' }) credits" Green }
    $why = if (!$f.flash) { Get-DropSkip $f.price $s $cfg }; $r = 'skipped'   # credits not read just now: never a reason to skip a drop
    if ($why) { Say "Skipped: $why" Yellow }
    elseif ($cfg.PracticeMode) { Say "PRACTICE: would have tried to buy $($f.name)." Cyan }
    else { if ($f.price) { $script:boxPrice[$k] = $f.price }; $r = Buy-Drop ([pscustomobject]@{ name=$f.name; price=$null; feed=$true; flash=$f.flash }) $false; $fastUntil = (Get-Date).AddSeconds(60) }
    [Console]::Beep(900, 200); $pending = @{}
    if ($r -in 'failed', 'nosale') { $pending[$k] = 1; $script:swordAt = [datetime]::MinValue } else { $known = @($f.name) + $known; $handled = @($f.name) + $handled }
    Open-Newest; $lastRefresh = Get-Date; $listAt = Get-Date; continue }
  # A "server resets in..." popup is up: only watch and jump until it's over.
  if ($Away) { $n = Get-NoticeState (Get-Date)
    if ($n -eq 'over') { Say 'The reset popup is gone. Looking for new items.' Cyan; $fastUntil = (Get-Date).AddMinutes(3); $warmUntil = (Get-Date).AddMinutes(10); $lastRefresh = [datetime]::MinValue; $pending = @{} }
    elseif ($n) { if (((Get-Date) - $lastJump).TotalMinutes -ge $cfg.JumpEveryMinutes -and (Invoke-Jump)) { $lastJump = Get-Date }; [void](Get-State); Pause-Ms 1000; continue }
    elseif (((Get-Date) - $start).TotalHours -gt 6 -and (Get-Date) -gt $warmUntil -and !$pending.Count -and !$script:betKey) { Say 'Planned fresh start, back in a few seconds.'; exit 90 } }
  $p = Get-LastPost
  if (!$p) { if (!$noDiscord) { Say "Can't see #item-drops in Discord. Still checking the catalog." Yellow; $noDiscord = $true } }
  else { if ($noDiscord) { Say 'Discord is visible again.'; $noDiscord = $false }
    $isNew = Test-NewPost $p
    if (!$post) { $post = $p; Say "Latest Discord post: $(($p -split '\|')[0])" }
    elseif ($isNew -or $script:postHit) { $script:postHit = $false; Say "New message in #item-drops ($(($p -split '\|')[0])). Checking the catalog fast." Cyan; $post = $p; $script:swordAt = (Get-Date).AddSeconds(-7); $fastUntil = (Get-Date).AddSeconds(90); $warmUntil = (Get-Date).AddMinutes(10); $lastRefresh = [datetime]::MinValue } }

  $fast = (Get-Date) -lt $fastUntil; $warm = (Get-Date) -lt $warmUntil; $every = if ($fast) { 3 } elseif ($warm) { 10 } else { [Math]::Max(4, $cfg.RefreshSeconds) }
  $idle = (Test-Mine) -or [TR.Win]::IdleSeconds() -gt 6
  if ($idle) { $busyAt = $null } elseif (!$busyAt) { $busyAt = Get-Date } elseif (((Get-Date) - $busyAt).TotalSeconds -gt 25 -and !$told['busy']) { $told['busy'] = 1; Say "You're using the mouse or keyboard, so I'm only watching. New drops still get bought right away. The rest goes on once you let go for 6 seconds." Cyan }
  if (!$WatchOnlySeconds -and ((Get-Date) - $lastRefresh).TotalSeconds -gt $(if ($idle) { $every } else { 15 }) -and !$pending.Count -and ($fast -or $idle)) { Open-Newest; $lastRefresh = Get-Date }

  if (!$WatchOnlySeconds -and !$fast -and (Test-JumpDue ((Get-Date) - $lastJump).TotalMinutes $idle $cfg.JumpEveryMinutes)) {
    if (Invoke-Jump) { $lastJump = Get-Date } else { $lastJump = $lastJump.AddMinutes(1) } }

  $s = Get-State $true
  if (!$s) { $blind++; if ($blind -eq 15) { Say "Can't see the Trade Revival menu. Is the game open, not minimized, and still connected?" Red; [Console]::Beep(500, 700) }
    if ($blind -eq 1) { $blindAt = Get-Date }
    if ($Away -and $script:online) { $gh = Get-GameWindow; if ($gh -and (Get-UserGone) -gt 2 -and [TR.Win]::IsIconic($gh)) { [void][TR.Win]::ShowWindow($gh, 9) }
      if (((Get-Date) - $blindAt).TotalMinutes -gt 6 -and (Get-UserGone) -gt 5 -and !$script:noticeAt) { Set-Offline "Couldn't see the Trade Revival menu for 6 minutes." } }
    Pause-Ms 1000; continue }
  $blind = 0; Update-StartMoney $s.balance
  # Someone listed something for next to nothing: go for it before anyone else does.
  if ($script:feedSteal) { $f = $script:feedSteal; $script:feedSteal = $null
    if (!$WatchOnlySeconds) { Say "STEAL: $($f.name) is listed for $($f.price). Going for it." Green; [Console]::Beep(1500, 200)
      $r = Invoke-Snipe { Open-Steal $f } $f.name $cfg; if ($r -eq 'failed') { Say "Didn't get $($f.name) for $($f.price): it was gone or didn't open." Yellow }
      Open-Newest; $lastRefresh = Get-Date; $listAt = Get-Date; $pending = @{}; continue } }
  # No item list for a while: something is in the way. Clear it, and in away mode reopen the game if that doesn't help.
  if (!$listAt -or !$idle -or $WatchOnlySeconds -or ($s.newestOn -and $s.cards.Count -ge 5)) { $listAt = Get-Date; $stuckAt = $null }
  elseif (((Get-Date) - $listAt).TotalSeconds -gt 30 -and (!$stuckAt -or ((Get-Date) - $stuckAt).TotalSeconds -gt 20)) {
    if (!$stuckAt) { Say "Can't get to the item list. Closing whatever is in the way." Yellow; Save-DropShot 'stuck' }
    $stuckAt = Get-Date
    if ($Away -and ((Get-Date) - $listAt).TotalMinutes -gt 4 -and (Get-UserGone) -gt 5) { Close-Roblox; Set-Offline 'Still stuck, so I closed the game to reopen it.'; $listAt = $null; $stuckAt = $null; continue }
    Close-Popup; Open-Newest; $pending = @{}; continue }
  if ($s.newest -and !$s.newestOn -and !$WatchOnlySeconds) { Open-Newest; $pending = @{}; continue }   # sorted some other way: never judge drops from that
  if ($s.newest -and !$WatchOnlySeconds -and !(Test-AtTop $s) -and ((Get-Date) - $topAt).TotalSeconds -gt 10) { $topAt = Get-Date; [void](Move-ToTop $s); $pending = @{}; continue }
  if ($s.cards.Count -ge 5 -and $s.newestOn -and (Test-AtTop $s)) {
    # Take the starting list only when two reads agree, so a half-loaded page isn't used.
    if (!$known) { $names = @($s.cards | ForEach-Object name); $same = ($names -join '|') -eq $first1; $first1 = $names -join '|'; if (!$same) { Pause-Ms 400; continue }
      $known = $names; $front = @($known | Select-Object -First 5); Say "Credits: $($s.balance). Already here, so ignored: $($known -join ', ')" }
    # Copies the game made me wait for.
    $l = @($script:later | Where-Object { (Get-Date) -ge $_.at }) | Select-Object -First 1
    if ($l -and !$WatchOnlySeconds) { $script:later = @($script:later | Where-Object { $_ -ne $l }); $c = $s.cards | Where-Object { $_.inStock -and (Test-Same $_.name $l.name) } | Select-Object -First 1
      if ($c) { Say "Time for the next copy of $($l.name)." Cyan; $c | Add-Member flash 'later' -Force; [void](Buy-Drop $c $false); Open-Newest; $lastRefresh = Get-Date; $listAt = Get-Date; $pending = @{}; continue } }
    Step 'looking for drops'; $drops = @(Find-Drops $s.cards $known $front $handled); $now = @{}
    # Everything listed after a known item is older, so remember it as "not new" for good.
    $hit = $false; foreach ($c in $s.cards) { if (Test-In $c.name $handled) { continue }; if (Test-In $c.name $known) { $hit = $true } elseif ($hit) { $known += $c.name } }
    foreach ($d in $drops) { $k = Get-Key $d.name; $now[$k] = 1
      if (!$pending[$k]) { continue }   # must be read the same way twice in a row
      Say "NEW DROP: $($d.name), $(if ($d.price) { $d.price } else { 'unknown' }) credits, $($d.left) left" Green
      if ($d.odd) { Say "It has no stock count, so I'm leaving that one to you. Go look!" Magenta; [Console]::Beep(1500, 600); $known = @($d.name) + $known; $handled = @($d.name) + $handled; break }
      $why = Get-DropSkip $d.price $s $cfg; $r = 'skipped'   # no price read here: the item page decides
      if ($why) { Say "Skipped: $why" Yellow }
      elseif ($cfg.PracticeMode -or $WatchOnlySeconds) { Say "PRACTICE: would have bought up to $(if ($d.price) { Get-Quantity $d.price $s.balance $cfg.KeepCredits $null $d.left } else { '?' })x $($d.name) at $($d.price) each (fewer if the item has a per-player limit)." Cyan }
      else { $r = Buy-Drop $d ($told["no|$k"] -ge 1); $fastUntil = (Get-Date).AddSeconds(60); [Console]::Beep(900, 200)
        if ($r -in 'failed', 'nosale') { $told[$k] = 1 + $told[$k]; if ($r -eq 'nosale') { $told["no|$k"] = 1 + $told["no|$k"] } }
        if (!$script:online) { break }
        if ($r -eq 'nosale' -and $told[$k] -ge 3) { Say "Giving up on $($d.name): it's really sold out (bugged stock count)." Yellow }
        Open-Newest }
      if ($r -notin 'failed', 'nosale' -or $told[$k] -ge $(if ($r -eq 'failed') { 10 } else { 3 })) { $known = @($d.name) + $known; $handled = @($d.name) + $handled }
      break }
    $pending = $now; Step 'updating the list'
    # That's the sword list: go back to All Items, never learn it as the normal one.
    if (@($s.cards | Where-Object { Test-In $_.name $script:swKnown }).Count -ge 3 -and !$WatchOnlySeconds) { $script:tabNow = ''; Open-Newest; $lastRefresh = Get-Date; continue }
    # Nothing on the page is familiar (it changed a lot while offline): the sold-out ones become the "old" list, and anything in stock above them is a drop.
    if ($s.cards.Count -ge 8 -and !($s.cards | Where-Object { Test-In $_.name $known })) { if (!$allNewAt) { $allNewAt = Get-Date }
      elseif (((Get-Date) - $allNewAt).TotalSeconds -gt 5) { $gone = @($s.cards | Where-Object { !$_.inStock } | ForEach-Object name); if ($gone.Count -lt 3) { $gone = @($s.cards | ForEach-Object name) }
        $known = $gone + $known; $front = @($gone | Select-Object -First 5) + $front; $allNewAt = $null; Say "The first page changed completely, so I learned it again. Sold out: $($gone -join ', ')" Cyan } }
    else { $allNewAt = $null }
    foreach ($n in @(Get-OldSoldOut $s.cards $known $handled (Get-Date))) { $known = @($n) + $known; $front = @($n) + $front }
    $sig = "$($known.Count)|$($handled.Count)|$($front -join '|')|$($script:swKnown.Count)|$($script:swFront -join '|')"
    if (!$WatchOnlySeconds -and ($sig -ne $saved -or (Get-Item $mem -ErrorAction SilentlyContinue).LastWriteTime -lt (Get-Date).AddMinutes(-1))) { @{ known=$known; front=$front; handled=$handled; swords=$script:swKnown; swordFront=$script:swFront } | ConvertTo-Json | Set-Content $mem -Encoding UTF8; $saved = $sig }
    foreach ($c in $s.cards) { if (!$c.inStock -and $c.price -and $c.rap -ge 100 -and $c.price -le $c.rap * $cfg.CheapAlertPercentOfRAP / 100) { $k = "cheap|$(Get-Key $c.name)|$($c.price)"
      if (!$told[$k]) { $told[$k] = 1; Say "CHEAP: $($c.name) is $($c.price), RAP $($c.rap). Take a look." Magenta; [Console]::Beep(1500, 400) } } }
  }
  # Sword skins have their own tab: they rarely drop, so look there every 10 minutes (SwordCheckMinutes, 0 = never), and once or twice right after a Discord post.
  $swordMin = if ($null -ne $cfg.SwordCheckMinutes) { [double]$cfg.SwordCheckMinutes } else { 10 }
  if (!$WatchOnlySeconds -and $swordMin -gt 0 -and $script:online -and $known -and $s.newest -and !$pending.Count -and ($fast -or $idle) -and ((Get-Date) - $script:swordAt).TotalSeconds -gt $(if ($fast) { [Math]::Min(45, $swordMin * 60) } else { $swordMin * 60 })) {
    Step-Swords $cfg; $lastRefresh = [datetime]::MinValue; $listAt = Get-Date; $pending = @{}; continue }
  # Drops come first: only look for cheap resales when no drop is being chased.
  if (!$WatchOnlySeconds -and !$fast -and $script:online -and $s.newest -and !$pending.Count -and (Find-Snipe $s $idle $cfg)) { Open-Newest; $lastRefresh = Get-Date; $listAt = Get-Date }
  # Every 10 minutes, look through the whole catalog for something worth owning (sooner after finding one).
  elseif (!$WatchOnlySeconds -and !$fast -and $idle -and $script:online -and $s.newest -and $cfg.FairBuyPercentOfRAP -gt 0 -and !$pending.Count -and (Get-Date) -gt $scanAt) {
    $script:scanAgain = $false; $did = Find-CatalogDeal $cfg $post; $scanAt = (Get-Date).AddMinutes($(if ($script:scanAgain) { 10 } else { 20 })); if ($did) { Open-Newest; $lastRefresh = Get-Date; $listAt = Get-Date } }
  Pause-Ms $(if ($pending.Count) { 0 } elseif ($fast) { 100 } else { 300 })
  } catch { if ("$($_.Exception.Message)" -ne 'FLASH') { throw }; $script:hands = $false; $script:quick = $false; $script:tab = 'All Items'; $pending = @{}; $lastRefresh = [datetime]::MinValue; $listAt = Get-Date }   # just bought something the quick way: start over
}
