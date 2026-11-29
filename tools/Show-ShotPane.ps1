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
    [switch]$Native,     # run $Exe from PATH (e.g. wsl) and do not echo a command line
    [int[]]$Rect,        # x, y, width, height of the window (instead of -Side)
    [switch]$LayoutOnly  # only size and place the window (used by video_driver.ps1)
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
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr w, out RECT r);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr w, int attr, out RECT r, int size);
    // Windows 10 windows have invisible resize borders; this places the
    // *visible* frame exactly on the requested rectangle, so two panes meet
    // without a strip of the desktop between them.
    public static void PlaceVisible(IntPtr w, int x, int y, int cx, int cy) {
        MoveWindow(w, x, y, cx, cy, true);
        RECT win, vis;
        if (!GetWindowRect(w, out win)) return;
        if (DwmGetWindowAttribute(w, 9, out vis, Marshal.SizeOf(typeof(RECT))) != 0) return;
        int l = vis.Left - win.Left, t = vis.Top - win.Top, r = win.Right - vis.Right, b = win.Bottom - vis.Bottom;
        MoveWindow(w, x - l, y - t, cx + l + r, cy + t + b, true);
    }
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
$y = $area.Y; $h = $area.Height
if ($Rect) { $x, $y, $w, $h = $Rect }
[ShotConsole]::PlaceVisible([ShotConsole]::GetConsoleWindow(), $x, $y, $w, $h)
Start-Sleep -Milliseconds 300
$fit = $raw.WindowSize
try { $raw.BufferSize = New-Object Management.Automation.Host.Size $fit.Width, 3000 } catch {}
try { $raw.WindowSize = New-Object Management.Automation.Host.Size $fit.Width, ([math]::Min($fit.Height, $raw.MaxWindowSize.Height)) } catch {}
Clear-Host
if ($LayoutOnly) { return }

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
        $lineRect = New-Object Management.Automation.Host.Rectangle 0, $row, ($width - 1), $row
        $text = -join ($raw.GetBufferContents($lineRect) | ForEach-Object { $_.Character })
        if ($text -match 'ERROR: (AddressSanitizer|LeakSanitizer)|runtime error:|WARNING: ThreadSanitizer|HEAP SUMMARY') {
            $raw.WindowPosition = New-Object Management.Automation.Host.Coordinates 0, ([math]::Max(0, $row - 1))
            # Hold the view here: printing the prompt would scroll back to the
            # bottom. Any key releases it (the rest of the report is below).
            $null = $raw.ReadKey('NoEcho,IncludeKeyDown')
            break
        }
    }
}
