@echo off
setlocal EnableExtensions
title MedKarta ARM
cd /d "%~dp0"

if not exist "%~dp0src\App.ps1" (
    echo [ERROR] src\App.ps1 not found.
    pause
    exit /b 1
)

net session >nul 2>&1
if %errorlevel% neq 0 (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0src\Elevate.ps1"
    exit /b
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0src\App.ps1"
exit /b
