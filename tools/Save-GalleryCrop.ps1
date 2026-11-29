# Crops a full-screen capture to the 5:3 gallery shape and resizes it.
#
#   .\tools\Save-GalleryCrop.ps1 -In screen.png -Out gallery\image-2.png [-X 0 -Y 0 -Width 1732 -Height 1040]
#
# The default crop (x 0-1732, y 0-1040 of a 1920x1080 screen) drops the
# taskbar and the empty right edge of the two side-by-side windows.
# Output: 1280x769 PNG (Fiverr gallery size).

param(
    [Parameter(Mandatory)] [string]$In,
    [Parameter(Mandatory)] [string]$Out,
    [int]$X = 0, [int]$Y = 0, [int]$Width = 1732, [int]$Height = 1040,
    [int]$OutWidth = 1280, [int]$OutHeight = 769
)

Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile((Resolve-Path $In))
try {
    $bmp = New-Object System.Drawing.Bitmap $OutWidth, $OutHeight
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.DrawImage($src, (New-Object System.Drawing.Rectangle 0, 0, $OutWidth, $OutHeight),
                 (New-Object System.Drawing.Rectangle $X, $Y, $Width, $Height), [System.Drawing.GraphicsUnit]::Pixel)
    $dir = Split-Path -Parent ([IO.Path]::GetFullPath($Out))
    New-Item -ItemType Directory -Force $dir | Out-Null
    $bmp.Save([IO.Path]::GetFullPath($Out), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
} finally { $src.Dispose() }
Write-Host "wrote $Out ($OutWidth x $OutHeight)"
