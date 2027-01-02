# Remembers every item's RAP over time, and picks items worth holding: rising, scarce, fairly priced. Has its own small budget.
$script:priceLog = "$PSScriptRoot\prices.csv"; $script:investLog = "$PSScriptRoot\invests.csv"; $script:hist = $null; $script:picks = @(); $script:investSaid = ''
function Import-Prices {
  $script:hist = @{}; $old = (Get-Date).AddDays(-14)
  if (Test-Path $script:priceLog) { foreach ($x in Import-Csv $script:priceLog -Encoding UTF8) { try { $t = [datetime]$x.time; if ($t -lt $old) { continue }
    $k = Get-Key $x.name; if (!$script:hist[$k]) { $script:hist[$k] = New-Object System.Collections.ArrayList }; [void]$script:hist[$k].Add([pscustomobject]@{ time=$t; rap=[double]$x.rap }) } catch { } } } }
# Saved when the RAP changes, and at least once an hour.
function Add-Price([string]$name, $price, $rap) {
  if (!$script:hist) { Import-Prices }
  $k = Get-Key $name; if ($k.Length -lt 3 -or !($rap -ge 100)) { return }
  if (!$script:hist[$k]) { $script:hist[$k] = New-Object System.Collections.ArrayList }
  $h = $script:hist[$k]; $now = Get-Date
  if ($h.Count -and $h[$h.Count - 1].rap -eq $rap -and ($now - $h[$h.Count - 1].time).TotalMinutes -lt 60) { return }
  [void]$h.Add([pscustomobject]@{ time=$now; rap=[double]$rap })
  try { [pscustomobject]@{ time=$now.ToString('o'); name=$name; price=$price; rap=$rap } | Export-Csv $script:priceLog -Append -NoTypeInformation -Encoding UTF8 } catch { }
}
# The catalog shows long names cut short, so join those with the full name's records.
function Get-History([string]$name, [double]$hours) {
  if (!$script:hist) { Import-Prices }
  $k = Get-Key $name; $from = (Get-Date).AddHours(-$hours); $all = @($script:hist[$k])
  foreach ($q in [TR.Names]::FindCut($script:hist.Keys, $name)) { if ($q -ne $k) { $all += @($script:hist[$q]) } }
  @($all | Where-Object { $_ -and $_.time -gt $from } | Sort-Object time)
}
function Get-Middle($v) { $v = @($v | Sort-Object); $v[[Math]::Floor(($v.Count - 1) / 2)] }
# Highest RAP lately. One odd reading is ignored once there are enough of them.
function Get-Peak($h) { $v = @($h | ForEach-Object rap | Sort-Object -Descending); if ($v.Count -ge 4) { $v[1] } elseif ($v.Count) { $v[0] } else { 0 } }
# A RAP that's sinking makes every listing look cheap. Gives back the earlier high if it dropped over 10% in a day.
function Get-FallFrom([string]$name, $rap) { $p = Get-Peak (Get-History $name 24); if ($p -gt 0 -and $rap -lt $p * .9) { $p } }
# How the RAP moved over the last week, comparing middle values so one misread can't fake a rise.
function Get-Trend([string]$name) {
  $h = @(Get-History $name 168); if ($h.Count -lt 4) { return [pscustomobject]@{ hours=0; growth=0; count=$h.Count; last=0; peak=0 } }
  $n = [Math]::Max(2, [Math]::Floor($h.Count / 3)); $a = Get-Middle ($h[0..($n - 1)] | ForEach-Object rap); $z = Get-Middle ($h[($h.Count - $n)..($h.Count - 1)] | ForEach-Object rap)
  [pscustomobject]@{ hours=($h[-1].time - $h[0].time).TotalHours; growth=$z / $a; count=$h.Count; last=$z; peak=(Get-Peak $h) }
}
function Get-NoTrend([string]$name, $cfg) {
  $t = Get-Trend $name
  if ($t.count -lt 4 -or $t.hours -lt $cfg.InvestWatchHours) { return "haven't watched its RAP long enough" }
  if ($t.last -lt $t.peak * .9) { return 'its RAP is dropping' }
  if ($t.growth -lt 1.03) { return "its RAP isn't rising" }
  if ($t.growth -gt 1.5) { return 'its RAP jumped too fast to trust' }
}
function Get-Spent($file, [double]$days) { $n = 0.0; if (Test-Path $file) { foreach ($x in Import-Csv $file -Encoding UTF8) { if ([datetime]$x.time -gt (Get-Date).AddDays(-$days)) { $n += [double]$x.price } } }; $n }
# Credits kept for new drops: a share of what you had when the day started (SavePercentForDrops), so it grows and shrinks with your money.
# The start amount is kept in a file, so restarting the bot doesn't lower it. A new day starts 24 hours later.
$script:startFile = "$PSScriptRoot\start-money.json"; $script:startMoney = $null; $script:startTry = $null
function Update-StartMoney($balance) {
  if ($null -eq $balance -or $balance -le 0) { return }; $now = Get-Date
  if (!$script:startMoney -and (Test-Path $script:startFile)) { try { $m = Get-Content $script:startFile -Raw | ConvertFrom-Json; if ($m.credits -gt 0) { $script:startMoney = @{ credits=[long]$m.credits; time=[datetime]$m.time } } } catch { } }
  if ($script:startMoney -and ($now - $script:startMoney.time).TotalHours -lt 24 -and $script:startMoney.time -le $now) { return }
  if ($script:startTry -ne $balance) { $script:startTry = $balance; return }   # must be read the same way twice
  $script:startMoney = @{ credits=[long]$balance; time=$now }; $script:startTry = $null
  try { @{ credits=[long]$balance; time=$now.ToString('o') } | ConvertTo-Json | Set-Content $script:startFile -Encoding UTF8 } catch { }
  if ($cfg.SavePercentForDrops -gt 0) { Say "Starting the day with $balance credits. Keeping $(Get-Savings $balance $cfg) for new drops, the rest can go to good deals." Cyan }
}
function Get-Savings($balance, $cfg) {
  $from = if ($script:startMoney) { $script:startMoney.credits } else { $balance }
  [long][Math]::Max([double]$cfg.SaveForRareDrops, [Math]::Floor($from * [Math]::Min(100, [Math]::Max(0, [double]$cfg.SavePercentForDrops)) / 100))
}
function Get-OverInvest($price, $balance, $cfg) {
  if (!$balance) { return 'could not read your credits' }
  $save = Get-Savings $balance $cfg; if ($save -and $balance - $price -lt $save) { return "saving $save credits for new drops" }
  if ($price -gt $balance * $cfg.InvestMaxPercentEach / 100) { return "$price is over $($cfg.InvestMaxPercentEach)% of your credits" }
  $day = Get-Spent $script:investLog 1; if ($day + $price -gt ($balance + $day) * $cfg.InvestMaxPercentPerDay / 100) { return "today's investing budget is used up" }
  $all = Get-Spent $script:investLog 36500; if ($all + $price -gt ($balance + $all) * $cfg.InvestMaxPercentTotal / 100) { return 'enough is invested already, the rest is for drops' }
}
# The five fastest risers that pass. Worked out before each trip through the catalog.
function Update-Picks($cfg) {
  $script:picks = @(); if (!$cfg.InvestOn) { return }; if (!$script:hist) { Import-Prices }
  # Only once every 10 minutes, and it keeps listening for your keys meanwhile.
  if ($script:picksAt -and $script:picksOf -eq $script:hist -and ((Get-Date) - $script:picksAt).TotalMinutes -lt 10) { $script:picks = $script:lastPicks; return }
  $up = @(foreach ($q in @($script:hist.Keys)) { Test-Stop; if ($script:hist[$q].Count -ge 4 -and !(Get-NoTrend $q $cfg)) { [pscustomobject]@{ k=$q; g=(Get-Trend $q).growth } } })
  $script:picks = @($up | Sort-Object g -Descending | Select-Object -First 5 | ForEach-Object k); $script:lastPicks = $script:picks; $script:picksAt = Get-Date; $script:picksOf = $script:hist
  $m = if ($script:picks.Count) { "Investing: $($script:picks.Count) rising item(s) found, waiting for a fair price on them." } else { "Investing: nothing is clearly rising yet. Still learning prices ($($script:hist.Count) items watched)." }
  if (($m -replace '\d+ items', '') -ne $script:investSaid) { $script:investSaid = $m -replace '\d+ items', ''; Say $m }
}
function Test-Pick([string]$name) { $k = Get-Key $name; [bool]($script:picks | Where-Object { $_ -eq $k -or (Test-CutName $_ $name) -or (Test-CutName $name $_) }) }
function Test-InvestCard($c, $balance, $cfg) { $cfg.InvestOn -and $c.price -gt 0 -and $c.rap -ge 500 -and $c.price -le $c.rap * $cfg.InvestMaxPercentOfRAP / 100 -and (Test-Pick $c.name) -and !(Get-OverInvest $c.price $balance $cfg) }
# Empty answer = worth investing in. Otherwise the reason not to.
function Get-NoInvest($r, $cfg) {
  if (!$cfg.InvestOn) { return 'investing is off' }
  if (!$r.rap -or $r.rap -lt 500 -or !$r.best -or !@($r.rows).Count) { return 'prices not readable' }
  $p = $r.rows[0].price; if ($p -ne $r.best) { return "prices don't agree" }
  if ($r.me -and $r.rows[0].seller -and (Test-Same ($r.rows[0].seller -replace '^[@O]', '') $r.me)) { return 'your own listing' }
  if ($p -gt $r.rap * $cfg.InvestMaxPercentOfRAP / 100) { return "$p is too much for a RAP of $($r.rap)" }
  if ($p -le $r.rap * $cfg.SnipeBelowPercentOfRAP / 100) { return 'suspiciously cheap for an investment' }
  $w = Get-NoTrend $r.title $cfg; if ($w) { return $w }
  if ([Math]::Abs((Get-Trend $r.title).last / $r.rap - 1) -gt .15) { return "its page shows a different RAP than I've been seeing" }
  if (Get-FallFrom $r.title $r.rap) { return 'its RAP is dropping' }
  if (!$r.copies) { return "couldn't read how many copies exist" }
  if ($r.copies -gt $cfg.InvestMaxCopies) { return "$($r.copies) copies exist, not rare enough" }
  if ($null -eq $r.own) { return "couldn't read how many you own" }
  if ($r.own -ge $cfg.InvestMaxOwned) { return "you already own $($r.own)" }
  if (!$r.low -or $r.rap -gt $r.low * 1.4) { return 'its RAP may be inflated' }
  $w = Get-TooNew $r.title $r.days $cfg; if ($w) { return $w }
  $w = Get-Skip $p $r.balance $cfg; if ($w) { return $w }
  $w = Get-OverInvest $p $r.balance $cfg; if ($w) { return $w }
  Get-NextRisk @($r.rows | Select-Object -Skip 1 | ForEach-Object price | Sort-Object) $r.rap $r.balance $cfg
}
