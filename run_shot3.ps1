# Gallery image 3: before/after run-time chart of the performance case study.
#
#   powershell -ExecutionPolicy Bypass -File run_shot3.ps1              # measure (about 4 min) + chart
#   powershell -ExecutionPolicy Bypass -File run_shot3.ps1 -ChartOnly   # redraw from results\summary.csv
#   add -Open to show the chart afterwards
#
# A full measurement is one more session: add its v0/v3 medians to
# perf-case-study\results\sessions.csv so the headline range stays honest.
#
# Close other heavy programs before measuring. Output:
#   perf-case-study\results\benchmark_chart_1280x769.png   (upload this one)
#   perf-case-study\results\benchmark_chart.png             (2x resolution)

[CmdletBinding()]
param([switch]$ChartOnly, [int]$Runs = 5, [int]$Lines = 1000000, [switch]$Open)

$ErrorActionPreference = 'Stop'
$perf = Join-Path $PSScriptRoot 'perf-case-study'
$python = Join-Path $PSScriptRoot '.venv\Scripts\python.exe'

if (-not (Test-Path $python)) {
    $sysPython = (Get-Command python -ErrorAction SilentlyContinue).Source
    if (-not $sysPython) { $sysPython = "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe" }
    & $sysPython -m venv (Join-Path $PSScriptRoot '.venv')
    & $python -m pip install --quiet --disable-pip-version-check matplotlib==3.9.2
}

if (-not $ChartOnly) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $perf 'scripts\bench.ps1') -Runs $Runs -Lines $Lines
    if ($LASTEXITCODE) { throw 'benchmark failed' }
}
& $python (Join-Path $perf 'scripts\make_chart.py')
if ($LASTEXITCODE) { throw 'chart failed' }
$png = Join-Path $perf 'results\benchmark_chart_1280x769.png'
Copy-Item $png (Join-Path $PSScriptRoot 'gallery\image-3-benchmark-chart-1280x769.png') -Force
Write-Host "Chart: $png (copied to gallery\image-3-benchmark-chart-1280x769.png)"
if ($Open) { Invoke-Item $png }   # opens the default image viewer; close it yourself
