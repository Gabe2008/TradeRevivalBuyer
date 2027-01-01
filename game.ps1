# Turns words read off the screen into catalog cards, item pages and purchase boxes.
function Get-Key([string]$s) { [TR.Names]::Key($s) }
# Allows small misreads only in longer names (1 letter in 8), and never when digits differ ("Sword 2" vs "Sword 3").
function Test-Same([string]$a, [string]$b) { [TR.Names]::Same($a, $b) }
function ConvertTo-Number([string]$s) { $d = ($s -replace '^\D{1,3}(?=\d)','') -replace '[,.]',''; if ($d -match '^\d{1,12}$') { [long]$d } else { $null } }
function Join-Words($ws) {
  $rows = @(); $row = @(); $lastB = $null
  foreach ($w in @($ws) | Where-Object { $_ } | Sort-Object { $_.y + $_.h / 2 }) { $m = $w.y + $w.h / 2
    if ($null -ne $lastB -and $m - $lastB -gt $tall * .6) { $rows += (($row | Sort-Object x | ForEach-Object t) -join ' '); $row = @() }
    if (!$row) { $tall = $w.h } else { $tall = [Math]::Max($tall, $w.h) }
    $row += $w; $lastB = $m }
  if ($row) { $rows += (($row | Sort-Object x | ForEach-Object t) -join ' ') }
  $rows -join ' '
}

# Small text gets misread: "10x" as "IOX", "50x" as "SOX", "for 5000" as "SCOO". Only used where a number has to be.
function ConvertTo-Digits([string]$t) { $n = $t -creplace '[OoCQD]','0' -creplace '[lI|i!]','1' -creplace '[Ss]','5' -creplace '[Zz]','2' -creplace 'B','8' -replace '[^\d]',''; if ($n -and $n.Length -le 12) { [long]$n } }
# How different two names may be when everything else about the box already fits: 1 letter in 3.
function Test-Near([string]$a, [string]$b) { $a = Get-Key $a; $b = Get-Key $b; if (!$a -or !$b) { return $false }
  $row = 0..$b.Length; for ($i = 1; $i -le $a.Length; $i++) { $last = $row[0]; $row[0] = $i; for ($j = 1; $j -le $b.Length; $j++) { $c = [Math]::Min([Math]::Min($row[$j], $row[$j - 1]) + 1, $last + [int]($a[$i - 1] -ne $b[$j - 1])); $last = $row[$j]; $row[$j] = $c } }
  $row[$b.Length] -le [Math]::Max($a.Length, $b.Length) / 3 }
# "Buy 10x Robot Beanie for 5000 Credits?" -> amount, name and total. BoxWant is what the bot is trying to buy (amount, name, price each).
$script:boxWant = $null
function Read-BoxText([string]$text) {
  $m = [regex]::Match($text, '\b\w?[uv]y\s+(?:(?<q>[\dlI|iOoCSsZzBQD ,]{1,6}?)\s?[xX\u00D7]\s+)?(?<n>.+?)\s+(?:for\s+)?(?<p>[\dOoCQDSslI|ZzB][\dOoCQDSslI|ZzB,. ]*?)\s*C[rn]\w+'); if (!$m.Success) { return }
  $qty = ConvertTo-Digits $m.Groups['q'].Value; $sum = ConvertTo-Digits $m.Groups['p'].Value; $name = $m.Groups['n'].Value; $w = $script:boxWant
  if ($w -and (Test-Near ($name -replace '^\S{1,4}[xX]\s+','' -replace '\s+f\w{1,2}$','') $w.name)) { $name = $w.name
    # The total says how many: 5000 for something that costs 500 is 10 copies.
    if ($w.price -and $sum -and $sum % $w.price -eq 0) { $q = $sum / $w.price; if ($q -ge 1 -and $q -le $w.n -and (!$qty -or $q -eq $w.n)) { $qty = $q } } }
  if ($qty -and $sum) { [pscustomobject]@{ qty=[int]$qty; name=$name; price=$sum } }
}
# "You can buy another in 8 seconds", "Buy again in 0:12", "Wait 1m 5s" -> seconds. Nothing if no such text.
function Get-WaitText([string]$t) {
  $m = [regex]::Match($t, '(?i)(?:\b(?:buy|purchase|another|again|more|available|ready|next)\b[^.!?]{0,40}?\bin\s+|\bwait\s+|\bcooldown\W+)(?:about |another )?(?:(?<h>\d{1,2}):(?<m>\d\d):(?<s>\d\d)|(?<m>\d{1,3}):(?<s>\d\d)|(?=\d)(?:(?<h>\d+)\s*h(?:rs?|ours?)?\b\W*)?(?:(?<m>\d+)\s*m(?:ins?|inutes?)?\b\W*)?(?:(?<s>\d+)(?:\.\d+)?\s*s(?:ecs?|econds?)?\b)?)')
  if (!$m.Success) { return }; $n = { param($k) if ($m.Groups[$k].Success) { [int]$m.Groups[$k].Value } else { 0 } }; $x = (& $n 'h') * 3600 + (& $n 'm') * 60 + (& $n 's'); if ($x -gt 0) { $x }
}
# Reads the whole Trade Revival panel. Sizes are all relative to the blue menu bar, so any resolution works.
function Read-Game($words) {
  $words = @($words); $home1 = $null; $set = $null
  # Find the blue menu bar from whichever buttons were readable (any 4 in a row, or both ends), since single words get missed.
  $spot = @{ Home=0; Catalog=.0835; Avatar=.186; Inventory=.278; Trade=.3955; Robux=.479; Names=.57; Leaderboards=.667; Settings=1 }
  $nav = @($words | Where-Object { $spot.ContainsKey($_.t) })
  foreach ($r in $nav) {
    $row = @($nav | Where-Object { [Math]::Abs(($_.y + $_.h / 2) - ($r.y + $r.h / 2)) -lt $r.h * .6 } | Sort-Object x)
    $seen = @($row | ForEach-Object t | Select-Object -Unique)
    if ($seen.Count -lt 4 -and !($seen -contains 'Home' -and $seen -contains 'Settings')) { continue }
    $f = $row[0]; $l = $row[-1]; $span = $spot[$l.t] - $spot[$f.t]; if ($span -lt .25) { continue }
    $u0 = ($l.x - $f.x) / $span; $x0 = $f.x - $u0 * $spot[$f.t]
    if ($row | Where-Object { [Math]::Abs($_.x - ($x0 + $u0 * $spot[$_.t])) -gt $u0 * .012 }) { continue }
    $top0 = ($row | Measure-Object y -Minimum).Minimum; $h0 = $u0 * .0145
    $home1 = [pscustomobject]@{ t='Home'; x=$x0; y=$top0; w=$u0 * .053; h=$h0 }; $set = [pscustomobject]@{ t='Settings'; x=$x0 + $u0; y=$top0; w=$u0 * .076; h=$h0 }
    break }
  if (!$home1) { return $null }
  $u = $set.x - $home1.x; $hy = $home1.y; $hx = $home1.x
  $s = [pscustomobject]@{ u=$u; balance=$null; navCatalog=$null; newest=$null; cards=@(); buy=$null; back=$null
    title=''; price=$null; dialog=$null; confirm=$null; cancel=$null; done=$false; close=$null; pageLeft=$null; pageTotal=$null; resaleClosed=$false; soldOut=$false; canBuy=$null; qtyBox=$null; closeX=$null; boxText=''; limitRead=$false; maxed=$false; boxOne=''; boxOpen=$false; boxRight=$null; own=$null; busy=$false; gone=$false; waitSec=$null }
  $next = $words | Where-Object { $_.t -eq 'Next' -and $_.y -lt $hy } | Select-Object -First 1
  if ($next) { $b = $words | Where-Object { $_.x -lt $next.x -and $next.x - $_.x -lt $u * .16 -and [Math]::Abs($_.y - $next.y) -lt $_.h -and $_.t -match '^[\d,.]+$' } | Sort-Object x | Select-Object -Last 1
    if ($b) { $s.balance = ConvertTo-Number $b.t } }
  $s.navCatalog = [pscustomobject]@{ t='Catalog'; x=$hx + $u * .0835; y=$hy; w=$u * .07; h=$u * .0145 }
  # The panel's X sits at a fixed spot next to the menu bar (it's too small to read reliably).
  $s.closeX = [pscustomobject]@{ t='X'; x=$hx + $u * 1.2175; y=$hy + $u * .064; w=$u * .012; h=$u * .012 }
  $s.back = $words | Where-Object { $_.t -eq 'Back' -and $_.y -gt $hy } | Select-Object -First 1
  # The highlighted "Newest" button isn't always readable, so any part of the catalog page counts as "open".
  $signs = @($words | Where-Object { $_.y -gt $hy + $u * .05 -and $_.x -lt $hx + $u * .5 -and $_.t -match '^(Category|Accessories|Bundles|Search|Faces|Gears)$' } | ForEach-Object t | Select-Object -Unique)
  $read = $words | Where-Object { $_.t -eq 'Newest' -and $_.y -gt $hy } | Select-Object -First 1
  if (!$s.back -and ($read -or $signs.Count -ge 2)) { $s.newest = [pscustomobject]@{ t='Newest'; x=$hx + $u * .5337; y=$hy + $u * .1263; w=$u * .066; h=$u * .0145 } }

  $all = ($words | ForEach-Object t) -join ' '
  if ($all -match 'Confirm Purchase') {
    # Read only inside the box: long text wraps onto a second line, and words from the page behind it got mixed in.
    $s.boxText = $all; $ct = $words | Where-Object { $a = $_; $_.t -eq 'Confirm' -and ($words | Where-Object { $_.t -eq 'Purchase' -and [Math]::Abs($_.y - $a.y) -lt $u * .01 -and $_.x -gt $a.x -and $_.x - $a.x -lt $u * .12 }) } | Select-Object -First 1
    $cb = if ($ct) { $words | Where-Object { $_.t -eq 'Confirm' -and $_.y - $ct.y -gt $u * .06 -and [Math]::Abs($_.x - $ct.x) -lt $u * .2 } | Sort-Object y | Select-Object -First 1 }
    # The box isn't the same size next to the menu on every screen (on a laptop it's much wider), so measure it by its own buttons.
    if ($cb) { $mid = $cb.x + $cb.w / 2; $ca = $words | Where-Object { $_.t -eq 'Cancel' -and [Math]::Abs($_.y - $cb.y) -lt $u * .02 -and $_.x -gt $cb.x } | Select-Object -First 1
      $s.boxRight = $u * .02 + $(if ($ca) { $ca.x + $ca.w / 2 + $mid - $ct.x } else { $ct.x + ($mid - $ct.x) * 3.8 }); $script:boxWide = $s.boxRight - $ct.x + $u * .012
      $s.boxText = Join-Words ($words | Where-Object { $_.y -gt $ct.y + $u * .02 -and $_.y -lt $cb.y - $u * .015 -and $_.x -gt $ct.x - $u * .012 -and $_.x + $_.w -lt $s.boxRight }) }
    if ($s.boxText -match 'Buy ([\dlI|O,]+)\s?x (.+?) for ([\d,.]+) Credits') { $s.dialog = [pscustomobject]@{ qty=[int](($Matches[1] -replace '[lI|]','1' -replace 'O','0') -replace ',',''); name=$Matches[2]; price=ConvertTo-Number $Matches[3] } }
    else { $s.dialog = Read-BoxText $s.boxText }
    if ($s.dialog -and $script:boxWant) { $d2 = Read-BoxText $s.boxText; if ($d2 -and $d2.name -eq $script:boxWant.name) { $s.dialog = $d2 } }
    if (!$s.dialog -and $s.boxText -match '\w?uy [1lI|]\s?x (.+?) for\b') { $s.boxOne = $Matches[1] }   # one copy, but the price isn't readable
    # Two "Confirm" words: the box title and, below it, the button.
    $cs = @($words | Where-Object t -eq 'Confirm' | Sort-Object y)
    if ($cs.Count -ge 2 -and $cs[-1].y - $cs[0].y -gt $u * .06) { $s.confirm = $cs[-1]; $s.boxOpen = $true }
    $s.cancel = $words | Where-Object t -eq 'Cancel' | Select-Object -First 1
    if (!$s.cancel -and $s.confirm) { $s.cancel = [pscustomobject]@{ t='Cancel'; x=$s.confirm.x + $(if ($ct -and $s.confirm.x -gt $ct.x) { ($s.confirm.x + $s.confirm.w / 2 - $ct.x) * 1.65 } else { $u * .154 }); y=$s.confirm.y; w=$s.confirm.w; h=$s.confirm.h } }
  }
  if ($all -match 'Purchase Complete|You got ') { $s.done = $true; $s.close = $words | Where-Object t -eq 'Close' | Select-Object -Last 1 }

  # The button is always at the same spot across: a description saying "Buy it now or walk de plank!" isn't it.
  $buy = $words | Where-Object { $_.t -ceq 'Buy' -and $_.y -gt $hy -and $_.x -gt $hx + $u * .2 -and $_.x -lt $hx + $u * .34 } | Where-Object { $b = $_; $words | Where-Object { $_.t -ceq 'Now' -and [Math]::Abs($_.y - $b.y) -lt $_.h -and $_.x -gt $b.x -and $_.x - $b.x -lt $u * .06 } } | Select-Object -Last 1
  if ($all -match 'You own ([\dOoIl|]{1,5}) of this') { $s.own = ConvertTo-Digits $Matches[1] }
  # The Buy button says "Buying..." while the game is still working on it, which can take many seconds when it lags.
  # Some items make you wait between copies and say so somewhere on the page or in a message.
  $s.waitSec = Get-WaitText (Join-Words ($words | Where-Object { $_.y -gt $hy + $u * .1 -and $_.x -gt $hx + $u * .17 -and $_.x -lt $hx + $u * 1.25 }))
  $s.busy = !$buy -and [bool]($words | Where-Object { $_.t -match '^Buying' -and $_.y -gt $hy + $u * .15 -and $_.x -gt $hx + $u * .15 -and $_.x -lt $hx + $u * .45 })
  $s.gone = !$buy -and !$s.busy -and [bool]$s.back -and $all -match 'Sold out[!l1]'
  if (!$buy -and $s.back -and $all -match 'You can buy [0Oo] more') { $s.maxed = $true }   # you already own the most allowed: the game hides the Buy button
  if ($buy) { $s.buy = $buy
    # Proof the item is still sold by the game itself, not by a reseller.
    # Rebuild the page text by position: Windows sometimes splits one line into separate pieces.
    $under = $words | Where-Object { $_.y -gt $hy + $u * .05 }
    $all = (Join-Words ($under | Where-Object { $_.x -gt $hx + $u * .17 -and $_.x -lt $hx + $u * .69 })) + ' ' + (Join-Words ($under | Where-Object { $_.x -ge $hx + $u * .69 }))
    $s.resaleClosed = $all -match 'Resale opens when this item sells out'; 
    if ($all -match 'Limited.{0,8}?([\d,.]+) of ([\d,.]+) remaining') { $s.pageLeft = ConvertTo-Number $Matches[1]; $s.pageTotal = ConvertTo-Number $Matches[2] }
    # Right after opening, the page can still show the previous item's resellers. "3 of 19 remaining" with a Buy Now button counts more than that.
    $s.soldOut = !$s.resaleClosed -and ($all -match '\bSold out\b' -or (!$s.pageLeft -and $all -match '\bResellers\b'))
    # "You can buy 34 more (limit 35 per player)". If a limit is shown but unreadable, play safe with 1.
    if ($all -match 'You can buy ([\d,.]+) more') { $s.canBuy = ConvertTo-Number $Matches[1]; $s.limitRead = $true } elseif ($all -match 'You can buy|per player') { $s.canBuy = 1 }
    $q = $words | Where-Object { $_.t -match '^Qty' -and [Math]::Abs($_.y - $buy.y) -lt $u * .02 } | Select-Object -First 1
    if ($q) { $s.qtyBox = [pscustomobject]@{ t='Qty'; x=$q.x + $u * .085; y=$q.y; w=$u * .012; h=$q.h } }
    elseif ($s.buy -and $s.canBuy -gt 1) { $s.qtyBox = [pscustomobject]@{ t='Qty'; x=$s.buy.x + $u * .2805; y=$s.buy.y; w=$u * .012; h=$s.buy.h; guess=$true } }   # label unread: it sits a fixed distance from Buy Now
    $col = $words | Where-Object { $_.x -ge $hx + $u * .17 -and $_.x -lt $hx + $u * .69 }
    $p = $col | Where-Object { $d = $buy.y - $_.y; $d -gt $u * .02 -and $d -lt $u * .07 -and $_.t -match '^\D{0,3}\d[\d,.]*$' } | Select-Object -Last 1
    if ($p) { $s.price = ConvertTo-Number $p.t }
    # The title sits between "Back to Catalog" and the grey "Hat | Limited U | ..." line.
    $meta = $col | Where-Object { $_.t -match '^(Limited|remaining)$' -and $_.y -lt $buy.y } | Sort-Object y | Select-Object -First 1
    if ($meta -and $s.back) { $s.title = Join-Words ($col | Where-Object { $_.y -gt $s.back.y + $u * .02 -and $_.y -lt $meta.y - $u * .018 }) } }

  if ($s.newest) {
    $pitch = $u * .2212; $top = $s.newest.y + $s.newest.h * 2; $cards = @()
    foreach ($a in $words | Where-Object { $_.y -gt $top -and $_.t -match '^(RAP:?|remaining)$' }) {
      $stock = $a.t -eq 'remaining'
      $col = [Math]::Round((($(if ($stock) { $a.x + $a.w / 2 - $u * .045 } else { $a.x + $u * .045 })) - ($hx + $u * .196)) / $pitch)
      if ($col -lt 0 -or $col -gt 4) { continue }
      $cx = $hx + $u * .196 + $col * $pitch
      $in = $words | Where-Object { [Math]::Abs($_.x + $_.w / 2 - $cx) -lt $pitch * .49 }
      $price = $in | Where-Object { $d = $a.y - $_.y; $d -gt $u * .018 -and $d -lt $u * .043 -and $_.t -match '^\D{0,3}\d[\d,.]*$' } | Sort-Object w | Select-Object -Last 1
      $name = Join-Words ($in | Where-Object { $d = $a.y - $_.y; $d -gt $u * .052 -and $d -lt $u * .096 -and $_.h -gt $u * .009 })
      if (!$name) { continue }
      $row = Join-Words ($in | Where-Object { [Math]::Abs($_.y - $a.y) -lt $a.h * .8 })
      # No "SOLD OUT" tag and no stock count: on sale some other way, so it gets an alert instead of a purchase.
      $tag = $in | Where-Object { $d = $a.y - $_.y; $d -gt $u * .23 -and $d -lt $u * .29 -and $_.t -match 'SOLD|OUT' }
      $left = if ($stock -and $row -match '^\D{0,2}([\d,.]+) of [\d,.]+ remaining') { ConvertTo-Number $Matches[1] }
      # In stock = a full "N of M remaining" line centred under this very card, N above 0, and no SOLD OUT tag.
      if ($stock) { $rw = @($in | Where-Object { [Math]::Abs($_.y - $a.y) -lt $a.h * .8 } | Sort-Object x)
        $mid = ($rw[0].x + $rw[-1].x + $rw[-1].w) / 2
        $stock = $left -gt 0 -and !$tag -and [Math]::Abs($mid - $cx) -lt $pitch * .15 }
      $rap = if (!$stock -and $row -match 'RAP:? ([\d,.]+)') { ConvertTo-Number $Matches[1] }
      $cards += [pscustomobject]@{ name=$name; price=$(if ($price) { ConvertTo-Number $price.t }); inStock=$stock; odd=($a.t -ne 'remaining' -and !$tag -and $a.y - $u * .26 -gt $top); left=$left; rap=$rap; cx=$cx; cy=$a.y - $u * .16; y=$a.y; col=$col } }
    # Rows are counted from the top one, so small height differences within a row can't mix up the order.
    $y0 = ($cards | Measure-Object y -Minimum).Minimum; $s.cards = @($cards | Sort-Object { [Math]::Round(($_.y - $y0) / ($u * .15)) }, col) }
  $s
}
function Test-In([string]$n, $list) { $null -ne [TR.Names]::Find(@($list), $n) }
# New drops = in-stock cards ahead of the items that were already there. "Handled" drops from this session are
# skipped but don't hide other new items next to them, so two drops at once both get tried.
function Find-Drops($cards, [string[]]$known, [string[]]$front, [string[]]$handled = @()) {
  $cards = @($cards); $first = -1; $lastDone = -1; $seen = 0
  for ($i = 0; $i -lt $cards.Count; $i++) { $n = $cards[$i].name
    if (Test-In $n $handled) { $seen++; $lastDone = $i }
    elseif (Test-In $n $known) { $seen++; if ($first -lt 0) { if (!(Test-In $n $front)) { return @() }; $first = $i } } }
  # Only recent drops on the page: something new can sit in between them, so look all the way down to the last one.
  if ($first -lt 0) { $first = $lastDone }
  if ($seen -lt 3 -or $first -lt 1) { return @() }
  @($cards[0..($first - 1)] | Where-Object { !(Test-In $_.name $handled) -and (($_.inStock -and $_.left -ne 0) -or ($_.odd -and $_.price -gt 0)) })
}
function Get-Skip($price, $balance, $cfg) {
  if (!$price) { return 'could not read the price' }
  if ($null -eq $balance) { return 'could not read your credits' }
  if ($cfg.MaxPricePerItem -gt 0 -and $price -gt $cfg.MaxPricePerItem) { return "costs $price, over your max of $($cfg.MaxPricePerItem)" }
  if ($balance - $price -lt $cfg.KeepCredits) { return "costs $price, you have $balance (keeping $($cfg.KeepCredits))" }
}
# Most copies allowed by credits, the game's per-player limit and the stock left.
function Get-Quantity($price, $balance, $keep, $canBuy, $left) {
  $n = [Math]::Floor(($balance - $keep) / $price)
  foreach ($cap in $canBuy, $left) { if ($null -ne $cap) { $n = [Math]::Min($n, $cap) } }
  [int][Math]::Max(0, $n)
}
function Test-Rare($total, $cfg) { [bool]($total -and $total -le $cfg.DropLowStock) }
# Most copies of one drop. Over 50k each: 2 if it's rare (200 or fewer made), otherwise 1. No answer = only the spending limit counts.
function Get-DropCap($price, $total, $cfg) {
  if ($cfg.DropBigPrice -and $price -gt $cfg.DropBigPrice) { if (Test-Rare $total $cfg) { 2 } else { 1 } }
}
# Credits to spend on one drop. Rare: 100k. Others: up to 50k. More copies made = less likely to go up much, so less money, except when it's cheap.
function Get-DropBudget([double]$balance, $total, $cfg, $price = 0) {
  if (!$cfg.DropSpend) { return $balance }
  $rare = Test-Rare $total $cfg
  if ($price -gt $cfg.DropBigPrice) { return [Math]::Floor($balance * $(if ($rare) { .4 } else { .25 })) }
  if ($rare) { return [double]$cfg.DropSpendRare }
  $share = if ($price -le 5000) { if ($total -and $total -le 1000) { 1 } else { .5 } } elseif ($total -and $total -le 500) { .8 } elseif ($total -and $total -gt 1000) { .2 } else { .4 }
  [Math]::Floor($cfg.DropSpend * $share)
}
# The catalog cuts long names short: "Imperfectly Illegitimate" opens "Imperfectly Illegitimate Businessman".
# Is this page the item I clicked? Allows a title cut short on the page, and stray words (like a player's name tag) read into the catalog name.
function Test-Title([string]$title, [string]$card) {
  if ((Test-Same $title $card) -or (Test-CutName $card $title) -or (Test-CutName $title $card)) { return $true }
  $t = @($title -split '\s+' | Where-Object { Get-Key $_ }); $c = @($card -split '\s+' | Where-Object { Get-Key $_ })
  if ($t.Count -lt 2 -or (Get-Key $title).Length -lt 10 -or $c.Count - $t.Count -notin 1, 2) { return $false }
  $i = 0; foreach ($w in $c) { if ($i -lt $t.Count -and (Get-Key $w) -eq (Get-Key $t[$i])) { $i++ } }
  $i -eq $t.Count
}
function Test-CutName([string]$short, [string]$full) { [TR.Names]::Cut($short, $full) }
