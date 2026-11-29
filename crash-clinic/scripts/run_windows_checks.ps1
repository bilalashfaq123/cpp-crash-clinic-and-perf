# Builds the before/ and after/ programs with every Windows tool and saves
# each tool's output to reports\windows\. Run from any folder:
#
#   powershell -ExecutionPolicy Bypass -File crash-clinic\scripts\run_windows_checks.ps1
#
# Tools: MSVC AddressSanitizer, clang-cl AddressSanitizer + UBSan (if LLVM is
# installed), the MSVC CRT debug-heap leak report, and a hang test for the
# deadlock on a plain Release build.

[CmdletBinding()]
param(
    [int]$DeadlockTimeoutSec = 20,
    [switch]$NoBuild
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $root '..\tools\Import-VsDevEnv.ps1')
Set-Location $root

$haveClang = [bool](Get-Command clang-cl.exe -ErrorAction SilentlyContinue)
$presets = @('win-asan', 'win-crt-leaks', 'win-release')
if ($haveClang) { $presets += 'win-clang-asan-ubsan' } else { Write-Warning 'clang-cl not found: skipping the UBSan build.' }

if (-not $NoBuild) {
    foreach ($p in $presets) {
        Write-Host "== build $p" -ForegroundColor Cyan
        cmake --preset $p | Out-Null
        if ($LASTEXITCODE) { throw "configure failed: $p" }
        cmake --build --preset $p
        if ($LASTEXITCODE) { throw "build failed: $p" }
    }
}

# Shorter stack traces: print source paths relative to crash-clinic\.
$env:ASAN_OPTIONS = "strip_path_prefix=`"$root\`""
$env:UBSAN_OPTIONS = 'print_stacktrace=1'

$out = Join-Path $root 'reports\windows'
New-Item -ItemType Directory -Force $out | Out-Null
$clVersion = (cmd /c "cl 2>&1" | Select-Object -First 1).Trim()

function Invoke-Check {
    param([string]$Name, [string]$Preset, [string]$Variant, [string]$Arguments, [string]$Tool, [int]$TimeoutSec = 120)
    $exe = "build\$Preset\$Variant\ledger_$Variant.exe"
    $log = Join-Path $out "$Name.txt"
    @("# tool: $Tool", "# compiler: $clVersion", "# preset: $Preset", "", "> $exe $Arguments") |
        Set-Content -Encoding ascii $log
    $proc = Start-Process cmd.exe -ArgumentList "/c $exe $Arguments >> `"$log`" 2>&1" -NoNewWindow -PassThru
    $null = $proc.Handle  # makes ExitCode available later (PowerShell 5.1)
    if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
        Get-Process "ledger_$Variant" -ErrorAction SilentlyContinue | Stop-Process -Force
        $proc.WaitForExit()
        Add-Content -Encoding ascii $log "`nTIMEOUT: no exit after $TimeoutSec s, process killed (hung)"
        $code = 'timeout'
    } else {
        $code = $proc.ExitCode
        Add-Content -Encoding ascii $log "`nexit code: $code"
    }
    $text = Get-Content -Raw $log
    $finding = @(
        [regex]::Matches($text, 'ERROR: AddressSanitizer: ([\w-]+)') | ForEach-Object { "ASan $($_.Groups[1].Value)" }
        [regex]::Matches($text, 'runtime error: ([^:\r\n]+?)(?: of| cannot|:|\r|\n)') | ForEach-Object { "UBSan $($_.Groups[1].Value)" }
        if ($text -match 'Detected memory leaks') { 'CRT memory leaks' }
        if ($code -eq 'timeout') { 'hang (deadlock)' }
        if ($text -match 'MISMATCH') { 'wrong counters (data race)' }
    ) | Select-Object -Unique
    $result = if ($finding) { $finding -join ', ' } else { 'clean' }
    [pscustomobject]@{ Check = $Name; Tool = $Tool; Exit = $code; Result = $result }
}

$accounts = 'data\accounts.csv'
$transfers = 'data\transfers.csv'
$results = @()
foreach ($v in 'before', 'after') {
    $asan = 'MSVC /fsanitize=address'
    $results += Invoke-Check "asan-import-$v"   'win-asan' $v "import $accounts" $asan
    $results += Invoke-Check "asan-report-$v"   'win-asan' $v "report $accounts" $asan
    $results += Invoke-Check "asan-history-$v"  'win-asan' $v "history $accounts $transfers" $asan
    $results += Invoke-Check "asan-transfer-$v" 'win-asan' $v "transfer $accounts $transfers --threads 4" $asan 30
    if ($haveClang) {
        $ub = 'clang-cl -fsanitize=address,undefined'
        $results += Invoke-Check "clang-ubsan-import-$v" 'win-clang-asan-ubsan' $v "import $accounts" $ub
        $results += Invoke-Check "clang-ubsan-report-$v" 'win-clang-asan-ubsan' $v "report $accounts" $ub
    }
    $results += Invoke-Check "crt-leaks-history-$v" 'win-crt-leaks' $v "history $accounts $transfers" 'MSVC Debug CRT leak report'
    $results += Invoke-Check "hang-transfer-$v" 'win-release' $v "transfer $accounts $transfers --threads 4 --repeat 2000" `
        "Release build, $DeadlockTimeoutSec s timeout" $DeadlockTimeoutSec
}

$table = $results | Format-Table -AutoSize | Out-String
Write-Host $table
$md = @('# Windows check results', '', "Generated $(Get-Date -Format 'yyyy-MM-dd HH:mm') with $clVersion.", '',
        '| Log | Tool | Exit code | Finding |', '|---|---|---|---|')
$md += $results | ForEach-Object { "| [$($_.Check).txt]($($_.Check).txt) | $($_.Tool) | $($_.Exit) | $($_.Result) |" }
$md | Set-Content -Encoding utf8 (Join-Path $out 'SUMMARY.md')
Write-Host "Logs and SUMMARY.md written to $out"
