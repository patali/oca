# Builds oca.exe (the command line) and oca-ui.exe (the window).
#
# Both are the same program. oca-ui.exe is a copy marked as a Windows application, so starting
# it from the Start menu or a shortcut opens the window without a console behind it.
#
# The window is drawn with Blood's UI library, which compiles a little C. Blood only accepts
# compiler headers from places it trusts, and learns about a Visual Studio installed outside
# the default folder from the developer environment variables, so those are set here first.
param(
    # Folder holding blood.exe. Empty: use the one on PATH.
    [string]$Blood = '',
    # Folder holding clang. Empty: use the one on PATH.
    [string]$Llvm = '',
    # vcvars64.bat of the Visual Studio Build Tools. Empty: look in the usual places.
    [string]$VcVars = '',
    [switch]$SkipTests
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

foreach ($dir in @($Blood, $Llvm)) {
    if ($dir) { $env:Path = "$dir;$env:Path" }
}
if (-not (Get-Command blood -ErrorAction SilentlyContinue)) {
    foreach ($dir in 'D:\Tools\Blood\bin', 'D:\Tools\LLVM\bin') {
        if (Test-Path $dir) { $env:Path = "$dir;$env:Path" }
    }
}
if (-not (Get-Command blood -ErrorAction SilentlyContinue)) {
    throw 'blood.exe was not found. Pass -Blood <folder>, or put it on PATH.'
}

if (-not $VcVars) {
    $candidates = @(
        'D:\Tools\VSBuildTools\VC\Auxiliary\Build\vcvars64.bat',
        "${env:ProgramFiles(x86)}\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat",
        "$env:ProgramFiles\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat"
    )
    $VcVars = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if ($VcVars -and (Test-Path $VcVars)) {
    $wanted = 'VCINSTALLDIR', 'VCToolsInstallDir', 'WindowsSdkDir', 'WindowsSDKVersion',
              'UniversalCRTSdkDir', 'UCRTVersion', 'INCLUDE', 'LIB', 'LIBPATH'
    foreach ($line in (cmd /c "`"$VcVars`" >nul 2>&1 && set")) {
        $name, $value = $line -split '=', 2
        if ($wanted -contains $name) { Set-Item -Path "Env:$name" -Value $value }
    }
} else {
    Write-Warning 'vcvars64.bat was not found; the build may refuse the compiler headers. Pass -VcVars <path>.'
}

function Invoke-Blood {
    param([string[]]$Arguments)
    & blood @Arguments
    if ($LASTEXITCODE -ne 0) { throw "blood $($Arguments -join ' ') failed" }
}

Invoke-Blood check
if (-not $SkipTests) { Invoke-Blood test }
Invoke-Blood build, oca.main, -o, oca.exe

# The copy for the window: the same bytes with the "subsystem" field of the program header
# changed from console (3) to Windows application (2).
Copy-Item oca.exe oca-ui.exe -Force
$bytes = [IO.File]::ReadAllBytes("$PSScriptRoot\oca-ui.exe")
$header = [BitConverter]::ToInt32($bytes, 0x3C)
if ([Text.Encoding]::ASCII.GetString($bytes, $header, 2) -ne 'PE') { throw 'oca.exe is not a Windows program file' }
$subsystem = $header + 24 + 68
if ([BitConverter]::ToUInt16($bytes, $subsystem) -ne 3) { throw 'oca.exe is not a console program; not changing it' }
$bytes[$subsystem] = 2
[IO.File]::WriteAllBytes("$PSScriptRoot\oca-ui.exe", $bytes)

Get-Item oca.exe, oca-ui.exe | ForEach-Object { '{0}  {1:N0} bytes' -f $_.Name, $_.Length }
