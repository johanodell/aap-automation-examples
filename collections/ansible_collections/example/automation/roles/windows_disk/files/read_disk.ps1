# Disk layout of a drive, read-only (the rescan only refreshes the view).
param([string]$Drive)
$ErrorActionPreference = 'Stop'
$Ansible.Changed = $false
Update-HostStorageCache
$part = Get-Partition -DriveLetter $Drive
$disk = $part | Get-Disk
$vol  = $part | Get-Volume
$Ansible.Result = @{
  DiskNumber        = $disk.Number
  DiskBytes         = $disk.Size
  PartitionBytes    = $part.Size
  PartitionMaxBytes = ($part | Get-PartitionSupportedSize).SizeMax
  UsedBytes         = $vol.Size - $vol.SizeRemaining
  VolumeBytes       = $vol.Size
}
