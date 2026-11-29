# Runs the on-screen part of the gig video inside one console window.
# Every command it types is really executed; the typing animation is only
# there so viewers can read the command. Started by make_video.ps1, which
# records the window and adds the captions. Not meant to be run by hand.
#
# It waits for $GoFile to appear (the recorder is running), then writes the
# start time of each phase to $MarkerFile so the captions can be timed.

param(
    [Parameter(Mandatory)] [string]$DemoDir,     # ...\crash-clinic\video-demo (on the subst drive)
    [Parameter(Mandatory)] [string]$GoFile,
    [Parameter(Mandatory)] [string]$MarkerFile,
    [Parameter(Mandatory)] [string]$ReadyFile,
    [int]$FontHeight = 18,
    [int[]]$WindowRect = @(60, 60, 1330, 700)
)

. (Join-Path $PSScriptRoot 'Show-ShotPane.ps1') -Title 'crash-clinic demo' -WorkDir $DemoDir -Exe 'cmd.exe' `
    -FontHeight $FontHeight -Rect $WindowRect -LayoutOnly

$raw = $Host.UI.RawUI
$promptText = "PS $DemoDir> "
$markers = [ordered]@{}
function Mark([string]$name) { $markers[$name] = (Get-Date).ToString('o') }

function Type-Command([string]$text) {
    Write-Host $promptText -NoNewline -ForegroundColor Gray
    foreach ($c in $text.ToCharArray()) { Write-Host $c -NoNewline -ForegroundColor Yellow; Start-Sleep -Milliseconds 28 }
    Start-Sleep -Milliseconds 350
    Write-Host ''
}

function Find-Row([string]$pattern, [int]$from = 0) {
    $width = $raw.BufferSize.Width
    for ($row = $from; $row -le $raw.CursorPosition.Y; $row++) {
        $lineRect = New-Object Management.Automation.Host.Rectangle 0, $row, ($width - 1), $row
        $text = -join ($raw.GetBufferContents($lineRect) | ForEach-Object { $_.Character })
        if ($text -match $pattern) { return $row }
    }
    return -1
}

function Show-Row([int]$row) {
    if ($row -lt 0) { return }
    $top = [math]::Max(0, [math]::Min($row - 1, $raw.CursorPosition.Y - $raw.WindowSize.Height + 1))
    $raw.WindowPosition = New-Object Management.Automation.Host.Coordinates 0, $top
}

Set-Location $DemoDir
Clear-Host
Set-Content -Path $ReadyFile -Value 'ready'
while (-not (Test-Path $GoFile)) { Start-Sleep -Milliseconds 100 }
Start-Sleep -Milliseconds 300

# 1. The crash: the buggy build under AddressSanitizer.
Mark 'crash'
Type-Command '.\demo.ps1'
& .\demo.ps1
Start-Sleep -Seconds 2

# 2. Read the report: scroll back to the bad read, then to the free.
Mark 'read'
$errorRow = Find-Row 'ERROR: AddressSanitizer'
Show-Row $errorRow
Start-Sleep -Seconds 5
Show-Row (Find-Row 'freed by thread' $errorRow)
Start-Sleep -Seconds 5

# 3. The fix: look at the three lines involved, change the reference to a copy.
Mark 'fix'
Write-Host ''
Type-Command "Select-String -Path src\report.cpp -Pattern 'largest =|push_back|largest.owner'"
Select-String -Path src\report.cpp -Pattern 'largest =|push_back|largest.owner' | ForEach-Object { Write-Host ("  {0,3}: {1}" -f $_.LineNumber, $_.Line.Trim()) }
Start-Sleep -Seconds 3
Type-Command "(Get-Content -Raw src\report.cpp).Replace('Account& largest', 'Account largest') | Set-Content -NoNewline src\report.cpp"
(Get-Content -Raw src\report.cpp).Replace('Account& largest', 'Account largest') | Set-Content -NoNewline src\report.cpp
# Show the change as a diff against the untouched buggy source.
Type-Command 'fc.exe /n ..\before\src\report.cpp src\report.cpp'
fc.exe /n ..\before\src\report.cpp src\report.cpp | ForEach-Object {
    if ($_ -match 'Account& largest') { Write-Host $_ -ForegroundColor Red }
    elseif ($_ -match 'Account largest') { Write-Host $_ -ForegroundColor Green }
    else { Write-Host $_ }
}
Start-Sleep -Seconds 5

# 4. Rebuild with the same flags and run again.
Mark 'clean'
Type-Command '.\demo.ps1'
& .\demo.ps1
Start-Sleep -Seconds 4
Mark 'end'

$markers | ConvertTo-Json | Set-Content -Path $MarkerFile
# Stay on screen until the recorder has stopped (it deletes $GoFile).
while (Test-Path $GoFile) { Start-Sleep -Milliseconds 100 }
