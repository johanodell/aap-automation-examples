# Approve updates for the production ring once they have been approved for the test
# ring for at least $Days days without being declined.
[CmdletBinding(SupportsShouldProcess)]
param([string]$TestRing, [string]$ProdRing, [int]$Days)
$Ansible.Changed = $false
$ErrorActionPreference = 'Stop'
$wsus = Get-WsusServer
$groups = $wsus.GetComputerTargetGroups()
$test = $groups | Where-Object Name -eq $TestRing
$prod = $groups | Where-Object Name -eq $ProdRing
$cutoff = (Get-Date).AddDays(-$Days)
$scope = [Microsoft.UpdateServices.Administration.UpdateScope]::new()
$scope.ApprovedStates = 'LatestRevisionApproved'
$promoted = foreach ($u in $wsus.GetUpdates($scope) | Where-Object { -not $_.IsDeclined }) {
  $a = $u.GetUpdateApprovals($test) | Where-Object Action -eq 'Install'
  if (-not $a -or $a.CreationDate -gt $cutoff) { continue }
  if ($u.GetUpdateApprovals($prod) | Where-Object Action -eq 'Install') { continue }
  if ($PSCmdlet.ShouldProcess($u.Title, "Approve for $ProdRing")) {
    $u.Approve('Install', $prod) | Out-Null
  }
  $Ansible.Changed = $true
  $u.KnowledgebaseArticles | ForEach-Object { "KB$_" }
}
@($promoted | Sort-Object -Unique)
