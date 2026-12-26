@echo off
title Diagnostico Rapido do Sistema
set "OUT=%USERPROFILE%\Desktop\Diagnostico_PC.txt"
echo Gerando relatorio em %OUT% ...

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$out = Join-Path $env:USERPROFILE 'Desktop\Diagnostico_PC.txt';" ^
  "$cs = Get-CimInstance Win32_ComputerSystem;" ^
  "$os = Get-CimInstance Win32_OperatingSystem;" ^
  "$bb = Get-CimInstance Win32_BaseBoard;" ^
  "$bios = Get-CimInstance Win32_BIOS;" ^
  "$cpu = Get-CimInstance Win32_Processor;" ^
  "$ram = Get-CimInstance Win32_PhysicalMemory;" ^
  "$disk = Get-CimInstance Win32_DiskDrive;" ^
  "$gpu = Get-CimInstance Win32_VideoController;" ^
  "$txt = @();" ^
  "$txt += '=== RESUMO DO SISTEMA ===';" ^
  "$txt += ('Host: ' + $cs.Name);" ^
  "$txt += ('Fabricante / Modelo: ' + $cs.Manufacturer + ' / ' + $cs.Model);" ^
  "$txt += ('Sistema: ' + $os.Caption + ' (' + $os.Version + ') - ' + $os.OSArchitecture);" ^
  "$txt += ('RAM Total: ' + [math]::Round($cs.TotalPhysicalMemory / 1GB, 2) + ' GB');" ^
  "$txt += '';" ^
  "$txt += '=== PLACA-MAE E BIOS ===';" ^
  "$txt += ($bb | Select-Object Manufacturer, Product, Version | Format-List | Out-String).Trim();" ^
  "$txt += ($bios | Select-Object SMBIOSBIOSVersion, ReleaseDate | Format-List | Out-String).Trim();" ^
  "$txt += '';" ^
  "$txt += '=== PROCESSADOR ===';" ^
  "$txt += ($cpu | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed | Format-Table -AutoSize | Out-String).Trim();" ^
  "$txt += '';" ^
  "$txt += '=== MEMORIA RAM (MODULOS) ===';" ^
  "$txt += ($ram | Select-Object BankLabel, @{N='GB';E={[math]::Round($_.Capacity/1GB,2)}}, Speed, Manufacturer, PartNumber | Format-Table -AutoSize | Out-String).Trim();" ^
  "$txt += '';" ^
  "$txt += '=== DISCOS E STATUS SMART ===';" ^
  "$txt += ($disk | Select-Object Index, Model, InterfaceType, @{N='GB';E={[math]::Round($_.Size/1GB,2)}}, Status | Format-Table -AutoSize | Out-String).Trim();" ^
  "$txt += '';" ^
  "$txt += '=== PLACA DE VIDEO (GPU) ===';" ^
  "$txt += ($gpu | Select-Object Name, DriverVersion, @{N='VRAM_GB';E={[math]::Round($_.AdapterRAM/1GB,2)}} | Format-Table -AutoSize | Out-String).Trim();" ^
  "$txt | Out-File -FilePath $out -Encoding UTF8"

if exist "%SystemRoot%\System32\powercfg.exe" (
    powercfg /batteryreport /output "%USERPROFILE%\Desktop\Relatorio_Bateria.html" >nul 2>&1
)

echo Concluido! Relatorio salvo na Area de Trabalho: %OUT%
echo (Se for notebook, Relatorio_Bateria.html tambem foi gerado.)
pause
