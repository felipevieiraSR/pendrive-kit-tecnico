# Redireciona / Instala Apps 100% Offline usando o cache local de Instaladores_Offline
$ErrorActionPreference = 'Continue'
$Host.UI.RawUI.WindowTitle = "Kit Pos-Formatacao - Instalador 100% Offline"

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit 0
}

$AppsDir = Join-Path (Split-Path -Parent $PSCommandPath) "Instaladores_Offline"
Write-Host "=== Instalador 100% Offline de Programas Essenciais ===" -ForegroundColor Cyan

$catalog = @(
    @{ Name = "Visual C++ 2015-2022 (x64)"; File = "vc_redist.x64.exe"; Args = "/install /quiet /norestart"; Msi = $false },
    @{ Name = "Visual C++ 2015-2022 (x86)"; File = "vc_redist.x86.exe"; Args = "/install /quiet /norestart"; Msi = $false },
    @{ Name = ".NET 8 Desktop Runtime (x64)"; File = "dotnet8-desktop-x64.exe"; Args = "/install /quiet /norestart"; Msi = $false },
    @{ Name = "7-Zip (x64)"; File = "7zip-x64.exe"; Args = "/S"; Msi = $false },
    @{ Name = "SumatraPDF"; File = "SumatraPDF-64.exe"; Args = "-s -all-users"; Msi = $false },
    @{ Name = "VLC Media Player"; File = "vlc-win64.exe"; Args = "/L=1046 /S"; Msi = $false },
    @{ Name = "Google Chrome"; File = "Chrome64.msi"; Args = "/qn /norestart"; Msi = $true }
)

$conf = Read-Host "Instalar todos os 7 pacotes offline do pendrive agora? (S/N)"
if ($conf -notmatch '^[SsYy]') { exit 0 }

foreach ($app in $catalog) {
    $pkg = Join-Path $AppsDir $app.File
    if (-not (Test-Path $pkg)) {
        Write-Host "[ERRO] Arquivo ausente: $pkg" -ForegroundColor Red
        continue
    }
    Write-Host "[INSTALANDO] $($app.Name)..." -ForegroundColor Cyan
    $p = if ($app.Msi) {
        Start-Process "msiexec.exe" -ArgumentList "/i `"$pkg`" $($app.Args)" -Wait -PassThru
    } else {
        Start-Process $pkg -ArgumentList $app.Args -Wait -PassThru
    }
    if ($p.ExitCode -eq 0 -or $p.ExitCode -eq 3010) {
        Write-Host "  -> [OK] $($app.Name)" -ForegroundColor Green
    } else {
        Write-Host "  -> [AVISO] Codigo $($p.ExitCode)" -ForegroundColor Yellow
    }
}
Write-Host "`nConcluido!" -ForegroundColor Green
Pause
