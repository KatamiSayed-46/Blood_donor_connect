@echo off
rem Stops the database and API containers. Data is kept for next time.
cd /d "%~dp0"
docker compose down
pause
