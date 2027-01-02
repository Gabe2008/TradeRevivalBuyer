# Clicking, buying and Discord checks.
# F6 = bet on the random fighter shown, F7 = bet on the best guess shown. (Not F9: Roblox uses that for its console.)
function Test-BetKey {
  if ([TR.Win]::GetAsyncKeyState(0x75) -ne 0) { $script:betKey = Get-Date; $script:betBest = $false } elseif ([TR.Win]::GetAsyncKeyState(0x76) -ne 0) { $script:betKey = Get-Date; $script:betBest = $true }
  if (!$script:betKey -or !$script:betsOn -or $script:hands -or $script:betting) { return }   # never between moving the mouse and clicking, or while typing
  if (!$script:online) { $script:betKey = $null; Say "I can't see the Trade Revival menu yet, so that key did nothing. Try again in a few seconds." Yellow; return }
  $script:betRuns++; Invoke-Bet $cfg
}
$script:betRuns = 0
$script:beatAt = $null
# Shows away.ps1 that the bot isn't frozen, and keeps the PC and screen from dozing off.
function Send-Beat { if ($script:beatAt -and $script:beatAt.Elapsed.TotalSeconds -lt 20) { return }
  $script:beatAt = [Diagnostics.Stopwatch]::StartNew(); [TR.Win]::StayAwake()
  try { Set-Content "$PSScriptRoot\alive.txt" (Get-Date -Format 's') } catch { }
  if ([TR.Win]::IdleSeconds() -gt 240) { [TR.Win]::mouse_nudge(); $script:mine = [TR.Win]::LastInput() } }
# Minutes since you last touched the mouse or keyboard yourself (the bot's own clicks don't count).
$script:userAt = Get-Date
function Get-UserGone { ((Get-Date) - $script:userAt).TotalMinutes }
$script:lastLook = $null
function Test-Stop {
  # Writes down any time the bot was too busy to listen, so a freeze can be tracked down.
  if ($Away) { if ($script:lastLook -and $script:lastLook.Elapsed.TotalSeconds -gt 4) { $busy = [Math]::Round($script:lastLook.Elapsed.TotalSeconds, 1); $script:lastLook = $null; Step 'x'; Say "(Was busy for $busy seconds: $($script:slowName) took $([Math]::Round($script:slowMs / 1000, 1)).)" DarkGray }
    $script:lastLook = [Diagnostics.Stopwatch]::StartNew(); Step 'after listening'; $script:slowMs = 0 }
  if ($Away) { if (!(Test-Mine) -and [TR.Win]::IdleSeconds() -lt 1) { $script:userAt = Get-Date }; Send-Beat }
  if ([TR.Win]::GetAsyncKeyState(0x77) -ne 0) { Say 'F8 pressed, stopped.' Yellow; exit 88 }
  Test-BetKey; Test-Session; if ($script:flashOn) { Watch-Feed; Step-Flash; if (!$script:hands) { Test-Abort } } }
function Pause-Ms($ms) { $e = [Environment]::TickCount + $ms; while ([Environment]::TickCount -lt $e) { Test-Stop; Start-Sleep -Milliseconds $(if ($script:flashOn) { 15 } else { 40 }) } }
# Was the last thing the mouse or keyboard did the bot's own? Windows can note the bot's click a moment late, and on some PCs that made it think you were at the PC all the time.
function Test-Mine { [Math]::Abs([long][TR.Win]::LastInput() - [long]$script:mine) -le 250 }
# Where the menu is: it can be dragged, and it sits differently on other screens. Starts with the usual spot, then follows the menu.
$script:menu = @{ size=''; box=$null; u=0; wideAt=[datetime]::MinValue }
function Get-Usual($b) { New-Object System.Drawing.Rectangle ([int]($b.Width * .16)), 0, ([int]($b.Width * .62)), ([int]($b.Height * .78)) }
function Get-Zoom($b) {
  $u = $script:menu.u; if (!$u) { $u = $b.Width * .407 }
  if ($u -ge 1300) { if ($script:quick) { 1 } else { 1.3 } } else { [Math]::Min(4, [Math]::Round(1950 / $u, 1)) }
}
# Puts the reading area around the whole menu. Says if that's a different area than before.
function Set-MenuBox($b, $g) {
  $m = $script:menu; $m.u = $g.u; $hx = $g.navCatalog.x - $g.u * .0835; $hy = $g.navCatalog.y; $m.hx = $hx; $m.hy = $hy; $r = if ($m.box) { $m.box } else { Get-Usual $b }
  $x0 = [Math]::Max(0, [int]($hx - $g.u * .19)); $x1 = [Math]::Min($b.Width, [int]($hx + $g.u * 1.2)); $y1 = [Math]::Min($b.Height, [int]($hy + $g.u * .86))
  if ($r.Left -le $x0 -and $r.Right -ge $x1 -and $r.Bottom -ge $y1) { return $false }
  # A bit extra around it. The usual spot stays included, since Roblox shows its own messages there.
  $n = New-Object System.Drawing.Rectangle ([Math]::Max(0, [int]($hx - $g.u * .24))), 0, ([int]($g.u * 1.53)), ([int]($hy + $g.u * .92))
  $m.box = [System.Drawing.Rectangle]::Intersect([System.Drawing.Rectangle]::Union($n, (Get-Usual $b)), (New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height)); $true
}
function Read-Area([System.Drawing.Bitmap]$b) {
  $m = $script:menu; $size = "$($b.Width)x$($b.Height)"; if ($m.size -ne $size) { $m.size = $size; $m.box = $null; $m.u = 0; $m.wideAt = [datetime]::MinValue; $script:newsBox = $null }
  $r = if ($m.box) { $m.box } else { Get-Usual $b }; $zoom = Get-Zoom $b
  $all = @(Read-Words $b $r $zoom); $g = Read-Game $all
  $strip = { param($z) $cut = [int]($b.Height * .16); if ($g) { $cut = [Math]::Min($r.Bottom, [int]($g.navCatalog.y + $g.u * .05)) }
    $s1 = @(Read-Words $b (New-Object System.Drawing.Rectangle $r.X, 0, $r.Width, $cut) $z); $g2 = Read-Game $s1
    if ($g2 -and (!$g -or $null -ne $g2.balance)) { $s1; $all | Where-Object { $_.y -gt $cut } | ForEach-Object { $_.line += 1000; $_ } } }
  # Busy scenery can hide the menu bar from the reader: read just that strip again up close.
  if (!$g) { $a2 = @(& $strip $zoom); if ($a2.Count) { $all = $a2; $g = Read-Game $all } }
  # Still nothing: look over the whole window now and then, in case the menu was moved.
  if (!$g) { $m.box = $null
    if (((Get-Date) - $m.wideAt).TotalSeconds -gt 3) { $m.wideAt = Get-Date; $a2 = @(Read-Words $b (New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height) $(if ($b.Width -lt 2400) { 2 } else { 1 })); $g = Read-Game $a2
      if (!$g) { return $all }; $all = $a2 } else { return $all } }
  if (Set-MenuBox $b $g) { $r = $m.box; $zoom = Get-Zoom $b; $a2 = @(Read-Words $b $r $zoom); $g2 = Read-Game $a2; if ($g2) { $all = $a2; $g = $g2 } }
  # Credits missed: read the top strip again, carefully.
  if ($null -eq $g.balance) { $a2 = @(& $strip $(if ($zoom -lt 1.3) { 1.3 } else { $zoom * 1.2 })); if ($a2.Count) { $all = $a2 } }
  $all
}
# A confirm box is open: read its text again up close, since small text is easily misread. Tries a few sizes until it makes sense.
function Read-BoxClose([System.Drawing.Bitmap]$b, $words) {
  $g = Read-Game $words; if (!$script:boxWant -or !$g -or !$g.boxOpen -or !$g.boxRight) { return $words }
  $w = $script:boxWant; $good = { param($d) $d -and (!$w -or ($d.name -eq $w.name -and (!$w.price -or ($d.qty -eq $w.n -and $d.price -eq $w.n * $w.price)))) }
  if ($w -and (& $good $g.dialog)) { return $words }
  $t = $words | Where-Object { $a = $_; $_.t -eq 'Confirm' -and ($words | Where-Object { $_.t -eq 'Purchase' -and [Math]::Abs($_.y - $a.y) -lt $g.u * .01 }) } | Select-Object -First 1; if (!$t) { return $words }
  $y0 = [int]($t.y + $g.u * .02); $r = [System.Drawing.Rectangle]::Intersect((New-Object System.Drawing.Rectangle ([int]($t.x - $g.u * .012)), $y0, ([int]($g.boxRight - $t.x + $g.u * .012)), ([Math]::Max(20, [int]($g.confirm.y - $g.u * .015 - $y0)))), (New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height))
  if ($r.Width -lt 30 -or $r.Height -lt 10) { return $words }
  $rest = @($words | Where-Object { !($_.x -ge $r.Left - 2 -and $_.x -lt $r.Right -and $_.y -ge $r.Top - 2 -and $_.y -lt $r.Bottom) }); $best = $words
  foreach ($k in 3900, 3000, 2300, 5200) { $z = [Math]::Min(8, [Math]::Max(1, $k / $g.u)); $n = @(Read-Words $b $r $z); foreach ($q in $n) { $q.line += 2000 }
    $try = $rest + $n; $d = (Read-Game $try).dialog; if ($d) { $best = $try }; if (& $good $d) { return $try } }
  $best
}
# The game darkens everything behind a pop-up. The menu bar's blue shows that for sure, even when the pop-up's text can't be read.
function Test-Dim([System.Drawing.Bitmap]$b) { $m = $script:menu; if (!$m.u -or $null -eq $m.hx) { return $false }
  $x = [int]($m.hx - $m.u * .09); $y = [int]$m.hy; if ($x -lt 0 -or $y -lt 0 -or $x -ge $b.Width -or $y -ge $b.Height) { return $false }
  $c = $b.GetPixel($x, $y); $c.R -lt 30 -and $c.G -lt 45 -and $c.B -gt 45 -and $c.B -lt 125 }
# A pop-up is open but nothing in it was recognized: read just the middle of the screen again up close.
function Read-Popup([System.Drawing.Bitmap]$b, $words) {
  if (($words | ForEach-Object t) -join ' ' -match 'Confirm Purchase|Purchase Complete|You got ') { return $words }
  $r = New-Object System.Drawing.Rectangle ([int]($b.Width * .36)), ([int]($b.Height * .36)), ([int]($b.Width * .28)), ([int]($b.Height * .28))
  $n = @(Read-Words $b $r $(if ($b.Width -ge 3000) { 1.7 } else { [Math]::Min(4, 4600 / $b.Width) })); if (!$n.Count) { return $words }; foreach ($q in $n) { $q.line += 3000 }
  @($words | Where-Object { !($_.x -ge $r.Left - 2 -and $_.x -lt $r.Right -and $_.y -ge $r.Top - 2 -and $_.y -lt $r.Bottom) }) + $n
}
function Get-Words([bool]$sort = $false) {
  Test-Stop; $h = Get-GameWindow; if (!$h -or [TR.Win]::IsIconic($h)) { return $null }
  Step 'copying the game picture'; $runs = $script:betRuns; $b = [TR.Win]::Capture($h); Step 'game picture copied'; if (!$b) { return $null }
  try {
    $r = @{ words = @(Read-BoxClose $b @(Read-Area $b)); w = $b.Width; h = $b.Height; newestOn = $true }
    $r.dim = Test-Dim $b; if ($r.dim) { $r.words = @(Read-Popup $b $r.words) }
    if ($sort) { $g = Read-Game $r.words; if ($g -and $g.newest) { $r.newestOn = Test-NewestOn $b $g; $r.barTop = Test-BarTop $b $g } }
    if ($script:watchNews -and !$script:buying -and $script:online) { Find-NewsDrop $b }
    if ($script:betRuns -eq $runs) { return $r } } finally { $b.Dispose() }
  Get-Words $sort   # a bet was placed while reading, so this picture is old: look again
}
# The Newest button is dark blue while the catalog is sorted by it, and gray otherwise.
function Test-NewestOn([System.Drawing.Bitmap]$bmp, $g) { $c = $bmp.GetPixel([int]($g.newest.x - $g.u * .012), [int]($g.newest.y + $g.newest.h / 2)); $c.B - $c.R -gt 50 }
# Is the catalog's scrollbar at the very top? (Scrolling by exact rows looks the same as the top otherwise.) No answer = no scrollbar found.
function Test-BarTop([System.Drawing.Bitmap]$bmp, $g) {
  $x = [int]($g.navCatalog.x + $g.u * 1.1532); $y0 = $g.navCatalog.y; $hit = $null
  for ($f = .176; $f -lt .8; $f += .004) { $y = [int]($y0 + $g.u * $f); if ($x -ge $bmp.Width -or $y -ge $bmp.Height) { break }
    $c = $bmp.GetPixel($x, $y); if ($c.R -gt 180 -and $c.R -lt 230 -and [Math]::Abs($c.R - $c.B) -lt 6) { $hit = $f; break } }
  if ($hit) { $hit -lt .181 }
}
# If your credits still can't be read, use the amount from the last few minutes. The game itself never lets you spend more than you have.
$script:credits = $null; $script:creditsAt = [datetime]::MinValue
function Set-Credits($g) {
  $old = $false
  if ($null -ne $g.balance) { $script:credits = $g.balance; $script:creditsAt = Get-Date } elseif ($null -ne $script:credits -and ((Get-Date) - $script:creditsAt).TotalMinutes -lt 10) { $g.balance = $script:credits; $old = $true }
  elseif ($Away -and !$g.dialog -and ((Get-Date) - $script:creditsAt).TotalMinutes -gt 1 -and (!$script:credWarn -or ((Get-Date) - $script:credWarn).TotalMinutes -gt 30)) { $script:credWarn = Get-Date; Say "Can't read your credits. For new drops I'll try to buy 1 anyway. (Saved a picture in drop-problems.)" Yellow; Save-DropShot 'nocredits' }
  $g | Add-Member balanceOld $old -Force
}
function Get-State([bool]$sort = $false) {
  $r = Get-Words $sort; if (!$r) { return $null }
  if (Test-DisconnectBox $r.words $r.w $r.h) { Set-Offline 'Roblox shows a Disconnected message.'; return $null }
  if ($Away) { Update-Notice $r.words $r.w $r.h }
  Step 'understanding the page'; $g = Read-Game $r.words; Step 'page understood'; if ($g -and $g.waitSec) { $script:coolAt = (Get-Date).AddSeconds($g.waitSec + .2) }; if ($g) { $g | Add-Member newestOn ($null -eq $r.newestOn -or $r.newestOn) -Force; $g | Add-Member barTop $r.barTop -Force; $g | Add-Member dim ([bool]$r.dim) -Force; Set-Credits $g }; $g
}
# While offline: press Reconnect if it's a restart, and wait for the Trade Revival menu. Returns $true once back in.
function Wait-Back {
  $r = Get-Words; if (!$r) { return $false }
  if (Test-DisconnectBox $r.words $r.w $r.h) { $script:seenMenu = 0
    if ($Away) { $box = ($r.words | Where-Object { $_.x -gt $r.w * .3 -and $_.x -lt $r.w * .7 -and $_.y -gt $r.h * .25 -and $_.y -lt $r.h * .72 } | ForEach-Object t) -join ' '
      if ((Get-BoxVerdict $box) -eq 'stop') { $script:stopSeen++; if ($script:stopSeen -ge 3) { Stop-Program "Roblox says: $box. That's not a restart, so I'm staying out." }; return $false } else { $script:stopSeen = 0 } }
    $re = $r.words | Where-Object { $_.t -match '^Reconnect$' } | Select-Object -Last 1
    if ($re -and $script:reTry -lt 8 -and (Get-Date) -gt $script:reNext -and (Test-CanReconnect (($r.words | ForEach-Object t) -join ' '))) {
      $script:reTry++; $script:reNext = (Get-Date).AddSeconds(15); Say "Pressing Reconnect (try $($script:reTry))."
      $script:online = $true; try { [void](Click-Word $re) } finally { $script:online = $false } }
    return $false }
  if (((Get-Date) - $script:offAt).TotalSeconds -lt 3 -or !(Read-Game $r.words)) { $script:seenMenu = 0; return $false }
  $script:seenMenu++
  if ($script:seenMenu -lt 3) { return $false }
  $script:online = $true; $true
}
# Closes a leftover popup without ever pressing Confirm or Buy.
function Close-Popup {
  # Button unread: click where it sits in the game's own pop-ups (in the other kinds that spot is empty).
  $spots = @(.2, .2), @(0, .13), @(0, .2), @(.2, .2)
  for ($i = 0; $i -lt 5; $i++) {
    $r = Get-Words; if (!$r -or ($i -and !$r.dim)) { return }
    if (($r.words | ForEach-Object t) -join ' ' -match 'Bet on|Place Bet') { return }   # that one is yours
    $x = $r.words | Where-Object { $_.t -match '^(OK|Okay|Close|Cancel|Dismiss)[.!]?$' -and $_.y -gt $r.h * .4 -and $_.x -gt $r.w * .3 -and $_.x -lt $r.w * .75 } | Select-Object -Last 1
    if ($x -and $i -lt 3) { [void](Click-Word $x) }
    elseif ($r.dim) { $v = if ($script:boxWide) { $script:boxWide } else { $r.w * .2 }; $q = $spots[$i % 4]; [void](Click-At ($r.w / 2 + $v * $q[0]) ($r.h / 2 + $v * $q[1])) }
    else { return }
    Pause-Ms 250 }
}
function Set-Front($h) {
  for ($i = 0; $i -lt 5 -and [TR.Win]::GetForegroundWindow() -ne $h; $i++) { if ($i -ne 1) { [TR.Win]::TapAlt() }; if ($i) { [TR.Win]::ForceFront($h) } else { [void][TR.Win]::SetForegroundWindow($h) }; $e = [Environment]::TickCount + 150; while ([Environment]::TickCount -lt $e -and [TR.Win]::GetForegroundWindow() -ne $h) { Start-Sleep -Milliseconds 10 } }
  [TR.Win]::GetForegroundWindow() -eq $h
}
function Click-At($x, $y) { $was = $script:hands; $script:hands = $true; try { Click-Now $x $y } finally { $script:hands = $was } }
function Click-Now($x, $y) {
  Test-Stop; if ($script:flashOn) { Test-Abort }; if (!$script:online) { return $false }
  $h = Get-GameWindow
  if (!$h -or !(Set-Front $h)) { if (!$script:frontAt -or ((Get-Date) - $script:frontAt).TotalMinutes -gt 2) { $script:frontAt = Get-Date; Say "Couldn't bring Roblox to the front, so nothing was clicked. If the screen is locked or a window that runs as administrator is open, that blocks me. Clicking on Roblox once helps." Red }; return $false }
  $o = [TR.Win]::Origin($h); $px = [int]($o.X + $x); $py = [int]($o.Y + $y); [TR.Win]::SlideTo($px, $py); Pause-Ms 40
  # Never click anything but the game: if another window covers this spot, lift the game above it or don't click.
  if ([TR.Win]::TopAt($px, $py) -ne $h) { [TR.Win]::Raise($h); Start-Sleep -Milliseconds 120
    if ([TR.Win]::TopAt($px, $py) -ne $h) { if (!$script:coverAt -or ((Get-Date) - $script:coverAt).TotalMinutes -gt 5) { $script:coverAt = Get-Date; Say 'Another window is covering that spot in the game, so I did not click.' Yellow }; return $false } }
  [TR.Win]::Click(); $script:mine = [TR.Win]::LastInput(); $true
}
function Click-Word($w) { Click-At ($w.x + $w.w / 2) ($w.y + $w.h / 2) }
function Set-Quantity($box, [int]$n, [bool]$enter = $true, [int]$settle = 250) {
  $was = $script:hands; $script:hands = $true
  try {
  if (!(Click-Word $box)) { return $false }
  Pause-Ms $settle; if ([TR.Win]::GetForegroundWindow() -ne (Get-GameWindow)) { return $false }
  if ($enter -and $settle -lt 250) { [TR.Win]::TypeQuick($n) } elseif ($enter) { [TR.Win]::TypeNumber($n) } else { [TR.Win]::TypeDigits($n) }; $script:mine = [TR.Win]::LastInput(); Pause-Ms 120; $true
  } finally { $script:hands = $was }
}
# While waiting, two out of three looks are quick ones (less than half the time), the third is a careful one.
$script:quick = $false
function Wait-State([scriptblock]$ok, $ms = 4000) {
  $e = [Environment]::TickCount + $ms; $look = 0
  do { $look++; $script:quick = $look % 3 -ne 0; try { $s = Get-State } finally { $script:quick = $false }
    if ($s -and (& $ok $s)) { return $s }; Pause-Ms 30 } while ([Environment]::TickCount -lt $e)
}
# The catalog keeps its scroll position even after reopening, and new drops only show at the very top.
function Test-AtTop($s) { if ($s.barTop -eq $false) { return $false }; if (!$s.cards.Count) { return $true }; @($s.cards | Where-Object { [Math]::Abs(($_.cy - $s.newest.y) / $s.u - .157) -lt .02 }).Count -gt 0 }
function Move-Grid($s, [int]$wheel, [int]$times) {   # the wheel only scrolls what's under the mouse
  $h = Get-GameWindow; if (!$h -or !(Set-Front $h)) { return }
  $o = [TR.Win]::Origin($h); $was = $script:hands; $script:hands = $true
  try { [void][TR.Win]::SetCursorPos([int]($o.X + $s.newest.x), [int]($o.Y + $s.newest.y + $s.u * .3)); [TR.Win]::mouse_nudge()
    for ($i = 0; $i -lt $times; $i++) { [TR.Win]::Wheel($wheel); Start-Sleep -Milliseconds 15 }; $script:mine = [TR.Win]::LastInput() } finally { $script:hands = $was }
}
function Move-ToTop($s) {
  for ($i = 0; $i -lt 5 -and $s -and $s.newest -and !(Test-AtTop $s); $i++) { Move-Grid $s 240 25; Pause-Ms 350; $s = Get-State $true }
  $s
}
# Which tab the catalog should show. The game remembers the last one (even one you clicked) and doesn't mark it, so it's clicked again unless nobody touched the PC since the last time.
$script:tab = 'All Items'; $script:tabNow = ''; $script:tabInput = $null
function Get-Quick([bool]$sort = $false) { $was = $script:quick; $script:quick = $true; try { Get-State $sort } finally { $script:quick = $was } }
function Get-Tab($s, [string]$name) {
  if (!$s.navCatalog -or !$s.u) { return }
  [pscustomobject]@{ t=$name; x=$s.navCatalog.x - $s.u * .2; y=$s.navCatalog.y + $s.u * $(if ($name -eq 'Sword Skins') { .3815 } else { .17 }); w=$s.u * .044; h=$s.u * .0145 }
}
# Refresh = close the catalog, open it again, and make sure it's on the right tab and sorted by Newest.
function Open-Newest {
  $same = $script:tabNow -eq $script:tab -and $null -ne $script:mine -and (Test-Mine); $script:tabNow = ''
  $s = Get-Quick; if (!$s) { return }
  # A box left open covers everything, so close it first (never with Confirm).
  if ($s.dialog -or $s.done -or $s.cancel -or $s.dim) { if ($s.done -and $s.close) { [void](Click-Word $s.close) } elseif ($s.cancel) { [void](Click-Word $s.cancel) } else { Close-Popup }
    Pause-Ms 300; $s = Get-State; if ($s.dim) { Close-Popup; $s = Get-State }; if (!$s -or $s.dialog -or $s.done -or $s.cancel -or $s.dim) { return } }
  if ($s.newest -or $s.back) {
    if (!(Click-Word $s.closeX)) { return }
    $c = Wait-State { param($q) !$q.newest -and !$q.back } 1500
    if ($c) { $s = $c } }
  if (!$s.newest) { if (!$s.navCatalog -or !(Click-Word $s.navCatalog)) { return }; $s = Wait-State { param($q) $q.newest } }
  if ($s -and $s.newest) { $t = Get-Tab $s $script:tab; if ($t -and !$same) { $same = Click-Word $t; Pause-Ms 200 } }
  # Click Newest and make sure it took: any other order would make old items look like new drops.
  for ($i = 0; $i -lt 3 -and $s -and $s.newest; $i++) { [void](Click-Word $s.newest); Pause-Ms 350; $s = Get-Quick $true; if ($s -and $s.newestOn -ne $false) { if ($same) { $script:tabNow = $script:tab }; break } }
  if ($s -and $s.newest) { [void](Move-ToTop $s) }
}
# The game itself still sells it: it says resale isn't open yet, or shows copies left without any sold-out sign.
function Test-InStock($q) { ($null -eq $q.pageLeft -or $q.pageLeft -gt 0) -and ($q.resaleClosed -or ($q.pageLeft -gt 0 -and !$q.soldOut)) }
# Keeps a picture of a drop that couldn't be bought (the last 20), so the reason can be checked later.
function Save-DropShot([string]$name) {
  try { $dir = "$PSScriptRoot\drop-problems"; New-Item -ItemType Directory -Force $dir | Out-Null; $b = [TR.Win]::Capture((Get-GameWindow)); if (!$b) { return }
    try { Save-Small $b "$dir\$(Get-Date -Format 'MM-dd HH-mm-ss') $(Get-Key $name).jpg" } finally { $b.Dispose() }
    Get-ChildItem "$dir\*.jpg" | Sort-Object LastWriteTime -Descending | Select-Object -Skip 20 | Remove-Item } catch { }
}
# Copies to ask for: what credits, limit and stock allow, minus what the drop rule holds back.
$script:gotCopies = @{}; $script:dropBudget = @{}; $script:boxPrice = @{}
$script:boxOnly = @{}   # drops whose price was read wrong somewhere: only the confirm box counts for those (0 = its price isn't known yet)
$script:resets = @{}; $script:singles = @{}; $script:typeFails = 0   # drops where typing an amount didn't work: those are bought one at a time. After 2 of them, every drop is.
$script:blindOk = @{}   # drops where buying 1 without knowing your credits worked
# An unreadable box still has to show this item's name somewhere, before 1 copy is bought.
function Test-BoxIs($s, [string]$name) {
  if ($s.boxOne) { return (Test-Same $s.boxOne $name) -or (Test-Near $s.boxOne $name) }
  $all = Get-Key $s.boxText; $words = @($name -split '\s+' | ForEach-Object { Get-Key $_ } | Where-Object { $_.Length -ge 3 }); if (!$words.Count) { $words = @(Get-Key $name) }
  $have = @($s.boxText -split '\s+' | ForEach-Object { Get-Key $_ }); @($words | Where-Object { $x = $_; $all.Contains($x) -or ($have | Where-Object { Test-Near $_ $x }) }).Count -ge [Math]::Ceiling($words.Count / 2)
}
# Can't afford a drop? Only believe that when a second look at your credits says the same.
function Get-DropSkip($price, $s, $cfg) {
  if (!$price -or $null -eq $s.balance) { return }
  $why = Get-Skip $price $s.balance $cfg; if (!$why) { return }
  $q = Get-State; if (!$q -or $q.balance -ne $s.balance) { return }; $why
}
function Get-Most($price, $page, $cfg, [string]$name) {
  $n = Get-Quantity $price $page.balance $cfg.KeepCredits $page.canBuy $page.pageLeft; $cap = Get-DropCap $price $page.pageTotal $cfg
  if ($null -ne $cap) { $n = [Math]::Min($n, [Math]::Max(0, $cap - [int]$script:gotCopies[(Get-Key $name)])) }
  # The budget is set once per drop, so buying in several rounds can't stretch it. At least one copy, unless it's a pricey one that isn't rare.
  $k = Get-Key $name; if ($null -eq $script:dropBudget[$k]) { $script:dropBudget[$k] = Get-DropBudget $page.balance $page.pageTotal $cfg $price }
  $room = [Math]::Floor($script:dropBudget[$k] / $price); if ($price -le $cfg.DropBigPrice -or (Test-Rare $page.pageTotal $cfg)) { $room = [Math]::Max(1, $room) }
  $n = [Math]::Min($n, [Math]::Max(0, $room - [int]$script:gotCopies[$k]))
  [int]$n
}
# Opens an item from the catalog. While a drop is selling fast its card keeps changing and the game can miss a click,
# so if the catalog is still showing, find the card again (it may have moved) and click it again right away.
function Open-Card($card) {
  if ($card.feed) {   # straight from the News Feed: find the link again right before clicking, since the feed keeps moving
    for ($i = 0; $i -lt 2; $i++) { $h = Get-GameWindow; if (!$h -or !(Set-Front $h)) { return $null }; $b = [TR.Win]::Capture($h); if (!$b) { return $null }
      try { $l = Get-News $b | Where-Object { Test-Same $_.name $card.name } | Select-Object -First 1 } finally { $b.Dispose() }
      if (!$l -or !(Click-Word $l.link)) { return $null }
      $s = Wait-State { param($q) $q.buy -and $q.title -and (Test-Title $q.title $card.name) } 1800; if ($s) { return $s } }
    return $null }
  $c = $card; $end = [Environment]::TickCount + 15000
  for ($try = 1; $try -le 8 -and [Environment]::TickCount -lt $end; $try++) {
    # Every other try clicks the name under the picture instead.
    if (!(Click-At $c.cx $(if ($try % 2 -eq 0 -and $c.y) { $c.y - ($c.y - $c.cy) * .42 } else { $c.cy }))) { return $null }
    $s = Wait-State { param($q) $q.buy -or $q.back } 700
    if (!$s) { $q = Get-State; if ($q -and !$q.newest) { $s = Wait-State { param($q) $q.buy -or $q.back -or $q.newest } 4000 } elseif ($q) { $s = $q } }
    if ($s -and ($s.buy -or $s.back)) { if ($try -gt 1) { Say "($($card.name) opened on click $try.)" DarkGray }; return $s }
    if (!$s) { return $null }
    $again = $s.cards | Where-Object { Test-Same $_.name $card.name } | Select-Object -First 1
    if ($again) { if (!$again.inStock -and $null -eq $again.left -and !$again.odd) { Say "$($card.name) sold out before its page opened." Yellow; return $null }; $c = $again }
  }
}
function Test-Loaded($q) { $null -ne $q.pageLeft -and $q.limitRead }
# Opens the item, checks it, and only confirms if the game's own box shows the same item, quantity and total.
$script:boxWide = $null
# Items sold one at a time have no number box, and some make you wait between copies.
$script:oneEach = @{}; $script:gap = @{}; $script:lastGot = @{}; $script:coolAt = [datetime]::MinValue; $script:later = @()
# Is the number box really there? (Its label wasn't readable, so its place was only worked out.)
function Test-QtyBox($box) {
  if (!$box.guess) { return $true }; $h = Get-GameWindow; $b = if ($h) { [TR.Win]::Capture($h) }; if (!$b) { return $true }; $u = $script:menu.u
  try { foreach ($z in 2, 3) { $r = [System.Drawing.Rectangle]::Intersect((New-Object System.Drawing.Rectangle ([int]($box.x - $u * .1)), ([int]($box.y - $u * .015)), ([int]($u * .17)), ([int]($u * .045))), (New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height)); if ($r.Width -lt 20 -or $r.Height -lt 8) { return $true }
      if (@(Read-Words $b $r ([Math]::Min(6, [Math]::Max(1, $z * 1500 / $u))) | Where-Object { $_.t -match '^[QO0]t[yv]|^\d+$' }).Count) { return $true } } } finally { $b.Dispose() }
  $false
}
# Waits until the next copy may be bought. Uses the time the game shows. If none is readable, it uses what it learned from the last tries.
# ready, queue (another drop was announced), or later (too long to stand around for).
function Wait-Turn([string]$k) {
  $told = $false; $until = if ($script:gap[$k] -and $script:lastGot[$k]) { $script:lastGot[$k].AddSeconds($script:gap[$k]) } else { [datetime]::MinValue }; if ($script:coolAt -gt $until) { $until = $script:coolAt }
  while ((Get-Date) -lt $until -and $script:online) { $left = ($until - (Get-Date)).TotalSeconds
    if ($left -gt 90) { return 'later' }; if (!$told -and $left -gt 2) { $told = $true; Say "The next copy can be bought in about $([Math]::Ceiling($left)) seconds. Waiting here." Cyan }
    if ($script:queue -and $script:queue.Count) { return 'queue' }
    Pause-Ms ([int][Math]::Max(30, [Math]::Min(250, $left * 1000))) }
  'ready'
}
# After pressing Confirm: waits until the game says how it went. While the button says "Buying..." the game is only slow, so keep waiting.
function Wait-Result($page, [int]$n) {
  $t = [Diagnostics.Stopwatch]::StartNew(); $look = 0; $again = $false; $calm = $null; $blur = 0; $end = 7000; $q = $null
  while ($t.ElapsedMilliseconds -lt $end) { $look++; $script:quick = $look % 2 -eq 1; try { $q = Get-State } finally { $script:quick = $false }
    if ($q) { $ms = $t.ElapsedMilliseconds
      if ($q.done) { return $q }
      # You own more of it than before: it worked, whatever the pop-up says.
      if ($null -ne $page.own -and $null -ne $q.own -and $q.own -gt $page.own -and $q.own -le $page.own + $n) { $q.done = $true; return $q }
      if ($q.waitSec -and !$q.busy -and !$q.boxOpen -and !$q.buy -and $ms -gt 1500) { return $q }   # the game says to wait first
      if ($q.busy) { $end = 20000; $calm = $null; if (!$script:flashing -and $script:queue -and $script:queue.Count -and $ms -gt 1500) { return $q } }   # another drop is waiting
      elseif ($q.boxOpen) { $calm = $null; if (!$again -and $ms -gt 1500) { $again = $true; [void](Click-Word $q.confirm) } }   # the click got lost
      elseif ($q.dim) { $calm = $null; if (++$blur -ge 4) { return $q } }   # some other message, like "failed"
      else { $blur = 0; if ($null -eq $calm) { $calm = $ms }; if (($q.gone -and $ms - $calm -gt 800) -or ($q.buy -and $ms - $calm -gt 3000)) { return $q } } }
    Pause-Ms 30 }
  $q
}
function Buy-Item($card, [bool]$real, [bool]$justOne = $false) { try { Buy-Now $card $real $justOne } finally { $script:boxWant = $null } }
function Buy-Now($card, [bool]$real, [bool]$justOne) {
  $clock = [Diagnostics.Stopwatch]::StartNew(); $tPage = 0; $tBox = 0
  $s = if ($card.here) { $card.here } else { Open-Card $card }
  if (!$s) { Say "Couldn't open $($card.name)$(if ($card.feed) { ' from the News Feed, trying the catalog' })." Yellow; return 'failed' }
  # Usually everything is there on the first look. A price that stays unreadable isn't worth waiting for if it's known already.
  if (!($s.buy -and $s.title -and $s.price)) { $s = Wait-State { param($q) $q.buy -and $q.title -and $q.price } $(if ($script:boxPrice[(Get-Key $card.name)]) { 400 } else { 1200 }) }
  # Price or name unreadable on the page: carry on, the confirm box shows both.
  if (!$s) { $s = Wait-State { param($q) $q.buy -or $q.maxed } 3000 }
  if ($s -and !$s.buy -and $s.maxed) { Say "You already own the most copies of $($card.name) the game allows." Yellow; return 'skipped' }
  # The Buy button shows up before the "482 of 1000 remaining, you can buy 20 more" lines. Buying before those are there means buying just 1.
  if ($s -and !(Test-Loaded $s)) { $m = Wait-State { param($q) $q.buy -and (Test-Loaded $q) } 2500; if ($m) { if (!$m.title) { $m.title = $s.title }; if (!$m.price) { $m.price = $s.price }; $s = $m } }
  if (!$s) { Say "No Buy button for $($card.name) (it may have sold out)." Yellow; return 'failed' }
  # The stock line can load a moment after the Buy button, so give it time before judging.
  if (!(Test-InStock $s)) { $more = Wait-State { param($q) $q.buy -and (Test-InStock $q) } 3000; if ($more) { $s = $more } }
  if (!$s.title) { $s.title = $card.name }; if (!$s.price) { $s.price = if ($card.price) { $card.price } else { $script:boxPrice[(Get-Key $card.name)] } }
  $full = $s.title   # the page has the whole name; the confirm box must match it
  if (Test-CutName $full $card.name) { $full = $card.name }   # unless the page cut it short
  if (!(Test-Title $s.title $card.name)) { Say "Opened '$($s.title)' instead of '$($card.name)', backing out." Red; return 'failed' }
  if (!(Test-InStock $s)) { Say "NOT buying $($card.name): its page doesn't prove it's in stock (sold out or resale)." Yellow; if ($s.pageLeft -eq 0 -or ($s.soldOut -and $null -eq $s.pageLeft)) { return 'skipped' }; return 'failed' }
  if ($card.price -and $card.price -ne $s.price) { Say "The catalog said $($card.price) but the page says $($s.price), so I'm going by the confirm box." Yellow; $s.price = $null }
  $bk = Get-Key $card.name; if ($script:boxOnly.ContainsKey($bk)) { $s.price = if ($script:boxOnly[$bk]) { $script:boxOnly[$bk] } }
  # A drop I started on stays a drop until I'm done with it, even if it has joined the list of known items meanwhile.
  if ($real -and !$script:isDrop[$bk] -and ($known | Where-Object { (Test-Same $_ $card.name) -or (Test-Same $_ $full) })) { Say "NOT buying $($card.name): it isn't new." Yellow; return 'skipped' }
  if ($null -eq $s.balance) { $q = Get-State; if ($q) { $s.balance = $q.balance } }
  # Never lose a drop over that: buy 1 first, and go on only if that worked. The game itself refuses anything you can't afford.
  $guess = $null -eq $s.balance; $first = $guess -and !($script:blindOk[(Get-Key $full)] -and $s.price -and $s.price -le $cfg.DropBigPrice)
  if ($guess) { $s.balance = if ($first) { [long]::MaxValue } else { [long]$cfg.DropSpendRare }; if ($first) { Say "Can't read your credits, so I'm trying to buy 1." Yellow } }
  $why = if ($s.price) { Get-Skip $s.price $s.balance $cfg }; if ($why) { Say "Skipped $($card.name): $why" Yellow; return 'skipped' }
  $expect = $s.price; $page = $s; $tPage = $clock.ElapsedMilliseconds
  $most = if ($expect -and !$first) { Get-Most $expect $s $cfg $full } elseif ($s.canBuy -eq 0) { 0 } else { 1 }
  $cap = if ($expect) { Get-DropCap $expect $s.pageTotal $cfg }
  if ($null -ne $cap -and $real) { $has = [int]$script:gotCopies[(Get-Key $full)]; if ($has -ge $cap) { return 'skipped' }
    if (!$has) { Say "$($card.name) costs over $($cfg.DropBigPrice) ($(if ($s.pageTotal) { $s.pageTotal } else { 'unknown' }) made), so buying $cap at most." } }
  if ($most -lt 1 -and $expect -and (Get-Quantity $expect $s.balance $cfg.KeepCredits $s.canBuy $s.pageLeft) -ge 1) {
    if (!$script:gotCopies[(Get-Key $full)]) { Say "Skipped $($card.name): $expect credits is over a quarter of what you have, and it isn't rare." Yellow }; return 'skipped' }
  if ($most -lt 1) { Say "Skipped $($card.name): the game won't let you buy any more of it." Yellow; return 'skipped' }
  if ($page.qtyBox -and $most -gt 1 -and !$justOne -and ($script:oneEach[$bk] -or !(Test-QtyBox $page.qtyBox))) { $page.qtyBox = $null }
  $many = $most -gt 1 -and !$justOne; if ($many -and !$page.qtyBox) { if (!$script:oneEach[$bk]) { Say "$($card.name) has no number box, so I'm buying them one at a time." Cyan }; $script:oneEach[$bk] = 1 }
  if (!$page.qtyBox -or $justOne) { $most = 1 }
  # Type the amount once. If that doesn't work, buy single copies as fast as possible instead (Buy-Drop keeps going until it has enough).
  # The game sometimes puts the amount back to 1. Then that 1 gets bought right away, and typing gets one more chance on the next purchase.
  if ($script:resets[$bk] -ge 2) { $script:oneEach[$bk] = 1 }   # the amount never sticks: really a one-at-a-time item
  $solo = $script:singles[$bk] -or $script:resets[$bk] -ge 2 -or $script:typeFails -ge 2; $left = $false
  $ok = $false; $script:more = $false; $try = 0
  foreach ($n in $(if (!$page.qtyBox) { ,1 } elseif ($most -eq 1 -or $solo) { 1, 1 } else { $most, 1 })) { $try++
    if ($try -eq 2 -and $most -gt 1 -and !$solo) { $script:singles[$bk] = 1; Say "Typing $most didn't work, so I'm buying them one at a time." Yellow }
    # The box already says 1, so there's nothing to type for a single copy.
    if ($page.qtyBox -and ($n -gt 1 -or $left) -and !(Set-Quantity $page.qtyBox $n $true $(if ($try -gt 1) { 400 } else { 180 }))) { return 'failed' }
    $script:boxWant = @{ n=$n; name=$full; price=$expect }; if (!(Click-Word $page.buy)) { return 'failed' }
    $script:openSince = $null   # an open box that stays unreadable isn't worth 6 seconds
    $s = Wait-State { param($q) if ($q.boxOpen -and !$q.dialog) { if (!$script:openSince) { $script:openSince = Get-Date } }; ($q.dialog -and $q.confirm -and $q.cancel) -or ($script:openSince -and $q.boxOpen -and ((Get-Date) - $script:openSince).TotalMilliseconds -gt 600) } $(if ($try -eq 1) { 2000 } else { 6000 })
    # The price isn't readable but the amount and the name are: that's enough, since the page already showed the price. Cancelling costs more time than it's worth.
    if ($s -and !$s.dialog -and $n -gt 1 -and $expect -and $s.boxText -match '\w?uy\s+([\dlI|OoSsZzB]{1,4}?)\s?[xX]\s') { $q1 = ConvertTo-Digits $Matches[1]
      if ($q1 -ge 1 -and $q1 -le $n -and (Test-BoxIs $s $full)) { if ($q1 -lt $n) { $script:resets[$bk] = 1 + $script:resets[$bk] }; Say "Can't read the price in the box, buying $q1 anyway." Yellow; $n = [int]$q1; $sum = $expect * $n; $ok = $true; break } }
    if ($s -and !$s.dialog -and $n -gt 1) { $left = $true; Say "The confirm box is open, but I can't read it. Trying again." Yellow; Save-DropShot "box $full"; [void](Click-Word $s.cancel); Pause-Ms 300; continue }
    # One copy, and the box is there but its price can't be read: the name is enough.
    if ($s -and !$s.dialog) {
      if ($s -and !$s.dialog) { if (!(Test-BoxIs $s $full)) { Say "The box says '$($s.boxText)', expected $full. Cancelling." Red; [void](Click-Word $s.cancel); return 'failed' }; Say "Can't read the price in the box, buying 1 anyway." Yellow; $sum = $expect; $ok = $true; break } }
    if (!$s) { Say 'The confirm box did not show up in time.' Red; Save-DropShot "nobox $full"; Close-Popup; $left = $n -gt 1
      # Still on the item: press Buy again right here, with 1 copy, instead of going back to the catalog.
      $q = if ($try -lt 2) { Get-State }; if ($q -and $q.buy -and $q.title -and (Test-Title $q.title $card.name)) { $page.buy = $q.buy; if ($q.qtyBox) { $page.qtyBox = $q.qtyBox }; continue }; return 'failed' }
    $d = $s.dialog
    if (!$expect -and $d.qty -ge 1 -and $d.price -gt 0) { $expect = [long]($d.price / $d.qty); $script:boxPrice[$bk] = $expect; if ((Test-Same $d.name $full) -and $script:boxOnly.ContainsKey($bk)) { $script:boxOnly[$bk] = $expect }; $why = Get-Skip $expect $page.balance $cfg; if ($why) { Say "Skipped $($card.name): $why" Yellow; [void](Click-Word $s.cancel); return 'skipped' }; $most = if ($first) { 1 } else { Get-Most $expect $page $cfg $full }
      if ($most -lt 1) { Say "Skipped $($card.name): saving for rare drops." Yellow; [void](Click-Word $s.cancel); return 'skipped' } }
    $sum = $expect * $n
    for ($look = 1; $look -le 2; $look++) {   # doesn't match: look once more, carefully, before cancelling
    $ok = $d.qty -eq $n -and ($d.price -eq $sum -or $d.price -eq $expect) -and (Test-Same $d.name $full)
    # The game caps how many fit in one purchase (50). Fewer than asked is fine if the total matches that number exactly.
    # Also fine: a number left in the box while buying singles, as long as it isn't more than wanted.
    if (!$ok -and $d.qty -ge 1 -and $d.qty -ne $n -and $d.qty -le $most -and $d.price -eq $expect * $d.qty -and (Test-Same $d.name $full)) { if ($d.qty -lt $n -and $d.qty -lt 50 -and !$solo) { $script:resets[$bk] = 1 + $script:resets[$bk]; Say "Typed $n but the box says $($d.qty), so I'm taking that right away." Yellow }; $n = [int]$d.qty; $sum = $expect * $n; $ok = $true }
    if ($ok -or $look -eq 2) { break }; $q = Get-State; if (!$q -or !$q.dialog -or !$q.confirm -or !$q.cancel) { break }; $s = $q; $d = $s.dialog }
    if ($ok) { break }
    Say "The box says $($d.qty)x $($d.name) for $($d.price), expected ${n}x $($card.name) for $sum. Cancelling." Red
    [void](Click-Word $s.cancel); Pause-Ms 300; $left = $d.qty -ne $n
    if ($d.qty -eq $n -and (Test-Same $d.name $full)) { $script:boxOnly[$bk] = 0 }   # right item, so the price was misread: next try goes by the box
    if ($d.qty -eq $n) { break }   # quantity was right, so the item or price is wrong: don't try again
  }
  if (!$ok) { return 'failed' }
  $tBox = $clock.ElapsedMilliseconds
  if (!$real) { Say "Box checked: ${n}x $($card.name) for $sum. (Page ready after $([Math]::Round($tPage / 1000, 1))s, box after $([Math]::Round($tBox / 1000, 1))s)"; [void](Click-Word $s.cancel); Pause-Ms 300; return 'rehearsed' }
  # Go again if more are allowed. "1" can also mean the limit wasn't readable, so check that once more too.
  $script:more = $n -lt $most -or (!$solo -and !$script:singles[$bk] -and $most -eq 1 -and $page.canBuy -eq 1 -and $page.pageLeft -gt 1 -and !$justOne -and !$script:oneMore); $script:oneMore = $most -eq 1
  if ($script:oneEach[$bk]) { $script:more = $many }
  if ($first) { $script:more = !$justOne -and $expect -and $expect -le $cfg.DropBigPrice -and $page.canBuy -ne 1 -and $page.pageLeft -ne 1; $script:oneMore = $false }
  if (!(Click-Word $s.confirm)) { return 'failed' }
  $gk = Get-Key $full; $script:gotCopies[$gk] = [int]$script:gotCopies[$gk] + $n   # counted as soon as it's confirmed, so it can never go over
  $s = Wait-Result $page $n
  if ($s -and !$s.done -and $s.dim) { Save-DropShot "message $full" }
  if (!$s -or !$s.done) {
    # After a restart the stock count can be wrong. Your credits show whether it really went through.
    Close-Popup; $st = Get-State
    if ($null -ne $page.own -and $null -ne $st.own) { $more = $st.own - $page.own
      if ($more -ge 1 -and $more -le $n) { $script:gotCopies[$gk] += $more - $n; if ($more -lt $n) { $script:more = $true }; Say "BOUGHT ${more}x $($card.name) (you now own $($st.own))" Green; [Console]::Beep(1200, 120); return 'bought' }
      if ($more -eq 0 -and !$st.busy) { $script:gotCopies[$gk] -= $n; $script:onSale = [bool]($st.buy -or $st.waitSec); Say "$($card.name): the purchase didn't go through$(if ($st.gone) { ', it sold out first' })." Yellow; return 'nosale' } }
    $now = if (!$st.balanceOld -and !$guess) { $st.balance }; $was = $page.balance
    if ($null -ne $now -and $now -lt $was -and $now -le $was - $sum * .5) { Say "BOUGHT ${n}x $($card.name) (credits went from $was to $now)" Green; [Console]::Beep(1200, 300); return 'bought' }
    if ($null -ne $now -and $now -ge $was -and $sum -ge 2000) { Say "$($card.name) says it's in stock, but the purchase didn't go through." Yellow; $script:gotCopies[$gk] -= $n; return 'nosale' }
    Say "Clicked Confirm on $($card.name) but never saw 'Purchase Complete'. Check your inventory." Red; return 'unsure' }
  if ($s.close) { [void](Click-Word $s.close); Pause-Ms 200 } elseif ($s.dim) { Close-Popup }
  $script:blindOk[$gk] = 1
  if ($n -gt 1 -and !$script:singles[$bk]) { $script:typeFails = 0 } elseif ($script:singles[$bk] -eq 1) { $script:singles[$bk] = 2; $script:typeFails++ }   # singles worked where typing didn't
  if (!$sum) { Say "BOUGHT 1x $($card.name) (couldn't read the price)" Green; [Console]::Beep(1200, 120); return 'bought' }
  Say "BOUGHT ${n}x $($card.name) for $sum total ($expect each, confirmed after $([Math]::Round($tBox / 1000, 1))s)" Green; [Console]::Beep(1200, 120); 'bought'
}
# Buys a drop, then goes again on the same page until your credits, the limit or the stock runs out (one purchase only holds so many).
$script:isDrop = @{}
function Add-Drop([string]$name) {
  $script:isDrop[(Get-Key $name)] = $name
  if ($script:queue) { foreach ($x in @($script:queue | Where-Object { (Test-Same $_.name $name) -or (Test-CutName $name $_.name) })) { $script:queue.Remove($x) } }   # the same drop, waiting in line a second time
}
function Buy-Drop($d, [bool]$one) {
  Add-Drop $d.name; $lost = 0; $paced = 0; $script:buying = $true; $script:oneMore = $false; $script:onSale = $false
  try { $quick = if ($d.flash) { $d.flash } elseif ($script:flashOn -and !$one -and !$d.here) { Invoke-Flash $d } else { '' }
    if ($quick -eq 'skipped') { return 'skipped' }
    if ($quick -eq 'bought') { $script:more = $true; $r = 'bought' } else { $r = Buy-Item $d $true $one }; $k = Get-Key $d.name; $got = $r -eq 'bought'; $miss = 0; if ($got) { $script:lastGot[$k] = Get-Date }; $clock2 = [Diagnostics.Stopwatch]::StartNew()
    # Buying singles: one that fails doesn't end it. Open the item fresh and carry on, up to 3 misses in a row.
    $again = !$one -and (($script:singles[$k] -and $r -eq 'failed') -or $r -eq 'unsure' -or ($r -eq 'nosale' -and $script:onSale))   # still for sale: try again right here
    if (!$got -and !$again) { Save-DropShot $d.name; return $r }
    for ($i = 0; $i -lt $(if ($script:singles[$k] -or $script:resets[$k] -or $script:typeFails -ge 2 -or $script:oneEach[$k]) { 120 } else { 25 }) -and $clock2.Elapsed.TotalSeconds -lt $(if ($script:oneEach[$k]) { 400 } else { 150 }) -and ($script:more -or $again) -and $script:online; $i++) {
      # Every 6th copy, try without waiting: the game drops the wait after a while (about 10 minutes after the release).
      $gap0 = $script:gap[$k]; $hurry = $gap0 -and ++$paced % 6 -eq 0; if ($hurry) { $script:gap[$k] = 0 }
      $turn = Wait-Turn $k
      if ($turn -eq 'later') { $at = $(if ($script:coolAt -gt (Get-Date)) { $script:coolAt } else { (Get-Date).AddMinutes(2) }); $script:coolAt = [datetime]::MinValue; $script:later = @($script:later | Where-Object { $_.name -ne $d.name }) + [pscustomobject]@{ name=$d.name; at=$at }; Say "$($d.name): the next copy can be bought at $($at.ToString('HH:mm:ss')). I'll come back for it." Cyan; break }
      if ($script:queue -and $script:queue.Count) { Invoke-Queue; $again = $true }   # another drop was just announced: 1 of that first, then back to this one
      $q = if (!$again) { Wait-State { param($q) (($q.buy -and $q.title) -or $q.maxed -or $q.gone) -and !$q.dialog -and !$q.done -and !$q.dim } 1500 }
      if ($q -and !$q.buy) { if ($q.gone -and !$q.maxed) { Say "$($d.name) is sold out now." Yellow }; break }
      if ($q -and (Test-Title $q.title $d.name)) { $c2 = [pscustomobject]@{ name=$d.name; price=$null; here=$q } }
      else { Open-Newest; $q = Wait-State { param($q) @($q.cards | Where-Object { $_.inStock -and (Test-Same $_.name $d.name) }).Count } 2500; $c2 = $q.cards | Where-Object { $_.inStock -and (Test-Same $_.name $d.name) } | Select-Object -First 1 }
      if (!$c2) { if ($got -and !$lost++) { $again = $true; continue }; break }; $script:tryAt = Get-Date; $r2 = Buy-Item $c2 $true; $again = $false
      if ($r2 -eq 'bought') { $script:lastGot[$k] = Get-Date } elseif ($hurry) { $script:gap[$k] = $gap0 }
      # Right after a purchase the game may refuse the next one without saying why: wait a bit longer each time, and remember what worked.
      elseif ($r2 -eq 'nosale' -and $script:onSale -and $script:lastGot[$k] -and ($script:oneEach[$k] -or $script:coolAt -gt (Get-Date)) -and $miss -lt 4) { $miss++; if ($script:coolAt -gt (Get-Date)) { $script:gap[$k] = [Math]::Min(90, ($script:coolAt - $script:lastGot[$k]).TotalSeconds) } elseif (!$hurry) { $script:gap[$k] = [Math]::Min(80, [Math]::Max([double]$script:gap[$k], ($script:tryAt - $script:lastGot[$k]).TotalSeconds) + 4) }; $script:more = $true; continue }
      if ($r2 -eq 'bought') { $got = $true; $miss = 0 } elseif ($r2 -in 'failed', 'unsure', 'nosale' -and ++$miss -lt 3) { $again = $true } else { if (!$got) { $r = $r2 }; break } }
    if ($got) { 'bought' } else { Save-DropShot $d.name; $r } } finally { $script:buying = $false }
}
# Jump on schedule while you're away. If you're busy on the PC, wait, but never past 15 minutes (Roblox kicks at about 20).
function Test-JumpDue([double]$minutes, [bool]$idle, [double]$every) {
  if ($every -le 0) { return $false }
  $every = [Math]::Min([Math]::Max($every, 1), 15)
  ($minutes -ge $every -and $idle) -or $minutes -ge 15
}
function Invoke-Jump {
  Test-Stop; $h = Get-GameWindow; if (!$h) { return $false }
  $before = [TR.Win]::GetForegroundWindow()
  if (!(Set-Front $h)) { Say "Couldn't bring Roblox to the front to jump. Trying again in a minute." Yellow; return $false }
  [TR.Win]::Space(); $script:mine = [TR.Win]::LastInput()
  if ($before -ne [IntPtr]::Zero -and $before -ne $h) { Pause-Ms 150; [void][TR.Win]::SetForegroundWindow($before) }
  Say 'Jumped to stay connected.'; $true
}
# Is there really a new post? Windows reads the same post's words in a different order, or misses some, from one look to the next.
# So only a new time, or at least two words never seen before, counts, and only when two looks in a row agree.
$script:postTimes = $null; $script:postWords = @{}; $script:postMaybe = $false; $script:postBlank = $true
function Test-NewPost([string]$p) {
  if (!$p) { return $false }
  $time, $text = $p -split '\|', 2; $words = @($text -split ' ' | Where-Object { $_ })
  $first = $null -eq $script:postTimes; if ($first) { $script:postTimes = @{} }
  $fresh = @($words | Where-Object { !$script:postWords[$_] -and !@([TR.Names]::FindNear($script:postWords.Keys, $_)).Count })
  # The time just became unreadable: older posts get read along with the last one, so learn those words without an alert.
  $blank = $time -eq 'time not shown'; $mixed = $blank -and !$script:postBlank; $script:postBlank = $blank
  $new = !$first -and !$mixed -and ((!$script:postTimes[$time] -and $time -ne 'time not shown') -or $fresh.Count -ge 2)
  if ($new -and !$script:postMaybe) { $script:postMaybe = $true; return $false }
  $script:postMaybe = $false; if ($time -ne 'time not shown') { $script:postTimes[$time] = 1 }; foreach ($x in $words) { $script:postWords[$x] = 1 }
  $new
}
function Get-LastPost {
  Step 'finding Discord'; $h = Get-DiscordWindow; Step 'copying Discord'; if (!$h -or [TR.Win]::IsIconic($h)) { return $null }
  $b = [TR.Win]::Capture($h); if (!$b) { return $null }
  try { $w = @(Read-Words $b (New-Object System.Drawing.Rectangle ([int]($b.Width*.3)), ([int]($b.Height*.08)), ([int]($b.Width*.7)), ([int]($b.Height*.9))) 1.5)
    # The chat is its own column, so a time like "10:08 AM" on the lowest line is the newest post.
    $t = $w | Where-Object { $_.t -match '^\d{1,2}[:.]\d\d$' } | Sort-Object y | Select-Object -Last 1
    # Also fingerprint the words under that time: follow-up messages are grouped there without a time of their own.
    # If the time has scrolled off the top, the words alone still show when something new is posted.
    $from = if ($t) { $t.y + $t.h } else { 0 }; $label = if ($t) { $t.t -replace '\.', ':' } else { 'time not shown' }
    if ($w) { $c = $w | Where-Object { $_.y -gt $from -and $_.x -gt $b.Width * .4 -and $_.x -lt $b.Width * .7 -and $_.y -lt $b.Height * .925 -and $_.t -ne 'NEW' -and ($_.t -replace '[^A-Za-z]','').Length -ge 3 }
      # Scrolled up to old messages: nothing here says anything about new ones.
      if ((($w | ForEach-Object t) -join ' ') -match 'viewing older messages|Jump To Present') { return $null }
      $label + '|' + ((@($c | ForEach-Object { Get-Key $_.t } | Where-Object { @($_.ToCharArray() | Select-Object -Unique).Count -ge 3 }) | Sort-Object -Unique) -join ' ') } } finally { $b.Dispose() }
}

