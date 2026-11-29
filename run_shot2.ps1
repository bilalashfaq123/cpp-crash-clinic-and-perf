# Gallery image 2: AddressSanitizer report BEFORE the fix (left) and the
# clean run AFTER the fix (right), in two console windows side by side.
#
#   powershell -ExecutionPolicy Bypass -File run_shot2.ps1 [-Command report|import]
#
# report = heap-use-after-free (default), import = heap-buffer-overflow.
# Builds the win-asan preset first if needed. Then press Win+Shift+S
# (or PrtScn) to capture the whole screen.

[CmdletBinding()]
param([ValidateSet('report', 'import')] [string]$Command = 'report')

$ErrorActionPreference = 'Stop'
$clinic = Join-Path $PSScriptRoot 'crash-clinic'
# The windows below run without the VS developer PATH: with it, ASan loads a
# different dbghelp.dll that prints full C++ signatures (much longer lines).
$plainPath = $env:PATH
. (Join-Path $PSScriptRoot 'tools\Import-VsDevEnv.ps1')
. (Join-Path $PSScriptRoot 'tools\ShotWindows.ps1')

Push-Location $clinic
try {
    if (-not (Test-Path 'build\win-asan\before\ledger_before.exe') -or -not (Test-Path 'build\win-asan\after\ledger_after.exe')) {
        cmake --preset win-asan | Out-Null
        if ($LASTEXITCODE) { throw 'configure failed' }
        cmake --build --preset win-asan
        if ($LASTEXITCODE) { throw 'build failed' }
    }
} finally { Pop-Location }
$env:PATH = $plainPath

# Child windows inherit these. They only shorten the report so it fits the
# window: relative source paths, one short line per stack frame, 6-frame
# allocation/free stacks, no shadow-byte legend. The findings are unchanged.
$env:ASAN_OPTIONS = "strip_path_prefix=`"$clinic\`":print_legend=0:malloc_context_size=6:stack_trace_format=`"    #%n %f %L`""

$bug = @{ report = 'heap-use-after-free'; import = 'heap-buffer-overflow' }[$Command]
$null = Open-ShotWindow -Side Left -Title 'BEFORE - AddressSanitizer' -WorkDir $clinic `
    -Exe 'build\win-asan\before\ledger_before.exe' -Arguments "$Command data\accounts.csv" `
    -Banner " BEFORE: buggy build, MSVC /fsanitize=address ($bug) "
Start-Sleep -Seconds 2
$null = Open-ShotWindow -Side Right -Title 'AFTER - AddressSanitizer' -WorkDir $clinic `
    -Exe 'build\win-asan\after\ledger_after.exe' -Arguments "$Command data\accounts.csv" `
    -Banner ' AFTER: fixed build, same flags, same input ' `
    -CleanMessage 'AddressSanitizer reported no errors'
Write-Host 'Two windows are open. Capture the screen, then close them.'
