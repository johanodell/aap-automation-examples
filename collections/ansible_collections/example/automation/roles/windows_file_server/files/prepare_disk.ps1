# Bring the first uninitialized disk online, partition and format it with the letter.
# Does nothing when the letter exists (and refuses when it is not a fixed disk, e.g.
# a driver CD that took D:).
[CmdletBinding(SupportsShouldProcess)]
param([string]$Letter, [string]$Label)
$ErrorActionPreference = 'Stop'
$Ansible.Changed = $false
$vol = Get-Volume -DriveLetter $Letter -ErrorAction SilentlyContinue
if ($vol) {
  if ($vol.DriveType -ne 'Fixed') { throw "${Letter}: is a $($vol.DriveType) drive, not a data disk" }
  return "${Letter}: already exists"
}
$disk = Get-Disk | Where-Object PartitionStyle -eq 'RAW' | Sort-Object Number | Select-Object -First 1
if (-not $disk) { throw "No uninitialized disk found and ${Letter}: does not exist" }
$Ansible.Changed = $true
if (-not $PSCmdlet.ShouldProcess("disk $($disk.Number)", "Format as ${Letter}:")) { return "Would format disk $($disk.Number) as ${Letter}:" }
# Windows Server keeps new disks offline by default
if ($disk.IsOffline) { Set-Disk -Number $disk.Number -IsOffline $false }
if ($disk.IsReadOnly) { Set-Disk -Number $disk.Number -IsReadOnly $false }
Initialize-Disk -Number $disk.Number -PartitionStyle GPT
New-Partition -DiskNumber $disk.Number -UseMaximumSize -DriveLetter $Letter |
  Format-Volume -FileSystem NTFS -NewFileSystemLabel $Label -Confirm:$false | Out-Null
"Disk $($disk.Number) ($([math]::Round($disk.Size / 1GB)) GB) formatted as ${Letter}:"
