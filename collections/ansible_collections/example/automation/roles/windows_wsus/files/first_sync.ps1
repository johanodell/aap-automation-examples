# Start the first full sync when WSUS knows no updates yet.
[CmdletBinding(SupportsShouldProcess)]
param()
$Ansible.Changed = $false
$ErrorActionPreference = 'Stop'
$wsus = Get-WsusServer
$sub = $wsus.GetSubscription()
# the category-only sync also sets LastSynchronizationTime, so look for updates
if ($wsus.GetStatus().UpdateCount -gt 0) { return }
if ($sub.GetSynchronizationStatus() -ne 'NotProcessing') { return }
if ($PSCmdlet.ShouldProcess('WSUS', 'Start sync')) { $sub.StartSynchronization() }
$Ansible.Changed = $true
