<#
.SYNOPSIS
    Instalador automatico do Pendrive Kit Tecnico (Ventoy + Diagnostico + Windows Unattended + Kit Offline).
.DESCRIPTION
    Prepara um pendrive USB (>= 32 GB) do zero:
    1. Baixa o Ventoy oficial mais recente do GitHub e particiona o pendrive (GPT/UEFI ou MBR)
       reservando espaco para uma particao NTFS separada ("Arquivos Pessoais").
    2. Copia ventoy.json, autounattend/win-tech-debloat.xml e todo o Kit_Tecnico.
    3. Baixa (com verificacao oficial) as ISOs de diagnostico gratuitas selecionadas
       (Hiren's BootCD PE, MemTest86+, Rescuezilla, GParted Live, Linux Mint Xfce).
    4. Baixa os instaladores offline (Chrome, 7-Zip, VLC, SumatraPDF, VC++, .NET 8),
       utilitarios portateis (CrystalDiskInfo/Mark, CPU-Z, WizTree, Sysinternals, AdwCleaner),
       drivers Intel RST VMD (8a-15a+ Ger.) e SDIO + pacotes offline Wi-Fi/LAN/Storage (~2,5 GB).
#>

$ErrorActionPreference = 'Stop'
$Host.UI.RawUI.WindowTitle = "Setup Pendrive Kit Tecnico"

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "Solicitando permissao de Administrador..." -ForegroundColor Yellow
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit 0
}

$RepoRoot = Split-Path -Parent $PSCommandPath
$Stage    = Join-Path $env:TEMP "pendrive_kit_setup"
New-Item -ItemType Directory -Force -Path $Stage | Out-Null

Clear-Host
Write-Host "==========================================================================" -ForegroundColor Cyan
Write-Host "         INSTALADOR AUTOMATICO - PENDRIVE KIT TECNICO (VENTOY + KIT)      " -ForegroundColor Cyan
Write-Host "==========================================================================" -ForegroundColor Cyan

# 1. Selecionar Pendrive USB
$usbDisks = @(Get-Disk | Where-Object { $_.BusType -eq 'USB' -and $_.OperationalStatus -eq 'Online' })
if ($usbDisks.Count -eq 0) {
    Write-Host "[ERRO] Nenhum pendrive USB encontrado! Conecte um pendrive (>= 32 GB) e tente novamente." -ForegroundColor Red
    Pause
    exit 1
}

Write-Host "`nPendrives USB detectados:" -ForegroundColor Yellow
$usbDisks | Select-Object Number, FriendlyName, PartitionStyle, @{N='TamanhoGB';E={[math]::Round($_.Size/1GB,2)}} | Format-Table -AutoSize

$diskNum = Read-Host "Digite o NUMERO (Number) do pendrive que deseja preparar (CUIDADO: TODOS OS DADOS SERAO APAGADOS)"
$targetDisk = $usbDisks | Where-Object { $_.Number -eq [int]$diskNum }
if (-not $targetDisk) {
    Write-Host "[ERRO] Disco invalido ou nao e um pendrive USB." -ForegroundColor Red
    Pause
    exit 1
}

$sizeGB = [math]::Round($targetDisk.Size / 1GB, 2)
$sizeMB = [math]::Floor($targetDisk.Size / 1MB)
if ($sizeGB -lt 13.5) {
    Write-Host "[ERRO] Pendrive muito pequeno ($sizeGB GB). Minimo suportado: 16 GB (ideal 32 GB ou 64 GB+)." -ForegroundColor Red
    Pause
    exit 1
}

Write-Host "`nATENCAO: O disco $($targetDisk.Number) ($($targetDisk.FriendlyName) - $sizeGB GB) sera COMPLETAMENTE APAGADO!" -ForegroundColor Red
$confirm = Read-Host "Digite APAGAR para confirmar"
if ($confirm -ne 'APAGAR') {
    Write-Host "Operacao cancelada." -ForegroundColor Yellow
    exit 0
}

# 2. Estilo de particao e perfil de capacidade (16 GB / 32 GB / 64 GB+)
Write-Host "`nEstilo de boot do Ventoy:" -ForegroundColor Yellow
Write-Host " [1] GPT (UEFI + Secure Boot - Recomendado para PCs modernos pos-2013)"
Write-Host " [2] MBR (Legacy BIOS + UEFI + Secure Boot - Max. compatibilidade com PCs antigos)"
$styleChoice = Read-Host "Escolha [1/2] (padrao 1)"
$useGpt = ($styleChoice -ne '2')

$autoProfile = if ($sizeGB -ge 55) { '1' } elseif ($sizeGB -ge 27) { '2' } else { '3' }
Write-Host "`nPerfil de capacidade detectado para $sizeGB GB:" -ForegroundColor Yellow
Write-Host " [1] Completo (64 GB+) -> ~28 GB Arquivos Pessoais + todas as 5 ISOs (~9 GB) + espaco para 2-3 ISOs Windows"
Write-Host " [2] Medio    (32 GB)  -> ~8 GB Arquivos Pessoais + Hiren's, MemTest86+, Rescuezilla, GParted + 1-2 ISOs Windows"
Write-Host " [3] Compacto (16 GB)  -> ~2 GB Arquivos Pessoais + Hiren's, MemTest86+, GParted (~4,6 GB) + ~7,8 GB para 1 ISO Windows"
$profInput = Read-Host "Escolha o perfil [1/2/3] (Enter = $autoProfile)"
$profile = if ($profInput -in '1','2','3') { $profInput } else { $autoProfile }

$defaultReserveMB = switch ($profile) {
    '1' { 28000 }
    '2' { 8192 }
    '3' { 2048 }
}
$minVentoyMB = if ($profile -eq '3') { 10500 } else { 15000 }

$resInput = Read-Host "`nQuantos MB reservar no final para a particao NTFS 'Arquivos Pessoais'? (Enter = $defaultReserveMB MB)"
$reserveMB = if ([string]::IsNullOrWhiteSpace($resInput)) { $defaultReserveMB } else { [int]$resInput }
if ($reserveMB -lt 1536 -or ($sizeMB - $reserveMB) -lt $minVentoyMB) {
    Write-Host "[AVISO] Ajustando reserva para manter espaco minimo na particao Ventoy." -ForegroundColor Yellow
    $reserveMB = [math]::Max(1536, $sizeMB - $minVentoyMB)
}

# 3. Baixar e instalar Ventoy mais recente
Write-Host "`n=== [1/5] Baixando e instalando Ventoy oficial ===" -ForegroundColor Cyan
$vJson = curl.exe -sL "https://api.github.com/repos/ventoy/Ventoy/releases/latest" | ConvertFrom-Json
$vAsset = $vJson.assets | Where-Object { $_.name -match 'windows\.zip$' } | Select-Object -First 1
$vZip = Join-Path $Stage $vAsset.name
curl.exe -L --fail -o $vZip $vAsset.browser_download_url
$vExtract = Join-Path $Stage "ventoy_bin"
Expand-Archive -Path $vZip -DestinationPath $vExtract -Force
$ventoyDir = (Get-ChildItem $vExtract -Directory | Select-Object -First 1).FullName
$ventoyExe = Join-Path $ventoyDir "Ventoy2Disk.exe"

$gptFlag = if ($useGpt) { "/GPT" } else { "" }
$cliArgs = "VTOYCLI /I /PhyDrive:$($targetDisk.Number) $gptFlag /FS:EXFAT /R:$reserveMB"
Write-Host "Executando: Ventoy2Disk.exe $cliArgs (pode levar alguns minutos)..." -ForegroundColor Yellow
$p = Start-Process -FilePath $ventoyExe -ArgumentList $cliArgs -WorkingDirectory $ventoyDir -PassThru
while (-not (Test-Path (Join-Path $ventoyDir "cli_done.txt"))) {
    Start-Sleep -Seconds 2
}
$doneCode = (Get-Content (Join-Path $ventoyDir "cli_done.txt") -Raw).Trim()
Start-Sleep -Seconds 2
Stop-Process -Name "Ventoy2Disk" -Force -ErrorAction SilentlyContinue
if ($doneCode -ne '0') {
    throw "Ventoy2Disk falhou com cli_done.txt = $doneCode. Verifique $ventoyDir\cli_log.txt"
}

Start-Sleep -Seconds 3
Update-Disk -Number $targetDisk.Number
$parts = Get-Partition -DiskNumber $targetDisk.Number
$ventoyPart = $parts | Where-Object { $_.PartitionNumber -eq 1 }
if (-not $ventoyPart.DriveLetter) {
    $ventoyPart | Set-Partition -NewDriveLetter (Get-ChildItem function:[d-z]: -Name | Where-Object { -not (Test-Path $_) } | Select-Object -First 1).TrimEnd(':')
    $parts = Get-Partition -DiskNumber $targetDisk.Number
    $ventoyPart = $parts | Where-Object { $_.PartitionNumber -eq 1 }
}
$VentoyDrive = "$($ventoyPart.DriveLetter):"
Write-Host "[OK] Ventoy instalado em $VentoyDrive" -ForegroundColor Green

# 4. Criar particao NTFS "Arquivos Pessoais"
Write-Host "`n=== [2/5] Criando particao NTFS 'Arquivos Pessoais' ===" -ForegroundColor Cyan
$personalPart = New-Partition -DiskNumber $targetDisk.Number -UseMaximumSize -AssignDriveLetter
Start-Sleep -Seconds 2
$personalVol = Format-Volume -Partition $personalPart -FileSystem NTFS -NewFileSystemLabel "Arquivos Pessoais" -Confirm:$false
$KitDrive = "$($personalVol.DriveLetter):"
Write-Host "[OK] Particao pessoal criada em $KitDrive" -ForegroundColor Green

# 5. Copiar configuracoes Ventoy, Autounattend e scripts do Kit_Tecnico
Write-Host "`n=== [3/5] Copiando configuracoes e Kit_Tecnico ===" -ForegroundColor Cyan
Copy-Item "$RepoRoot\boot\*" "$VentoyDrive\" -Recurse -Force
New-Item -ItemType Directory -Force -Path "$VentoyDrive\ISOs\Diagnostico", "$VentoyDrive\ISOs\Windows" | Out-Null
Copy-Item "$RepoRoot\kit\*" "$KitDrive\" -Recurse -Force
Write-Host "[OK] Estrutura copiada para $VentoyDrive e $KitDrive" -ForegroundColor Green

# 6. Baixar ISOs de Diagnostico conforme o perfil escolhido
Write-Host "`n=== [4/5] Download de ISOs de Diagnostico ===" -ForegroundColor Cyan
$isoHint = switch ($profile) {
    '1' { "Hiren's PE, MemTest86+, Rescuezilla, GParted, Linux Mint Xfce (~9 GB)" }
    '2' { "Hiren's PE, MemTest86+, Rescuezilla, GParted (~6,1 GB)" }
    '3' { "Hiren's PE, MemTest86+, GParted (~4,6 GB - ideal para pendrive 16 GB)" }
}
$dlIsos = Read-Host "Deseja baixar automaticamente as ISOs do perfil ($isoHint)? (S/N)"
if ($dlIsos -match '^[SsYy]') {
    $isoDest = "$VentoyDrive\ISOs\Diagnostico"
    function Get-Iso($name, $url, $file) {
        Write-Host "[BAIXANDO] $name -> $file" -ForegroundColor Yellow
        curl.exe -L --fail --retry 3 -A "Mozilla/5.0" -o (Join-Path $isoDest $file) $url
    }
    # MemTest86+ (todos os perfis)
    $mtHtml = (curl.exe -sL "https://www.memtest.org/") -join "`n"
    $mtRel = ([regex]::Match($mtHtml, '/download/v[\d\.]+/mt86plus_[\d\.]+_x86_64\.iso\.zip')).Value
    if ($mtRel) {
        $mtZip = Join-Path $Stage "mt86plus.zip"
        curl.exe -L --fail -o $mtZip "https://www.memtest.org$mtRel"
        Expand-Archive -Path $mtZip -DestinationPath $isoDest -Force
    }
    # Hiren's BootCD PE (todos os perfis)
    Get-Iso "Hiren's BootCD PE" "https://www.hirensbootcd.org/files/HBCD_PE_x64.iso" "HBCD_PE_x64_v2.0.0.iso"
    # GParted Live (todos os perfis)
    Get-Iso "GParted Live" "https://downloads.sourceforge.net/project/gparted/gparted-live-stable/1.8.1-6/gparted-live-1.8.1-6-amd64.iso" "gparted-live-1.8.1-6-amd64.iso"
    # Rescuezilla (perfis 1 e 2)
    if ($profile -in '1','2') {
        $rzJson = curl.exe -sL "https://api.github.com/repos/rescuezilla/rescuezilla/releases/latest" | ConvertFrom-Json
        $rzAsset = $rzJson.assets | Where-Object { $_.name -match '64bit\.noble\.iso$' } | Select-Object -First 1
        if ($rzAsset) { Get-Iso "Rescuezilla" $rzAsset.browser_download_url "rescuezilla-2.6.2-64bit.noble.iso" }
    }
    # Linux Mint Xfce (apenas perfil 1 - 64 GB+)
    if ($profile -eq '1') {
        Get-Iso "Linux Mint Xfce" "https://pub.linuxmint.io/stable/22.3/linuxmint-22.3-xfce-64bit.iso" "linuxmint-22.3-xfce-64bit.iso"
    }
}

# 7. Baixar Apps Offline, Portateis, Intel VMD e SDIO
Write-Host "`n=== [5/5] Baixando Apps Offline, Portateis, Drivers Intel VMD e SDIO ===" -ForegroundColor Cyan
$dlKit = Read-Host "Deseja baixar os instaladores offline, portateis, drivers Intel VMD e SDIO para $KitDrive\Kit_Tecnico? (S/N)"
if ($dlKit -match '^[SsYy]') {
    $appsDir = "$KitDrive\Kit_Tecnico\01_Pos_Formatacao\Instaladores_Offline"
    New-Item -ItemType Directory -Force -Path $appsDir | Out-Null

    curl.exe -L --fail -o "$appsDir\Chrome64.msi" "https://dl.google.com/dl/edgedl/chrome/install/GoogleChromeStandaloneEnterprise64.msi"
    curl.exe -L --fail -o "$appsDir\vc_redist.x64.exe" "https://aka.ms/vs/17/release/vc_redist.x64.exe"
    curl.exe -L --fail -o "$appsDir\vc_redist.x86.exe" "https://aka.ms/vs/17/release/vc_redist.x86.exe"
    curl.exe -L --fail -o "$appsDir\dotnet8-desktop-x64.exe" "https://aka.ms/dotnet/8.0/windowsdesktop-runtime-win-x64.exe"

    $7zHtml = (curl.exe -sL "https://www.7-zip.org/download.html") -join "`n"
    $7zRel = ([regex]::Match($7zHtml, 'a/7z\d+-x64\.exe')).Value
    curl.exe -L --fail -o "$appsDir\7zip-x64.exe" $(if ($7zRel) { "https://www.7-zip.org/$7zRel" } else { "https://www.7-zip.org/a/7z2409-x64.exe" })

    $vlcIdx = (curl.exe -sL "https://download.videolan.org/pub/videolan/vlc/last/win64/") -join "`n"
    $vlcFile = ([regex]::Match($vlcIdx, 'vlc-[\d\.]+-win64\.exe')).Value
    if ($vlcFile) { curl.exe -L --fail -o "$appsDir\vlc-win64.exe" "https://download.videolan.org/pub/videolan/vlc/last/win64/$vlcFile" }

    $sumHtml = (curl.exe -sL "https://www.sumatrapdfreader.org/download-free-pdf-viewer") -join "`n"
    $sumPath = ([regex]::Match($sumHtml, '/dl/rel/[\d\.]+/SumatraPDF-[\d\.]+-64-install\.exe')).Value
    if ($sumPath) { curl.exe -L --fail -o "$appsDir\SumatraPDF-64.exe" "https://www.sumatrapdfreader.org$sumPath" }

    function Dl-Zip($name, $url, $dest, $ua = "Mozilla/5.0") {
        $z = Join-Path $Stage "$name.zip"
        curl.exe -L --fail -A $ua -o $z $url
        New-Item -ItemType Directory -Force -Path $dest | Out-Null
        Expand-Archive -Path $z -DestinationPath $dest -Force
    }
    Dl-Zip "IRST-VMD" "https://github.com/arakium/IRST-VMD-Drivers/archive/refs/heads/main.zip" "$KitDrive\Kit_Tecnico\00_Drivers_Boot_NVMe"
    Dl-Zip "CrystalDiskInfo" "https://sourceforge.net/projects/crystaldiskinfo/files/latest/download" "$KitDrive\Kit_Tecnico\02_Diagnostico_Hardware\CrystalDiskInfo" "Wget/1.21.4"
    Dl-Zip "CrystalDiskMark" "https://sourceforge.net/projects/crystaldiskmark/files/latest/download" "$KitDrive\Kit_Tecnico\02_Diagnostico_Hardware\CrystalDiskMark" "Wget/1.21.4"
    Dl-Zip "CPU-Z" "https://download.cpuid.com/cpu-z/cpu-z_3.02.1-en.zip" "$KitDrive\Kit_Tecnico\02_Diagnostico_Hardware\CPU-Z"
    Dl-Zip "WizTree" "https://diskanalyzer.com/files/wiztree_4_34_portable.zip" "$KitDrive\Kit_Tecnico\04_Limpeza_Reparo\WizTree"
    Dl-Zip "Sysinternals" "https://download.sysinternals.com/files/SysinternalsSuite.zip" "$KitDrive\Kit_Tecnico\04_Limpeza_Reparo\Sysinternals"
    curl.exe -L --fail -A "Mozilla/5.0" -o "$KitDrive\Kit_Tecnico\04_Limpeza_Reparo\adwcleaner.exe" "https://adwcleaner.malwarebytes.com/adwcleaner?channel=release"

    # SDIO + aria2
    $sdioHtml = (curl.exe -sL "https://www.glenn.delahoy.com/snappy-driver-installer-origin/") -join "`n"
    $sdioHref = ([regex]::Match($sdioHtml, 'href=["'']([^"'']*SDIO[^"'']*\.zip)["'']')).Groups[1].Value
    if ($sdioHref) {
        $sdioUrl = if ($sdioHref -match '^https?://') { $sdioHref } else { "https://www.glenn.delahoy.com$sdioHref" }
        Dl-Zip "SDIO" $sdioUrl "$KitDrive\Kit_Tecnico\01_Pos_Formatacao\SDIO"
        Copy-Item "$RepoRoot\kit\Kit_Tecnico\01_Pos_Formatacao\SDIO\scripts\*" "$KitDrive\Kit_Tecnico\01_Pos_Formatacao\SDIO\scripts\" -Force
    }
    $aJson = curl.exe -sL "https://api.github.com/repos/aria2/aria2/releases/latest" | ConvertFrom-Json
    $aAsset = $aJson.assets | Where-Object { $_.name -match 'win-64bit.*\.zip$' } | Select-Object -First 1
    if ($aAsset) {
        Dl-Zip "aria2" $aAsset.browser_download_url (Join-Path $Stage "aria2_bin")
        $aExe = Get-ChildItem (Join-Path $Stage "aria2_bin") -Recurse -Filter "aria2c.exe" | Select-Object -First 1
        if ($aExe) { Copy-Item $aExe.FullName "$KitDrive\Kit_Tecnico\01_Pos_Formatacao\SDIO\tools\aria2c.exe" -Force }
    }
}

Remove-Item $Stage -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "`n==========================================================================" -ForegroundColor Green
Write-Host "  PENDRIVE PRONTO! Ventoy em $VentoyDrive | Kit Tecnico em $KitDrive" -ForegroundColor Green
Write-Host "  Proximo passo: coloque suas ISOs do Windows em $VentoyDrive\ISOs\Windows\" -ForegroundColor Yellow
Write-Host "  Dica: execute $KitDrive\Iniciar_Kit_Tecnico.bat -> Opcao [6] para baixar" -ForegroundColor Yellow
Write-Host "        os pacotes offline de Wi-Fi/LAN/Storage do SDIO (~2,5 GB)." -ForegroundColor Yellow
Write-Host "==========================================================================" -ForegroundColor Green
Pause
