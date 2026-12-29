@echo off
title Trade Revival drop buyer (F8 stops it)
if "%~1"=="-Away" (
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0away.ps1"
) else (
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0buyer.ps1" %*
)
rem F8 closes the window; anything else keeps it open so you can read why it stopped
if %errorlevel%==88 exit
pause
