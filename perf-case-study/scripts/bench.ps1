# Builds logstat (MSVC Release), generates the test log if needed, then runs
# every version several times and writes:
#   results\runs.csv        one row per timed run
#   results\summary.csv     min / median / mean / max per version
#   results\hardware.txt    CPU, RAM, OS and compiler used
#   results\profile_v0.txt .. profile_v2.txt   sampling profiles
#
#   powershell -ExecutionPolicy Bypass -File perf-case-study\scripts\bench.ps1 [-Runs 5] [-Lines 1000000]

[CmdletBinding()]
param(
    [int]$Runs = 5,
    [int]$Lines = 1000000,
    [string[]]$Variants = @('v0', 'v1', 'v2', 'v3'),
    [switch]$NoBuild,
    [switch]$NoProfile,
    [switch]$ProfileOnly   # skip the timed runs, only write results\profile_*.txt
)

$ErrorActionPreference = 'Stop'
$Variants = @($Variants | ForEach-Object { $_ -split ',' })  # "-Variants v2,v3" via -File arrives as one string
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $root '..\tools\Import-VsDevEnv.ps1')
Set-Location $root

$build = 'build\win-release'
if (-not $NoBuild) {
    cmake -S . -B $build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=cl | Out-Null
    if ($LASTEXITCODE) { throw 'configure failed' }
    cmake --build $build
    if ($LASTEXITCODE) { throw 'build failed' }
}
$logstat = Join-Path $root "$build\logstat.exe"
$genLogs = Join-Path $root "$build\gen_logs.exe"

New-Item -ItemType Directory -Force data, results | Out-Null
$log = "data\access_$Lines.log"
if (-not (Test-Path $log)) {
    Write-Host "Generating $log ($Lines lines)..."
    & $genLogs $log $Lines 42
    if ($LASTEXITCODE) { throw 'gen_logs failed' }
}
$logInfo = Get-Item $log

function Invoke-Logstat([string]$variant, [string[]]$extra = @()) {
    $output = & $logstat $log --variant $variant @extra
    if ($LASTEXITCODE) { throw "logstat $variant failed" }
    $last = $output | Where-Object { $_ -match '^variant=' } | Select-Object -Last 1
    if ($last -notmatch 'threads=(\d+) elapsed_ms=([\d.]+) digest=([0-9a-f]+)') { throw "unexpected output: $last" }
    [pscustomobject]@{ Threads = [int]$Matches[1]; Ms = [double]$Matches[2]; Digest = $Matches[3]; Output = $output }
}

if (-not $ProfileOnly) {
    # Hardware and toolchain, recorded next to the numbers.
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $ramGb = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1)
    $os = Get-CimInstance Win32_OperatingSystem
    $clVersion = (cmd /c "cl 2>&1" | Select-Object -First 1).Trim()
    @(
        "cpu: $($cpu.Name.Trim()) ($($cpu.NumberOfCores) cores / $($cpu.NumberOfLogicalProcessors) threads)"
        "ram: $ramGb GB"
        "os: $($os.Caption) $($os.Version)"
        "compiler: $clVersion, Release (/O2), x64"
        "input: $($logInfo.Name), $Lines lines, $([math]::Round($logInfo.Length / 1MB, 1)) MB"
        "method: $Runs timed runs per version after 1 warm-up run (file in OS cache); time = wall clock of the whole analysis incl. reading the file"
        "date: $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
    ) | Set-Content -Encoding utf8 results\hardware.txt
    Get-Content results\hardware.txt

    $rows = @()
    $digests = @{}
    foreach ($v in $Variants) {
        $warm = Invoke-Logstat $v
        $digests[$v] = $warm.Digest
        $warm.Output | Set-Content -Encoding utf8 "results\output_$v.txt"
        for ($i = 1; $i -le $Runs; $i++) {
            $r = Invoke-Logstat $v
            if ($r.Digest -ne $warm.Digest) { throw "$v produced different results between runs" }
            Write-Host ("{0} run {1}: {2,10:N1} ms" -f $v, $i, $r.Ms)
            $rows += [pscustomobject]@{ variant = $v; run = $i; threads = $r.Threads; elapsed_ms = $r.Ms; digest = $r.Digest }
        }
    }
    $rows | Export-Csv -NoTypeInformation -Encoding utf8 results\runs.csv

    $distinct = $digests.Values | Select-Object -Unique
    if (@($distinct).Count -ne 1) { throw "versions disagree: $($digests | Out-String)" }
    Write-Host "All versions produced identical results (digest $distinct)." -ForegroundColor Green

    $baseline = $null
    $summary = foreach ($v in $Variants) {
        $t = @($rows | Where-Object variant -eq $v | ForEach-Object elapsed_ms | Sort-Object)
        $median = if ($t.Count % 2) { $t[($t.Count - 1) / 2] } else { ($t[$t.Count / 2 - 1] + $t[$t.Count / 2]) / 2 }
        if (-not $baseline) { $baseline = $median }
        [pscustomobject]@{
            variant   = $v
            threads   = ($rows | Where-Object variant -eq $v | Select-Object -First 1).threads
            runs      = $t.Count
            min_ms    = [math]::Round($t[0], 1)
            median_ms = [math]::Round($median, 1)
            mean_ms   = [math]::Round(($t | Measure-Object -Average).Average, 1)
            max_ms    = [math]::Round($t[-1], 1)
            speedup   = [math]::Round($baseline / $median, 1)
        }
    }
    $summary | Export-Csv -NoTypeInformation -Encoding utf8 results\summary.csv
    $summary | Format-Table -AutoSize
}

if (-not $NoProfile) {
    foreach ($v in 'v0', 'v1', 'v2') {
        if ($Variants -notcontains $v) { continue }
        Write-Host "Profiling $v..."
        (Invoke-Logstat $v @('--profile')).Output | Set-Content -Encoding utf8 "results\profile_$v.txt"
    }
}
Write-Host 'Done. Make the chart with: ..\.venv\Scripts\python.exe scripts\make_chart.py'
