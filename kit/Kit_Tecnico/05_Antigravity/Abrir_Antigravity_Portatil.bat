@echo off
setlocal EnableExtensions
title Antigravity Portatil (Limpo)

set "BASE=%~dp0"
if "%BASE:~-1%"=="\" set "BASE=%BASE:~0,-1%"
set "APP=%BASE%\App\Antigravity.exe"
set "DATA=%BASE%\Data"
set "PROF=%DATA%\profile"

if not exist "%APP%" (
    echo [ERRO] Antigravity.exe nao encontrado em "%APP%"!
    pause
    exit /b 1
)

if not exist "%DATA%\user-data" mkdir "%DATA%\user-data"
if not exist "%DATA%\extensions" mkdir "%DATA%\extensions"
if not exist "%PROF%\AppData\Roaming" mkdir "%PROF%\AppData\Roaming"
if not exist "%PROF%\AppData\Local" mkdir "%PROF%\AppData\Local"

set "EXTRA_ARGS="
reg query "HKLM\SYSTEM\CurrentControlSet\Control\MiniNT" >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    set "EXTRA_ARGS=--no-sandbox --disable-gpu-sandbox"
    set "USERPROFILE=%PROF%"
    set "APPDATA=%PROF%\AppData\Roaming"
    set "LOCALAPPDATA=%PROF%\AppData\Local"
)
if /I "%SystemDrive%"=="X:" (
    set "EXTRA_ARGS=--no-sandbox --disable-gpu-sandbox"
    set "USERPROFILE=%PROF%"
    set "APPDATA=%PROF%\AppData\Roaming"
    set "LOCALAPPDATA=%PROF%\AppData\Local"
)

start "Antigravity Portatil" "%APP%" %EXTRA_ARGS% --user-data-dir="%DATA%\user-data" --extensions-dir="%DATA%\extensions" %*
