@echo off
setlocal EnableExtensions
title Kit Tecnico - Modo Hirens BootCD / Windows PE (100%% CMD)

set "KIT=%~dp0"
if "%KIT:~-1%"=="\" set "KIT=%KIT:~0,-1%"

:MENU
cls
echo ==========================================================================
echo        KIT TECNICO - MODO HIREN'S BOOTCD PE / RESGATE OFFLINE (CMD)
echo ==========================================================================
echo  Unidade do Kit: %KIT%
echo.
echo  [1] Ativar Wi-Fi / Rede Offline no Hiren's (SDIO Automatico)
echo  [2] Abrir SDIO Visual (Instalar drivers faltantes no Hiren's)
echo  [3] CrystalDiskInfo 64-bit (Saude S.M.A.R.T. dos SSDs/HDs)
echo  [4] CrystalDiskMark 64-bit (Teste de Velocidade do SSD/HD)
echo  [5] WizTree 64-bit (Ver arquivos gigantes / Liberar espaco no SSD)
echo  [6] Autoruns 64-bit (File ^> Analyze Offline System para remover virus)
echo  [7] Process Explorer 64-bit (Processos ativos no WinPE)
echo  [8] CPU-Z 64-bit (Placa-mae, Processador e Memoria RAM)
echo  [9] Reparar Windows do SSD (CHKDSK + SFC Offline)
echo  [B] Reconstruir Boot UEFI (BCDBOOT - Erro 0xc000000e / Sem Boot)
echo  [A] Abrir Antigravity Portatil (Limpo - Requer Rede/Wi-Fi via [1])
echo  [0] Sair
echo ==========================================================================
set "OP="
set /p "OP=Escolha uma opcao: "

if /I "%OP%"=="1" goto OPT1
if /I "%OP%"=="2" goto OPT2
if /I "%OP%"=="3" goto OPT3
if /I "%OP%"=="4" goto OPT4
if /I "%OP%"=="5" goto OPT5
if /I "%OP%"=="6" goto OPT6
if /I "%OP%"=="7" goto OPT7
if /I "%OP%"=="8" goto OPT8
if /I "%OP%"=="9" goto OPT9
if /I "%OP%"=="B" goto OPTB
if /I "%OP%"=="A" goto OPTA
if /I "%OP%"=="0" exit /b 0
goto MENU

:OPT1
echo.
echo Instalando drivers de Rede/Wi-Fi compativeis nesta sessao WinPE via SDIO...
pushd "%KIT%\01_Pos_Formatacao\SDIO"
SDIO_x64_R894.exe -script:scripts\auto_offline.txt -autoclose
popd
echo Concluido! Verifique o icone de rede/Wi-Fi na barra do Hiren's.
pause
goto MENU

:OPT2
start "" /D "%KIT%\01_Pos_Formatacao\SDIO" "%KIT%\01_Pos_Formatacao\SDIO\SDIO_x64_R894.exe"
goto MENU

:OPT3
start "" "%KIT%\02_Diagnostico_Hardware\CrystalDiskInfo\DiskInfo64.exe"
goto MENU

:OPT4
start "" "%KIT%\02_Diagnostico_Hardware\CrystalDiskMark\DiskMark64.exe"
goto MENU

:OPT5
start "" "%KIT%\04_Limpeza_Reparo\WizTree\WizTree64.exe"
goto MENU

:OPT6
echo.
echo DICA: No Autoruns, clique em File ^> Analyze Offline System e aponte para C:\Windows do SSD do cliente!
start "" "%KIT%\04_Limpeza_Reparo\Sysinternals\Autoruns64.exe" /accepteula
pause
goto MENU

:OPT7
start "" "%KIT%\04_Limpeza_Reparo\Sysinternals\procexp64.exe" /accepteula
goto MENU

:OPT8
start "" "%KIT%\02_Diagnostico_Hardware\CPU-Z\cpuz_x64.exe"
goto MENU

:OPT9
cls
echo === REPARO DE DISCO E ARQUIVOS DO WINDOWS DO CLIENTE (OFFLINE) ===
echo Listando volumes montados para voce identificar a letra do Windows do cliente:
echo list volume | diskpart
echo.
set "WDRV="
set /p "WDRV=Digite APENAS a letra da particao Windows do cliente (ex: C): "
if "%WDRV%"=="" goto MENU
if not exist "%WDRV%:\Windows\System32" (
    echo [ERRO] Nao encontrei %WDRV%:\Windows\System32. Confira a letra correta acima!
    pause
    goto MENU
)
echo.
echo [1/2] Executando CHKDSK em %WDRV%: ...
chkdsk %WDRV%: /f
echo.
echo [2/2] Executando SFC Offline em %WDRV%:\Windows ...
sfc /scannow /offbootdir=%WDRV%:\ /offwindir=%WDRV%:\Windows
echo.
echo Reparo offline finalizado!
pause
goto MENU

:OPTA
start "" "%KIT%\05_Antigravity\Abrir_Antigravity_Portatil.bat"
goto MENU

:OPTB
cls
echo === RECONSTRUIR BOOTLOADER UEFI DO WINDOWS (BCDBOOT) ===
echo Listando discos e volumes atuais:
(
echo list disk
echo list volume
) | diskpart
echo.
set "WDRV="
set /p "WDRV=1. Digite APENAS a letra onde esta a pasta Windows do cliente (ex: C): "
if "%WDRV%"=="" goto MENU
if not exist "%WDRV%:\Windows\System32\winload.efi" (
    echo [ERRO] Nao encontrei %WDRV%:\Windows\System32\winload.efi!
    pause
    goto MENU
)
set "DSK="
set /p "DSK=2. Digite o NUMERO do Disco do SSD/HD do cliente (ex: 0): "
if "%DSK%"=="" goto MENU
echo.
echo Particoes do Disco %DSK%:
(
echo select disk %DSK%
echo list partition
) | diskpart
echo.
set "PRT="
set /p "PRT=3. Digite o NUMERO da particao Sistema/EFI (FAT32 de ~100 a 300 MB, geralmente 1): "
if "%PRT%"=="" goto MENU
echo.
echo Montando particao EFI temporariamente na letra S: ...
(
echo select disk %DSK%
echo select partition %PRT%
echo assign letter=S
) | diskpart
echo.
echo Gravando arquivos de boot UEFI de %WDRV%:\Windows em S: ...
bcdboot %WDRV%:\Windows /s S: /f UEFI
echo.
echo Removendo letra temporaria S: ...
(
echo select volume S
echo remove letter=S
) | diskpart
echo.
echo [CONCLUIDO] Se apareceu 'Boot files successfully created', o boot UEFI foi restaurado!
pause
goto MENU
