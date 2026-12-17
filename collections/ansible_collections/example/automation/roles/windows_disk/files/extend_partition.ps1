# Wait until Windows sees the new disk size, then extend the partition to the end of
# the disk. Extends only when -Remove is true (check mode reports only).
param([string]$Drive, [long]$DiskBytes, [bool]$Remove)
$ErrorActionPreference = 'Stop'
# KubeVirt passes the new size to the running VM within a minute or so
$deadline = (Get-Date).AddMinutes(5)
do {
  Update-HostStorageCache
  $part = Get-Partition -DriveLetter $Drive
  $size = ($part | Get-Disk).Size
  if ($size -ge $DiskBytes) { break }
  Start-Sleep -Seconds 10
} while ((Get-Date) -lt $deadline)
if ($size -lt $DiskBytes) { throw "Windows still sees $([math]::Round($size / 1GB, 1)) GB after 5 minutes" }

$max = ($part | Get-PartitionSupportedSize).SizeMax
$Ansible.Changed = $max - $part.Size -gt 1MB
if ($Ansible.Changed -and $Remove) { Resize-Partition -DriveLetter $Drive -Size $max }
