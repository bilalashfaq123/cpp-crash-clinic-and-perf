# Extra shot (Linux tools through WSL): the buggy build on the left, the fixed
# build on the right, under Valgrind (memory leak) or ThreadSanitizer
# (data race + lock-order inversion).
#
#   powershell -ExecutionPolicy Bypass -File run_shot4_linux.ps1 [-Tool valgrind|tsan]
#
# Needs WSL Ubuntu with: sudo apt install -y build-essential cmake ninja-build valgrind

[CmdletBinding()]
param([ValidateSet('valgrind', 'tsan')] [string]$Tool = 'valgrind', [string]$Distro = 'Ubuntu')

$ErrorActionPreference = 'Stop'
$clinic = Join-Path $PSScriptRoot 'crash-clinic'
. (Join-Path $PSScriptRoot 'tools\ShotWindows.ps1')

$probe = & wsl.exe -d $Distro -- bash -c 'command -v valgrind && command -v cmake && command -v ninja' 2>$null
if ($LASTEXITCODE -or -not $probe) {
    throw "WSL '$Distro' with valgrind, cmake and ninja is required: wsl -d $Distro -- sudo apt install -y build-essential cmake ninja-build valgrind"
}

Push-Location $clinic
try {
    Write-Host 'Building the Linux binaries in WSL (first run takes a minute)...'
    & wsl.exe -d $Distro -- bash scripts/shot_linux.sh build all
    if ($LASTEXITCODE) { throw 'Linux build failed' }
} finally { Pop-Location }

$what = @{ valgrind = 'Valgrind memcheck, ledger history (memory leak)'; tsan = 'ThreadSanitizer, ledger transfer (data race, deadlock)' }[$Tool]
$wslArgs = "-d $Distro -- bash scripts/shot_linux.sh $Tool"
$null = Open-ShotWindow -Side Left -Native -Title "BEFORE - $Tool" -WorkDir $clinic -Exe 'wsl.exe' `
    -Arguments "$wslArgs before" -Banner " BEFORE: buggy build, $what "
Start-Sleep -Seconds 2
$null = Open-ShotWindow -Side Right -Native -Title "AFTER - $Tool" -WorkDir $clinic -Exe 'wsl.exe' `
    -Arguments "$wslArgs after" -Banner ' AFTER: fixed build, same tool, same input '
Write-Host 'Two windows are open. Capture the screen, then close them.'
