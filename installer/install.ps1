# Installs oca for the current Windows user. No administrator rights are needed, and nothing
# is set to run in the background.
#
#   -Quiet          no dialogs; problems are printed and the exit code is not 0
#   -NoPath         do not add the folder to the PATH (the 'oca' command then needs its full path)
#   -Desktop        also put a shortcut on the desktop
#   -CloseRunning   with -Quiet: close an installed oca that is open, instead of stopping
#   -Launch         with -Quiet: open the window when done
#   -Target <dir>   where to install; default %LOCALAPPDATA%\Programs\oca
#
# Written for Windows PowerShell 5.1, which every Windows has. Keep this file plain ASCII.
param(
    [string]$Target = (Join-Path $env:LOCALAPPDATA 'Programs\oca'),
    [switch]$Quiet,
    [switch]$NoPath,
    [switch]$Desktop,
    [switch]$CloseRunning,
    [switch]$Launch
)
$ErrorActionPreference = 'Stop'
$AppName = 'oca'
$ShortcutName = 'oca - Sound Blaster G8.lnk'
$UninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\oca'

function Show-Message([string]$text, [string]$buttons = 'OK', [string]$icon = 'Information') {
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show($text, "$AppName setup", $buttons, $icon)
}

function Stop-WithProblem([string]$text, [int]$code = 1) {
    if ($Quiet) { Write-Output "oca setup: $text" } else { [void](Show-Message $text 'OK' 'Error') }
    exit $code
}

# The programs are next to this script (in the setup program) or one folder up (in the
# source tree, after build.ps1).
function Find-Source {
    foreach ($dir in $PSScriptRoot, (Split-Path -Parent $PSScriptRoot)) {
        if ((Test-Path (Join-Path $dir 'oca.exe')) -and (Test-Path (Join-Path $dir 'oca-ui.exe'))) { return $dir }
    }
    $null
}

# Processes running from the folder being installed to. Asked of Windows by path, so it
# works whether this script runs as a 32-bit or a 64-bit program.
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

# Adds a folder to the user's own PATH, leaving every other entry and the value's kind as
# they are. Returns whether it had to be added.
function Add-ToUserPath([string]$dir) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try {
        $current = [string]$key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        foreach ($entry in $current.Split(';')) { if (Same-Folder $entry $dir) { return $false } }
        $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString
        if ($current -ne '') { $kind = $key.GetValueKind('Path') }
        $joined = $dir
        if ($current.Trim(';').Trim() -ne '') { $joined = $current.TrimEnd(';') + ';' + $dir }
        $key.SetValue('Path', $joined, $kind)
        return $true
    } finally { $key.Close() }
}

# Tells running programs (Explorer, so new terminals too) that the environment changed.
function Send-EnvironmentChanged {
    if (-not ('OcaSetup.Native' -as [type])) {
        Add-Type -Namespace OcaSetup -Name Native -MemberDefinition '[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, UIntPtr wParam, string lParam, uint flags, uint timeout, out UIntPtr result);'
    }
    $result = [UIntPtr]::Zero
    [void][OcaSetup.Native]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero, 'Environment', 2, 2000, [ref]$result)
}

function New-Shortcut([string]$path, [string]$exe, [string]$dir) {
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($path)
    $link.TargetPath = $exe
    $link.WorkingDirectory = $dir
    $link.IconLocation = "$exe,0"
    $link.Description = 'Sound Blaster G8 control'
    $link.Save()
}

try {
    $source = Find-Source
    if (-not $source) { Stop-WithProblem 'oca.exe and oca-ui.exe were not found next to this script. Run build.ps1 first.' 2 }
    $version = (Get-Item (Join-Path $source 'oca.exe')).VersionInfo.ProductVersion
    if (-not $version) { $version = '0.0.0' }

    # A function hands a single item back bare, so it goes into a list again to be counted.
    $running = @(Get-InstalledRunning $Target)
    if ($running.Count -gt 0) {
        if ($Quiet -and -not $CloseRunning) { Stop-WithProblem 'oca is open. Close it and run setup again, or pass -CloseRunning.' 3 }
        if (-not $Quiet) {
            $answer = Show-Message "oca is open and has to be closed to be replaced.`n`nClose it and go on?" 'YesNo' 'Question'
            if ($answer -ne 'Yes') { exit 3 }
        }
        foreach ($p in $running) { Stop-Process -Id $p.ProcessId -Force }
        Start-Sleep -Milliseconds 600
    }

    New-Item -ItemType Directory -Force $Target | Out-Null
    $files = @('oca.exe', 'oca-ui.exe')
    foreach ($name in $files) { Copy-Item (Join-Path $source $name) (Join-Path $Target $name) -Force }
    # The uninstaller and the read-me travel with the programs.
    Copy-Item (Join-Path $PSScriptRoot 'uninstall.ps1') (Join-Path $Target 'uninstall.ps1') -Force
    foreach ($dir in $source, (Split-Path -Parent $PSScriptRoot)) {
        $readme = Join-Path $dir 'README.md'
        if (Test-Path $readme) { Copy-Item $readme (Join-Path $Target 'README.md') -Force; break }
    }

    $window = Join-Path $Target 'oca-ui.exe'
    New-Shortcut (Join-Path ([Environment]::GetFolderPath('Programs')) $ShortcutName) $window $Target
    $onDesktop = 0
    if ($Desktop) { New-Shortcut (Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) $ShortcutName) $window $Target; $onDesktop = 1 }

    # Remember whether the PATH entry is ours, so that removing oca only takes back what
    # setup added. An earlier install may already have added it.
    $addedPath = 0
    $earlier = Get-ItemProperty $UninstallKey -ErrorAction SilentlyContinue
    if ($earlier -and $earlier.OcaAddedPath -eq 1) { $addedPath = 1 }
    if ($earlier -and $earlier.OcaDesktopShortcut -eq 1) { $onDesktop = 1 }
    if (-not $NoPath) {
        if (Add-ToUserPath $Target) { $addedPath = 1; Send-EnvironmentChanged }
    }

    $size = 0
    foreach ($f in Get-ChildItem $Target -File) { $size += $f.Length }
    $ps = '"' + (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') + '"'
    $script = '"' + (Join-Path $Target 'uninstall.ps1') + '"'
    New-Item $UninstallKey -Force | Out-Null
    $values = [ordered]@{
        DisplayName          = 'oca (Sound Blaster G8 control)'
        DisplayVersion       = $version
        DisplayIcon          = "$window,0"
        Publisher            = 'oca (open source)'
        InstallLocation      = $Target
        URLInfoAbout         = 'https://github.com/patali/oca'
        UninstallString      = "$ps -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File $script"
        QuietUninstallString = "$ps -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File $script -Quiet"
    }
    foreach ($name in $values.Keys) { Set-ItemProperty $UninstallKey -Name $name -Value $values[$name] }
    foreach ($pair in @(@('NoModify', 1), @('NoRepair', 1), @('EstimatedSize', [int]($size / 1KB)), @('OcaAddedPath', $addedPath), @('OcaDesktopShortcut', $onDesktop))) {
        Set-ItemProperty $UninstallKey -Name $pair[0] -Value $pair[1] -Type DWord
    }

    if ($Quiet) {
        Write-Output "oca $version installed in $Target"
        if ($Launch) { Start-Process $window -WorkingDirectory $Target }
    } else {
        $text = "oca $version is installed.`n`nYou will find it in the Start menu as 'oca - Sound Blaster G8'."
        if (-not $NoPath) { $text += " In a new terminal, 'oca' runs the command line." }
        $text += "`n`nOpen it now?"
        if ((Show-Message $text 'YesNo' 'Information') -eq 'Yes') { Start-Process $window -WorkingDirectory $Target }
    }
    exit 0
} catch {
    Stop-WithProblem "Setup could not finish: $($_.Exception.Message)" 1
}
