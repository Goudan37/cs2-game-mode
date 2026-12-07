@echo off
chcp 65001 >nul 2>&1
setlocal enabledelayedexpansion
cd /d "%~dp0"
title CS2 GameMode

rem ---- strip trailing backslash so -Root "path" has no escaped quote ----
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"

set "FLAG=%ROOT%\self_pid.txt"
if exist "%FLAG%" del "%FLAG%" >nul 2>&1

rem ---- write our own cmd pid ----
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\writepid.ps1" -Out "%FLAG%"

rem ---- main work, returns 0 when user pressed [0] ----
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\main.ps1" -Root "%ROOT%"
set "RC=%ERRORLEVEL%"

if not "%RC%"=="0" goto :keep

rem ---- user pressed [0]: kill this window via detached helper ----
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\killwin.ps1" -PidFile "%FLAG%"
if exist "%FLAG%" del "%FLAG%" >nul 2>&1
ping -n 5 127.0.0.1 >nul
exit

:keep
if exist "%FLAG%" del "%FLAG%" >nul 2>&1
echo.
echo script ended with code %RC%
pause
exit /b
