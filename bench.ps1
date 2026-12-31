# Compares what the Creative App and oca cost while they sit idle: memory, and processor time
# over a number of seconds.
#
# Start whichever of the two you want measured first; anything not running is left out.
# The Creative App is three programs (its window and two background services), so they are
# added up. oca has no background part: closing the window leaves nothing running.
#
#   working set          memory in RAM right now (shrinks when a window is minimized)
#   private working set  the part of that no other program shares
#   private bytes        memory the program has asked for, in RAM or not
param([int]$Seconds = 30)

$groups = [ordered]@{
    'Creative App' = 'Creative.App', 'Creative.VADMonitorService', 'CTAudSvc'
    'oca window'   = , 'oca-ui'
}

function Read-Sample {
    $privateSets = @{}
    Get-CimInstance Win32_PerfRawData_PerfProc_Process -Property IDProcess, WorkingSetPrivate |
        ForEach-Object { $privateSets[[int]$_.IDProcess] = [double]$_.WorkingSetPrivate }
    $rows = @()
    foreach ($group in $groups.Keys) {
        foreach ($p in (Get-Process -Name $groups[$group] -ErrorAction SilentlyContinue)) {
            # Processor time of a service is only readable from an elevated prompt.
            $cpu = try { $p.TotalProcessorTime.TotalSeconds } catch { $null }
            $rows += [pscustomobject]@{
                Group = $group; Name = $p.ProcessName; Id = $p.Id
                WorkingSet = $p.WorkingSet64; PrivateSet = $privateSets[$p.Id]
                PrivateBytes = $p.PrivateMemorySize64; Cpu = $cpu; Threads = $p.Threads.Count; Handles = $p.HandleCount
            }
        }
    }
    $rows
}

$before = Read-Sample
if (-not $before) { 'Neither the Creative App nor the oca window is running.'; return }
"Measuring for $Seconds seconds; leave both alone meanwhile."
Start-Sleep -Seconds $Seconds
$after = Read-Sample

$mb = { param($bytes) if ($null -eq $bytes) { '      ?' } else { '{0,7:N1}' -f ($bytes / 1MB) } }
''
'{0,-30} {1,10} {2,10} {3,10} {4,9} {5,8} {6,8}' -f 'program', 'work set', 'priv set', 'priv bytes', 'cpu', 'threads', 'handles'
'{0,-30} {1,10} {2,10} {3,10} {4,9} {5,8} {6,8}' -f '', 'MB', 'MB', 'MB', "s/$($Seconds)s", '', ''
foreach ($group in $groups.Keys) {
    $now = @($after | Where-Object Group -eq $group)
    if (-not $now) { continue }
    $sum = @{ ws = 0.0; ps = 0.0; pb = 0.0; cpu = 0.0; th = 0; h = 0 }; $cpuUnknown = $false
    foreach ($row in $now) {
        $was = $before | Where-Object Id -eq $row.Id
        $cpu = if ($null -ne $row.Cpu -and $was -and $null -ne $was.Cpu) { $row.Cpu - $was.Cpu } else { $null }
        if ($null -eq $cpu) { $cpuUnknown = $true } else { $sum.cpu += $cpu }
        $sum.ws += $row.WorkingSet; $sum.ps += $row.PrivateSet; $sum.pb += $row.PrivateBytes; $sum.th += $row.Threads; $sum.h += $row.Handles
        '{0,-30} {1,10} {2,10} {3,10} {4,9} {5,8} {6,8}' -f "  $($row.Name)", (& $mb $row.WorkingSet), (& $mb $row.PrivateSet), (& $mb $row.PrivateBytes), $(if ($null -eq $cpu) { '?' } else { '{0:N2}' -f $cpu }), $row.Threads, $row.Handles
    }
    '{0,-30} {1,10} {2,10} {3,10} {4,9} {5,8} {6,8}' -f "$group, in all", (& $mb $sum.ws), (& $mb $sum.ps), (& $mb $sum.pb), $('{0:N2}{1}' -f $sum.cpu, $(if ($cpuUnknown) { '+?' } else { '' })), $sum.th, $sum.h
    ''
}
