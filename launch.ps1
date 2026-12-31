param([switch]$Rehearse, [switch]$Away)
# Closes older copies of this program (only ones started from this folder), then opens a fresh window.
$all = Get-CimInstance Win32_Process; $keep = @(); $p = $PID
while ($p -and $keep -notcontains $p) { $keep += $p; $p = ($all | Where-Object ProcessId -eq $p).ParentProcessId }
$mine = '\\(away\.ps1|betwatch\.ps1|buyer\.ps1|duels\.ps1|run\.cmd|run-duels\.cmd|1 Rehearse[^"]*\.cmd|2 Start\.cmd|3 Away[^"]*\.cmd)"'
$old = $all | Where-Object { $_.Name -in 'powershell.exe', 'cmd.exe', 'conhost.exe' -and $keep -notcontains $_.ProcessId -and $_.CommandLine -and
  $_.CommandLine.IndexOf("$PSScriptRoot\", [StringComparison]::OrdinalIgnoreCase) -ge 0 -and $_.CommandLine -match $mine }
foreach ($o in $old) { Stop-Process -Id $o.ProcessId -Force -ErrorAction SilentlyContinue }
# Opens the bot's window and makes sure it stays open. If it doesn't, try the plain way, and otherwise say why instead of just disappearing.
$need = 'run.cmd', 'away.ps1', 'buyer.ps1', 'screen.ps1', 'game.ps1', 'session.ps1', 'rejoin.ps1', 'actions.ps1', 'snipe.ps1', 'swords.ps1', 'fast.ps1', 'invest.ps1', 'fights.ps1', 'bets.ps1', 'duels.ps1', 'betwatch.ps1', 'settings.json'
$gone = @($need | Where-Object { !(Test-Path -LiteralPath "$PSScriptRoot\$_") })
if ($gone.Count) { Write-Host "`n  These files are missing: $($gone -join ', ')`n  Unzip the whole TradeRevivalBuyer.zip again. If they disappear again, your antivirus is removing them." -ForegroundColor Yellow; exit 1 }
Write-Host "`n  Starting the bot..." -ForegroundColor Cyan
$log = "$PSScriptRoot\log.txt"; $began = Get-Date; $why = @()
$line = "cmd.exe /c `"`"$PSScriptRoot\run.cmd`" $(if ($Rehearse) { '-Rehearse' } elseif ($Away) { '-Away' })`""
foreach ($way in 'conhost.exe', 'cmd.exe') {
  try { $w = Start-Process $way -ArgumentList $(if ($way -eq 'cmd.exe') { $line.Substring(8) } else { $line }) -PassThru -ErrorAction Stop } catch { $why += "$way`: $($_.Exception.Message)"; continue }
  if (!$w.WaitForExit(5000)) { exit 0 }
  $new = if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).LastWriteTime -ge $began) { @(Get-Content -LiteralPath $log -Tail 6) } else { @() }
  if ($new -match 'F8 pressed') { exit 0 }
  $why += "$way closed after $([int]((Get-Date) - $began).TotalSeconds) seconds (code $($w.ExitCode))."; $why += $new
}
Write-Host "`n  The bot's window closed right away:" -ForegroundColor Yellow; $why | ForEach-Object { Write-Host "    $_" }
Write-Host "    Windows $([Environment]::OSVersion.Version), PowerShell $($PSVersionTable.PSVersion) $($ExecutionContext.SessionState.LanguageMode), $PSScriptRoot"; exit 1
