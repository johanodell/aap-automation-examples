# Server snapshot: load, disks, services, event log, restarts, recent changes. Read-only.
[CmdletBinding()]
param([int]$Hours, [string[]]$IgnoreServices)
$ErrorActionPreference = 'Stop'
$Ansible.Changed = $false
$since = (Get-Date).AddHours(-$Hours)
function Short([string]$Text) { $t = ("$Text" -split "`r?`n")[0].Trim(); $t.Substring(0, [math]::Min(160, $t.Length)) }
$os = Get-CimInstance Win32_OperatingSystem
$cs = Get-CimInstance Win32_ComputerSystem
$r = [ordered]@{}
$r.fqdn = if ($cs.PartOfDomain) { "$($env:COMPUTERNAME).$($cs.Domain)".ToLower() } else { $env:COMPUTERNAME.ToLower() }
$r.domain = if ($cs.PartOfDomain) { $cs.Domain } else { '' }
$r.os = $os.Caption
$r.last_boot = $os.LastBootUpTime.ToString('yyyy-MM-dd HH:mm')
$r.uptime_hours = [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalHours, 1)
$r.memory_used_pct = [int](100 - 100 * $os.FreePhysicalMemory / $os.TotalVisibleMemorySize)
$r.cpu_pct = [int](Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average
$r.disks = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object Size | ForEach-Object {
  [ordered]@{ drive = $_.DeviceID; used_pct = [int](100 - 100 * $_.FreeSpace / $_.Size); free_gb = [math]::Round($_.FreeSpace / 1GB, 1) } })
$r.top_memory = @(Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 5 |
  ForEach-Object { "$($_.ProcessName) $([int]($_.WorkingSet64 / 1MB)) MB" })
$r.pending_reboot = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
                    (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')

# automatic services that are not running - except trigger-started ones and
# delayed ones that ended normally (they stop by design)
$r.stopped_services = @(Get-CimInstance Win32_Service -Filter "StartMode='Auto' AND State<>'Running'" | Where-Object {
    $_.Name -notin $IgnoreServices -and
    -not (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\$($_.Name)\TriggerInfo") -and
    -not ($_.DelayedAutoStart -and $_.ExitCode -eq 0) } |
  ForEach-Object { [ordered]@{ name = $_.Name; display = $_.DisplayName; state = $_.State } })

# errors in the window, grouped by source + event id, most frequent first
$filter = @{ LogName = 'System', 'Application'; Level = 1, 2; StartTime = $since }
$events = @(Get-WinEvent -FilterHashtable $filter -MaxEvents 1000 -ErrorAction SilentlyContinue)
$r.error_count = $events.Count
$r.errors = @($events | Group-Object LogName, ProviderName, Id | Sort-Object Count -Descending | Select-Object -First 8 | ForEach-Object {
  $e = $_.Group[0]
  [ordered]@{ log = $e.LogName; source = $e.ProviderName; id = $e.Id; count = $_.Count
              last = $e.TimeCreated.ToString('yyyy-MM-dd HH:mm'); text = Short $e.Message } })

# restarts in the window: 1074 = who/what restarted, 6008 = unexpected shutdown
$filter = @{ LogName = 'System'; Id = 1074, 6008; StartTime = $since }
$r.restarts = @(Get-WinEvent -FilterHashtable $filter -MaxEvents 5 -ErrorAction SilentlyContinue |
  ForEach-Object { [ordered]@{ time = $_.TimeCreated.ToString('yyyy-MM-dd HH:mm'); id = $_.Id; text = Short $_.Message } })

# what changed in the last 7 days
$week = (Get-Date).AddDays(-7)
$r.patches = @(Get-HotFix | Where-Object { $_.InstalledOn -and $_.InstalledOn -ge $week } |
  ForEach-Object { "$($_.HotFixID) $($_.InstalledOn.ToString('yyyy-MM-dd'))" })
$r.software = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                                 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
  Where-Object { $_.DisplayName -and $_.InstallDate -match '^\d{8}$' -and [datetime]::ParseExact($_.InstallDate, 'yyyyMMdd', $null) -ge $week.Date } |
  ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion) ($($_.InstallDate))" } | Sort-Object -Unique)
$r.iis_installed = [bool](Get-Service W3SVC -ErrorAction SilentlyContinue)
$r
