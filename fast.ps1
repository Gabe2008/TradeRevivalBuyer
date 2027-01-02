# The instant way to buy: watches just the News Feed many times a second, finds the green buttons by their color,
# and reads only the small confirm box before paying. Always 1 copy. Buying more afterwards is Buy-Drop's job.
$script:flashOn = $false; $script:queue = New-Object System.Collections.ArrayList; $script:after = New-Object System.Collections.ArrayList
$script:flashing = $false; $script:abort = $false; $script:canAbort = $false; $script:noBreak = $false; $script:feedBusy = $false; $script:feedTick = 0; $script:feedMark = 0; $script:winAt = 0; $script:win = $null; $script:rowSeen = $false
function Get-WinFast { $t = [Environment]::TickCount; if (!$script:win -or $t - $script:winAt -gt 1500) { $script:win = Get-GameWindow; $script:winAt = $t }; $script:win }
# Copies one part of the game off the screen (about 2 ms). Nothing if another window covers it.
function Get-Part($x, $y, $w, $h) { $g = Get-WinFast; if ($g) { [TR.Win]::Grab($g, [int]$x, [int]$y, [int]$w, [int]$h) } }
function Get-Mark($x, $y, $w, $h) { $b = Get-Part $x $y $w $h; if (!$b) { return 0 }; try { [TR.Win]::Mark($b) } finally { $b.Dispose() } }
function Test-NewsNew([string]$nm) {
  # Already being bought (found in the catalog first, say): the News Feed announcing it too doesn't make it a second drop.
  if ($script:isDrop.Values | Where-Object { $_ -and ((Test-Same $_ $nm) -or (Test-CutName $_ $nm)) }) { return $false }
  !((Get-Key $nm).Length -lt 2 -or (Test-In $nm $script:newsTried.Values) -or (Test-In $nm $handled) -or (Test-In $nm $known) -or (@($known) + @($handled) | Where-Object { $_ -and (Test-CutName $_ $nm) }))
}
# Puts every new drop in line, not just the first: two can be announced back to back.
function Add-News($news) {
  foreach ($x in @($news)) { if ($x -and (Test-NewsNew $x.name)) { $script:newsTried[(Get-Key $x.name)] = $x.name
    [void]$script:queue.Add([pscustomobject]@{ name=$x.name; price=$x.price; link=$x.link; feed=$true; seen=[Diagnostics.Stopwatch]::StartNew(); flash='' }) } }
}
function Watch-Feed {
  if (!$script:flashOn -or $script:feedBusy -or !$script:online -or !$script:newsBox -or !@($known).Count) { return }
  $t = [Environment]::TickCount; if ($t - $script:feedTick -lt 25) { return }; $script:feedTick = $t
  $r = $script:newsBox; $b = Get-Part $r.X $r.Y $r.Width $r.Height; if (!$b) { return }
  $script:feedBusy = $true
  try { $m = [TR.Win]::Mark($b); if ($m -eq $script:feedMark) { return }
    $k = $script:newsK; $w = @(Read-Words $b (New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height) $(if ($k -lt .39) { 3 } elseif ($k -lt .65) { 2.5 } else { 1 }))
    foreach ($q in $w) { $q.x += $r.X; $q.y += $r.Y }
    $script:feedMark = $m; Add-News (Read-News $w $k); Find-Steal (Read-Feed $w $k)
  } finally { $script:feedBusy = $false; $b.Dispose() }
}
# Goes ahead of whatever the bot was doing, except when it's in the middle of a click, a bet or a purchase.
function Step-Flash {
  if ((!$script:queue.Count -and !$script:feedSteal) -or !$script:flashOn -or !$script:online -or $script:flashing -or $script:hands -or $script:betting -or $script:buying -or $script:noBreak -or $script:feedBusy) { return }
  try { Invoke-Queue
    if ($script:feedSteal) { $f = $script:feedSteal; $script:feedSteal = $null; Buy-Steal $f } } finally { $script:abort = $true; $script:betRuns++; $script:tabNow = '' }
}
# One copy of everything in line first, then the main loop comes back for more of each.
function Invoke-Queue {
  while ($script:queue.Count) { $x = $script:queue[0]; $script:queue.RemoveAt(0)
    Say "NEW DROP (News Feed): $($x.name), $(if ($x.price) { $x.price } else { 'unknown' }) credits" Green
    if ($x.price) { $script:boxPrice[(Get-Key $x.name)] = $x.price }
    $x.flash = Invoke-Flash $x; [void]$script:after.Add($x) }
}
# After a flash the screen shows something else, so whatever was going on has to start over (the main loop catches this).
function Test-Abort { if ($script:abort -and $script:canAbort -and !$script:flashing -and !$script:reading -and !$script:buying -and !$script:betting) { $script:abort = $false; throw 'FLASH' } }
function Click-Fast($x, $y, [bool]$slow = $false) {
  if ($slow) { return Click-At $x $y }
  $h = Get-WinFast; if (!$h -or !(Set-Front $h)) { return $false }; $o = [TR.Win]::Origin($h); $px = [int]($o.X + $x); $py = [int]($o.Y + $y)
  if ([TR.Win]::TopAt($px, $py) -ne $h) { return Click-At $x $y }
  [TR.Win]::QuickClick($px, $py); $script:mine = [TR.Win]::LastInput(); $true
}
# Where the green button is: L = Buy Now on an item page, R = the first (cheapest) reseller's Buy. Nothing if it isn't there.
function Find-Button([string]$side) {
  $m = $script:menu; $u = $m.u; if (!$u) { return }; $c = if ($side -eq 'L') { .195, .22, .41, .43 } else { 1.112, 1.122, 1.198, 1.208 }
  $x0 = [int]($m.hx + $u * $c[0]); $y0 = [int]($m.hy + $u * .1); $b = Get-Part $x0 $y0 ([int]($u * ($c[3] - $c[0])) + 2) ([int]($u * .66)); if (!$b) { return }
  try { $y = [TR.Win]::GreenRow($b, [int[]]@($c | ForEach-Object { [int]($m.hx + $u * $_) - $x0 }), [int]($u * .02)); if ($y -ge 0) { [pscustomobject]@{ x=$m.hx + $u * ($c[0] + $c[3]) / 2; y=$y0 + $y } } } finally { $b.Dispose() }
}
# The confirm box: its green button, and the text above it.
function Read-FastBox {
  $g = Get-WinFast; if (!$g) { return }; if (!(Test-DimNow)) { return }; $z = [TR.Win]::Size($g); $x0 = [int]($z.X * .3); $y0 = [int]($z.Y * .34); $b = Get-Part $x0 $y0 ([int]($z.X * .4)) ([int]($z.Y * .34)); if (!$b) { return }
  try { if (!(Test-DimNow)) { return }; $r = [TR.Win]::GreenBox($b); if ($r.Width -lt 25 -or $r.Height -lt 8 -or $r.Width -gt $r.Height * 9) { return }
    $bw = $r.Width; $t = [System.Drawing.Rectangle]::Intersect((New-Object System.Drawing.Rectangle ([int]($r.X - $bw * .34)), ([int]($r.Y - $bw * .68)), ([int]($bw * 2.9)), ([int]($bw * .64))), (New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height)); if ($t.Height -lt 8) { return }
    $o = [pscustomobject]@{ text=''; spot=@(($x0 + $t.X), ($y0 + $t.Y), $t.Width, $t.Height); x=$x0 + $r.X + $bw / 2; y=$y0 + $r.Y + $r.Height / 2; cx=$x0 + $r.X + $bw * 1.74; box=$b.Clone($t, $b.PixelFormat); bw=$bw }
    $o } finally { $b.Dispose() }
}
function Read-BoxLine($o, [double]$wide) { Join-Words @(Read-Words $o.box (New-Object System.Drawing.Rectangle 0, 0, $o.box.Width, $o.box.Height) ([Math]::Max(1, $wide / $o.box.Width))) }
function Test-DimNow { $m = $script:menu; $b = Get-Part ($m.hx - $m.u * .09) $m.hy 2 2; if (!$b) { return $false }; try { $c = $b.GetPixel(0, 0); $c.R -lt 30 -and $c.G -lt 45 -and $c.B -gt 45 -and $c.B -lt 125 } finally { $b.Dispose() } }
function Wait-Fast([scriptblock]$look, [int]$ms) { $e = [Environment]::TickCount + $ms; do { $r = & $look; if ($r) { return $r }; Start-Sleep -Milliseconds 8; if ([TR.Win]::GetAsyncKeyState(0x77) -ne 0) { Say 'F8 pressed, stopped.' Yellow; exit 88 } } while ([Environment]::TickCount -lt $e) }
# Clicks something that opens an item, then waits for its green button. If one was already showing, the page has to change first.
function Open-Fast([scriptblock]$click, [string]$side) {
  $m = $script:menu; $u = $m.u; $area = ($m.hx + $u * .17), ($m.hy + $u * .11), ($u * .5), ($u * .16)
  for ($i = 0; $i -lt 2; $i++) { $was = if (Find-Button $side) { Get-Mark @area } else { 0 }
    if (!(& $click ($i -gt 0))) { return }
    $b = Wait-Fast { if (!$was -or (Get-Mark @area) -ne $was) { Find-Button $side } } $(if ($i) { 1200 } else { 700 }); if ($b) { return $b } }
}
# Presses the green button and waits for the confirm box.
# Only for the game's own Buy Now (it always asks first). Never use this on a reseller's button: that one buys at once.
function Open-Box($b) { $side = 'L'
  for ($i = 0; $i -lt 3; $i++) { if (!(Click-Fast $b.x $b.y ($i -gt 1))) { return }
    $o = Wait-Fast { Read-FastBox } $(if ($i) { 700 } else { 450 }); if ($o) { return $o }
    $n = Find-Button $side; if ($n) { $b = $n } else { return } }
}
# Buys exactly 1 of a new drop. $d has either a News Feed link or a place in the catalog (cx, cy). $dry = press Cancel instead of Confirm.
# bought, skipped (against your spending rules), nosale (the game said no), or failed (couldn't do it this way: the careful way takes over).
function Invoke-Flash($d, [bool]$dry = $false) {
  if (!$script:menu.u -or $null -eq $script:menu.hx) { return 'failed' }
  $k = Get-Key $d.name; if (!$dry) { Add-Drop $d.name }; $was = $script:hands, $script:buying; $script:hands = $true; $script:buying = $true; $script:flashing = $true; $t = [Diagnostics.Stopwatch]::StartNew(); $o = $null
  try { if (Test-DimNow) { Close-Popup }
    $price = if ($d.price) { $d.price } else { $script:boxPrice[$k] }
    $b = Open-Fast { param($slow) if ($d.link) { $l = $d.link; if ($slow) { $l = Find-Link $d; if (!$l) { return $false } }; Click-Fast ($l.x + $l.w / 2) ($l.y + $l.h / 2) $slow } else { Click-Fast $d.cx $d.cy $slow } } 'L'
    if (!$b) { return 'failed' }; $t1 = $t.ElapsedMilliseconds; $m = $script:menu; $page = Get-Part ($m.hx + $m.u * .17) ($m.hy + $m.u * .1) ($m.u * .52) ($m.u * .16)
    for ($round = 0; $round -lt 2; $round++) {
      $o = Open-Box $b; if (!$o) { return 'failed' }; $t2 = $t.ElapsedMilliseconds; $script:boxWant = @{ n=1; name=$d.name; price=$price }; $ok = $false; $x = $null
      foreach ($wide in 1000, 1400, 760) { $o.text = Read-BoxLine $o $wide; $x = Read-BoxText $o.text; if ($x -and $x.qty -eq 1 -and (Test-Same $x.name $d.name) -and (!$price -or $x.price -eq $price)) { $ok = $true; break } }
      # Right name and 1 copy, but a price that doesn't fit or can't be read: the feed or catalog said what it costs.
      if (!$ok -and $x -and $x.qty -eq 1 -and (Test-Same $x.name $d.name)) { $ok = $true; if ($x.price) { $price = $x.price } }
      if ($ok) { break }
      [void](Click-Fast $o.cx $o.y); [void](Wait-Fast { !(Test-DimNow) } 600)   # some other item, or more than 1 copy
      if ($round) { Say "The quick box check said '$($o.text)', expected 1x $($d.name). Doing it the careful way." Yellow; return 'failed' }; $o.box.Dispose()
      $b = Find-Button 'L'; if (!$b) { return 'failed' } }
    if ($x.price) { $price = $x.price }; $why = if ($null -ne $script:credits) { Get-Skip $price $script:credits $cfg }
    if (!$why -and $price -gt $cfg.DropBigPrice -and $null -ne $script:credits -and $price -gt $script:credits * .25) {   # a lot of money: only if it's rare
      $all = if ($page) { Join-Words @(Read-Words $page (New-Object System.Drawing.Rectangle 0, 0, $page.Width, $page.Height) 1.5) }; $total = if ($all -match '[\d,.]+ of ([\d,.]+) remaining') { ConvertTo-Number $Matches[1] }
      if (!(Test-Rare $total $cfg)) { $why = "$price credits is over a quarter of what you have, and it isn't rare." } }
    if ($why -or $dry) { [void](Click-Fast $o.cx $o.y); [void](Wait-Fast { !(Test-DimNow) } 600); if ($dry) { Say "Dry run: page after $t1 ms, box after $t2 ms, checked after $($t.ElapsedMilliseconds) ms: '$($o.text)'. Pressed Cancel."; return 'rehearsed' }; Say "Skipped $($d.name): $why" Yellow; return 'skipped' }
    if (!(Click-Fast $o.x $o.y)) { return 'failed' }; $t3 = $t.ElapsedMilliseconds
    $script:gotCopies[$k] = 1 + $script:gotCopies[$k]; $script:boxPrice[$k] = $price; $script:boxWant = $null
    Say "Pressed Confirm on 1x $($d.name) for $price, $([Math]::Round($t3 / 1000, 2))s after starting (page $([Math]::Round($t1 / 1000, 2)), box $([Math]::Round($t2 / 1000, 2)))." Cyan
    $q = Wait-Result ([pscustomobject]@{ own=0 }) 1
    if ($q -and $q.done) { if ($q.close) { [void](Click-Word $q.close) } else { Close-Popup }; Say "BOUGHT 1x $($d.name) for $price" Green; [Console]::Beep(1200, 120); return 'bought' }
    if ($q -and $q.dim) { Save-DropShot "message $($d.name)" }; Close-Popup; $q = Get-State
    if ($q -and $q.own -eq 1) { Say "BOUGHT 1x $($d.name) for $price" Green; return 'bought' }
    if ($q -and !$q.busy) { $script:gotCopies[$k] -= 1 }; Say "$($d.name): the first purchase didn't go through$(if ($q.gone) { ', it sold out first' })." Yellow; 'nosale'
  } finally { if ($page) { $page.Dispose() }; if ($o -and $o.box) { $o.box.Dispose() }; $script:boxWant = $null; $script:hands, $script:buying = $was; $script:flashing = $false }
}
function Find-Link($d) {
  $r = $script:newsBox; if (!$r) { return }; $b = Get-Part $r.X $r.Y $r.Width $r.Height; if (!$b) { return }
  try { $k = $script:newsK; $w = @(Read-Words $b (New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height) $(if ($k -lt .39) { 3 } elseif ($k -lt .65) { 2.5 } else { 1 })) } finally { $b.Dispose() }
  foreach ($q in $w) { $q.x += $r.X; $q.y += $r.Y }
  (@($(if ($d.steal) { Read-Feed $w $k } else { Read-News $w $k })) | Where-Object { (Test-Same $_.name $d.name) -and (!$d.steal -or $_.price -eq $d.price) } | Select-Object -First 1).link
}
# The open item page: its title and what the first (cheapest) reseller asks. Two small reads, about 30 ms together.
function Read-Row {
  $m = $script:menu; $u = $m.u; $t = Get-Part ($m.hx + $u * .17) ($m.hy + $u * .1) ($u * .52) ($u * .168); $r = Get-Part ($m.hx + $u * .7) ($m.hy + $u * .135) ($u * .41) ($u * .075); $n = Get-Part ($m.hx + $u * .93) ($m.hy + $u * .145) ($u * .165) ($u * .055)
  try { if (!$t -or !$r -or !$n) { return }; $title = Join-Words @(Read-Words $t (New-Object System.Drawing.Rectangle 0, 0, $t.Width, $t.Height) 1); $title = (($title -replace '^.*Back to \S+\s+', '') -split ' \S+ \S{0,2} ?Limited\b| Hat [|Il1] | Face [|Il1] | [|Il1] Limited| RAP:')[0]   # long names take two lines
    $ink = [TR.Win]::InkWidth($n) / $u; $price = $null
    foreach ($z in 1.6, 2.5, 1) { $w = @(Read-Words $r (New-Object System.Drawing.Rectangle 0, 0, $r.Width, $r.Height) $z | Where-Object { [Math]::Abs($_.x + $_.w - $u * .381) -lt $u * .012 -and $_.t -match '^[\dOolI|,.]+$' }) | Select-Object -Last 1
      if (!$w) { continue }; $p = ConvertTo-Digits $w.t; $len = "$p".Length; $wide = $len * .0108 + [Math]::Floor(($len - 1) / 3) * .0045; if ($p -and $ink -lt $wide + .005 -and $ink -gt $wide * .35) { $price = $p; break } }
    # A lone "1" is too thin for the reader, but nothing else is that narrow.
    if (!$price -and $ink -gt .003 -and $ink -lt .0075) { $price = 1 }
    [pscustomobject]@{ title=$title; price=$price; ink=$ink } } finally { foreach ($q in $t, $r, $n) { if ($q) { $q.Dispose() } } }
}
# What listings 2, 3 and 4 ask. Nothing = there are no others. 0 = couldn't read it. Stops at the first one that isn't practically free.
function Read-Next($cfg) {
  $m = $script:menu; $u = $m.u; $free = if ($null -ne $cfg.StealPrice) { [Math]::Max(1, [double]$cfg.StealPrice) } else { 100 }
  foreach ($i in 1..3) { $y = $m.hy + $u * (.145 + .0671 * $i); $n = Get-Part ($m.hx + $u * .93) $y ($u * .165) ($u * .055); $r = Get-Part ($m.hx + $u * .7) ($y - $u * .01) ($u * .41) ($u * .075); $p = 0
    try { if (!$n -or !$r) { return 0 }; $ink = [TR.Win]::InkWidth($n) / $u; if ($ink -le .003) { return }   # empty: no more listings
      foreach ($z in $(if ($u -gt 1100) { 1, 1.6 } else { 1.6, 2.5, 1 })) { $w = @(Read-Words $r (New-Object System.Drawing.Rectangle 0, 0, $r.Width, $r.Height) $z | Where-Object { [Math]::Abs($_.x + $_.w - $u * .381) -lt $u * .012 -and $_.t -match '^[\dOolI|,.]+$' }) | Select-Object -Last 1
        if (!$w) { continue }; $q = ConvertTo-Digits $w.t; $len = "$q".Length; $wide = $len * .0108 + [Math]::Floor(($len - 1) / 3) * .0045; if ($q -and $ink -lt $wide + .005 -and $ink -gt $wide * .35) { $p = $q; break } }
      if (!$p -and $ink -lt .0075) { $p = 1 } } finally { foreach ($q in $n, $r) { if ($q) { $q.Dispose() } } }
    $p; if (!$p -or $p -gt $free) { return } }
}
# The first reseller's row: number, seller and price.
function Get-RowSpot { $m = $script:menu; $u = $m.u; New-Object System.Drawing.Rectangle ([int]($m.hx + $u * .775)), ([int]($m.hy + $u * .155)), ([int]($u * .33)), ([int]($u * .04)) }
function Get-RowInk { $r = Get-RowSpot; $b = Get-Part $r.X $r.Y $r.Width $r.Height; if ($b) { try { ,[TR.Win]::Ink($b) } finally { $b.Dispose() } } }
# Presses a reseller's Buy only if the first listing is still the very same one. When a cheap one sells, the next one (maybe 250,000) jumps into its place.
function Click-Row($b, $ink) {
  $h = Get-WinFast; if (!$h -or !$ink -or !(Set-Front $h)) { return 'failed' }; $o = [TR.Win]::Origin($h); $px = [int]($o.X + $b.x); $py = [int]($o.Y + $b.y); if ([TR.Win]::TopAt($px, $py) -ne $h) { return 'failed' }
  $n = [TR.Win]::ClickIfSame($h, $px, $py, (Get-RowSpot), $ink); $script:mine = [TR.Win]::LastInput(); if ($n) { 'changed' } else { 'clicked' }
}
# The careful way's last check before it buys: the row must still show this price.
function Click-Listing([string]$title, $price) {
  $ink = Get-RowInk; $q = Read-Row; if (!$q -or $q.price -ne $price) { $i = Get-ItemPage; if (!$i -or !@($i.rows).Count -or $i.rows[0].price -ne $price -or !(Test-Title $i.title $title)) { return 'changed' } } elseif (!(Test-RowTitle $q.title $title)) { return 'changed' }
  $b = Find-Button 'R'; if (!$b) { return 'changed' }; Click-Row $b $ink
}
# The game's Notifications list on the left: "You bought Newton #8261 for 1 Credits". The surest proof of what was bought, and for how much.
function Get-NoteSpot { $h = Get-WinFast; if (!$h) { return }; $z = [TR.Win]::Size($h); Get-Part 0 ($z.Y * .1) ($z.X * .2) ($z.Y * .45) }
function Read-Notes($b) { if (!$b) { return }
  $t = Join-Words @(Read-Words $b (New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height) $(if ($b.Width -lt 450) { 2.5 } elseif ($b.Width -lt 650) { 1.7 } else { 1 }))
  foreach ($m in [regex]::Matches($t, 'You b\w{4,5}\s+(.+?)\s*#\s?(\S+)\s+for\s+([\dOolI|][\dOolI|,.]*)\s+[Cc]r')) { [pscustomobject]@{ name=$m.Groups[1].Value; id=$m.Groups[2].Value; price=(ConvertTo-Digits $m.Groups[3].Value) } } }
# What was bought since the first picture: the entry on top that wasn't there before.
function Get-NewNote($old, [string]$name) { $b = Get-NoteSpot; if (!$b) { return }
  try { $n = @(Read-Notes $b) | Select-Object -First 1; if ($n -and (Test-Title $n.name $name) -and !(@($old) | Where-Object { $_ -and ($_.id -eq $n.id -or (Test-Near $_.id $n.id)) -and (Test-Same $_.name $n.name) })) { $n } } finally { $b.Dispose() } }
function Test-RowTitle([string]$title, [string]$name) { (Test-Same $title $name) -or (Test-CutName $name $title) -or (Get-Key $title).StartsWith((Get-Key $name)) }
# "Buy Purple Shaggy #47 from @Someone for 1 Credits?" -> yes (right item, not more than $max), no, or nothing if it can't be read.
function Test-AskText([string]$t, [string]$name, $max) {
  $m = [regex]::Match($t, 'uy (.+?)(?: ?#\S+)?(?: from .+?)? for ([\dOolI|][\dOolI|,. ]*?) ?Cr'); if (!$m.Success) { return }
  $q = ConvertTo-Digits $m.Groups[2].Value; if (!$q) { return }; if ($q -le $max -and (Test-RowTitle $m.Groups[1].Value $name)) { 'yes' } else { 'no' }
}
# Someone listed something for next to nothing. The game asks first since January 1; before that, a reseller's Buy button bought ON THE SPOT.
# So name and price are checked first, it's clicked only once per listing, and a missed click is never tried again blindly.
function Buy-Steal($f, [bool]$dry = $false) {
  $was = $script:hands, $script:buying; $script:hands = $true; $script:buying = $true; $script:flashing = $true; $t = [Diagnostics.Stopwatch]::StartNew(); $got = 0; $f | Add-Member steal $true -Force; $before = $null; $notes = Get-NoteSpot; $old = $null; $moved = $false
  if (!$dry) { Say "STEAL: $($f.name) is listed for $($f.price). Going for it." Green }
  try { if (Test-DimNow) { Close-Popup }
    $b = Open-Fast { param($slow) $l = $f.link; if ($slow) { $l = Find-Link $f; if (!$l) { return $false } }; Click-Fast ($l.x + $l.w / 2) ($l.y + $l.h / 2) $slow } 'R'
    if (!$b) { Say "Didn't get $($f.name) for $($f.price): it was gone or didn't open." Yellow; return 'failed' }; $t1 = $t.ElapsedMilliseconds
    for ($n = 0; $n -lt 5; $n++) { $r = $null; $high = 0; $e = [Environment]::TickCount + 900
      do { $ink = Get-RowInk; $q = Read-Row; if ($q -and $q.price -and (Test-RowTitle $q.title $f.name)) { if ($q.price -le $f.price) { $r = $q; break }; if (++$high -ge 4) { break } } } while ([Environment]::TickCount -lt $e)   # the title changes before the prices do
      if (!$r) { if (!$got) { Say "Didn't get $($f.name) for $($f.price): $(if ($q.price) { "the cheapest one now is $($q.price)" } else { 'it was gone' })." Yellow }; return $(if ($got) { 'bought' } else { 'pass' }) }
      if ($dry) { Say "Dry run: page after $t1 ms, '$($r.title)' for $($r.price) checked after $($t.ElapsedMilliseconds) ms. Didn't click Buy."; return 'rehearsed' }
      if ($null -ne $script:credits -and $r.price -gt $script:credits) { return 'pass' }
      $risk = if (!$script:asks) { Get-NextRisk @(Read-Next $cfg) $(if (!(Get-TooNew $f.name $null $cfg)) { Get-Rap $f.name }) $script:credits $cfg }; if ($risk) { Say "Left $($f.name) for $($r.price) alone: $risk." Yellow; return $(if ($got) { 'bought' } else { 'pass' }) }
      if (!$got) { $m = $script:menu; $before = Get-Part ($m.hx + $m.u * .17) ($m.hy + $m.u * .1) ($m.u * .52) ($m.u * .4) }
      $b = Find-Button 'R'; $c = if ($b) { Click-Row $b $ink } else { 'changed' }; if ($c -eq 'changed') { $moved = $true; continue }; if ($c -ne 'clicked') { return $(if ($got) { 'bought' } else { 'failed' }) }; $t3 = $t.ElapsedMilliseconds
      # The confirm box names the item and the price, so Confirm is only pressed when both are right. If the click doesn't register, it's pressed again.
      $o = Wait-Fast { Read-FastBox } $(if ($script:asks) { 1200 } else { 500 }); $asked = [bool]$o
      if ($asked) { Set-Asks $true; $sure = $false; $pressed = 0
        try { foreach ($wide in 1000, 1400, 760) { $o.text = Read-BoxLine $o $wide; $a = Test-AskText $o.text $f.name $f.price; if ($a -eq 'yes') { $sure = $true; break } }
          for ($c = 0; $sure -and $c -lt 4; $c++) { $pressed++; [void](Click-Fast $o.x $o.y ($c -gt 1)); if (Wait-Fast { !(Test-DimNow) } 600) { break }
            $at = $o.spot; $z = Get-Part @at; if (!$z) { break }; $o.box.Dispose(); $o.box = $z; $o.text = Read-BoxLine $o 1000; $sure = (Test-AskText $o.text $f.name $f.price) -eq 'yes' }   # still the same question?
        } finally { $o.box.Dispose() }
        if (!$pressed) { [void](Click-Fast $o.cx $o.y); Say "Didn't get $($f.name) for $($f.price): the box said '$($o.text)', so I pressed Cancel." Yellow; return $(if ($got) { 'bought' } else { 'pass' }) } }
      if ($null -eq $old) { $old = @(Read-Notes $notes) }; $note = $null
      $own = if ($got) { $own0 + $got } else { Read-Own $before }; $own0 = if ($got) { $own0 } else { $own }; $ok = $false; $e = [Environment]::TickCount + 4000
      do { $note = Get-NewNote $old $f.name; if ($note) { $ok = $true; $old += $note; break }; $i = Get-ItemPage; $g = Get-State; if ($g -and $g.done) { $ok = $true; if ($g.close) { [void](Click-Word $g.close) } else { Close-Popup } } elseif ($i -and $null -ne $i.own -and $null -ne $own -and $i.own -gt $own) { $ok = $true } } while (!$ok -and [Environment]::TickCount -lt $e)
      if ($ok -and !$asked) { Set-Asks $false }
      if (!$ok) { Save-DropShot "steal $($f.name)"; if (Test-DimNow) { Close-Popup }; if (!$got) { Say "Didn't get $($f.name) for $($r.price): clicked Buy after $([Math]::Round($t3 / 1000, 2))s, but someone was faster." Yellow }; return $(if ($got) { 'bought' } else { 'failed' }) }
      $got++; if ($note -and $note.price) { if ($note.price -gt $r.price) { Say "WARNING: $($f.name) was listed for $($r.price), but the game says it cost $($note.price)." Red }; $r.price = $note.price }
      [pscustomobject]@{ time=(Get-Date).ToString('o'); name=$f.name; price=$r.price; rap=(Get-Rap $f.name) } | Export-Csv $script:snipeLog -Append -NoTypeInformation -Encoding UTF8
      Say "SNIPED $($f.name) for $($r.price) (clicked Buy after $([Math]::Round($t3 / 1000, 2))s)" Green; [Console]::Beep(1500, 200) }
    if ($got) { 'bought' } else { if ($moved) { Say "Didn't get $($f.name) for $($f.price): it sold right before the click, so I didn't press Buy." Yellow }; 'pass' }
  } finally { if ($notes) { $notes.Dispose() }; if ($before) { $before.Dispose() }; $script:hands, $script:buying = $was; $script:flashing = $false }
}
function Read-Own($b) { if ($b -and ((Join-Words @(Read-Words $b (New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height) 1.5)) -match 'You own ([\dOoIl|]{1,5}) of this')) { ConvertTo-Digits $Matches[1] } }
