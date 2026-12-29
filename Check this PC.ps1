# Checks whether this computer is ready to run the bot. Clicks nothing and buys nothing.
$script:bad = 0
function Show($ok, $good, $fix) { if ($ok) { Write-Host "  OK    $good" -ForegroundColor Green } else { $script:bad++; Write-Host "  FIX   $fix" -ForegroundColor Yellow } }
Write-Host "`n  Checking this PC...`n" -ForegroundColor Cyan
try { . "$PSScriptRoot\screen.ps1"; . "$PSScriptRoot\game.ps1"; . "$PSScriptRoot\actions.ps1"; . "$PSScriptRoot\snipe.ps1"; . "$PSScriptRoot\rejoin.ps1" } catch { Show $false '' "The program couldn't load: $($_.Exception.Message)"; Read-Host "`n  Press Enter to close"; exit }
function Test-Stop { }; $script:quick = $false
Show ([Environment]::OSVersion.Version.Major -ge 10) 'Windows version' 'This needs Windows 10 or 11.'
Show ($null -ne $script:Ocr) 'Windows can read text on the screen' 'Windows text reading is missing. Settings > Time & language > Language & region > add English (United States), then restart the PC.'
Show ([bool](Get-RobloxExe)) 'Roblox is installed' 'Install Roblox from roblox.com. The Microsoft Store version does not work with this.'
$h = Get-GameWindow; $min = $h -and [TR.Win]::IsIconic($h)
Show ($h -and !$min) 'Roblox is open' 'Open Trade Revival in Roblox and keep it un-minimized.'
if ($h -and !$min) { $b = [TR.Win]::Capture($h)
  if ($b) { $g = Read-Game (Read-Area $b); Show ($b.Width -ge 1360) "Game window size ($($b.Width) x $($b.Height))" "The game window is small ($($b.Width) wide). Maximize it."
    Show ([bool]$g) 'Can see the Trade Revival menu' "Can't see the Trade Revival menu. Open the menu with the blue bar (Home, Catalog, ...) and maximize the game."
    if ($g) { Show ($null -ne $g.balance) "Can read your credits ($($g.balance))" "Can't read your credits. Maximize the game window." }
    $script:newsAt = $null; $null = @(Get-News $b); Show ($null -ne $script:newsAt) 'Can see the News Feed' "Can't see the News Feed. Open it (+) and leave it on the right side."; $b.Dispose() } }
Show ([bool](Get-DiscordWindow)) 'Discord is on #item-drops' 'Open the Discord app on the Trade Revival #item-drops channel and keep it un-minimized. (The bot still works without it.)'
Write-Host $(if ($script:bad) { "`n  $($script:bad) thing(s) to fix above, then run this again.`n" } else { "`n  All good. Double-click '2 Start' to run it.`n" }) -ForegroundColor Cyan
if (!$env:TR_TEST) { Read-Host '  Press Enter to close' }
