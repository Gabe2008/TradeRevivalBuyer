# Reads duels off the screen and keeps fighters' records. Never clicks and never bets.
function Get-TextLines($words) { @($words) | Group-Object line | ForEach-Object { $g = @($_.Group | Sort-Object x); [pscustomobject]@{ text=(($g | ForEach-Object t) -join ' '); x=$g[0].x; y=$g[0].y; h=$g[0].h; words=$g } } }
function Test-ChatArea($o, $w, $h) { $o.x -lt $w * .4 -and $o.y -gt $h * .7 }   # so nobody can fake a result by typing it in chat
# The number in "trader_11111111311" gets read as letters ("tttttttt3i1"). Those names are always digits, so put them back.
function Repair-Name([string]$n) {
  if ($n -cmatch '^\W*((?i:trad[ea][rt]))[_ ]*([\dtTiIlLjJ|!oOsSzZB .,_:]{5,})$') { $d = $Matches[2] -creplace '[tTiIlLjJ|!]', '1' -creplace '[oO]', '0' -creplace '[sS]', '5' -creplace '[zZ]', '2' -creplace 'B', '8' -replace '\D', ''; if ($d.Length -ge 5) { return "trader_$d" } }
  $n
}
function Read-Result($lines, $w, $h) {
  foreach ($l in $lines) { if (!(Test-ChatArea $l $w $h) -and $l.text -match '^\W*(\S.*?) beat (\S.*?) in a duel') { [pscustomobject]@{ winner=(Repair-Name $Matches[1].Trim()); loser=(Repair-Name $Matches[2].Trim()) } } }   # there can be several
}
# Several fights can run at once, each with its own scoreboard.
function Read-Score($words, $w, $h) {
  foreach ($f in @($words | Where-Object { $a = $_; $_.t -eq 'First' -and !(Test-ChatArea $_ $w $h) -and ($words | Where-Object { $_.t -eq 'to' -and [Math]::Abs($_.y - $a.y) -lt $a.h -and $_.x -gt $a.x -and $_.x - $a.x -lt $a.h * 5 }) })) {
  $row = @($words | Where-Object { [Math]::Abs(($_.y + $_.h / 2) - ($f.y + $f.h / 2)) -lt $f.h * .7 -and [Math]::Abs($_.x - $f.x) -lt $f.h * 22 } | Sort-Object x)
  $a = (@($row | Where-Object { $_.x -lt $f.x }) | ForEach-Object t) -join ' '; $z = (@($row | Where-Object { $_.x -gt $f.x + $f.h * 3.4 }) | ForEach-Object t) -join ' '
  if ($a -match '^(.+?) ?[\[(|]\s?(\S)\s?[\])|]' ) { $n1 = $Matches[1]; $s1 = $Matches[2] } else { continue }
  if ($z -match '[\[(|]\s?(\S)\s?[\])|] ?(.+)$') { $n2 = $Matches[2]; $s2 = $Matches[1] } else { continue }
  $num = { param($c) $c = $c -replace '[oO]','0' -replace '[lI|]','1' -replace '[sS]','5'; if ($c -match '^\d$') { [int]$c } }
  [pscustomobject]@{ a=(Repair-Name $n1.Trim()); b=(Repair-Name $n2.Trim()); sa=(& $num $s1); sb=(& $num $s2) }
  }
}
# Windows skips very short names ("vfx") when they stand alone, so read just that spot, enlarged and written twice.
function Read-CardName([System.Drawing.Bitmap]$bmp, [double]$cx, [double]$cy, [double]$gap) {
  $r = New-Object System.Drawing.Rectangle ([int]($cx - $gap * .44)), ([int]($cy - $gap * .075)), ([int]($gap * .88)), ([int]($gap * .15))
  if ($r.X -lt 0 -or $r.Y -lt 0 -or $r.Right -gt $bmp.Width -or $r.Bottom -gt $bmp.Height -or $r.Width -lt 20) { return }
  $k = 612 / $r.Width; $pad = 60; $wide = [int]($r.Width * $k); $tall = [int]($r.Height * $k)
  $c = New-Object System.Drawing.Bitmap ($wide * 2 + $pad * 2), ($tall + $pad * 2); $g = [System.Drawing.Graphics]::FromImage($c)
  try { $g.Clear($bmp.GetPixel($r.X, $r.Y)); $g.InterpolationMode = 'HighQualityBicubic'
    foreach ($i in 0, 1) { $g.DrawImage($bmp, (New-Object System.Drawing.Rectangle ($pad + $i * $wide), $pad, $wide, $tall), $r, 'Pixel') }
    Read-Words $c (New-Object System.Drawing.Rectangle 0, 0, $c.Width, $c.Height) 1 | Where-Object { $_.x + $_.w / 2 -lt $pad + $wide } | ForEach-Object { [pscustomobject]@{ t=$_.t; x=$r.X + ($_.x - $pad) / $k; y=$r.Y + ($_.y - $pad) / $k; w=$_.w / $k; h=$_.h / $k; line=9000; angle=0 } } } finally { $g.Dispose(); $c.Dispose() }
}
# Some names only show up at certain sizes, so try a few. Whatever two sizes agree on wins, otherwise the longest.
function Read-NameHard([System.Drawing.Bitmap]$bmp, [double]$cx, [double]$cy, [double]$gap) {
  $r = [System.Drawing.Rectangle]::Intersect((New-Object System.Drawing.Rectangle ([int]($cx - $gap * .46)), ([int]($cy - $gap * .09)), ([int]($gap * .92)), ([int]($gap * .17))), (New-Object System.Drawing.Rectangle 0, 0, $bmp.Width, $bmp.Height)); if ($r.Width -lt 20 -or $r.Height -lt 5) { return }
  # A row of 1s only shows up when stretched sideways: "tra d e r -1-111-1-1-1-131-1" is trader_11111111311.
  $r2 = [System.Drawing.Rectangle]::Intersect((New-Object System.Drawing.Rectangle ([int]($cx - $gap * .45)), ([int]($cy - $gap * .055)), ([int]($gap * .9)), ([int]($gap * .11))), $r)
  foreach ($high in 72, 96, 48) { $k = $high / $r2.Height; $wide = [int]($r2.Width * $k * 2.6); $z = New-Object System.Drawing.Bitmap ($wide + $high * 4), ($high * 3); $g = [System.Drawing.Graphics]::FromImage($z)
    try { $g.Clear($bmp.GetPixel($r2.X + 1, $r2.Y + 1)); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($bmp, (New-Object System.Drawing.Rectangle ($high * 2), $high, $wide, $high), $r2, 'Pixel')
      $t = (@(Read-Words $z (New-Object System.Drawing.Rectangle 0, 0, $z.Width, $z.Height) 1 | Sort-Object x) | ForEach-Object t) -join '' } finally { $g.Dispose(); $z.Dispose() }
    if ($t -match '^\W*tra(d|ci|cl)?e?r?[-_.]*([-\dlI|.]{5,})$') { $d = $Matches[2] -creplace '[lI|]', '1' -replace '\D', ''; if ($d.Length -ge 5) { return [pscustomobject]@{ t="trader_$d"; x=$cx - $gap * .4; y=$cy - $gap * .035; w=$gap * .8; h=$gap * .07; line=9000; angle=0 } } } }
  $seen = @{}; $best = $null; $long = 0
  foreach ($wide in 520, 1000, 1300, 700, 1600) { $k = [Math]::Max(1, $wide / $r.Width); $w = @(Read-Words $bmp $r $k | Where-Object { $_.t -ne 'vs' }); $t = Repair-Name ((@($w | Sort-Object x) | ForEach-Object t) -join ' '); $key = Get-Key $t
    if ($key.Length -lt 2 -or $key -eq 'trader') { continue }
    $x = $w | Sort-Object x; $o = [pscustomobject]@{ t=$t; x=$x[0].x; y=$x[0].y; w=$x[-1].x + $x[-1].w - $x[0].x; h=$x[0].h; line=9000; angle=0 }
    if ($seen[$key]) { return $o }; $seen[$key] = 1; if ($key.Length -gt $long) { $long = $key.Length; $best = $o } }
  $best
}
$script:boxUnread = $false
function Read-BetBox($words, $w, $h, $bmp = $null) {
  $script:boxUnread = $false
  $t = $words | Where-Object { $a = $_; $_.t -eq 'Duel' -and !(Test-ChatArea $_ $w $h) -and ($words | Where-Object { $_.t -eq 'Bet' -and [Math]::Abs($_.y - $a.y) -lt $a.h -and $_.x -lt $a.x -and $a.x - $_.x -lt $a.h * 8 }) } | Select-Object -First 1
  if (!$t) { return }
  $near = @($words | Where-Object { $_.y -gt $t.y -and $_.y -lt $t.y + $t.h * 8 -and [Math]::Abs($_.x - $t.x) -lt $t.h * 24 })
  $p = @($near | Where-Object { $_.t -match '^P[oO0v]{2}[lIt1|]' } | Sort-Object x); if ($p.Count -lt 2) { return }
  $row = @($near | Where-Object { [Math]::Abs($_.y - $p[0].y) -lt $p[0].h })
  $end = ($row | Where-Object { $_.x -lt $p[1].x } | ForEach-Object { $_.x + $_.w } | Measure-Object -Maximum).Maximum; $mid = ($end + $p[1].x) / 2
  $names = @($near | Where-Object { $_.y -gt $t.y + $t.h -and $_.y -lt $p[0].y - $p[0].h * .5 -and $_.t -ne 'vs' })
  if ($bmp) { $mids = @(foreach ($q in ($row | Where-Object { $_.x -lt $p[1].x }), ($row | Where-Object { $_.x -ge $p[1].x })) { $m = $q | ForEach-Object { $_.x; $_.x + $_.w } | Measure-Object -Minimum -Maximum; ($m.Minimum + $m.Maximum) / 2 })
    $gap = $mids[1] - $mids[0]; $ny = $p[0].y + $p[0].h / 2 - $gap * .107
    foreach ($i in 0, 1) { if (!($names | Where-Object { (($_.x + $_.w / 2) -lt $mid) -eq ($i -eq 0) })) { $names += @(Read-CardName $bmp $mids[$i] $ny $gap) }
      $side = @($names | Where-Object { (($_.x + $_.w / 2) -lt $mid) -eq ($i -eq 0) })
      if (!$side.Count -or (Get-Key (@($side | ForEach-Object t) -join '')) -in '', 'trader') {
        $names = @($names | Where-Object { (($_.x + $_.w / 2) -lt $mid) -ne ($i -eq 0) }); $hard = Read-NameHard $bmp $mids[$i] $ny $gap
        # Still nothing: you can bet anyway, this fighter just has no name (and no record).
        $names += if ($hard) { $hard } else { [pscustomobject]@{ t='(unreadable name)'; x=$mids[$i] - $gap * .2; y=$ny - $gap * .02; w=$gap * .4; h=$gap * .04; line=9000; angle=0 } } } } }
  $n1 = (@($names | Where-Object { $_.x + $_.w / 2 -lt $mid } | Sort-Object x) | ForEach-Object t) -join ' '; $n2 = (@($names | Where-Object { $_.x + $_.w / 2 -gt $mid } | Sort-Object x) | ForEach-Object t) -join ' '
  $n1 = $n1 -replace '^\W*[sS]{1,2} [sS]{2} (?=\S)', ''; $n2 = $n2 -replace '^\W*[sS]{1,2} [sS]{2} (?=\S)', ''   # a badge in front of a name, read as letters
  $n1 = Repair-Name $n1; $n2 = Repair-Name $n2
  if (!$n1 -or !$n2 -or $n1 -eq $n2) { $script:boxUnread = $true; return }
  $pool = { param($q) $v = $row | Where-Object { $_.x -gt $q.x + $q.w * .8 } | Sort-Object x | Select-Object -First 1; if ($v) { ConvertTo-Number ($v.t -replace '^[oO]$','0') } }
  # Where to click, and what the amount box shows. The button is the "Bet" below the pools, right of the amount box.
  $low = @($words | Where-Object { $_.y -gt $p[0].y + $p[0].h * 1.5 -and $_.y -lt $t.y + $t.h * 14 -and [Math]::Abs($_.x - $t.x) -lt $t.h * 24 })
  $btn = $low | Where-Object { $_.t -ceq 'Bet' -and $_.y -gt $p[0].y + $p[0].h * 1.5 } | Sort-Object y | Select-Object -First 1; $field = $null; $typed = $null; $raw = ''; $last = $null
  if ($btn) { $left = $t.x - $t.h * 6; $field = [pscustomobject]@{ t='amount'; x=$btn.x - $t.h * 13; y=$btn.y; w=$t.h * 4; h=$btn.h }
    $in = @($low | Where-Object { [Math]::Abs(($_.y + $_.h / 2) - ($btn.y + $btn.h / 2)) -lt $btn.h -and $_.x + $_.w -lt $btn.x -and $_.x -gt $left } | Sort-Object x)
    $txt = ($in | ForEach-Object t) -join ''; $raw = $txt; $last = $in | Select-Object -Last 1; if ($txt -match '^[\d,.]+$') { $typed = ConvertTo-Number $txt } }
  $spotOf = { param($side) $q = @($names | Where-Object { (($_.x + $_.w / 2) -lt $mid) -eq $side } | Sort-Object x); [pscustomobject]@{ t='name'; x=$q[0].x; y=$q[0].y; w=$q[-1].x + $q[-1].w - $q[0].x; h=$q[0].h } }
  [pscustomobject]@{ a=$n1; b=$n2; pa=(& $pool $p[0]); pb=(& $pool $p[1]); atA=(& $spotOf $true); atB=(& $spotOf $false); field=$field; button=$btn; typed=$typed; raw=$raw; last=$last }
}
# --- records ---
$script:fighters = @{}; $script:pairs = @{}
function Get-Fighter([string]$name) {
  $k = Get-Key $name; if ($script:fighters[$k]) { return $script:fighters[$k] }
  $hit = [TR.Names]::Find($script:fighters.Keys, $name); if ($hit) { return $script:fighters[$hit] }
  [pscustomobject]@{ name=$name; key=$k; won=0; lost=0; rating=1500.0; unsure=200.0; at=$null }
}
# Ratings (Glicko): everyone starts at 1500, and beating a strong fighter counts for more than beating a weak one.
# "unsure" is how far off the rating could be: 200 for a stranger, down to 80 with plenty of fights.
# Usernames get sold, so an old rating fades: every 14 days without a fight it goes halfway back to a stranger's.
function Get-Faded($f, [datetime]$when) {
  $r = $f.rating; $u = $f.unsure
  if ($f.at) { $keep = [Math]::Pow(.5, [Math]::Max(0, ($when - $f.at).TotalDays) / 14); $r = 1500 + ($r - 1500) * $keep; $u = [Math]::Sqrt(200 * 200 - (200 * 200 - $u * $u) * $keep) }
  [pscustomobject]@{ rating=$r; unsure=$u }
}
$script:gq = [Math]::Log(10) / 400
function Get-Trust([double]$u) { 1 / [Math]::Sqrt(1 + 3 * $script:gq * $script:gq * $u * $u / ([Math]::PI * [Math]::PI)) }
# Win chance, pulled toward 50% when either rating is shaky.
function Get-Chance($a, $b, [datetime]$when = (Get-Date)) { $a = Get-Faded $a $when; $b = Get-Faded $b $when
  1 / (1 + [Math]::Pow(10, (Get-Trust ([Math]::Sqrt($a.unsure * $a.unsure + $b.unsure * $b.unsure))) * ($b.rating - $a.rating) / 400)) }
function Get-NewRating($me, $them, [int]$score) {
  $g = Get-Trust $them.unsure; $e = 1 / (1 + [Math]::Pow(10, $g * ($them.rating - $me.rating) / 400))
  $v = 1 / (1 / ($me.unsure * $me.unsure) + $script:gq * $script:gq * $g * $g * $e * (1 - $e))
  [pscustomobject]@{ rating=$me.rating + $script:gq * $v * $g * ($score - $e); unsure=[Math]::Max(80, [Math]::Sqrt($v)) }
}
function Add-Fight([string]$winner, [string]$loser, [datetime]$when = (Get-Date)) {
  $w = Get-Fighter $winner; $l = Get-Fighter $loser; if ($w.key -eq $l.key) { return $false }
  $script:fighters[$w.key] = $w; $script:fighters[$l.key] = $l
  $fw = Get-Faded $w $when; $fl = Get-Faded $l $when; $nw = Get-NewRating $fw $fl 1; $nl = Get-NewRating $fl $fw 0
  $w.rating = $nw.rating; $w.unsure = $nw.unsure; $l.rating = $nl.rating; $l.unsure = $nl.unsure; $w.at = $when; $l.at = $when; $w.won++; $l.lost++
  $script:pairs["$($w.key)>$($l.key)"] = 1 + $script:pairs["$($w.key)>$($l.key)"]; $true
}
function Get-Rating($f) { if ($f.won + $f.lost) { "rating $([Math]::Round((Get-Faded $f (Get-Date)).rating))" } else { 'no rating yet' } }
# A list you can open: best fighters first.
function Save-Ratings($file) {
  $now = Get-Date; $n = 0
  $rows = @($script:fighters.Values | ForEach-Object { $f = Get-Faded $_ $now; [pscustomobject]@{ name=$_.name; r=$f.rating; u=$f.unsure; won=$_.won; all=$_.won + $_.lost } } | Sort-Object r -Descending)
  $out = @('Everyone starts at 1500. "Give or take" is how far off the rating could be.', "Only the last $(Get-FightDays) days count, because usernames get traded.", '', ('{0,4}  {1,-26} {2,6}  {3,12}  {4}' -f '#', 'Name', 'Rating', 'Give or take', 'Record')) + @($rows | ForEach-Object { $n++; '{0,4}  {1,-26} {2,6}  {3,12}  won {4} of {5}' -f $n, $_.name, [Math]::Round($_.r), [Math]::Round($_.u), $_.won, $_.all })
  try { Set-Content $file $out -Encoding UTF8 } catch { }
}
# Only adds the fights that are new since last time, instead of working through the whole list again.
# Usernames get traded, so a name may belong to a different fighter by now: only the last 7 days count (FightDays in settings.json).
$script:readFile = ''; $script:readRows = 0; $script:readAt = [datetime]::MinValue
function Get-FightDays { if ($cfg -and $cfg.FightDays -gt 0) { [double]$cfg.FightDays } else { 7 } }
function Test-FightsOld { ((Get-Date) - $script:readAt).TotalMinutes -gt 60 }   # once an hour, start over so older fights drop out
function Import-Fights($file) {
  $rows = @(if (Test-Path $file) { Import-Csv $file -Encoding UTF8 })
  $from = (Get-Date).AddDays(-(Get-FightDays))
  if ($file -ne $script:readFile -or $rows.Count -lt $script:readRows -or (Test-FightsOld)) { $script:readAt = Get-Date; $script:fighters = @{}; $script:pairs = @{}; $script:readRows = 0; $script:readFile = $file }
  for ($i = $script:readRows; $i -lt $rows.Count; $i++) { $r = $rows[$i];  $t = [datetime]::MinValue; if (![datetime]::TryParse($r.time, [ref]$t)) { $t = Get-Date }; if ($t -lt $from) { continue }; [void](Add-Fight $r.winner $r.loser $t) }
  $script:readRows = $rows.Count }
function Save-Fight($file, [string]$winner, [string]$loser) { [pscustomobject]@{ time=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); winner=$winner; loser=$loser } | Export-Csv $file -Append -NoTypeInformation -Encoding UTF8 }
function Get-Record($f) { $n = $f.won + $f.lost; if ($n) { "won $($f.won) of $n" } else { 'never seen' } }
function Get-Summary([string]$na, [string]$nb) {
  $a = Get-Fighter $na; $b = Get-Fighter $nb; $least = [Math]::Min($a.won + $a.lost, $b.won + $b.lost)
  $h1 = [int]$script:pairs["$($a.key)>$($b.key)"]; $h2 = [int]$script:pairs["$($b.key)>$($a.key)"]
  "$na ($(Get-Rating $a), $(Get-Record $a))  vs  $nb ($(Get-Rating $b), $(Get-Record $b))"
  if ($h1 + $h2) { "Against each other: $na $h1, $nb $h2" }
  $c = [Math]::Round(100 * (Get-Chance $a $b)); $sure = if ($least -ge 15) { 'good amount of history' } elseif ($least -ge 7) { 'some history' } elseif ($least -ge 3) { 'little history' } else { 'mostly a guess, hardly any history' }
  "Win chance: $na $c%, $nb $(100 - $c)%  ($sure)"
}
