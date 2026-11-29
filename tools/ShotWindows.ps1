# Helper for the run_shot*.ps1 scripts. Dot-source it.
#   Open-ShotWindow -Side Left|Right|Full -Title ... -WorkDir ... -Exe ... -Arguments ...
# opens a new console window running Show-ShotPane.ps1, which places itself
# on that part of the primary screen and runs the command.

function Open-ShotWindow {
    param(
        [ValidateSet('Left', 'Right', 'Full')] [string]$Side,
        [string]$Title, [string]$WorkDir, [string]$Exe, [string]$Arguments = '',
        [string]$Banner = '', [string]$CleanMessage = '', [switch]$Native, [int]$FontHeight = 15
    )
    $pane = Join-Path $PSScriptRoot 'Show-ShotPane.ps1'
    $q = { param($s) '"' + ($s -replace '"', '\"') + '"' }
    $argList = @('-NoExit', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (& $q $pane),
                 '-Title', (& $q $Title), '-WorkDir', (& $q $WorkDir), '-Exe', (& $q $Exe),
                 '-Arguments', (& $q $Arguments), '-Side', $Side, '-Banner', (& $q $Banner),
                 '-CleanMessage', (& $q $CleanMessage)) -join ' '
    if ($Native) { $argList += ' -Native' }
    $argList += " -FontHeight $FontHeight"
    Start-Process powershell.exe -ArgumentList $argList -PassThru
}
