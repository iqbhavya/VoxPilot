@echo off
title Voice Companion
cd /d "%~dp0"

echo Starting Voice Companion server...
start "Voice Companion Server" /min cmd /c "node server.js"

timeout /t 1 /nobreak >nul

echo Launching Floating Bar UI...
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0floating-bar.ps1"
