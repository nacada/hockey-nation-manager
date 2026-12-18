@echo off
setlocal

cd /d "%~dp0"

set "PY_CMD=py -3"
set "DASH_URL=http://127.0.0.1:8050"
set "CHROME_EXE=C:\Program Files (x86)\Google\Chrome\Application\chrome.exe"

if not exist "%CHROME_EXE%" set "CHROME_EXE=C:\Program Files\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME_EXE%" set "CHROME_EXE=%LOCALAPPDATA%\Google\Chrome\Application\chrome.exe"

powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*balance_dashboard.py*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }" >nul 2>&1

start "" cmd /c "timeout /t 3 /nobreak >nul && if exist ""%CHROME_EXE%"" (start """" ""%CHROME_EXE%"" ""%DASH_URL%"") else (start """" ""%DASH_URL%"")"
%PY_CMD% scripts\debug\balance_dashboard.py

if errorlevel 1 (
	echo.
	echo Focused badge dashboard exited with an error.
	pause
)
