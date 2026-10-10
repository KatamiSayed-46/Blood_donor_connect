@echo off
rem Double-click to start Blood Donor Connect (database, API, phone app).
rem Extra options are passed through, e.g.  start-demo.bat -Apk app-debug.apk
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-demo.ps1" %*
pause
