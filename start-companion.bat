@echo off
title Voice Companion
cd /d "%~dp0"

start "Voice Companion Server" /min cmd /k "node server.js"
timeout /t 1 /nobreak >nul
start "" powershell.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0floating-bar.ps1"
exit
