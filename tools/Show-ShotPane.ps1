# Runs one real command in its own console window, laid out for a screenshot:
# the window places itself on the left or right half of the screen, uses a
# compact font, echoes the command in yellow, shows the program's own output
# and exit code, and scrolls so a sanitizer's ERROR line is at the top.
# Started by tools\ShotWindows.ps1 (run_shot2.ps1); not meant to be run by hand.

param(
    [Parameter(Mandatory)] [string]$Title,
    [Parameter(Mandatory)] [string]$WorkDir,
    [Parameter(Mandatory)] [string]$Exe,
    [string]$Arguments = '',
    [ValidateSet('Left', 'Right', 'Full')] [string]$Side = 'Full',
    [string]$Banner = '',
    [string]$CleanMessage = '',
    [string]$PromptText = 'PS crash-clinic> ',
    [int]$FontHeight = 15,
    [switch]$Native   # run $Exe from PATH (e.g. wsl) and do not echo a command line
)

Add-Type -AssemblyName System.Windows.Forms
if (-not ('ShotConsole' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class ShotConsole {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct FontInfoEx {
        public uint cbSize; public uint nFont; public short X; public short Y;
        public int FontFamily; public int FontWeight;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string FaceName;
    }
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern bool SetCurrentConsoleFontEx(IntPtr h, bool max, ref FontInfoEx f);
    [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr w, int x, int y, int cx, int cy, bool r);
    public static void SetFont(string face, short height) {
        var f = new FontInfoEx();
        f.cbSize = (uint)Marshal.SizeOf(f); f.Y = height; f.FontFamily = 54; f.FontWeight = 400; f.FaceName = face;
        SetCurrentConsoleFontEx(GetStdHandle(-11), false, ref f);
    }
}
'@
}

$raw = $Host.UI.RawUI
$raw.WindowTitle = $Title
$raw.BackgroundColor = 'Black'
$raw.ForegroundColor = 'Gray'

# Layout: font first, a wide buffer so the window can grow, then the move,
# then shrink the buffer to the window width (no horizontal scroll bar).
[ShotConsole]::SetFont('Consolas', $FontHeight)
try { $raw.BufferSize = New-Object Management.Automation.Host.Size 400, 3000 } catch {}
$area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$half = [int]($area.Width / 2)
switch ($Side) {
    'Left'  { $x = $area.X;         $w = $half }
    'Right' { $x = $area.X + $half; $w = $area.Width - $half }
    'Full'  { $x = $area.X;         $w = $area.Width }
}
[void][ShotConsole]::MoveWindow([ShotConsole]::GetConsoleWindow(), $x, $area.Y, $w, $area.Height, $true)
Start-Sleep -Milliseconds 300
$fit = $raw.WindowSize
try { $raw.BufferSize = New-Object Management.Automation.Host.Size $fit.Width, 3000 } catch {}
try { $raw.WindowSize = New-Object Management.Automation.Host.Size $fit.Width, ([math]::Min($fit.Height, $raw.MaxWindowSize.Height)) } catch {}
Clear-Host

Set-Location $WorkDir
$promptValue = $PromptText
function global:prompt { $script:promptValue }

if ($Banner) { Write-Host $Banner -ForegroundColor White -BackgroundColor DarkBlue; Write-Host '' }
$argv = if ($Arguments) { $Arguments -split ' ' } else { @() }
if ($Native) {
    & $Exe @argv   # the script it runs prints its own command line
} else {
    Write-Host $PromptText -NoNewline -ForegroundColor Gray
    Write-Host ".\$Exe $Arguments" -ForegroundColor Yellow
    & ".\$Exe" @argv
}
$code = $LASTEXITCODE

Write-Host ''
if ($code -eq 0) {
    Write-Host " exit code 0 " -ForegroundColor Black -BackgroundColor Green -NoNewline
    if ($CleanMessage) { Write-Host "  $CleanMessage" -ForegroundColor Green } else { Write-Host '' }
} else {
    Write-Host " exit code $code " -ForegroundColor White -BackgroundColor DarkRed
}

# If the output is taller than the window, put the sanitizer's ERROR line
# (the line that names the bug) at the top of the window.
$last = $raw.CursorPosition.Y
if ($last -ge $raw.WindowSize.Height) {
    $width = $raw.BufferSize.Width
    for ($row = 0; $row -le $last; $row++) {
        $rect = New-Object Management.Automation.Host.Rectangle 0, $row, ($width - 1), $row
        $text = -join ($raw.GetBufferContents($rect) | ForEach-Object { $_.Character })
        if ($text -match 'ERROR: (AddressSanitizer|LeakSanitizer)|runtime error:|WARNING: ThreadSanitizer|HEAP SUMMARY') {
            $raw.WindowPosition = New-Object Management.Automation.Host.Coordinates 0, ([math]::Max(0, $row - 1))
            break
        }
    }
}
