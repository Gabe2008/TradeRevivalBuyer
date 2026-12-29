# Notices when the server restarts (waits and carries on) and when Roblox is closed (ends the program).
# Reads new lines of Roblox's own log file (read only, stays on this PC).
$script:GoneRx = "\[DFLog::NetworkClient\] Client:Disconnect|leaveUGCGameInternal|\] ! Joining game '|Sending disconnect with reason|Connection lost|Lost connection with reason"
$script:sess = $null; $script:online = $true; $script:offAt = $null; $script:goneAt = $null; $script:reTry = 0; $script:reNext = Get-Date; $script:seenMenu = 0
function Set-Offline([string]$why) {
  if ($script:online) { Say "$why Waiting to get back in, then I'll check for new items." Yellow; $script:offAt = Get-Date; $script:reTry = 0; $script:reNext = (Get-Date).AddSeconds(4) }
  $script:online = $false; $script:seenMenu = 0
}
function Read-LogFrom([string]$path, [long]$from) {
  $f = New-Object System.IO.FileStream $path, 'Open', 'Read', 'ReadWrite, Delete'
  try { [void]$f.Seek([Math]::Min($from, $f.Length), 'Begin'); (New-Object System.IO.StreamReader $f).ReadToEnd() } finally { $f.Dispose() }
}
function Stop-Program([string]$why) { Say "$why Program ended." Red; [Console]::Beep(600, 300); [Console]::Beep(400, 500); if ($Away) { exit 77 }; exit }
# The newest Roblox log that has actually joined a game.
function Find-Log($p, [string]$logDir) {
  Get-ChildItem $logDir -Filter '*_Player_*.log' -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notmatch 'CrashHandler' -and $_.CreationTime -gt $p.StartTime.AddMinutes(-1) } | Sort-Object CreationTime -Descending |
    Where-Object { (Read-LogFrom $_.FullName 0) -match "! Joining game '" } | Select-Object -First 1
}
function Start-Session([string]$logDir = "$env:LOCALAPPDATA\Roblox\logs") {
  $p = Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if (!$p) { if (!$Away) { Stop-Program "Roblox isn't open." }
    Set-Offline "Roblox isn't open."; $script:sess = @{ id = -1; log = $null; pos = 0; next = 0; dir = $logDir; find = 0 }; return }
  $robloxLog = Find-Log $p $logDir
  $path = $null; $pos = 0
  if ($robloxLog) { $path = $robloxLog.FullName; $txt = Read-LogFrom $path 0; $pos = [Text.Encoding]::UTF8.GetByteCount($txt)
    $last = [regex]::Matches($txt, $script:GoneRx) | Select-Object -Last 1
    if ($last.Value -notmatch 'Joining') { Set-Offline "You aren't in a game right now." } }
  elseif ($script:online) { Say "Couldn't find Roblox's log, so I'll only notice the game closing or a Disconnected box." Yellow }
  $script:sess = @{ id = $p.Id; log = $path; pos = $pos; next = 0; dir = $logDir; find = 0 }
}
function Test-Session {
  $s = $script:sess; if (!$s -or [Environment]::TickCount -lt $s.next) { return }
  $s.next = [Environment]::TickCount + 500
  if (!(Get-Process -Id $s.id -ErrorAction SilentlyContinue)) {
    # Rejoining from the website replaces Roblox with a new copy, so give it a minute before ending.
    if (!$script:goneAt) { $script:goneAt = Get-Date; Set-Offline 'Roblox closed.'; if ($Away) { Say 'Reopening it in 20 seconds. If you closed it on purpose, press F8.' Yellow } }
    if (Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }) { $script:goneAt = $null; Start-Session $s.dir }
    elseif (!$Away -and ((Get-Date) - $script:goneAt).TotalSeconds -gt 60) { Stop-Program 'Roblox was closed and not reopened.' }
    return }
  # Just reopened: its log only shows up once it has joined a game.
  if (!$s.log -and [Environment]::TickCount -gt $s.find) { $s.find = [Environment]::TickCount + 10000
    $f = try { Find-Log (Get-Process -Id $s.id) $s.dir } catch { }
    if ($f) { $s.log = $f.FullName; $s.pos = [Text.Encoding]::UTF8.GetByteCount((Read-LogFrom $s.log 0)) } }
  if ($s.log) { try { $new = Read-LogFrom $s.log $s.pos } catch { return }
    if ($new -match $script:GoneRx) { Set-Offline 'The game disconnected or changed servers.' }
    # only move past whole lines, so a half-written one is read again next time
    $end = $new.LastIndexOf("`n"); if ($end -ge 0) { $s.pos += [Text.Encoding]::UTF8.GetByteCount($new.Substring(0, $end + 1)) } }
}
# Roblox's own popup: "Disconnected" plus a Leave/Reconnect button or an error code, in the middle of the window.
function Test-DisconnectBox($words, $w, $h) {
  $t = ($words | Where-Object { $_.x -gt $w * .3 -and $_.x -lt $w * .7 -and $_.y -gt $h * .25 -and $_.y -lt $h * .72 } | ForEach-Object t) -join ' '
  $t -match '\bDisconnected\b' -and $t -match 'Reconnect|Leave|Error Code'
}
# Reconnect only for restarts and lost connections. Never after a ban, a kick for another reason, or a login on another device.
function Test-CanReconnect([string]$t) { $t -match 'shut ?down|restart|reset|idle|updat|lost connection|connection|Error Code:? ?(274|275|277|278|279|288)\b' -and $t -notmatch 'banned|another device|different device|moderat|exploit|Error Code:? ?(264|273)\b' }
