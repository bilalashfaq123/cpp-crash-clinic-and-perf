# Runs `ledger transfer` many times on the plain Release build and counts
# how often it hangs (deadlock) or reports wrong counters (data race).
# Intermittent bugs need many runs to show up; the fixed build must pass all.
#
#   powershell -ExecutionPolicy Bypass -File crash-clinic\scripts\flaky_transfer.ps1 [-Runs 50]
#   (build first: run_windows_checks.ps1, or cmake --preset win-release && cmake --build --preset win-release)

[CmdletBinding()]
param([int]$Runs = 50, [int]$TimeoutSec = 5)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
$tmp = Join-Path $env:TEMP "ledger_flaky_$PID.txt"
$lines = @("# $Runs runs per build of: ledger transfer data\accounts.csv data\transfers.csv --threads 4",
           "# Release build (no sanitizer), $TimeoutSec s timeout per run, $(Get-Date -Format 'yyyy-MM-dd HH:mm')", "")

foreach ($v in 'before', 'after') {
    $exe = "build\win-release\$v\ledger_$v.exe"
    if (-not (Test-Path $exe)) { throw "$exe not found: build the win-release preset first" }
    $ok = 0; $hung = 0; $wrong = 0
    for ($i = 1; $i -le $Runs; $i++) {
        $p = Start-Process $exe -ArgumentList 'transfer data\accounts.csv data\transfers.csv --threads 4' `
            -NoNewWindow -PassThru -RedirectStandardOutput $tmp
        if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $p.WaitForExit(); $hung++ }
        elseif ((Get-Content $tmp) -match 'MISMATCH') { $wrong++ }
        else { $ok++ }
        Write-Progress -Activity "ledger_$v transfer" -Status "run $i of $Runs" -PercentComplete (100 * $i / $Runs)
    }
    Write-Progress -Activity "ledger_$v transfer" -Completed
    $lines += "ledger_{0,-7} ok {1,3}   hung (deadlock) {2,3}   wrong counters (data race) {3,3}" -f $v, $ok, $hung, $wrong
}
Remove-Item $tmp -ErrorAction SilentlyContinue

New-Item -ItemType Directory -Force reports\windows | Out-Null
$lines | Set-Content -Encoding ascii reports\windows\flaky-transfer.txt
$lines | ForEach-Object { Write-Host $_ }
