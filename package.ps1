# Makes the things to hand out, in dist\:
#
#   oca-setup-<version>.exe      a setup program: double-click to install for the current user
#                                (run it with /Q to install without any dialogs)
#   oca-<version>-windows.zip    the same files, to unpack anywhere and run as they are
#
# The setup program is made with IExpress, which is part of Windows, so nothing has to be
# downloaded. It carries the programs and installer\install.ps1, and runs that script.
#
#   -SkipBuild   use the oca.exe and oca-ui.exe that are already here
param([switch]$SkipBuild)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
Set-Location $root

if (-not $SkipBuild) {
    & (Join-Path $root 'build.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'build.ps1 failed' }
}
foreach ($name in 'oca.exe', 'oca-ui.exe') {
    if (-not (Test-Path (Join-Path $root $name))) { throw "$name is missing; run build.ps1" }
}

$manifest = Get-Content (Join-Path $root 'package.blood') -Raw
if ($manifest -notmatch 'version:\s*"([^"]+)"') { throw 'no version in package.blood' }
$version = $Matches[1]

$dist = Join-Path $root 'dist'
$stage = Join-Path $dist 'stage'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null

$payload = 'oca.exe', 'oca-ui.exe', 'README.md', 'installer\install.ps1', 'installer\uninstall.ps1'
foreach ($name in $payload) { Copy-Item (Join-Path $root $name) $stage -Force }
$names = $payload | ForEach-Object { Split-Path -Leaf $_ }

# --- the setup program
$setup = Join-Path $dist "oca-setup-$version.exe"
if (Test-Path $setup) { Remove-Item $setup -Force }
$run = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File install.ps1'
$strings = @()
$files = @()
for ($i = 0; $i -lt $names.Count; $i++) { $strings += "FILE$i=`"$($names[$i])`""; $files += "%FILE$i%=" }
$sed = @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=1
HideExtractAnimation=1
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=%InstallPrompt%
DisplayLicense=%DisplayLicense%
FinishMessage=%FinishMessage%
TargetName=%TargetName%
FriendlyName=%FriendlyName%
AppLaunched=%AppLaunched%
PostInstallCmd=%PostInstallCmd%
AdminQuietInstCmd=%AdminQuietInstCmd%
UserQuietInstCmd=%UserQuietInstCmd%
SourceFiles=SourceFiles
[Strings]
InstallPrompt=
DisplayLicense=
FinishMessage=
TargetName=$setup
FriendlyName=oca $version setup
AppLaunched=$run
PostInstallCmd=<None>
AdminQuietInstCmd=$run -Quiet
UserQuietInstCmd=$run -Quiet
$($strings -join "`r`n")
[SourceFiles]
SourceFiles0=$stage\
[SourceFiles0]
$($files -join "`r`n")
"@
$sedPath = Join-Path $dist 'setup.sed'
# IExpress reads its instructions as plain text in the system's own encoding, and only
# with Windows line endings.
[System.IO.File]::WriteAllText($sedPath, (($sed -replace "`r`n", "`n") -replace "`n", "`r`n"), [System.Text.Encoding]::Default)
# It does not take a quoted path either, so it is started in the folder and given the bare name.
$made = Start-Process (Join-Path $env:SystemRoot 'System32\iexpress.exe') -ArgumentList '/N', '/Q', 'setup.sed' -WorkingDirectory $dist -Wait -PassThru
if (-not (Test-Path $setup)) { throw "IExpress did not make $setup (exit code $($made.ExitCode))" }
Remove-Item $sedPath -Force

# --- the zip
$zip = Join-Path $dist "oca-$version-windows.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
Remove-Item $stage -Recurse -Force

foreach ($made in $setup, $zip) { '{0}  {1:N0} bytes' -f $made, (Get-Item $made).Length }
