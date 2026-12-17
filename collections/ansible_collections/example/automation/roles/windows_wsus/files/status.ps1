# WSUS status for the report. Read-only.
[CmdletBinding(SupportsShouldProcess)]
param([string[]]$Groups)
$Ansible.Changed = $false
$ErrorActionPreference = 'Stop'
$WhatIfPreference = $false
$wsus = Get-WsusServer
$sub = $wsus.GetSubscription()
$content = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Update Services\Server\Setup').ContentDir
[PSCustomObject]@{
  Url        = "http://$((Get-CimInstance Win32_ComputerSystem | ForEach-Object { "$($_.Name).$($_.Domain)" }).ToLower()):8530"
  SyncStatus = "$($sub.GetSynchronizationStatus())"
  LastSync   = if ($sub.LastSynchronizationTime -gt [datetime]'2000-01-01') {
                 $sub.LastSynchronizationTime.ToLocalTime().ToString('yyyy-MM-dd HH:mm') } else { 'never' }
  Updates    = $wsus.GetStatus() | ForEach-Object { "$($_.UpdateCount) known, $($_.ApprovedUpdateCount) approved" }
  ContentGB  = [math]::Round(((Get-ChildItem $content -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1GB), 1)
  Computers  = @(foreach ($g in $Groups) {
                 $grp = $wsus.GetComputerTargetGroups() | Where-Object Name -eq $g
                 "${g}: " + ((@($grp.GetComputerTargets()) | ForEach-Object { $_.FullDomainName.Split('.')[0] }) -join ', ')
               })
}
