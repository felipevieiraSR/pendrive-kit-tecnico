# Painel Tecnico Inteligente - Scanner de Compatibilidade, Drivers e Pos-Formatacao Offline
# Compativel com Windows 10 e Windows 11 (incluindo LTSC sem Winget e PCs 100% Offline)

$ErrorActionPreference = 'Continue'
$Host.UI.RawUI.WindowTitle = "Painel Tecnico Inteligente - Diagnostico & Piloto Automatico"

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "Elevando para Administrador..." -ForegroundColor Yellow
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit 0
}

$KitRoot   = Split-Path -Parent $PSCommandPath
$UsbRoot   = Split-Path -Parent $KitRoot
$AppsDir   = Join-Path $KitRoot "01_Pos_Formatacao\Instaladores_Offline"
$SdioDir   = Join-Path $KitRoot "01_Pos_Formatacao\SDIO"
$NetDrvDir = Join-Path $KitRoot "01_Pos_Formatacao\Drivers_Rede_Offline"
$DiagDir   = Join-Path $KitRoot "02_Diagnostico_Hardware"
$CleanDir  = Join-Path $KitRoot "04_Limpeza_Reparo"
$StressMod = Join-Path $KitRoot "stress_test_60s.ps1"
if (Test-Path $StressMod) { . $StressMod }

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class CpuFeatures {
    [DllImport("kernel32.dll")]
    public static extern bool IsProcessorFeaturePresent(uint ProcessorFeature);
}
"@ -ErrorAction SilentlyContinue

function Test-InternetFast {
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $ar = $tcp.BeginConnect("1.1.1.1", 443, $null, $null)
        $ok = $ar.AsyncWaitHandle.WaitOne(2000, $false)
        if ($ok -and $tcp.Connected) { $tcp.Close(); return $true }
        $tcp.Close()
    } catch {}
    return $false
}

function Get-InstalledAppNames {
    $paths = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    $items = Get-ItemProperty $paths -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName }
    return ($items | Select-Object -ExpandProperty DisplayName)
}

function Invoke-HardwareScan {
    Clear-Host
    Write-Host "==========================================================================" -ForegroundColor Cyan
    Write-Host "   PAINEL TECNICO INTELIGENTE - VARREDURA DE HARDWARE E COMPATIBILIDADE   " -ForegroundColor Cyan
    Write-Host "==========================================================================" -ForegroundColor Cyan

    $report = New-Object System.Collections.Generic.List[string]
    $warnings = New-Object System.Collections.Generic.List[string]

    $cs   = Get-CimInstance Win32_ComputerSystem
    $os   = Get-CimInstance Win32_OperatingSystem
    $bb   = Get-CimInstance Win32_BaseBoard
    $bios = Get-CimInstance Win32_BIOS
    $cpu  = Get-CimInstance Win32_Processor | Select-Object -First 1
    $rams = @(Get-CimInstance Win32_PhysicalMemory)
    $arr  = Get-CimInstance Win32_PhysicalMemoryArray | Select-Object -First 1
    $gpus = @(Get-CimInstance Win32_VideoController)

    $ramGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 2)
    $hasSse42 = $true
    try { $hasSse42 = [CpuFeatures]::IsProcessorFeaturePresent(38) } catch {}

    $sbState = "Nao Suportado / Legacy"
    try {
        if (Confirm-SecureBootUEFI) { $sbState = "ATIVO" } else { $sbState = "DESATIVADO (UEFI)" }
    } catch {}

    $tpmState = "Ausente"
    try {
        $tpm = Get-Tpm -ErrorAction Stop
        if ($tpm.TpmPresent) { $tpmState = "Presente (Ready=$($tpm.TpmReady))" }
    } catch {}

    $oemKey = ""
    try { $oemKey = (Get-CimInstance SoftwareLicensingService).OA3xOriginalProductKey } catch {}
    $oemInfo = if ($oemKey) { "Gravada na BIOS ($oemKey)" } else { "Sem chave OEM na BIOS" }

    $isOnline = Test-InternetFast

    Write-Host "`n[SISTEMA & PLACA-MAE]" -ForegroundColor Yellow
    Write-Host "  Equipamento : $($cs.Manufacturer) $($cs.Model) | Placa: $($bb.Manufacturer) $($bb.Product)"
    Write-Host "  BIOS        : $($bios.SMBIOSBIOSVersion) | Secure Boot: $sbState | TPM: $tpmState"
    Write-Host "  Windows     : $($os.Caption) (Build $($os.BuildNumber)) [$($os.OSArchitecture)]"
    Write-Host "  Licenca OEM : $oemInfo"
    Write-Host -NoNewline "  Internet    : "
    if ($isOnline) {
        Write-Host "CONECTADO (ONLINE)" -ForegroundColor Green
    } else {
        Write-Host "SEM CONEXAO (OFFLINE - Usando Modo 100% Offline do Pendrive)" -ForegroundColor Red
    }

    Write-Host "`n[PROCESSADOR & MEMORIA RAM]" -ForegroundColor Yellow
    Write-Host "  CPU         : $($cpu.Name) ($($cpu.NumberOfCores)C / $($cpu.NumberOfLogicalProcessors)T) | SSE4.2/POPCNT: $hasSse42"
    $totalSlots = if ($arr -and $arr.MemoryDevices) { $arr.MemoryDevices } else { $rams.Count }
    Write-Host "  RAM Total   : $ramGB GB ($($rams.Count) de $totalSlots slots usados)"
    foreach ($r in $rams) {
        Write-Host "    - Slot $($r.BankLabel): $([math]::Round($r.Capacity/1GB,2)) GB @ $($r.Speed) MHz ($($r.Manufacturer) $($r.PartNumber))"
    }

    if (-not $hasSse42) {
        $warnings.Add("CRITICO CPU: Sem SSE4.2/POPCNT -> Incompativel com Windows 11 24H2+ (instale apenas Windows 10).")
    }
    if ($ramGB -le 4.5) {
        $warnings.Add("ALERTA RAM: Apenas $ramGB GB de RAM -> Evite navegadores pesados em multitarefa; recomendado Win 10 LTSC ou upgrade.")
    }
    if ($rams.Count -eq 1 -and $totalSlots -ge 2) {
        $warnings.Add("DICA PERFORMANCE: Memoria operando em Single-Channel (1 pente com slot livre disponivel para Dual-Channel).")
    }

    Write-Host "`n[SAUDE FISICA DOS DISCOS (S.M.A.R.T.)]" -ForegroundColor Yellow
    $pDisks = @(Get-PhysicalDisk | Where-Object { $_.BusType -ne 'USB' })
    foreach ($pd in $pDisks) {
        $rel = $pd | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
        $temp = if ($rel -and $rel.Temperature) { "$($rel.Temperature)C" } else { "N/D" }
        $wear = if ($rel -and $null -ne $rel.Wear) { "$($rel.Wear)%" } else { "N/D" }
        $hrs  = if ($rel -and $null -ne $rel.PowerOnHours) { "$($rel.PowerOnHours)h" } else { "N/D" }
        $errs = if ($rel -and $null -ne $rel.ReadErrorsUncorrected) { $rel.ReadErrorsUncorrected } else { 0 }
        $sz   = [math]::Round($pd.Size / 1GB, 1)
        $color = if ($pd.HealthStatus -eq 'Healthy' -and $errs -eq 0) { 'Green' } else { 'Red' }
        Write-Host "  - [$($pd.MediaType)] $($pd.FriendlyName) ($sz GB) | Status: $($pd.HealthStatus) | Temp: $temp | Desgaste: $wear | Uso: $hrs | Erros: $errs" -ForegroundColor $color
        if ($pd.HealthStatus -ne 'Healthy' -or $errs -gt 0) {
            $warnings.Add("CRITICO DISCO: $($pd.FriendlyName) com alerta de saude ($($pd.HealthStatus), Erros=$errs)! Faca backup imediato.")
        }
    }

    # Bateria (Notebooks)
    try {
        $batStatic = Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData -ErrorAction Stop | Select-Object -First 1
        $batFull   = Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity -ErrorAction Stop | Select-Object -First 1
        if ($batStatic -and $batFull -and $batStatic.DesignedCapacity -gt 0) {
            $batHealth = [math]::Round(($batFull.FullChargedCapacity / $batStatic.DesignedCapacity) * 100, 1)
            $bColor = if ($batHealth -ge 70) { 'Green' } else { 'Red' }
            Write-Host "`n[BATERIA DO NOTEBOOK]" -ForegroundColor Yellow
            Write-Host "  Saude Real  : $batHealth% (Original: $($batStatic.DesignedCapacity) mWh -> Atual: $($batFull.FullChargedCapacity) mWh)" -ForegroundColor $bColor
            if ($batHealth -lt 70) {
                $warnings.Add("ALERTA BATERIA: Desgaste elevado (Saude atual em $batHealth%).")
            }
            powercfg /batteryreport /output "$env:USERPROFILE\Desktop\Relatorio_Bateria.html" >$null 2>&1
        }
    } catch {}

    Write-Host "`n[PLACAS DE VIDEO (GPU)]" -ForegroundColor Yellow
    foreach ($g in $gpus) {
        $gColor = if ($g.Name -match 'Basic Display|Basico da Microsoft') { 'Red' } else { 'White' }
        Write-Host "  - $($g.Name) | Driver: $($g.DriverVersion)" -ForegroundColor $gColor
        if ($g.Name -match 'Basic Display|Basico da Microsoft') {
            $warnings.Add("DRIVER GPU AUSENTE: Video rodando com Adaptador Basico da Microsoft (sem aceleracao 3D/HDMI/Brilho).")
        }
    }

    Write-Host "`n[DISPOSITIVOS SEM DRIVER OU COM FALHA]" -ForegroundColor Yellow
    $badDevs = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.ConfigManagerErrorCode -ne 0 -and $_.ConfigManagerErrorCode -ne 22 })
    if ($badDevs.Count -eq 0) {
        Write-Host "  Nenhum dispositivo com erro no Gerenciador de Dispositivos! [100% OK]" -ForegroundColor Green
    } else {
        foreach ($d in $badDevs) {
            $reason = switch ($d.ConfigManagerErrorCode) {
                28 { "SEM DRIVER INSTALADO (Cod 28)" }
                43 { "FALHA DE HARDWARE/DRIVER (Cod 43)" }
                10 { "NAO PODE INICIAR (Cod 10)" }
                default { "ERRO COD $($d.ConfigManagerErrorCode)" }
            }
            Write-Host "  [!] $($d.FriendlyName) [$($d.Class)] -> $reason" -ForegroundColor Red
            Write-Host "      HWID: $($d.InstanceId)" -ForegroundColor DarkGray
        }
        $warnings.Add("DRIVERS FALTANDO: $($badDevs.Count) dispositivo(s) precisam de driver compativel.")
    }

    if ($warnings.Count -gt 0) {
        Write-Host "`n[DIAGNOSTICO & RECOMENDACOES AUTOMATICAS]" -ForegroundColor Magenta
        foreach ($w in $warnings) { Write-Host "  * $w" -ForegroundColor Yellow }
    }

    # Salva relatorio na Area de Trabalho
    $report.Add("RELATORIO TECNICO - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    $report.Add("Equipamento: $($cs.Manufacturer) $($cs.Model) | Placa: $($bb.Manufacturer) $($bb.Product)")
    $report.Add("Windows: $($os.Caption) ($($os.BuildNumber)) | Licenca BIOS: $oemInfo")
    $report.Add("CPU: $($cpu.Name) | SSE4.2: $hasSse42 | RAM: $ramGB GB ($($rams.Count)/$totalSlots slots)")
    foreach ($d in $badDevs) { $report.Add("FALTA DRIVER: $($d.FriendlyName) [Cod $($d.ConfigManagerErrorCode)] - $($d.InstanceId)") }
    foreach ($w in $warnings) { $report.Add("AVISO: $w") }
    $report | Out-File -FilePath "$env:USERPROFILE\Desktop\Diagnostico_Completo_PC.txt" -Encoding UTF8 -Force

    return @{
        IsOnline = $isOnline
        RamGB    = $ramGB
        BadDevs  = $badDevs
        Warnings = $warnings
    }
}

function Invoke-SmartDrivers($scan) {
    Write-Host "`n=== MOTOR INTELIGENTE DE DRIVERS (SDIO) ===" -ForegroundColor Cyan
    $sdioExe = Join-Path $SdioDir "SDIO_x64_R894.exe"
    if (-not (Test-Path $sdioExe)) {
        $found = Get-ChildItem $SdioDir -Filter "SDIO_x64*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { $sdioExe = $found.FullName }
    }
    if (-not (Test-Path $sdioExe)) {
        Write-Host "[ERRO] Executavel do SDIO nao encontrado em $SdioDir" -ForegroundColor Red
        return
    }

    $localPacks = @(Get-ChildItem (Join-Path $SdioDir "drivers") -Filter "*.7z" -ErrorAction SilentlyContinue)
    $net3dp = Get-ChildItem $NetDrvDir -Filter "*3DP_Net*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1

    if ($scan.IsOnline) {
        Write-Host "[ONLINE] Atualizando indices oficiais e instalando automaticamente todos os drivers faltantes/melhores compativeis..." -ForegroundColor Green
        Start-Process -FilePath $sdioExe -ArgumentList "-script:scripts\auto_online.txt -autoclose" -WorkingDirectory $SdioDir -Wait
    } else {
        if ($localPacks.Count -gt 0) {
            Write-Host "[OFFLINE] Usando $($localPacks.Count) pacote(s) offline do SDIO salvos no pendrive..." -ForegroundColor Yellow
            Start-Process -FilePath $sdioExe -ArgumentList "-script:scripts\auto_offline.txt -autoclose" -WorkingDirectory $SdioDir -Wait
        } elseif ($net3dp) {
            Write-Host "[OFFLINE] Abrindo pacote offline de rede ($($net3dp.Name)) para levantar Wi-Fi/LAN..." -ForegroundColor Yellow
            Start-Process -FilePath $net3dp.FullName -Wait
        } else {
            Write-Host "[AVISO OFFLINE] Este PC esta sem internet e a pasta SDIO\drivers ainda nao possui os arquivos .7z offline." -ForegroundColor Red
            Write-Host " -> Use a Opcao [6] em um PC com internet uma unica vez para salvar os pacotes Wi-Fi/LAN/Storage (~2,8 GB) no pendrive," -ForegroundColor Yellow
            Write-Host " -> Ou conecte o celular via Ancoragem USB (USB Tethering) para liberar internet imediata!" -ForegroundColor Yellow
        }

        Start-Sleep -Seconds 3
        if (Test-InternetFast) {
            Write-Host "[REDE ATIVADA!] Internet detectada apos driver de rede! Buscando demais drivers compativeis online..." -ForegroundColor Green
            Start-Process -FilePath $sdioExe -ArgumentList "-script:scripts\auto_online.txt -autoclose" -WorkingDirectory $SdioDir -Wait
        }
    }
}

function Invoke-SmartApps($scan) {
    Write-Host "`n=== INSTALACAO INTELIGENTE DE APPS E RUNTIMES (100% OFFLINE) ===" -ForegroundColor Cyan
    $installed = Get-InstalledAppNames

    $skipChrome = $false
    if ($scan.RamGB -le 4.5) {
        $ans = Read-Host "PC com pouca RAM ($($scan.RamGB) GB). Deseja PULAR o Google Chrome para economizar memoria? (S/N)"
        if ($ans -match '^[SsYy]') { $skipChrome = $true }
    }

    $catalog = @(
        @{ Name = "Visual C++ 2015-2022 (x64)"; Match = "Visual C\+\+ 2015-2022.*x64|Visual C\+\+ 2022 X64"; File = "vc_redist.x64.exe"; Args = "/install /quiet /norestart"; Msi = $false },
        @{ Name = "Visual C++ 2015-2022 (x86)"; Match = "Visual C\+\+ 2015-2022.*x86|Visual C\+\+ 2022 X86"; File = "vc_redist.x86.exe"; Args = "/install /quiet /norestart"; Msi = $false },
        @{ Name = ".NET 8 Desktop Runtime (x64)"; Match = "Windows Desktop Runtime - 8\."; File = "dotnet8-desktop-x64.exe"; Args = "/install /quiet /norestart"; Msi = $false },
        @{ Name = "7-Zip (x64)"; Match = "^7-Zip"; File = "7zip-x64.exe"; Args = "/S"; Msi = $false },
        @{ Name = "SumatraPDF"; Match = "SumatraPDF"; File = "SumatraPDF-64.exe"; Args = "-s -all-users"; Msi = $false },
        @{ Name = "VLC Media Player"; Match = "VLC media player"; File = "vlc-win64.exe"; Args = "/L=1046 /S"; Msi = $false },
        @{ Name = "Google Chrome"; Match = "Google Chrome"; File = "Chrome64.msi"; Args = "/qn /norestart"; Msi = $true }
    )

    foreach ($app in $catalog) {
        if ($app.File -eq "Chrome64.msi" -and $skipChrome) {
            Write-Host "[PULADO] Google Chrome (modo economia de RAM)" -ForegroundColor DarkGray
            continue
        }
        $already = $installed | Where-Object { $_ -match $app.Match } | Select-Object -First 1
        if ($already) {
            Write-Host "[JA INSTALADO] $($app.Name) ($already)" -ForegroundColor Gray
            continue
        }
        $pkgPath = Join-Path $AppsDir $app.File
        if (-not (Test-Path $pkgPath)) {
            Write-Host "[AUSENTE NO PENDRIVE] $($app.File)" -ForegroundColor Red
            continue
        }
        Write-Host "[INSTALANDO OFFLINE] $($app.Name)..." -ForegroundColor Cyan
        if ($app.Msi) {
            $p = Start-Process "msiexec.exe" -ArgumentList "/i `"$pkgPath`" $($app.Args)" -Wait -PassThru
        } else {
            $p = Start-Process $pkgPath -ArgumentList $app.Args -Wait -PassThru
        }
        if ($p.ExitCode -eq 0 -or $p.ExitCode -eq 3010) {
            Write-Host "  -> [OK] $($app.Name) instalado com sucesso!" -ForegroundColor Green
        } else {
            Write-Host "  -> [AVISO] Codigo de retorno: $($p.ExitCode)" -ForegroundColor Yellow
        }
    }

    if ((Test-InternetFast) -and (Get-Command winget -ErrorAction SilentlyContinue)) {
        $up = Read-Host "`nInternet e Winget detectados! Deseja verificar e atualizar programas ja existentes no PC? (S/N)"
        if ($up -match '^[SsYy]') {
            winget upgrade --all --silent --accept-package-agreements --accept-source-agreements
        }
    }
}

function Show-PortablesMenu {
    Write-Host "`n=== UTILITARIOS PORTATEIS (100% OFFLINE) ===" -ForegroundColor Cyan
    Write-Host " [1] CrystalDiskInfo (Saude SMART detalhada HD/SSD/NVMe)"
    Write-Host " [2] CrystalDiskMark (Benchmark velocidade SSD/HD)"
    Write-Host " [3] CPU-Z (Processador, Placa-mae, Timings RAM)"
    Write-Host " [4] WizTree (Descobrir o que esta lotando o disco)"
    Write-Host " [5] Autoruns64 - Sysinternals (Programas na inicializacao)"
    Write-Host " [6] Process Explorer - Sysinternals (Gerenciador de processos avancado)"
    Write-Host " [7] AdwCleaner (Limpeza de Adware / Navegadores)"
    Write-Host " [8] Antigravity IDE Portatil (Limpo - Sem conta salva)"
    Write-Host " [0] Voltar"
    $c = Read-Host "Escolha"
    $target = switch ($c) {
        '1' { Join-Path $DiagDir "CrystalDiskInfo\DiskInfo64.exe" }
        '2' { Join-Path $DiagDir "CrystalDiskMark\DiskMark64.exe" }
        '3' { Join-Path $DiagDir "CPU-Z\cpuz_x64.exe" }
        '4' { Join-Path $CleanDir "WizTree\WizTree64.exe" }
        '5' { Join-Path $CleanDir "Sysinternals\Autoruns64.exe" }
        '6' { Join-Path $CleanDir "Sysinternals\procexp64.exe" }
        '7' { Join-Path $CleanDir "adwcleaner.exe" }
        '8' { Join-Path $KitRoot "05_Antigravity\Abrir_Antigravity_Portatil.bat" }
        default { $null }
    }
    if ($target -and (Test-Path $target)) {
        Start-Process $target
    } elseif ($c -ne '0') {
        Write-Host "Executavel nao encontrado: $target" -ForegroundColor Red
        Pause
    }
}

function Invoke-WindowsRepair {
    Write-Host "`n=== REPARO DO WINDOWS E REDE ===" -ForegroundColor Cyan
    Write-Host "[1/3] Resetando pilha de rede (Winsock / DNS)..." -ForegroundColor Yellow
    ipconfig /flushdns | Out-Null
    netsh winsock reset | Out-Null
    Write-Host "[2/3] Verificando imagem do sistema (DISM CheckHealth)..." -ForegroundColor Yellow
    DISM.exe /Online /Cleanup-Image /CheckHealth
    Write-Host "[3/3] Reparando arquivos protegidos do Windows (SFC /SCANNOW)..." -ForegroundColor Yellow
    sfc.exe /scannow
    Write-Host "Limpeza de arquivos temporarios..." -ForegroundColor Yellow
    Remove-Item "$env:TEMP\*" -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "[OK] Reparo finalizado!" -ForegroundColor Green
    Pause
}

function Invoke-SeedOfflineDrivers {
    Write-Host "`n=== ATUALIZAR BASE OFFLINE DO SDIO (WI-FI, LAN, STORAGE, CHIPSET, USB, HID) ===" -ForegroundColor Cyan
    if (-not (Test-InternetFast)) {
        Write-Host "[ERRO] Conecte este PC na internet primeiro para atualizar os pacotes offline!" -ForegroundColor Red
        Pause
        return
    }
    $aria2 = Join-Path $SdioDir "tools\aria2c.exe"
    if (-not (Test-Path $aria2)) {
        Write-Host "[ERRO] aria2c.exe nao encontrado em $aria2" -ForegroundColor Red
        Pause
        return
    }
    $tmpDl = Join-Path $env:TEMP "sdio_offline_sync"
    New-Item -ItemType Directory -Force -Path $tmpDl | Out-Null
    $tor = Join-Path $tmpDl "SDIO_Update.torrent"
    Write-Host "1. Baixando manifesto oficial SDIO_Update.torrent..." -ForegroundColor Yellow
    curl.exe -L --fail -o $tor "http://www.snappy-driver-installer.org/downloads/SDIO_Update.torrent"
    $raw = (& $aria2 --show-files $tor) -join "`n"

    $kitLetter = ($UsbRoot.TrimEnd('\')).TrimEnd(':')
    $kitVol = Get-Volume -DriveLetter $kitLetter -ErrorAction SilentlyContinue
    $freeGB = if ($kitVol) { [math]::Round($kitVol.SizeRemaining / 1GB, 2) } else { 10 }
    if ($freeGB -lt 3.2) {
        Write-Host "[MODO COMPACTO 16 GB] Espaco livre em ${kitLetter}: ($freeGB GB). Baixando apenas Wi-Fi + LAN + Storage (~1,0 GB)..." -ForegroundColor Yellow
        $rx = '(?m)^\s*(\d+)\|\./SDIO_Update/(drivers/DP_(?:WLAN-WiFi|LAN_Intel|LAN_Realtek-NT|LAN_Others|MassStorage|SCSIAdapter_SDIO\d+|HDC_SDIO\d+)_[^\r\n]+\.7z|indexes/SDIO/[^\r\n]+\.bin)'
    } else {
        Write-Host "[MODO COMPLETO] Baixando Wi-Fi + LAN + Storage + Chipset + USB + HID (~2,5 GB)..." -ForegroundColor Cyan
        $rx = '(?m)^\s*(\d+)\|\./SDIO_Update/(drivers/DP_(?:WLAN-WiFi|Net_SDIO\d+|LAN_Intel|LAN_Realtek-NT|LAN_Others|MassStorage|SCSIAdapter_SDIO\d+|HDC_SDIO\d+|HID_SDIO\d+|USB_SDIO\d+|xUSB|zUSB3|Chipset)_[^\r\n]+\.7z|indexes/SDIO/[^\r\n]+\.bin)'
    }
    $ids = @([regex]::Matches($raw, $rx) | ForEach-Object { $_.Groups[1].Value })
    Write-Host "2. Baixando $($ids.Count) arquivos selecionados para disco local temporario..." -ForegroundColor Cyan
    & $aria2 --dir="$tmpDl" --select-file="$($ids -join ',')" --seed-time=0 --file-allocation=none --max-connection-per-server=8 --bt-max-peers=80 $tor
    Write-Host "3. Copiando pacotes .7z e indices .bin para o pendrive..." -ForegroundColor Yellow
    New-Item -ItemType Directory -Force -Path (Join-Path $SdioDir "drivers"), (Join-Path $SdioDir "indexes\SDIO") | Out-Null
    Copy-Item "$tmpDl\SDIO_Update\drivers\*.7z" (Join-Path $SdioDir "drivers") -Force -ErrorAction SilentlyContinue
    Copy-Item "$tmpDl\SDIO_Update\indexes\SDIO\*.bin" (Join-Path $SdioDir "indexes\SDIO") -Force -ErrorAction SilentlyContinue
    Remove-Item $tmpDl -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "[OK] Base offline de drivers do pendrive atualizada com sucesso!" -ForegroundColor Green
    Pause
}

$scan = Invoke-HardwareScan

while ($true) {
    Write-Host "`n==========================================================================" -ForegroundColor Cyan
    Write-Host " [1] PILOTO AUTOMATICO (Recomendado: Instala Drivers Compativeis + Apps Offline)" -ForegroundColor Green
    Write-Host " [2] Somente Drivers (Abrir Snappy Driver Installer Origin - Visual)"
    Write-Host " [3] Somente Programas e Runtimes Essenciais (100% Offline do Pendrive)"
    Write-Host " [4] Abrir Ferramentas Portateis (CrystalDisk, CPU-Z, WizTree, Sysinternals...)"
    Write-Host " [5] Reparo do Windows e Rede (DISM + SFC + Reset Rede + Limpar Temp)"
    Write-Host " [6] Atualizar Base Offline de Drivers Wi-Fi/LAN/Storage no Pendrive (Requer Internet)"
    Write-Host " [7] Teste Rapido de Estresse e Velocidade (~60s: CPU 100% + RAM + Disco C:)" -ForegroundColor Yellow
    Write-Host " [R] Re-escanear Hardware e Gerenciador de Dispositivos   [0] Sair"
    Write-Host "==========================================================================" -ForegroundColor Cyan
    $opt = Read-Host "Escolha uma opcao"
    switch ($opt.ToUpper()) {
        '1' {
            Invoke-SmartDrivers $scan
            Invoke-SmartApps $scan
            Write-Host "`nRe-verificando dispositivos apos Piloto Automatico..." -ForegroundColor Cyan
            Start-Sleep -Seconds 2
            $scan = Invoke-HardwareScan
            Write-Host "`n[PILOTO AUTOMATICO CONCLUIDO!] Relatorio salvo na Area de Trabalho." -ForegroundColor Green
            Pause
        }
        '2' {
            $sdioExe = Get-ChildItem $SdioDir -Filter "SDIO_x64*.exe" | Select-Object -First 1
            if ($sdioExe) { Start-Process $sdioExe.FullName -WorkingDirectory $SdioDir }
        }
        '3' { Invoke-SmartApps $scan; Pause }
        '4' { Show-PortablesMenu }
        '5' { Invoke-WindowsRepair }
        '6' { Invoke-SeedOfflineDrivers }
        '7' { Invoke-QuickStressBenchmark }
        'R' { $scan = Invoke-HardwareScan }
        '0' { break }
    }
}
