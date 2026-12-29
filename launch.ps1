param([switch]$Rehearse, [switch]$Away)
# Closes older copies of this program (only ones started from this folder), then opens a fresh window.
$all = Get-CimInstance Win32_Process; $keep = @(); $p = $PID
while ($p -and $keep -notcontains $p) { $keep += $p; $p = ($all | Where-Object ProcessId -eq $p).ParentProcessId }
$mine = '\\(away\.ps1|betwatch\.ps1|buyer\.ps1|duels\.ps1|run\.cmd|run-duels\.cmd|1 Rehearse[^"]*\.cmd|2 Start\.cmd|3 Away[^"]*\.cmd)"'
$old = $all | Where-Object { $_.Name -in 'powershell.exe', 'cmd.exe', 'conhost.exe' -and $keep -notcontains $_.ProcessId -and $_.CommandLine -and
  $_.CommandLine.IndexOf("$PSScriptRoot\", [StringComparison]::OrdinalIgnoreCase) -ge 0 -and $_.CommandLine -match $mine }
foreach ($o in $old) { Stop-Process -Id $o.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Process conhost.exe -ArgumentList "cmd.exe /c `"`"$PSScriptRoot\run.cmd`" $(if ($Rehearse) { '-Rehearse' } elseif ($Away) { '-Away' })`""
