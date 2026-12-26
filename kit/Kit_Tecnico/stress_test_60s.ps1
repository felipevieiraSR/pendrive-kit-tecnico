# Modulo de Estresse e Benchmark Rapido (~60s: CPU Multi-Core + RAM Bit-Flip + Disco WriteThrough)

Add-Type -TypeDefinition @"
using System;
using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Threading.Tasks;

public static class BenchEngine {
    private static ulong ComputeDeterministicBlock(ulong seed) {
        ulong x = seed ^ 0x9E3779B97F4A7C15UL;
        double acc = 1.0000001;
        for (int i = 1; i <= 4096; i++) {
            x ^= x >> 12;
            x ^= x << 25;
            x ^= x >> 27;
            x *= 0x2545F4914F6CDD1DUL;
            acc = Math.Sqrt(acc * 1.000123 + (i & 7)) + Math.Sin(i * 0.01);
        }
        ulong fbits = (ulong)BitConverter.DoubleToInt64Bits(Math.Round(acc, 6));
        return x ^ fbits;
    }

    public static double[] RunCpuStress(int seconds) {
        int threads = Environment.ProcessorCount;
        ulong expected = ComputeDeterministicBlock(0x12345678ABCDEF01UL);
        long totalBlocks = 0;
        long mathErrors = 0;
        Stopwatch sw = Stopwatch.StartNew();
        long limitMs = (long)seconds * 1000L;

        Parallel.For(0, threads, t => {
            while (sw.ElapsedMilliseconds < limitMs) {
                ulong actual = ComputeDeterministicBlock(0x12345678ABCDEF01UL);
                if (actual != expected) {
                    Interlocked.Increment(ref mathErrors);
                }
                Interlocked.Increment(ref totalBlocks);
            }
        });
        sw.Stop();
        double elapsedSec = Math.Max(0.001, sw.Elapsed.TotalSeconds);
        return new double[] { totalBlocks / elapsedSec, (double)mathErrors, (double)threads };
    }

    public static double[] RunRamTest(int sizeMB, int seconds) {
        int count = (sizeMB * 1024 * 1024) / 8;
        ulong[] buf = new ulong[count];
        ulong[] patterns = new ulong[] { 0x5555555555555555UL, 0xAAAAAAAAAAAAAAAAUL, 0xF0F0F0F00F0F0F0FUL };
        long bitErrors = 0;
        long bytesTransferred = 0;
        int pass = 0;
        Stopwatch sw = Stopwatch.StartNew();
        long limitMs = (long)seconds * 1000L;

        while (sw.ElapsedMilliseconds < limitMs) {
            ulong pat = patterns[pass % patterns.Length];
            for (int i = 0; i < count; i++) {
                buf[i] = pat ^ ((ulong)i * 0x5851F42D4C957F2DUL);
            }
            for (int i = 0; i < count; i++) {
                ulong exp = pat ^ ((ulong)i * 0x5851F42D4C957F2DUL);
                if (buf[i] != exp) {
                    bitErrors++;
                }
            }
            bytesTransferred += (long)count * 8L * 2L;
            pass++;
        }
        sw.Stop();
        double gbs = (bytesTransferred / (1024.0 * 1024.0 * 1024.0)) / Math.Max(0.001, sw.Elapsed.TotalSeconds);
        return new double[] { Math.Round(gbs, 2), (double)bitErrors, (double)pass };
    }

    public static double[] RunDiskBench(string filePath, int sizeMB) {
        int blockSize = 4 * 1024 * 1024;
        int blocks = Math.Max(1, sizeMB / 4);
        byte[] data = new byte[blockSize];
        Random rng = new Random(42);
        rng.NextBytes(data);

        double writeMBs = 0;
        double readMBs = 0;
        try {
            Stopwatch swW = Stopwatch.StartNew();
            using (FileStream fs = new FileStream(filePath, FileMode.Create, FileAccess.Write, FileShare.None, blockSize, FileOptions.WriteThrough | FileOptions.SequentialScan)) {
                for (int i = 0; i < blocks; i++) {
                    data[0] = (byte)i;
                    fs.Write(data, 0, blockSize);
                }
                fs.Flush(true);
            }
            swW.Stop();
            writeMBs = (blocks * 4.0) / Math.Max(0.001, swW.Elapsed.TotalSeconds);

            byte[] rbuf = new byte[blockSize];
            Stopwatch swR = Stopwatch.StartNew();
            using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.None, blockSize, FileOptions.SequentialScan)) {
                int read;
                while ((read = fs.Read(rbuf, 0, blockSize)) > 0) { }
            }
            swR.Stop();
            readMBs = (blocks * 4.0) / Math.Max(0.001, swR.Elapsed.TotalSeconds);
        }
        finally {
            if (File.Exists(filePath)) {
                try { File.Delete(filePath); } catch { }
            }
        }
        return new double[] { Math.Round(writeMBs, 1), Math.Round(readMBs, 1) };
    }
}
"@ -ErrorAction SilentlyContinue

function Invoke-QuickStressBenchmark {
    Write-Host "`n==========================================================================" -ForegroundColor Cyan
    Write-Host "   TESTE RAPIDO DE ESTRESSE E ESTABILIDADE (~60s: CPU + RAM + DISCO C:)   " -ForegroundColor Cyan
    Write-Host "==========================================================================" -ForegroundColor Cyan

    $os = Get-CimInstance Win32_OperatingSystem
    $freeRamMB = [math]::Floor([double]$os.FreePhysicalMemory / 1024)
    $ramTestMB = [math]::Min(512, [math]::Max(128, [math]::Floor($freeRamMB * 0.25)))

    $sysDisk = Get-PhysicalDisk | Where-Object { $_.BusType -ne 'USB' } | Select-Object -First 1
    $relBefore = if ($sysDisk) { $sysDisk | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue } else { $null }
    $errBefore = if ($relBefore -and $null -ne $relBefore.ReadErrorsUncorrected) { $relBefore.ReadErrorsUncorrected } else { 0 }

    # 1. CPU Stress (30s)
    Write-Host "`n[1/3] Estressando CPU em 100% de todos os nucleos por 30 segundos..." -ForegroundColor Yellow
    $cpuRes = [BenchEngine]::RunCpuStress(30)
    $opsPerSec = [math]::Round($cpuRes[0], 0)
    $cpuErrors = [int]$cpuRes[1]
    $threads   = [int]$cpuRes[2]
    $cpuNow    = Get-CimInstance Win32_Processor | Select-Object -First 1
    if ($cpuErrors -eq 0) {
        Write-Host "  -> [APROVADO] CPU 100% Estavel em $threads threads | Taxa: $opsPerSec blocos/s | Clock: $($cpuNow.CurrentClockSpeed) MHz | Erros: 0" -ForegroundColor Green
    } else {
        Write-Host "  -> [REPROVADO] Detectados $cpuErrors ERRO(S) matematicos na CPU sob carga! Verifique temperatura/VRM/overclock!" -ForegroundColor Red
    }

    # 2. RAM Integrity & Speed (15s)
    Write-Host "`n[2/3] Testando integridade de bits e velocidade da RAM ($ramTestMB MB por 15 segundos)..." -ForegroundColor Yellow
    $ramRes = [BenchEngine]::RunRamTest($ramTestMB, 15)
    $ramGBs = $ramRes[0]
    $ramErr = [long]$ramRes[1]
    $passes = [int]$ramRes[2]
    if ($ramErr -eq 0) {
        Write-Host "  -> [APROVADO] Memoria RAM sem bit-flips ($passes passagens completas) | Banda: $ramGBs GB/s | Erros: 0" -ForegroundColor Green
    } else {
        Write-Host "  -> [REPROVADO] Detectados $ramErr ERRO(S) de bits na Memoria RAM! Rode o MemTest86 pelo boot para isolar o pente!" -ForegroundColor Red
    }

    # 3. System Drive Benchmark (WriteThrough 512 MB)
    $freeSysMB = [math]::Floor((Get-PSDrive C).Free / 1MB)
    $diskTestMB = if ($freeSysMB -gt 2048) { 512 } elseif ($freeSysMB -gt 600) { 256 } else { 64 }
    $tmpBenchFile = Join-Path $env:TEMP "kit_disk_bench.tmp"
    Write-Host "`n[3/3] Testando velocidade real sem cache (WriteThrough $diskTestMB MB) no disco C: ..." -ForegroundColor Yellow
    $dskRes = [BenchEngine]::RunDiskBench($tmpBenchFile, $diskTestMB)
    $wMBs = $dskRes[0]
    $rMBs = $dskRes[1]

    $relAfter = if ($sysDisk) { $sysDisk | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue } else { $null }
    $errAfter = if ($relAfter -and $null -ne $relAfter.ReadErrorsUncorrected) { $relAfter.ReadErrorsUncorrected } else { 0 }
    $tempAfter = if ($relAfter -and $relAfter.Temperature) { "$($relAfter.Temperature)C" } else { "N/D" }
    $newDiskErrs = $errAfter - $errBefore

    $mediaType = if ($sysDisk) { $sysDisk.MediaType } else { "Disco" }
    $slowWarn = ($mediaType -eq 'SSD' -and $wMBs -lt 80) -or ($wMBs -lt 25)
    if ($newDiskErrs -gt 0) {
        Write-Host "  -> [REPROVADO] Novos erros fisicos S.M.A.R.T. detectados durante o teste (+$newDiskErrs)! Gravacao: $wMBs MB/s | Leitura: $rMBs MB/s | Temp: $tempAfter" -ForegroundColor Red
    } elseif ($slowWarn) {
        Write-Host "  -> [ALERTA LENTIDAO] [$mediaType] Gravacao: $wMBs MB/s | Leitura: $rMBs MB/s | Temp: $tempAfter (velocidade abaixo do esperado para $mediaType)" -ForegroundColor Yellow
    } else {
        Write-Host "  -> [APROVADO] [$mediaType] Gravacao Real: $wMBs MB/s | Leitura: $rMBs MB/s | Temp Pico: $tempAfter | Novos Erros SMART: 0" -ForegroundColor Green
    }

    # Grava resultado no relatorio da Area de Trabalho
    $outFile = "$env:USERPROFILE\Desktop\Diagnostico_Completo_PC.txt"
    $summary = @(
        "",
        "=== TESTE RAPIDO DE ESTRESSE E VELOCIDADE ($(Get-Date -Format 'HH:mm:ss')) ===",
        "CPU (30s / $threads threads): $opsPerSec blocos/s | Erros Matematicos: $cpuErrors",
        "RAM (15s / $ramTestMB MB / $passes passes): $ramGBs GB/s | Bit-Flips: $ramErr",
        "DISCO C: [$mediaType] ($diskTestMB MB WriteThrough): Gravacao $wMBs MB/s | Leitura $rMBs MB/s | Temp: $tempAfter | Novos Erros SMART: $newDiskErrs"
    )
    $summary | Out-File -FilePath $outFile -Append -Encoding UTF8
    Write-Host "`nResultado anexado em: $outFile" -ForegroundColor Cyan
    Pause
}
