# Fill C: to Pct percent with one file, created with fsutil so it takes no time.
# Writes only when -Remove is true, so check mode reports only.
param([string]$Path, [string[]]$AllPaths, [int]$Pct, [bool]$Remove)
$ErrorActionPreference = 'Stop'
$Ansible.Changed = $false
$d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
$bytes = [long]($d.FreeSpace - $d.Size * (100 - $Pct) / 100)
if ($bytes -gt 0) {
  $Ansible.Changed = $true
  if ($Remove) {
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    if (Test-Path -LiteralPath $Path) {
      Remove-Item -LiteralPath $Path -Force
      $d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
      $bytes = [long]($d.FreeSpace - $d.Size * (100 - $Pct) / 100)
    }
    fsutil file createnew $Path $bytes | Out-Null
    if ($LASTEXITCODE) { throw "fsutil failed with exit code $LASTEXITCODE" }
    # old enough for the cleanup (it removes temp files older than 7 days)
    if ($Path -like '*\Windows\Temp\*') { (Get-Item -LiteralPath $Path).LastWriteTime = (Get-Date).AddDays(-30) }
  }
}
$d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
$Ansible.Result = @{ UsedPct = [math]::Round(100 - 100 * $d.FreeSpace / $d.Size, 1); SizeGB = [math]::Round($d.Size / 1GB, 1) }
