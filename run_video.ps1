# Gig video (45-60 s): AddressSanitizer finds the use-after-free, the fix is
# made in the editor, the program runs clean.
#
#   powershell -ExecutionPolicy Bypass -File run_video.ps1 -Step setup    # before recording
#   powershell -ExecutionPolicy Bypass -File run_video.ps1 -Step reset    # put the bug back for a retake
#   powershell -ExecutionPolicy Bypass -File run_video.ps1 -Step autofix  # apply the fix without typing
#
# setup copies before\src into crash-clinic\video-demo (a scratch copy, so
# the real before\ folder is never edited), builds it with MSVC ASan and opens
# VS Code on report.cpp. During the recording, in the VS Code terminal, run:
#
#   .\demo.ps1          # build + run `ledger report` under AddressSanitizer
#
# The on-camera fix: on line 17 of src\report.cpp change
#   const Account& largest = ...   to   const Account largest = ...
# (keep a copy instead of a reference into the vector), save, run .\demo.ps1.

[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidateSet('setup', 'reset', 'autofix')] [string]$Step,
    [switch]$NoEditor   # setup without opening VS Code
)

$ErrorActionPreference = 'Stop'
$clinic = Join-Path $PSScriptRoot 'crash-clinic'
$demo = Join-Path $clinic 'video-demo'

function Copy-BuggySources {
    New-Item -ItemType Directory -Force "$demo\src" | Out-Null
    Copy-Item "$clinic\before\src\*" "$demo\src" -Force
    # Copy-Item keeps the old timestamps; touch the files so Ninja rebuilds.
    Get-ChildItem "$demo\src" | ForEach-Object { $_.LastWriteTime = Get-Date }
}

switch ($Step) {
    'setup' {
        Copy-BuggySources
        @'
cmake_minimum_required(VERSION 3.20)
project(ledger_video_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
include(../cmake/Sanitizers.cmake)
add_executable(ledger src/main.cpp src/ledger.cpp src/legacy_export.cpp src/report.cpp
                      src/history.cpp src/transfer_engine.cpp)
clinic_configure(ledger "demo")
'@ | Set-Content -Encoding ascii "$demo\CMakeLists.txt"

        @'
# Build (incremental) and run `ledger report` under AddressSanitizer.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$plainPath = $env:PATH

# A build tree configured from another path (for example the V: drive that
# make_video.ps1 maps) cannot be reused here: start it again.
$cache = 'build\CMakeCache.txt'
if (Test-Path $cache) {
    $src = (Select-String -Path $cache -Pattern '^CMAKE_HOME_DIRECTORY:INTERNAL=(.*)$').Matches[0].Groups[1].Value
    if (($src -replace '/', '\').TrimEnd('\') -ne $PSScriptRoot.TrimEnd('\')) { Remove-Item -Recurse -Force build }
}

# Only load the MSVC environment (a few seconds) when something must be built.
$upToDate = (Test-Path build\build.ninja) -and ((ninja -C build -n 2>$null) -match 'no work to do')
if (-not $upToDate) {
    . ..\..\tools\Import-VsDevEnv.ps1
    if (-not (Test-Path build\build.ninja)) {
        cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_CXX_COMPILER=cl -DCLINIC_SANITIZER=address | Out-Null
    }
    cmake --build build | ForEach-Object { Write-Host $_ -ForegroundColor DarkGray }
    if ($LASTEXITCODE) { return }
    $env:PATH = $plainPath   # the VS PATH makes ASan print full C++ signatures
}
$env:ASAN_OPTIONS = "strip_path_prefix=`"$PSScriptRoot\`":print_legend=0:malloc_context_size=6:stack_trace_format=`"    #%n %f %L`""
Write-Host '> ledger report ..\data\accounts.csv' -ForegroundColor Yellow
.\build\ledger.exe report ..\data\accounts.csv
if ($LASTEXITCODE -eq 0) { Write-Host "`n exit code 0  AddressSanitizer reported no errors " -ForegroundColor Black -BackgroundColor Green }
else { Write-Host "`n exit code $LASTEXITCODE " -ForegroundColor White -BackgroundColor DarkRed }
'@ | Set-Content -Encoding ascii "$demo\demo.ps1"

        # Build once now so the build output does not appear in the recording.
        $null = cmd /c "powershell -NoProfile -ExecutionPolicy Bypass -File `"$demo\demo.ps1`" >nul 2>&1"
        if ($NoEditor) {
            Write-Host "Ready: $demo (run .\demo.ps1 there)."
        } elseif (Get-Command code -ErrorAction SilentlyContinue) {
            code $demo -g "$demo\src\report.cpp:17"
            Write-Host 'VS Code opened. Open its terminal (Ctrl+`) and run .\demo.ps1 when recording.'
        } else {
            Write-Host "Open $demo in your editor; run .\demo.ps1 in a terminal there."
        }
    }
    'reset' {
        Copy-BuggySources
        Write-Host 'video-demo\src restored to the buggy version.'
    }
    'autofix' {
        $file = "$demo\src\report.cpp"
        $text = [IO.File]::ReadAllText($file)
        $fixed = $text.Replace('const Account& largest = ', 'const Account largest = ')
        if ($fixed -eq $text) { throw 'Pattern not found: run -Step reset first.' }
        [IO.File]::WriteAllText($file, $fixed)
        Write-Host 'Fix applied to video-demo\src\report.cpp (reference -> copy).'
    }
}
