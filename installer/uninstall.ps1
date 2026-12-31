# Removes oca from the current Windows user: the programs, the shortcuts, the PATH entry and
# the entry in Windows' list of installed apps. Presets and profiles in %APPDATA%\oca are
# kept unless -RemoveSettings is given.
#
#   -Quiet            no dialogs
#   -RemoveSettings   also delete %APPDATA%\oca (your presets and profiles)
#   -CloseRunning     with -Quiet: close oca if it is open, instead of stopping
#
# Written for Windows PowerShell 5.1. Keep this file plain ASCII.
param(
    # Where oca is installed. Left out, it is what setup recorded.
    [string]$Target,
    [switch]$Quiet,
    [switch]$RemoveSettings,
    [switch]$CloseRunning,
    [switch]$FromCopy
)
$ErrorActionPreference = 'Stop'
$AppName = 'oca'
$ShortcutName = 'oca - Sound Blaster G8.lnk'
$UninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\oca'
# Everything setup puts in the folder. Only these are deleted, never the folder wholesale.
$Installed = 'oca.exe', 'oca-ui.exe', 'README.md', 'uninstall.ps1'

function Show-Message([string]$text, [string]$buttons = 'OK', [string]$icon = 'Information') {
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show($text, "Remove $AppName", $buttons, $icon)
}

function Stop-WithProblem([string]$text, [int]$code = 1) {
    if ($Quiet) { Write-Output "oca uninstall: $text" } else { [void](Show-Message $text 'OK' 'Error') }
    exit $code
}

function Get-InstalledRunning([string]$dir) {
    $prefix = $dir.TrimEnd('\') + '\'
    @(Get-CimInstance Win32_Process -Filter "Name = 'oca.exe' OR Name = 'oca-ui.exe'" |
        Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase) })
}

function Same-Folder([string]$a, [string]$b) {
    $x = [Environment]::ExpandEnvironmentVariables($a).Trim().Trim('"').TrimEnd('\')
    $y = [Environment]::ExpandEnvironmentVariables($b).Trim().Trim('"').TrimEnd('\')
    $x -ne '' -and [string]::Equals($x, $y, [System.StringComparison]::OrdinalIgnoreCase)
}

# Takes a folder out of the user's own PATH, leaving every other entry and the value's kind
# as they are. Returns whether it was there.
function Remove-FromUserPath([string]$dir) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try {
        $current = [string]$key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($current -eq '') { return $false }
        $kept = @(); $found = $false
        foreach ($entry in $current.Split(';')) { if (Same-Folder $entry $dir) { $found = $true } else { $kept += $entry } }
        if (-not $found) { return $false }
        $key.SetValue('Path', ($kept -join ';'), $key.GetValueKind('Path'))
        return $true
    } finally { $key.Close() }
}

function Send-EnvironmentChanged {
    if (-not ('OcaSetup.Native' -as [type])) {
        Add-Type -Namespace OcaSetup -Name Native -MemberDefinition '[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, UIntPtr wParam, string lParam, uint flags, uint timeout, out UIntPtr result);'
    }
    $result = [UIntPtr]::Zero
    [void][OcaSetup.Native]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero, 'Environment', 2, 2000, [ref]$result)
}

try {
    $recorded = Get-ItemProperty $UninstallKey -ErrorAction SilentlyContinue
    if (-not $Target) {
        if ($recorded -and $recorded.InstallLocation) { $Target = $recorded.InstallLocation }
        elseif (Test-Path (Join-Path $PSScriptRoot 'oca-ui.exe')) { $Target = $PSScriptRoot }
        else { Stop-WithProblem 'oca is not installed for this user.' 2 }
    }
    $Target = $Target.TrimEnd('\')
    # Files are only deleted from a folder that is known to be an install of oca.
    $isInstall = (Test-Path (Join-Path $Target 'oca-ui.exe')) -or ($recorded -and $recorded.InstallLocation -and (Same-Folder $recorded.InstallLocation $Target))
    if (-not $isInstall) { Stop-WithProblem "oca is not installed in $Target." 2 }

    # A script cannot delete the folder it is running from, so carry on from a copy.
    if (-not $FromCopy -and (Same-Folder (Split-Path -Parent $PSCommandPath) $Target)) {
        $copy = Join-Path $env:TEMP ("oca-uninstall-" + [Guid]::NewGuid().ToString('N') + '.ps1')
        Copy-Item $PSCommandPath $copy -Force
        $pass = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$copy`"", '-Target', "`"$Target`"", '-FromCopy')
        if ($Quiet) { $pass += '-Quiet' } else { $pass = @('-WindowStyle', 'Hidden') + $pass }
        if ($RemoveSettings) { $pass += '-RemoveSettings' }
        if ($CloseRunning) { $pass += '-CloseRunning' }
        $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $child = Start-Process $powershell -ArgumentList $pass -PassThru -Wait:$Quiet -NoNewWindow:$Quiet
        if ($Quiet) { exit $child.ExitCode }
        exit 0
    }


    if (-not $Quiet) {
        $answer = Show-Message "Remove oca from this PC?`n`nYour presets and profiles in $env:APPDATA\oca are kept." 'YesNo' 'Question'
        if ($answer -ne 'Yes') { exit 3 }
    }

    # A function hands a single item back bare, so it goes into a list again to be counted.
    $running = @(Get-InstalledRunning $Target)
    if ($running.Count -gt 0) {
        if ($Quiet -and -not $CloseRunning) { Stop-WithProblem 'oca is open. Close it and try again, or pass -CloseRunning.' 3 }
        if (-not $Quiet) {
            $answer = Show-Message "oca is open and has to be closed to be removed.`n`nClose it and go on?" 'YesNo' 'Question'
            if ($answer -ne 'Yes') { exit 3 }
        }
        foreach ($p in $running) { Stop-Process -Id $p.ProcessId -Force }
        Start-Sleep -Milliseconds 600
    }

    foreach ($folder in 'Programs', 'DesktopDirectory') {
        $link = Join-Path ([Environment]::GetFolderPath($folder)) $ShortcutName
        if (Test-Path $link) { Remove-Item $link -Force }
    }

    # Only take the PATH entry back if setup was what added it.
    if ($recorded -and $recorded.OcaAddedPath -eq 1) {
        if (Remove-FromUserPath $Target) { Send-EnvironmentChanged }
    }

    foreach ($name in $Installed) {
        $file = Join-Path $Target $name
        if (Test-Path $file) { Remove-Item $file -Force }
    }
    if ((Test-Path $Target) -and @(Get-ChildItem $Target -Force).Count -eq 0) { Remove-Item $Target -Force }

    if (Test-Path $UninstallKey) { Remove-Item $UninstallKey -Recurse -Force }

    $keptSettings = $false
    if ($env:APPDATA) {
        $settings = Join-Path $env:APPDATA 'oca'
        $keptSettings = Test-Path $settings
    }
    if ($RemoveSettings -and $keptSettings) { Remove-Item $settings -Recurse -Force; $keptSettings = $false }

    $text = 'oca has been removed.'
    if ($keptSettings) { $text += " Your presets and profiles are still in $settings." }
    if ($Quiet) { Write-Output $text } else { [void](Show-Message $text) }
    if ($FromCopy) { Remove-Item $PSCommandPath -Force -ErrorAction SilentlyContinue }
    exit 0
} catch {
    Stop-WithProblem "oca could not be removed completely: $($_.Exception.Message)" 1
}
