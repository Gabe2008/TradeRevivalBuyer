@echo off
if not exist "%~dp0Check this PC.ps1" goto zip
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Check this PC.ps1"
if errorlevel 1 goto bad
exit /b
:zip
echo.
echo   This can't run from inside the zip file.
echo   Right-click TradeRevivalBuyer.zip, choose "Extract All", then open the new folder and start it from there.
echo.
pause
exit /b
:bad
echo.
echo   It couldn't start. The reason is above. Send a picture of this window to get it fixed.
echo.
pause
