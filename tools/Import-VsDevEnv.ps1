# Loads the Visual Studio x64 developer environment (cl, link, Windows SDK)
# into the current PowerShell session. Dot-source it:
#
#   . .\tools\Import-VsDevEnv.ps1
#
# Safe to run twice. Also puts LLVM (clang-cl) on PATH when it is installed.
# All work happens inside a script block so no variables leak into the caller.

& {
    if (-not (Get-Command cl.exe -ErrorAction SilentlyContinue)) {
        $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
        if (-not (Test-Path $vswhere)) { throw "vswhere.exe not found: install Visual Studio 2022 Build Tools (C++ workload)." }

        $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        if (-not $vsPath) { throw "No Visual Studio installation with the C++ x64 tools was found." }

        $vcvars = Join-Path $vsPath "VC\Auxiliary\Build\vcvars64.bat"
        foreach ($entry in (cmd /c "`"$vcvars`" >nul 2>&1 && set")) {
            if ($entry -match '^([^=]+)=(.*)$') { Set-Item -Path "Env:$($Matches[1])" -Value $Matches[2] }
        }
        if (-not (Get-Command cl.exe -ErrorAction SilentlyContinue)) { throw "vcvars64.bat ran but cl.exe is still not on PATH." }
    }

    $llvmBin = "$env:ProgramFiles\LLVM\bin"
    if ((Test-Path "$llvmBin\clang-cl.exe") -and ($env:PATH -notlike "*$llvmBin*")) {
        $env:PATH = "$llvmBin;$env:PATH"
    }
}
