# Away mode: gets back into the game by itself. Only ever opens or closes Roblox, never any other program.
$script:opens = 0; $script:openNext = $null; $script:stopSeen = 0; $script:noticeAt = $null; $script:noticeOff = [datetime]::MinValue; $script:noticeLast = [datetime]::MinValue
# What a Disconnected box means. stop = a ban, a kick or a login on another device, so stay out. retry = restart, idle or lost connection.
function Get-BoxVerdict([string]$t) {
  if ($t -match 'banned|another device|different device|moderat|exploit|Error Code:? ?(264|273)\b') { return 'stop' }
  if (Test-CanReconnect $t) { return 'retry' }
  if ($t -match 'kicked|Error Code:? ?267\b') { return 'stop' }
  'unknown'
}
# Starts the normal Roblox app directly. Opening the link through Windows shows a "Pick an app" box when the Store version is installed too.
function Get-RobloxExe {
  $c = (Get-ItemProperty 'HKCU:\Software\Classes\roblox-player\shell\open\command' -ErrorAction SilentlyContinue).'(default)'
  if ($c -match '^"([^"]+RobloxPlayerBeta\.exe)"' -and (Test-Path $Matches[1])) { return $Matches[1] }
  (Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions\*\RobloxPlayerBeta.exe" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
}
function Open-Roblox { $exe = Get-RobloxExe; if (!$exe) { throw "the Roblox app isn't installed where I expected" }
  Start-Process $exe -ArgumentList "`"roblox://experiences/start?placeId=$($cfg.PlaceId)`"" }
function Close-Roblox {
  foreach ($p in @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue)) { try { [void]$p.CloseMainWindow() } catch { } }
  Pause-Ms 6000
  foreach ($p in @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue)) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
  Pause-Ms 2000
}
# When to reopen: 20 seconds after Roblox closed, or 4 minutes if it's open but not getting back in. Then waits longer each time, up to 30 minutes.
function Test-OpenDue([bool]$running, [datetime]$offAt, $next, [datetime]$now) {
  if ($next) { return $now -ge $next }
  ($now - $offAt).TotalSeconds -ge $(if ($running) { 240 } else { 20 })
}
function Get-OpenWait([int]$n) { [Math]::Min(30, 4 * [Math]::Pow(2, [Math]::Max(0, $n - 1))) }
function Step-Rejoin {
  $on = [bool](Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
  if (!(Test-OpenDue $on $script:offAt $script:openNext (Get-Date))) { return }
  # Never close Roblox while you're at the PC: you may be playing something else.
  if ($on -and (Get-UserGone) -lt 5) { if (!$script:holdSaid) { $script:holdSaid = $true; Say "Not in Trade Revival. You're using the PC, so I won't touch Roblox. Go back in yourself, or I'll do it once you've been away 5 minutes." Yellow }; return }
  $script:opens++; $wait = Get-OpenWait $script:opens; $script:openNext = (Get-Date).AddMinutes($wait); $script:reTry = 0
  Say "Reopening Trade Revival (try $($script:opens)). If that doesn't work I'll try again in $wait minutes." Cyan
  if ($on) { Close-Roblox }
  try { Open-Roblox } catch { Say "Couldn't open Roblox: $($_.Exception.Message)" Red }
}
function Reset-Rejoin { $script:opens = 0; $script:openNext = $null; $script:stopSeen = 0; $script:holdSaid = $false }
# "Server resets in 2:00" popup: hands off until it happens. Only counts in the middle of the screen, with a time in it.
function Test-ResetNotice($words, $w, $h) {
  $mid = @($words | Where-Object { $_.x -gt $w * .25 -and $_.x -lt $w * .75 -and $_.y -gt $h * .2 -and $_.y -lt $h * .8 })
  $time = '(\d{1,2}\s?:\s?\d\d|\d+\s?(s|m|sec|secs|seconds?|min|mins|minutes?)\b)'; $act = '(reset|restart|reboot|shut(ting)? ?down|shutdown)'
  (Join-Words $mid) -match "\bservers?\b.{0,40}$act.{0,40}$time" -or (Join-Words $mid) -match "\b$act\w*.{0,20}\bin\b.{0,15}$time"
}
function Update-Notice($words, $w, $h) {
  if (!(Test-ResetNotice $words $w $h)) { return }
  $script:noticeLast = Get-Date
  if (!$script:noticeAt -and (Get-Date) -gt $script:noticeOff) { $script:noticeAt = Get-Date; Say 'The game says the server is about to reset. Hands off until it does.' Cyan }
}
# waiting = popup still up. over = it just went away. '' = nothing going on. Never waits more than 15 minutes.
function Get-NoticeState([datetime]$now) {
  if (!$script:noticeAt) { return '' }
  if (($now - $script:noticeAt).TotalMinutes -gt 15) { $script:noticeAt = $null; $script:noticeOff = $now.AddMinutes(30); return 'over' }
  if (($now - $script:noticeLast).TotalSeconds -gt 12) { $script:noticeAt = $null; return 'over' }
  'waiting'
}
# Over days the first items slide off the page. New ones that have been sold out for an hour become the new "already here" markers.
$script:soldSince = @{}
function Get-OldSoldOut($cards, $known, $handled, [datetime]$now) {
  $seen = @{}; $out = @()
  foreach ($c in $cards) { if ($c.inStock -or $c.odd -or (Test-In $c.name $known) -or (Test-In $c.name $handled)) { continue }
    $k = Get-Key $c.name; $seen[$k] = 1; if (!$script:soldSince[$k]) { $script:soldSince[$k] = $now }
    if (($now - $script:soldSince[$k]).TotalMinutes -ge 60) { $out += $c.name } }
  foreach ($k in @($script:soldSince.Keys)) { if (!$seen[$k]) { $script:soldSince.Remove($k) } }
  $out
}
