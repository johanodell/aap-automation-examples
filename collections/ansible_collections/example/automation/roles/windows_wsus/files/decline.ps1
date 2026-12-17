# Decline superseded and unneeded updates (title patterns), then remove their files.
# Without this WSUS downloads every cumulative update since 2021.
[CmdletBinding(SupportsShouldProcess)]
param([string[]]$Patterns)
$Ansible.Changed = $false
$ErrorActionPreference = 'Stop'
$wsus = Get-WsusServer
$regex = ($Patterns | ForEach-Object { "($_)" }) -join '|'
$declined = 0
foreach ($u in $wsus.GetUpdates() | Where-Object { -not $_.IsDeclined -and ($_.IsSuperseded -or ($regex -and $_.Title -match $regex)) }) {
  if ($PSCmdlet.ShouldProcess($u.Title, 'Decline')) { $u.Decline() }
  $declined++
}
if ($declined -and $PSCmdlet.ShouldProcess('WSUS', 'Remove unneeded content')) {
  Invoke-WsusServerCleanup -CleanupUnneededContentFiles -CleanupObsoleteUpdates | Out-Null
}
$Ansible.Changed = $declined -gt 0
"$declined declined"
