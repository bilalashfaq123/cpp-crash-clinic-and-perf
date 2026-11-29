# Records the gig video (about 50 s, H.264, silent) from a real run:
#   AddressSanitizer stops the buggy build -> the report is read -> one-line
#   fix -> rebuild and clean run -> the measured benchmark chart.
# Captions sit in their own strip below the picture, so they cover nothing.
#
#   powershell -ExecutionPolicy Bypass -File make_video.ps1 [-Drive V:] [-Out gallery\gig01-demo.mp4 | C:\any\path.mp4]
#
# The folder is mapped to a spare drive letter (subst) for the run, so no
# user name or home path appears on screen; the mapping is removed at the end.
# Only the console window's text area is recorded (no title bar, no mouse
# pointer). Keep other windows away from the top-left of the screen while it
# records. Needs ffmpeg: imageio-ffmpeg in a .venv next to or above this
# folder, or ffmpeg on PATH.

[CmdletBinding()]
param(
    [string]$Drive = 'V:',
    [string]$Out = 'gallery\gig01-demo.mp4',
    [string]$Ffmpeg = ''
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

if (-not $Ffmpeg) {
    foreach ($venv in (Join-Path $root '.venv'), (Join-Path $root '..\.venv')) {
        $bin = Get-ChildItem (Join-Path $venv 'Lib\site-packages\imageio_ffmpeg\binaries') -Filter 'ffmpeg*.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($bin) { $Ffmpeg = $bin.FullName; break }
    }
}
if (-not $Ffmpeg) { $Ffmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue).Source }
if (-not $Ffmpeg) { throw 'ffmpeg not found: pip install imageio-ffmpeg into .venv, or put ffmpeg on PATH' }

if (-not ('VideoWin32' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class VideoWin32 {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
'@
}

function Invoke-Ffmpeg([string[]]$ffArgs) {
    $p = Start-Process $Ffmpeg -ArgumentList $ffArgs -NoNewWindow -Wait -PassThru -RedirectStandardError (Join-Path $work 'ffmpeg.log')
    if ($p.ExitCode) { Get-Content (Join-Path $work 'ffmpeg.log') -Tail 15; throw "ffmpeg failed ($($p.ExitCode))" }
}

$work = Join-Path $env:TEMP "gig01-video-$PID"
New-Item -ItemType Directory -Force $work | Out-Null
if (Test-Path "$Drive\") { throw "$Drive is already in use; pass another letter with -Drive" }
subst $Drive $root
if ($LASTEXITCODE) { throw "subst $Drive failed" }

$driver = $null
try {
    # Fresh demo copy, configured and built from the neutral drive so that
    # even the debug-info source paths are $Drive\...
    $demoDir = "$Drive\crash-clinic\video-demo"
    if (Test-Path "$root\crash-clinic\video-demo") { Remove-Item -Recurse -Force "$root\crash-clinic\video-demo" }
    & powershell -NoProfile -ExecutionPolicy Bypass -File "$Drive\run_video.ps1" -Step setup -NoEditor | Out-Null

    $go = Join-Path $work 'go'; $ready = Join-Path $work 'ready'; $markerFile = Join-Path $work 'markers.json'
    $q = { param($s) '"' + $s + '"' }
    $driverArgs = "-NoProfile -ExecutionPolicy Bypass -File $(& $q "$Drive\tools\video_driver.ps1") -DemoDir $(& $q $demoDir) " +
                  "-GoFile $(& $q $go) -MarkerFile $(& $q $markerFile) -ReadyFile $(& $q $ready)"
    $driver = Start-Process powershell.exe -ArgumentList $driverArgs -WorkingDirectory "$Drive\" -PassThru
    $deadline = (Get-Date).AddSeconds(30)
    while (-not (Test-Path $ready) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 200 }
    if (-not (Test-Path $ready)) { throw 'demo window did not start' }
    $driver.Refresh()
    $hwnd = $driver.MainWindowHandle
    [void][VideoWin32]::SetForegroundWindow($hwnd)

    $rc = New-Object VideoWin32+RECT
    [void][VideoWin32]::GetClientRect($hwnd, [ref]$rc)
    $pt = New-Object VideoWin32+POINT
    [void][VideoWin32]::ClientToScreen($hwnd, [ref]$pt)
    # The whole text area (rows snap to the font size), even dimensions for H.264.
    $capW = $rc.Right - ($rc.Right % 2); $capH = $rc.Bottom - ($rc.Bottom % 2)
    if ($capW -lt 1200 -or $capH -lt 600) { throw "console client area too small: $($rc.Right)x$($rc.Bottom)" }

    # Record the text area only.
    $rawFile = Join-Path $work 'raw.mp4'
    $psi = New-Object Diagnostics.ProcessStartInfo $Ffmpeg
    $psi.Arguments = "-hide_banner -loglevel error -y -f gdigrab -framerate 30 -draw_mouse 0 -offset_x $($pt.X) -offset_y $($pt.Y) " +
                     "-video_size ${capW}x${capH} -i desktop -c:v libx264 -preset veryfast -crf 16 -pix_fmt yuv420p `"$rawFile`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.CreateNoWindow = $true
    $recStart = Get-Date
    $rec = [Diagnostics.Process]::Start($psi)
    Start-Sleep -Milliseconds 1500
    Set-Content -Path $go -Value 'go'

    $deadline = (Get-Date).AddMinutes(3)
    while (-not (Test-Path $markerFile) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 200 }
    $rec.StandardInput.Write('q')
    $rec.WaitForExit()
    Remove-Item $go   # lets the demo window close
    if (-not (Test-Path $markerFile)) { throw 'demo did not finish in 3 minutes' }

    # Caption times from the driver's phase markers.
    $m = Get-Content $markerFile -Raw | ConvertFrom-Json
    # Trim the recording to start just before the first command is typed.
    $trim = [math]::Max(0, [math]::Round(([datetime]$m.crash - $recStart).TotalSeconds - 0.4, 2))
    $at = { param($name) [math]::Round(([datetime]$m.$name - $recStart).TotalSeconds - $trim - 0.3, 2) }
    $tCrash = 0; $tRead = & $at 'read'; $tFix = & $at 'fix'; $tClean = & $at 'clean'
    Invoke-Ffmpeg @('-hide_banner', '-i', $rawFile, '-f', 'null', '-')
    $durLine = Select-String -Path (Join-Path $work 'ffmpeg.log') -Pattern 'Duration: (\d+):(\d+):([\d.]+)' | Select-Object -First 1
    $d = $durLine.Matches[0].Groups
    $tChart = [math]::Round([double]$d[1].Value * 3600 + [double]$d[2].Value * 60 + [double]$d[3].Value - $trim, 2)
    $tAsk = $tChart + 5; $tEnd = $tChart + 10

    # The end card quotes the range over every measured session, not the best one.
    $speedups = Import-Csv (Join-Path $root 'perf-case-study\results\sessions.csv') | ForEach-Object { [double]$_.speedup }
    $range = '{0:N0}x to {1:N0}x' -f ($speedups | Measure-Object -Minimum).Minimum, ($speedups | Measure-Object -Maximum).Maximum

    $captions = @(
        @($tCrash, $tRead,  'AddressSanitizer stops the buggy build: heap-use-after-free (MSVC /fsanitize=address)'),
        @($tRead,  $tFix,   'The report names the bad read (report.cpp:32) and the push_back that freed the memory (line 23)'),
        @($tFix,   $tClean, 'The fix, line 17: keep a copy of the account instead of a reference into the vector'),
        @($tClean, $tChart, 'Rebuilt with the same flags and input: clean run, exit code 0'),
        @($tChart, $tAsk,   "Performance work is measured: same output, $range faster across $($speedups.Count) sessions"),
        @($tAsk,   $tEnd,   'Send your code, the error message, your compiler and your OS')
    )
    $font = 'C\:/Windows/Fonts/segoeui.ttf'
    $draws = for ($i = 0; $i -lt $captions.Count; $i++) {
        $file = Join-Path $work "caption$i.txt"
        [IO.File]::WriteAllText($file, $captions[$i][2])
        $esc = ($file -replace '\\', '/') -replace ':', '\:'
        "drawtext=fontfile='$font':textfile='$esc':fontsize=26:fontcolor=white:x=(w-text_w)/2:y=640+(80-text_h)/2:enable='between(t,$($captions[$i][0]),$($captions[$i][1]))'"
    }
    $chart = Join-Path $root 'perf-case-study\results\benchmark_chart_1280x769.png'
    $graph = "[1:v]scale=-2:640,pad=1280:640:(ow-iw)/2:0:color=0xfcfcfb,setsar=1,fps=30,format=yuv420p[c];" +
             "[0:v]scale=w=1280:h=640:force_original_aspect_ratio=decrease,pad=1280:640:(ow-iw)/2:(oh-ih)/2:color=0x0c0c0c,setsar=1,fps=30,format=yuv420p[a];[a][c]concat=n=2:v=1:a=0[v];" +
             "[v]pad=1280:720:0:0:color=0x161616," + ($draws -join ',') + '[out]'
    $graphFile = Join-Path $work 'graph.txt'
    [IO.File]::WriteAllText($graphFile, $graph)

    $outPath = if ([IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path $root $Out }
    New-Item -ItemType Directory -Force (Split-Path $outPath) | Out-Null
    Invoke-Ffmpeg @('-hide_banner', '-y', '-ss', "$trim", '-i', "`"$rawFile`"", '-loop', '1', '-framerate', '30', '-t', '10', '-i', "`"$chart`"",
                    '-/filter_complex', "`"$graphFile`"", '-map', '[out]', '-an', '-c:v', 'libx264', '-preset', 'slow',
                    '-crf', '20', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', "`"$outPath`"")
    Write-Host ("wrote {0} ({1:N1} s)" -f $Out, $tEnd)
} finally {
    if ($driver -and -not $driver.HasExited) { Stop-Process -Id $driver.Id -ErrorAction SilentlyContinue }
    subst $Drive /D | Out-Null
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
    # The scratch copy was configured from $Drive; remove it so the manual
    # demo (run_video.ps1 -Step setup) starts from a clean tree.
    Start-Sleep -Milliseconds 500
    Remove-Item -Recurse -Force (Join-Path $root 'crash-clinic\video-demo') -ErrorAction SilentlyContinue
}
