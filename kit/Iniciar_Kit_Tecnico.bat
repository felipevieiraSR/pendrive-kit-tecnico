@echo off
title Kit Tecnico Inteligente - Diagnostico, Drivers e Pos-Formatacao

REM Detecta automaticamente se esta rodando dentro do Hiren's BootCD / Windows PE (chave MiniNT)
reg query "HKLM\SYSTEM\CurrentControlSet\Control\MiniNT" >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    call "%~dp0Kit_Tecnico\Menu_Hirens_WinPE.bat"
    exit /b 0
)

if /I "%SystemDrive%"=="X:" (
    call "%~dp0Kit_Tecnico\Menu_Hirens_WinPE.bat"
    exit /b 0
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Kit_Tecnico\painel_tecnico.ps1"
