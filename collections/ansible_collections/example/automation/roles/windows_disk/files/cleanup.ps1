# Disk cleanup, run by ansible.windows.win_powershell (role windows_disk, cleanup).
# Removes only when -Remove is true, so check mode reports what would go.
param([string]$Drive, [int]$Days, [int]$IisLogDays, [bool]$Remove)
$ErrorActionPreference = 'Stop'

function Get-Space([string]$Drive) {
  $d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$Drive'"
  if (-not $d) { throw "Drive $Drive not found" }
  if ($d.DriveType -ne 3) { throw "Drive $Drive is not a fixed disk (DriveType $($d.DriveType)) - nothing to clean" }
  [pscustomobject]@{
    FreeGB      = [math]::Round($d.FreeSpace / 1GB, 2)
    SizeGB      = [math]::Round($d.Size / 1GB, 2)
    FreePercent = [math]::Round(100 * $d.FreeSpace / $d.Size, 1)
  }
}

$before = Get-Space $Drive
$cutoff = (Get-Date).AddDays(-$Days)
$targets = @(
  @{ Name = 'Windows temp';           Paths = @("$env:windir\Temp");                                 Cutoff = $cutoff }
  @{ Name = 'User temp';              Cutoff = $cutoff
     Paths = @(Get-ChildItem "$env:SystemDrive\Users\*\AppData\Local\Temp" -Directory -Force -ErrorAction SilentlyContinue |
               ForEach-Object FullName) }
  @{ Name = 'Windows Update cache';   Paths = @("$env:windir\SoftwareDistribution\Download");          Cutoff = $cutoff }
  @{ Name = 'Error reports';          Cutoff = $cutoff
     Paths = @("$env:ProgramData\Microsoft\Windows\WER\ReportArchive", "$env:ProgramData\Microsoft\Windows\WER\ReportQueue") }
  @{ Name = 'IIS logs';               Paths = @("$env:SystemDrive\inetpub\logs\LogFiles");             Cutoff = (Get-Date).AddDays(-$IisLogDays) }
)

$report = foreach ($t in $targets) {
  # only folders on the drive being cleaned
  $paths = @($t.Paths | Where-Object { $_ -and $_.StartsWith($Drive, 'OrdinalIgnoreCase') -and (Test-Path -LiteralPath $_) })
  $files = @(foreach ($p in $paths) {
    Get-ChildItem -LiteralPath $p -Recurse -File -Force -ErrorAction SilentlyContinue |
      Where-Object LastWriteTime -lt $t.Cutoff
  })
  $removed = 0
  if ($Remove) {
    foreach ($f in $files) {
      # files in use stay; they are not counted as removed
      try { Remove-Item -LiteralPath $f.FullName -Force; $removed++ } catch { }
    }
  }
  [pscustomobject]@{
    Name    = $t.Name
    Files   = $files.Count
    Removed = $removed
    MB      = [math]::Round(($files | Measure-Object Length -Sum).Sum / 1MB, 1)
  }
}

# recycle bin of this drive
# (each user's bin folder always holds a desktop.ini - that is not content)
$bin = @(Get-ChildItem -LiteralPath "$Drive\`$Recycle.Bin" -Recurse -File -Force -ErrorAction SilentlyContinue |
         Where-Object Name -ne 'desktop.ini')
if ($Remove -and $bin.Count) { Clear-RecycleBin -DriveLetter $Drive.Substring(0, 1) -Force -ErrorAction SilentlyContinue }
$report = @($report) + [pscustomobject]@{
  Name    = 'Recycle bin'
  Files   = $bin.Count
  Removed = if ($Remove) { $bin.Count } else { 0 }
  MB      = [math]::Round(($bin | Measure-Object Length -Sum).Sum / 1MB, 1)
}

# check mode: changed = something would be removed; files in use are not a change
$Ansible.Changed = if ($Remove) { [bool]($report | Where-Object Removed -gt 0) }
                   else { [bool]($report | Where-Object Files -gt 0) }
$Ansible.Result = @{
  Drive  = $Drive
  Before = $before
  After  = Get-Space $Drive
  Items  = $report
}
