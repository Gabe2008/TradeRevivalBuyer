# Watches the News Feed and catalog for resale listings far below normal, and buys one only after checking its page.
$script:raps = @{}; $script:looked = @{}; $script:stockSeen = @{}
. "$PSScriptRoot\invest.ps1"
function Get-Lines($ws) {
  $rows = @(); $row = @(); $m = 0
  foreach ($w in @($ws) | Sort-Object { $_.y + $_.h / 2 }) { $c = $w.y + $w.h / 2
    if ($row.Count -and $c - $m -gt 14 * $script:feedScale) { $rows += , @($row | Sort-Object x); $row = @() }
    $row += $w; $m = $c }
  if ($row.Count) { $rows += , @($row | Sort-Object x) }
  , $rows
}
# Returns item listings: name, price (empty if the feed cut it off) and the link to click.
function Read-Feed($words, [double]$scale = 1) {
  $script:feedScale = $scale; $words = @($words)
  $n = $words | Where-Object { $a = $_; $_.t -eq 'News' -and ($words | Where-Object { $_.t -eq 'Feed' -and [Math]::Abs($_.y - $a.y) -lt $a.h }) } | Select-Object -First 1
  if (!$n) { return }
  $entry = @()
  foreach ($l in (Get-Lines ($words | Where-Object { $_.y -gt $n.y + $n.h * 1.5 -and $_.x -gt $n.x + 60 * $scale }))) { $t = ($l | ForEach-Object t) -join ' '
    if ($t -match '\bago\b|\bjust n[oc]') {
      $text = ($entry | ForEach-Object t) -join ' '; $i = -1; for ($k = 0; $k -lt $entry.Count; $k++) { if ($entry[$k].t -eq 'listed') { $i = $k; break } }
      if ($i -ge 0 -and $i + 1 -lt $entry.Count -and $entry[$i + 1].t -notmatch '^Username') {
        if ($text -match ' listed (.+?)(?: ?#\S*)? for ([\d,.]+|[\dOolI|][\dOolI|,. ]*)$') { $nm = $Matches[1]; $pr = $Matches[2]; [pscustomobject]@{ name=$nm; price=$(if ($pr -match '^[\d,.]+$') { ConvertTo-Number $pr } else { ConvertTo-Digits $pr }); link=$entry[$i + 1] } }
        elseif ($text -match ' listed (.+?) ?(\.{2,}|…)') { $nm = $Matches[1] -replace '\s*#.*$', ''   # "#526" is only which copy it is, not part of the name
          if ($nm) { [pscustomobject]@{ name=$nm; price=$null; link=$entry[$i + 1] } } } }
      $entry = @() }
    else { $entry += $l } }
}
# "New: Snowcat for 1" = the game itself announcing a drop. Returns name, price (empty if unread) and the link to click.
function Read-News($words, [double]$scale = 1) {
  $script:feedScale = $scale; $words = @($words)
  $n = $words | Where-Object { $a = $_; $_.t -eq 'News' -and ($words | Where-Object { $_.t -eq 'Feed' -and [Math]::Abs($_.y - $a.y) -lt $a.h }) } | Select-Object -First 1
  if (!$n) { return }
  $script:newsAt = $n; $entry = @()
  foreach ($l in (Get-Lines ($words | Where-Object { $_.y -gt $n.y + $n.h * 1.5 -and $_.x -gt $n.x + 60 * $scale }))) { $t = ($l | ForEach-Object t) -join ' '
    if ($t -match '\bago\b|\bjust n[oc]') {
      if ((($entry | ForEach-Object t) -join ' ') -match '^New ?[:;.] ?(.+?) for ?([\d,.]*)$' -and $entry.Count -ge 2) { $nm = $Matches[1]; $pr = $Matches[2]
        if ($nm -notmatch '^Username') { [pscustomobject]@{ name=$nm; price=$(if ($pr) { ConvertTo-Number $pr }); link=$entry[1] } } }
      $entry = @() }
    else { $entry += $l } }
}
# Reads only the News Feed box (about 1/30 of a second once its place on screen is known).
$script:newsAt = $null; $script:newsBox = $null; $script:newsTried = @{}; $script:feedDrop = $null; $script:watchNews = $false; $script:buying = $false
function Get-NewsWords([System.Drawing.Bitmap]$b, [double]$sharp = 1) {
  $script:newsK = if ($script:menu.u) { $script:menu.u / 1562 } else { $b.Width / 3840 }; $k = $script:newsK
  $zoom = if ($k -lt .39) { 3 } elseif ($k -lt .65) { 2.5 } else { $sharp }; $full = New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height
  $spots = @(); if ($script:newsBox) { $spots += [System.Drawing.Rectangle]::Intersect($script:newsBox, $full) }
  $spots += New-Object System.Drawing.Rectangle ([int]($b.Width * .74)), ([int]($b.Height * .05)), ([int]($b.Width * .26)), ([int]($b.Height * .9))
  foreach ($i in 0..$spots.Count) {
    if ($i -eq $spots.Count) { if ($script:newsWide -and ((Get-Date) - $script:newsWide).TotalSeconds -lt 10) { return }; $script:newsWide = Get-Date; $a = $full } else { $a = $spots[$i] }   # not there: look everywhere, now and then
    if ($a.Width -lt 50 -or $a.Height -lt 50) { continue }
    $w = @(Read-Words $b $a $(if ($a -eq $full) { [Math]::Min($zoom, 2) } else { $zoom })); $n = $w | Where-Object { $q = $_; $_.t -eq 'News' -and ($w | Where-Object { $_.t -eq 'Feed' -and [Math]::Abs($_.y - $q.y) -lt $q.h }) } | Select-Object -First 1
    if (!$n) { continue }
    $box = New-Object System.Drawing.Rectangle ([int]($n.x - 40 * $k)), ([int]($n.y - 30 * $k)), ([int](680 * $k)), ([int](830 * $k)); $script:newsBox = $box; $script:newsAt = $n
    # Cut off at the edge of what was read, or read from far away: read it once more in place.
    $in = [System.Drawing.Rectangle]::Intersect($box, $full); if ($a -eq $full -or $in.Left -lt $a.Left -or $in.Right -gt $a.Right) { $w = @(Read-Words $b $in $zoom) }
    return $w }
  $script:newsBox = $null; $script:newsAt = $null
}
function Get-News([System.Drawing.Bitmap]$b) { $script:newsAt = $null; $w = @(Get-NewsWords $b); $script:newsLast = $w; if ($w.Count) { Read-News $w $script:newsK } }
# A listing so cheap that RAP and price history don't matter, like 1 credit. Up to StealPrice (100), or a tenth of its RAP and at most 2000.
function Test-Steal($price, $rap, $cfg) {
  $m = if ($null -ne $cfg.StealPrice) { [double]$cfg.StealPrice } else { 100 }; if ($m -le 0 -or !$price -or $price -le 0) { return $false }
  ($price -le $m -and (!$rap -or $rap -ge $price * 10)) -or ($rap -ge 1000 -and $price -le $rap * .1 -and $price -le $m * 20)
}
$script:feedSteal = $null; $script:stealTried = @{}
# When the cheapest listing sells, the next one jumps into its place, sometimes at the very moment of the click. Then THAT one gets bought.
# So a listing is only clicked if the next one would be fine too: not far over its RAP, and no more than one resale may cost. Empty answer = fine.
# Since January 1 the game asks before a resale purchase too, naming item and price, so this only matters if that box ever goes away again.
$script:asksFile = "$PSScriptRoot\no-resale-box.txt"; $script:asks = !(Test-Path $script:asksFile)
function Set-Asks([bool]$on) { if ($on -eq $script:asks) { return }; $script:asks = $on
  if ($on) { Remove-Item $script:asksFile -ErrorAction SilentlyContinue } else { try { Set-Content $script:asksFile 'The last resale purchase went through without a confirm box.' } catch { }; Say "The game didn't ask before that resale purchase, so from now on I only click listings when the next one is fine too." Yellow } }
function Get-NextRisk($next, $rap, $balance, $cfg) {
  if ($script:asks -or $null -eq $next) { return }
  $m = if ($null -ne $cfg.StealPrice) { [Math]::Max(1, [double]$cfg.StealPrice) } else { 100 }
  foreach ($q in @($next)) { if ($null -eq $q -or $q -le 0) { return "couldn't read what the next listing costs" }; if ($q -le $m) { continue }   # another practically free one: look at the one after it
    if ($q -gt $(if ($rap) { $rap * 1.25 } else { $m * 10 })) { return "the next listing is $q$(if ($rap) { " (RAP $rap)" }), and I'd get that one if this sells first" }
    if ($null -eq $balance -or $q -gt $balance * $cfg.SnipeMaxPercentEach / 100) { return "the next listing is $q, over $($cfg.SnipeMaxPercentEach)% of your credits, and I'd get that one if this sells first" }
    return }
}
# Right after a drop sells out, resale prices start high and fall for days.
function Get-WaitDays($cfg) { if ($null -ne $cfg.ResaleWaitDays) { [double]$cfg.ResaleWaitDays } else { 3 } }
function Get-TooNew([string]$name, $days, $cfg) { $min = Get-WaitDays $cfg; if ($min -le 0) { return }
  if ($null -eq $days) { $h = @(Get-History $name 400); $days = if ($h.Count) { [Math]::Floor(((Get-Date) - $h[0].time).TotalDays) } else { 0 } }
  if ($days -lt $min) { "it only just started reselling, and prices usually drop in the first $min days" } }
function Find-Steal($listings) {
  if (!@($listings).Count) { return }   # couldn't read the feed: that doesn't mean the listings are gone
  # A listing stays in the feed long after it's sold, so each one gets one try. Listed again = it shows up one more time than before.
  $now = Get-Date; $seen = @{}; foreach ($f in @($listings)) { if ($f.price) { $k = "$(Get-Key $f.name)|$($f.price)"; $seen[$k] = 1 + $seen[$k] } }
  foreach ($k in @($script:stealTried.Keys)) { $t = $script:stealTried[$k]
    if ($seen[$k] -ge $t.count) { $t.at = $now } elseif (($now - $t.at).TotalSeconds -gt 20) { if ($seen[$k]) { $t.count = $seen[$k]; $t.at = $now } else { $script:stealTried.Remove($k) } } }   # gone for real, not just misread once
  if ($script:feedSteal) { return }
  foreach ($f in @($listings)) { if (!$f.price -or !(Test-Steal $f.price (Get-Rap $f.name) $cfg)) { continue }
    if ($f.price -gt $(if ($null -ne $cfg.StealPrice) { [double]$cfg.StealPrice } else { 100 }) -and (Get-TooNew $f.name $null $cfg)) { continue }   # only cheap compared to a RAP that hasn't settled
    $k = "$(Get-Key $f.name)|$($f.price)"; $t = $script:stealTried[$k]; if ($t -and $seen[$k] -le $t.count) { continue }
    $script:stealTried[$k] = @{ count=$seen[$k]; at=$now }; $script:feedSteal = $f; return }
}
# The feed keeps moving, so find the listing again right before clicking it.
function Open-Steal($f) {
  $h = Get-GameWindow; if (!$h -or !(Set-Front $h)) { return $false }; $b = [TR.Win]::Capture($h); if (!$b) { return $false }
  try { $w = @(Get-NewsWords $b); $l = @(if ($w.Count) { Read-Feed $w $script:newsK }) | Where-Object { $_.price -eq $f.price -and (Test-Same $_.name $f.name) } | Select-Object -First 1 } finally { $b.Dispose() }
  if ($l) { Click-Word $l.link } else { $false }
}
# Remembers a freshly announced item that isn't known yet, so the main loop buys it first.
function Find-NewsDrop([System.Drawing.Bitmap]$b) {
  if ($script:feedDrop -or !@($known).Count) { return }
  $news = @(Get-News $b); if ($cfg) { Find-Steal (Read-Feed $script:newsLast $script:newsK) }
  if ($script:flashOn) { Add-News $news; return }
  foreach ($x in $news) { $nm = $x.name
    if ((Get-Key $nm).Length -lt 2 -or (Test-In $nm $script:newsTried.Values) -or (Test-In $nm $handled) -or (Test-In $nm $known) -or (@($known) + @($handled) | Where-Object { $_ -and (Test-CutName $_ $nm) })) { continue }
    $script:feedDrop = $x; return }
}
# The game marks projected items with a small yellow triangle in the top left corner of the picture.
function Test-Warning([System.Drawing.Bitmap]$bmp, $g) {
  $u = $g.u; $cx = $g.navCatalog.x - $u * .0835 - $u * .14; $cy = $g.navCatalog.y + $u * .169; $r = $u * .012; $n = 0
  for ($y = [int]($cy - $r); $y -lt $cy + $r; $y++) { for ($x = [int]($cx - $r); $x -lt $cx + $r; $x++) { $c = $bmp.GetPixel($x, $y); if ($c.R -gt 140 -and $c.R - $c.B -gt 50 -and $c.G -gt 90) { $n++ } } }
  $n -gt $r * $r * .06
}
function Test-Projected { $h = Get-GameWindow; $s = Get-State; if (!$h -or !$s) { return $true }
  $b = [TR.Win]::Capture($h); if (!$b) { return $true }; try { Test-Warning $b $s } finally { $b.Dispose() } }
# Cheap resales may only use a small part of your credits, so most stays ready for new drops.
$script:snipeLog = "$PSScriptRoot\snipes.csv"
function Get-OverBudget($price, $balance, $cfg) {
  $save = Get-Savings $balance $cfg; if ($save -and $balance - $price -lt $save) { return "saving $save credits for new drops" }
  if ($price -gt $balance * $cfg.SnipeMaxPercentEach / 100) { return "$price is over $($cfg.SnipeMaxPercentEach)% of your credits, saving them for new drops" }
  $spent = 0; if (Test-Path $script:snipeLog) { foreach ($x in Import-Csv $script:snipeLog -Encoding UTF8) { if ([datetime]$x.time -gt (Get-Date).AddDays(-1)) { $spent += [double]$x.price } } }
  $spent += Get-Spent $script:investLog 1
  if ($spent + $price -gt ($balance + $spent) * $cfg.SnipeMaxPercentPerDay / 100) { return "today's resale budget is used up, saving the rest for new drops" }
}
# Reads a sold-out item's page: title, RAP, best price and the reseller rows.
function Read-Resale($words) {
  $words = @($words); $g = Read-Game $words; if (!$g -or !$g.back -or $g.dialog) { return $null }
  $u = $g.u; $hx = $g.navCatalog.x - $u * .0835
  # Text by position, left and right halves separately, so wrapped or split lines still read in order.
  $under = $words | Where-Object { $_.y -gt $g.navCatalog.y + $u * .05 }
  $leftText = Join-Words ($under | Where-Object { $_.x -gt $hx + $u * .17 -and $_.x -lt $hx + $u * .69 }); $rightText = Join-Words ($under | Where-Object { $_.x -ge $hx + $u * .69 })
  if ($leftText -notmatch 'Sold out') { return $null }
  $res = $words | Where-Object { $_.t -eq 'Resellers' -and $_.x -gt $hx + $u * .6 } | Select-Object -First 1; if (!$res) { return $null }
  $end = $words | Where-Object { $_.t -eq 'Sell' -and $_.x -gt $hx + $u * .6 -and $_.y -gt $res.y } | Select-Object -First 1
  $endY = if ($end) { $end.y } else { $res.y + $u * .35 }
  $col = $words | Where-Object { $_.x -gt $hx + $u * .17 -and $_.x -lt $hx + $u * .68 }
  $meta = $col | Where-Object { $_.t -eq 'Limited' -and $_.y -gt $g.back.y } | Sort-Object y | Select-Object -First 1; if (!$meta) { return $null }
  $title = Join-Words ($col | Where-Object { $_.y -gt $g.back.y + $u * .02 -and $_.y -lt $meta.y - $u * .018 })
  $raps = @([regex]::Matches("$leftText # $rightText", 'RAP: ?([\d,.]+)') | ForEach-Object { ConvertTo-Number $_.Groups[1].Value } | Select-Object -Unique)
  $best = if ($leftText -match 'Best price:? ?([\d,.]+)') { ConvertTo-Number $Matches[1] }
  $top = Join-Words ($words | Where-Object { $_.y -lt $g.navCatalog.y - $u * .03 -and $_.x -gt $hx + $u * .5 })
  $me = if ($top -match 'Logged in as (.+?)(?: \S{1,3})? [\d,.]+ Next') { $Matches[1] -replace '\s', '' }
  $rows = @($words | Where-Object { $_.x -gt $hx + $u * .97 -and $_.x + $_.w -lt $hx + $u * 1.11 -and $_.y -gt $res.y + $u * .03 -and $_.y -lt $endY - $u * .02 -and $_.t -match '^(\d[\d,.]*|[1lI|][\dOolI|]{0,2})$' } | Sort-Object y | ForEach-Object {
    $p = $_; $who = ($words | Where-Object { $_.x -gt $hx + $u * .76 -and $_.x -lt $p.x -and [Math]::Abs($_.y - $p.y) -lt $u * .02 -and $_.t -match '^[@O]' } | Select-Object -First 1).t
    [pscustomobject]@{ price=$(if ($p.t -match '^\d[\d,.]*$') { ConvertTo-Number $p.t } else { ConvertTo-Digits $p.t }); seller=$who; buy=[pscustomobject]@{ t='Buy'; x=$hx + $u * 1.153; y=$p.y; w=$u * .012; h=$p.h } } })
  # Lowest price on the 30 day chart: its scale is printed left of the chart, highest on top and lowest at the bottom.
  $ph = $col | Where-Object { $_.t -eq 'history' } | Select-Object -First 1; $low = $null
  if ($ph) { $sc = @($words | Where-Object { $_.x -gt $hx + $u * .14 -and $_.x + $_.w -lt $hx + $u * .27 -and $_.y -gt $ph.y - $u * .005 -and $_.y -lt $ph.y + $u * .2 -and $_.t -match '^\d[\d,.]*[KM]?$' } | ForEach-Object {
      $m = if ($_.t -match 'K$') { 1000 } elseif ($_.t -match 'M$') { 1000000 } else { 1 }; if ($m -gt 1) { [double]($_.t -replace '[KM,]', '') * $m } else { ConvertTo-Number $_.t } } | Where-Object { $_ -ge 50 })
    if ($sc.Count -ge 2) { $low = ($sc | Measure-Object -Minimum).Minimum } }
  # First and last day under the chart: how long it has been reselling.
  $days = $null; if ($ph) { $dt = Join-Words ($words | Where-Object { $_.x -gt $ph.x - $u * .1 -and $_.x -lt $hx + $u * .69 -and $_.y -gt $ph.y + $u * .12 -and $_.y -lt $ph.y + $u * .2 })
    $ds = @([regex]::Matches($dt, '\b(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]* ?([0-3]?[\dOolI])\b') | ForEach-Object { try { [datetime]::new(2026, 1 + [Array]::IndexOf(('Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'), $_.Groups[1].Value), [int](ConvertTo-Digits $_.Groups[2].Value)) } catch { } })
    if ($ds.Count -eq 2) { $days = ($ds[1] - $ds[0]).TotalDays; if ($days -lt 0) { $days += 365 }; if ($days -gt 31) { $days = $null } } }
  $own = if ($leftText -match 'You own ([\dOo]+) of this item') { ConvertTo-Number ($Matches[1] -replace '[Oo]', '0') }
  $copies = if ($leftText -match '([\d,.]+) cop(?:y|ies) exist') { ConvertTo-Number $Matches[1] }
  [pscustomobject]@{ copies=$copies; own=$own; low=$low; days=$days; title=$title; rap=$(if ($raps.Count -eq 1) { $raps[0] }); best=$best; rows=$rows; me=$me; balance=$g.balance }
}
# Empty answer = good deal. Otherwise the reason not to buy.
function Get-NoDeal($r, $cfg) {
  # Over StealPrice it only counts when the others ask at least double, so a fake-high RAP can't make a normal price look like a steal.
  $o = @($r.rows | Select-Object -Skip 1 | ForEach-Object price | Sort-Object); $m = if ($null -ne $cfg.StealPrice) { [double]$cfg.StealPrice } else { 100 }
  if ($r.rows.Count -and (Test-Steal $r.rows[0].price $r.rap $cfg) -and ($r.rows[0].price -le $m -or (!(Get-TooNew $r.title $r.days $cfg) -and $o.Count -and $r.rows[0].price * 2 -le $o[[Math]::Floor($o.Count / 2)]))) {   # practically free: only skip your own listing
    if ($r.me -and $r.rows[0].seller -and (Test-Same ($r.rows[0].seller -replace '^[@O]', '') $r.me)) { return 'your own listing' }
    $why = Get-NextRisk $o $(if (!(Get-TooNew $r.title $r.days $cfg)) { $r.rap }) $r.balance $cfg; if ($why) { return $why }
    if ($null -ne $r.balance) { return Get-Skip $r.rows[0].price $r.balance $cfg }; return }
  if (!$r.rap -or $r.rap -lt 100) { return 'no clear RAP' }
  if (!$r.rows.Count -or !$r.best) { return 'no listings readable' }
  $p = $r.rows[0].price
  if ($p -ne $r.best) { return "prices don't agree ($p vs $($r.best))" }
  if ($r.me -and $r.rows[0].seller -and (Test-Same ($r.rows[0].seller -replace '^[@O]', '') $r.me)) { return 'your own listing' }
  $why = Get-TooNew $r.title $r.days $cfg; if ($why) { return $why }
  $high = Get-FallFrom $r.title $r.rap; if ($high) { return "its RAP is dropping fast ($high to $($r.rap)), so $p may not be cheap for long" }
  # Not a steal, but still under its RAP: worth owning one copy to build your total RAP.
  $fair = $p -gt $r.rap * $cfg.SnipeBelowPercentOfRAP / 100
  if ($fair -and $p -gt $r.rap * $cfg.FairBuyPercentOfRAP / 100) { return "$p isn't cheap enough (RAP $($r.rap))" }
  if ($fair -and $r.own -ne 0) { return $(if ($null -eq $r.own) { "couldn't read how many you own" } else { "you already own one, and $p isn't cheap enough for another (RAP $($r.rap))" }) }
  $o = @($r.rows | Select-Object -Skip 1 | ForEach-Object price | Sort-Object)
  if (!$fair -and $o.Count -and $p -gt $o[[Math]::Floor($o.Count / 2)] * .75) { return "others are selling for about the same, so the RAP looks inflated" }
  if (!$r.low) { return "couldn't read its price history, so I can't rule out an inflated RAP" }
  if ($r.rap -gt $r.low * 1.4) { return "its RAP shot up from $($r.low) to $($r.rap), so it may be inflated" }
  $why = Get-Skip $p $r.balance $cfg; if ($why) { return $why }
  $why = Get-OverBudget $p $r.balance $cfg; if ($why) { return $why }
  Get-NextRisk $o $r.rap $r.balance $cfg
}
function Get-ItemPage { $w = Get-Words; if ($w) { Read-Resale $w.words } }
# The new title appears before the new prices, so wait for a complete page that reads the same twice.
function Wait-Page([string]$name, $ms = 4500) {
  $e = [Environment]::TickCount + $ms; $prev = ''; $last = $null
  do { $r = Get-ItemPage
    if ($r -and $r.title) { $last = $r
      if ($r.rows.Count -and (Test-Title $r.title $name) -and (Test-Steal $r.rows[0].price $r.rap $script:cfg)) { return $r }   # no time to lose
      $full = $r.rap -and $r.best -and $r.rows.Count -and $r.rows[0].price -eq $r.best -and (Test-Title $r.title $name)
      $now = "$($r.title)|$($r.rap)|$($r.best)|$(@($r.rows | ForEach-Object price) -join ',')"
      if ($full -and $now -eq $prev) { return $r }; $prev = $now }
    Pause-Ms 120 } while ([Environment]::TickCount -lt $e)
  $last
}
# Reads whatever box the game shows after pressing a reseller's Buy button.
function Get-ResaleBox { $w = Get-Words; if (!$w) { return $null }
  $g = Read-Game $w.words; $all = ($w.words | ForEach-Object t) -join ' '; $m = [regex]::Match($(if ($g -and $g.boxText) { $g.boxText } else { $all }), 'Buy ([^?]+?) for ([\d,.]+|[\dOolI|][\dOolI|,.]*) Cr\w+')
  [pscustomobject]@{ box=($all -match 'Confirm Purchase'); name=$(if ($m.Success) { $m.Groups[1].Value }); price=$(if ($m.Success) { if ($m.Groups[2].Value -match '^[\d,.]+$') { ConvertTo-Number $m.Groups[2].Value } else { ConvertTo-Digits $m.Groups[2].Value } }); confirm=$g.confirm; cancel=$g.cancel; done=$g.done; close=$g.close; balance=$g.balance; busy=$g.busy } }
function Test-Cheap($price, $rap, $cfg) { $price -gt 0 -and $rap -ge 100 -and $price -le $rap * [Math]::Max([double]$cfg.SnipeBelowPercentOfRAP, [double]$cfg.FairBuyPercentOfRAP) / 100 }
# Goes through the whole catalog, cheapest first, and checks the first good buy it sees. Stops for a new Discord post.
function Find-CatalogDeal($cfg, $post) {
  $r = Get-Words; if (!$r) { return $false }; $s = Read-Game $r.words; if (!$s -or !$s.newest) { return $false }
  $lo = $r.words | Where-Object { $_.t -match '^Low' -and [Math]::Abs($_.y - $s.newest.y) -lt $s.u * .025 } | Select-Object -First 1
  if (!$lo -or !(Click-Word $lo)) { return $false }; Pause-Ms 800
  $s = Get-State; if ($s -and $s.newest) { [void](Move-ToTop $s) }
  Update-Picks $cfg
  $seen = @{}; $still = 0; $e = (Get-Date).AddSeconds(30)
  for ($n = 1; $still -lt 4 -and (Get-Date) -lt $e; $n++) {
    $s = Get-State; if (!$s -or !$s.newest) { return $true }; $new = 0
    foreach ($c in $s.cards) { $k = Get-Key $c.name; if (!$k) { continue }; if (!$seen[$k]) { $seen[$k] = 1; $new++; if (!$c.inStock) { Add-Price $c.name $c.price $c.rap } }
      # Something in stock that I've never seen: stop here and look at the newest items right away.
      if ($c.inStock -and $known -and !$script:stockSeen[$k] -and !(Test-In $c.name $known)) { $script:stockSeen[$k] = 1; return $true }
      if ($c.inStock -or $c.odd -or $c.cy -lt $s.newest.y + $s.u * .08) { continue }
      if ((!(Test-Cheap $c.price $c.rap $cfg) -or (Get-OverBudget $c.price $s.balance $cfg)) -and !(Test-InvestCard $c $s.balance $cfg)) { continue }
      $j = "$k|$($c.price)|$($c.rap)"; if ($script:looked[$j] -and ((Get-Date) - $script:looked[$j]).TotalMinutes -lt 30) { continue }
      $script:looked[$j] = Get-Date; $x1 = $c.cx; $y1 = $c.cy; [void](Invoke-Snipe { Click-At $x1 $y1 } $c.name $cfg); $script:scanAgain = $true; return $true }
    if ($new) { $still = 0 } else { $still++ }
    if ($script:feedDrop) { return $true }
    if ($n % 5 -eq 0 -and $post) { if (Test-NewPost (Get-LastPost)) { $script:postHit = $true; return $true } }
    Move-Grid $s -240 2
    Pause-Ms 240 }
  $true
}
function Get-Rap([string]$name) { foreach ($k in $script:raps.Keys) { if ((Test-Same $k $name) -or (Test-CutName $name $k)) { return $script:raps[$k] } } }

function Invoke-Snipe([scriptblock]$open, [string]$name, $cfg) { try { Invoke-SnipeNow $open $name $cfg } finally { $script:noBreak = $false } }
function Invoke-SnipeNow([scriptblock]$open, [string]$name, $cfg) {
  if (!(& $open)) { return 'failed' }
  $got = 0
  for ($i = 0; $i -lt 5; $i++) { $script:noBreak = $false
    $r = Wait-Page $name; if (!$r) { return $(if ($got) { 'bought' } else { 'failed' }) }
    if ($r.rap) { $script:raps[$r.title] = $r.rap }
    if (!(Test-Title $r.title $name)) { Say "Opened '$($r.title)' instead of '$name', leaving it." Yellow; return 'failed' }
    if ($r.rap) { Add-Price $r.title $r.best $r.rap }
    $why = Get-NoDeal $r $cfg; $inv = $false
    if ($why -and $cfg.InvestOn) { $no = Get-NoInvest $r $cfg; if (!$no) { $inv = $true; $why = $null } elseif (Test-Pick $r.title) { $why = "$why. Not investing: $no" } }
    if ($why) { if (!$got) { Say "Checked $($r.title): $why." }; return $(if ($got) { 'bought' } else { 'pass' }) }
    $steal = Test-Steal $r.rows[0].price $r.rap $cfg
    if (!$steal -and (Test-Projected)) { Say "Checked $($r.title): it has the projected warning, leaving it." Yellow; return $(if ($got) { 'bought' } else { 'pass' }) }
    $p = $r.rows[0].price
    if ($cfg.PracticeMode) { Say "PRACTICE: would have $(if ($inv) { 'invested in' } else { 'sniped' }) $($r.title) for $p (RAP $($r.rap))." Cyan; return 'pass' }
    if (!$steal) { $again = Get-ItemPage; if (!$again -or $again.rows.Count -lt 1 -or $again.rows[0].price -ne $p -or $again.best -ne $p) { continue } }   # must read the same twice
    if ($inv) { Say "INVESTING in $($r.title): $p, RAP $($r.rap), up $([Math]::Round(((Get-Trend $r.title).growth - 1) * 100))% while I watched, $($r.copies) copies exist. Buying." Green } else { Say "DEAL: $($r.title) for $p, RAP $($r.rap). Buying." Green }
    $script:noBreak = $true   # don't walk away from a half-done purchase
    $notes = Get-NoteSpot; $old = @(Read-Notes $notes); if ($notes) { $notes.Dispose() }; $note = $null
    $c = Click-Listing $r.title $p; if ($c -eq 'changed') { Say "$($r.title) for ${p}: that listing just changed, so I didn't press Buy." Yellow; continue }
    if ($c -ne 'clicked') { return 'failed' }   # this buys at once, without a confirm box: never click it twice
    $e = [Environment]::TickCount + 4000; $b = $null
    do { Pause-Ms 80; $b = Get-ResaleBox; if (!($b -and $b.box)) { $note = Get-NewNote $old $r.title } } while (!$note -and !($b -and ($b.done -or ($b.box -and $b.confirm))) -and [Environment]::TickCount -lt $e)
    $asked = $b -and $b.box; if ($asked) { Set-Asks $true }
    if ($asked -and !$b.done) {
      if ($b.price -ne $p -or !(Get-Key $b.name).Contains((Get-Key $r.title))) { Say "The box says '$($b.name)' for $($b.price), expected $($r.title) for $p. Cancelling." Red; if ($b.cancel) { [void](Click-Word $b.cancel) } else { Close-Popup }; return 'failed' }
      if (!(Click-Word $b.confirm)) { return 'failed' }
      $e = [Environment]::TickCount + 5000; $e2 = $e + 10000; $press = [Environment]::TickCount; $n2 = 0
      do { Pause-Ms 80; $b = Get-ResaleBox
        # Still asking the same thing: the click didn't register.
        if ($b.box -and $b.confirm -and !$b.busy -and $b.price -eq $p -and $n2 -lt 3 -and [Environment]::TickCount - $press -gt 600 -and (Get-Key $b.name).Contains((Get-Key $r.title))) { $n2++; $press = [Environment]::TickCount; [void](Click-Word $b.confirm) }
        if ($b.busy) { $e = [Math]::Min($e2, [Environment]::TickCount + 3000) } } while (!($b -and $b.done) -and [Environment]::TickCount -lt $e) }
    if (!$note) { $note = Get-NewNote $old $r.title }
    if ($note -and !$asked) { Set-Asks $false }
    if ($note) { $ok = $true; if ($b -and $b.done -and $b.close) { [void](Click-Word $b.close) }; if ($note.price) { if ($note.price -gt $p) { Say "WARNING: $($r.title) was listed for $p, but the game says it cost $($note.price)." Red }; $p = $note.price } }
    elseif ($b -and $b.done) { if ($b.close) { [void](Click-Word $b.close) }; $ok = $true }
    else { Close-Popup; $st = Get-State; $now = $st.balance; $ok = if ($null -ne $r.own -and $null -ne $st.own) { $st.own -gt $r.own } else { $null -ne $now -and $now -le $r.balance - $p * .5 } }
    if (!$ok) { Say "Didn't get $($r.title). Someone was probably faster." Yellow; return $(if ($got) { 'bought' } else { 'failed' }) }
    [pscustomobject]@{ time=(Get-Date).ToString('o'); name=$r.title; price=$p; rap=$r.rap } | Export-Csv $(if ($inv) { $script:investLog } else { $script:snipeLog }) -Append -NoTypeInformation -Encoding UTF8
    $got++; Say "$(if ($inv) { 'INVESTED in' } else { 'SNIPED' }) $($r.title) for $p (RAP $($r.rap))" Green; [Console]::Beep(1500, 300); Pause-Ms 500
    if (!$steal -and $p -gt $r.rap * $cfg.SnipeBelowPercentOfRAP / 100) { return 'bought' } }   # fair buys: one copy only
  'bought'
}
# One quick pass. $idle = you're not using the PC, so it may also open pages just to learn an item's RAP.
function Find-Snipe($s, [bool]$idle, $cfg) {
  if ($cfg.SnipeBelowPercentOfRAP -le 0 -or !$s) { return $false }
  foreach ($c in $s.cards) { if ($c.rap) { $script:raps[$c.name] = $c.rap; if (!$c.inStock) { Add-Price $c.name $c.price $c.rap } } }
  Step 'copying the news feed'; $h = Get-GameWindow; $b = if ($h) { [TR.Win]::Capture($h) }; if (!$b) { return $false }
  try { $w = @(Get-NewsWords $b 1.5); $feed = @(if ($w.Count) { Read-Feed $w $script:newsK }) } finally { $b.Dispose() }
  Step 'checking the feed'; $jobs = @()
  foreach ($c in $s.cards) { if (!$c.inStock -and !$c.odd -and (Test-Cheap $c.price $c.rap $cfg)) { $x1 = $c.cx; $y1 = $c.cy; $jobs += @{ name=$c.name; key="$(Get-Key $c.name)|$($c.price)"; wait=30; sure=$true; open={ Click-At $x1 $y1 }.GetNewClosure() } } }
  foreach ($c in $s.cards) { if (!$c.inStock -and !$c.odd -and (Test-Steal $c.price $c.rap $cfg)) { $x1 = $c.cx; $y1 = $c.cy; $jobs = @(@{ name=$c.name; key="$(Get-Key $c.name)|$($c.price)"; wait=3; sure=$true; open={ Click-At $x1 $y1 }.GetNewClosure() }) + $jobs } }
  foreach ($f in $feed) { $rap = Get-Rap $f.name; $l = $f.link
    $go = if ($f.price -and $rap) { Test-Cheap $f.price $rap $cfg } elseif ($f.price) { $idle -and $f.price -le $s.balance } else { $idle }
    if ($go) { $jobs += @{ name=$f.name; key="$(Get-Key $f.name)|$(if ($rap -or !$f.price) { $f.price } else { 'learn' })"; wait=30; sure=[bool]($f.price -and $rap); open={ Click-Word $l }.GetNewClosure() } } }
  foreach ($j in $jobs) { if ($script:looked[$j.key] -and ((Get-Date) - $script:looked[$j.key]).TotalMinutes -lt $j.wait) { continue }
    # Each page takes several seconds away from watching for drops, so only peek at unknown items every 2 minutes.
    if (!$j.sure) { if ($script:peekAt -and ((Get-Date) - $script:peekAt).TotalSeconds -lt 120) { continue }; $script:peekAt = Get-Date }
    $script:looked[$j.key] = Get-Date; [void](Invoke-Snipe $j.open $j.name $cfg); return $true }
  $false
}
