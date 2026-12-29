# Runs the bot and keeps it going: starts it again if it crashes or freezes, and gives it a fresh start every few hours.
# F8 ends everything. Changes no Windows settings.
param([string]$Child = "$PSScriptRoot\buyer.ps1", [string]$Beat = "$PSScriptRoot\alive.txt", [string]$LogFile = "$PSScriptRoot\log.txt", [int]$FrozenSeconds = 300, [int]$WaitSeconds = 10)
Add-Type -Namespace TRA -Name Con -MemberDefinition '[DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int n); [DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr h, out uint m); [DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr h, uint m); [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int k);'
$in = [TRA.Con]::GetStdHandle(-10); [uint32]$m = 0   # a click in this window would otherwise freeze the bot
if ([TRA.Con]::GetConsoleMode($in, [ref]$m)) { [void][TRA.Con]::SetConsoleMode($in, ($m -band 0xFFFFFFBF) -bor 0x80) }
function Note($t, $color = 'Cyan') { $l = "$(Get-Date -Format 'MM-dd HH:mm:ss')  $t"; Write-Host $l -ForegroundColor $color; try { Add-Content $LogFile $l -Encoding UTF8 } catch { } }
function Wait-Sec([int]$s) { $w = [Diagnostics.Stopwatch]::StartNew(); while ($w.Elapsed.TotalSeconds -lt $s) { if ([TRA.Con]::GetAsyncKeyState(0x77) -ne 0) { Note 'F8 pressed, stopped.' Yellow; exit 88 }; Start-Sleep -Milliseconds 40 } }
[void][TRA.Con]::GetAsyncKeyState(0x77)   # forget an F8 from before this started, or it would stop right away
Note 'STARTED. It rejoins by itself and restarts if it breaks. F6/F7 still place bets. F8 stops everything.'
$until = try { [datetime](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' -ErrorAction Stop).PauseUpdatesExpiryTime } catch { $null }
if (!$until -or $until -lt (Get-Date).AddDays(3)) { Note "Leaving it on for days? Pause Windows updates first, because an update restart would stop the bot." Gray }
# Keeps files small: over 2 MB, a log keeps only its newest 8,000 lines, and prices older than the 14 days it uses are dropped.
function Limit-File([string]$f, [string]$kind) {
  try { if (!(Test-Path $f) -or (Get-Item $f).Length -lt 2MB) { return }
    $l = [IO.File]::ReadAllLines($f)
    $keep = if ($kind -eq 'prices') { $old = (Get-Date).AddDays(-14).ToString('yyyy-MM-dd'); @($l[0]) + @($l | Select-Object -Skip 1 | Where-Object { $_.Trim('"').Substring(0, 10) -ge $old }) } else { $l | Select-Object -Last 8000 }
    [IO.File]::WriteAllLines("$f.new", [string[]]$keep, (New-Object Text.UTF8Encoding $true)); Move-Item "$f.new" $f -Force } catch { }
}
$bad = @()
while ($true) {
  if ($Child -eq "$PSScriptRoot\buyer.ps1") { Limit-File $LogFile; Limit-File "$PSScriptRoot\fights-log.txt"; Limit-File "$PSScriptRoot\prices.csv" 'prices' }
  $p = Start-Process powershell.exe -NoNewWindow -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$Child`" -Away"
  $null = $p.Handle; $born = Get-Date; $froze = $false
  while (!$p.HasExited) { Start-Sleep -Milliseconds 500
    $last = $born; try { $t = (Get-Item $Beat -ErrorAction Stop).LastWriteTime; if ($t -gt $born) { $last = $t } } catch { }
    if (((Get-Date) - $last).TotalSeconds -gt $FrozenSeconds) { $froze = $true; Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; $p.WaitForExit(5000) | Out-Null } }
  $code = if ($froze) { -1 } else { $p.ExitCode }
  if ($code -eq 88) { exit 88 }                       # F8
  if ($code -eq 77) { Note 'Stopped on purpose (the reason is above).' Red; exit 77 }
  if ($code -eq 90) { Wait-Sec 3; continue }          # planned fresh start
  $bad = @($bad | Where-Object { $_ -gt (Get-Date).AddMinutes(-30) }) + (Get-Date)
  $wait = if ($bad.Count -ge 5) { $WaitSeconds * 60 } else { $WaitSeconds }
  Note "The bot $(if ($froze) { 'froze' } else { "stopped unexpectedly (code $code)" }). Starting it again in $wait seconds." Yellow
  Wait-Sec $wait
}
