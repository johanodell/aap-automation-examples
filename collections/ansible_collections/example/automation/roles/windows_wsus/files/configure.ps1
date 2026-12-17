# WSUS configuration: Microsoft Update as source, languages, client-side targeting,
# products and classifications, a nightly sync, the ring groups and approval rules.
[CmdletBinding(SupportsShouldProcess)]
param([string[]]$Products, [string[]]$Classifications, [string[]]$Languages,
      [string[]]$Groups, [string]$TestRing, [string]$ProdRing, [string]$DefinitionId)
$Ansible.Changed = $false
$ErrorActionPreference = 'Stop'
$changes = @()
$wsus = Get-WsusServer
$cfg = $wsus.GetConfiguration()

# Microsoft Update as source, only our languages, groups chosen by the servers (GPO/registry)
$want = @{ SyncFromMicrosoftUpdate = $true; AllUpdateLanguagesEnabled = $false
           TargetingMode = 'Client'; DownloadExpressPackages = $false }
foreach ($k in $want.Keys) { if ("$($cfg.$k)" -ne "$($want[$k])") { $cfg.$k = $want[$k]; $changes += $k } }
if (Compare-Object @($cfg.GetEnabledUpdateLanguages()) $Languages) { $cfg.SetEnabledUpdateLanguages($Languages); $changes += 'Languages' }
if ($changes -and $PSCmdlet.ShouldProcess('WSUS', 'Save configuration')) { $cfg.Save() }

# Product list is empty until the first category sync
if (-not (Get-WsusProduct | Where-Object { $_.Product.Title -in $Products })) {
  if (-not $PSCmdlet.ShouldProcess('WSUS', 'Category sync')) { return }
  $sub = $wsus.GetSubscription()
  $sub.StartSynchronizationForCategoryOnly()
  while ($sub.GetSynchronizationStatus() -ne 'NotProcessing') { Start-Sleep 10 }
  $changes += 'Category sync'
}

# Products and classifications, set through the subscription (compare as sorted text:
# Compare-Object cannot take an empty list, which is the state on a fresh install)
$sub = $wsus.GetSubscription()
$key = { param($list) (@($list) | Sort-Object) -join '|' }
$prodColl = [Microsoft.UpdateServices.Administration.UpdateCategoryCollection]::new()
# Get-WsusProduct: GetUpdateCategories() can come back empty over a remote session
$found = @(Get-WsusProduct | Where-Object { $_.Product.Title -in $Products } | ForEach-Object { $_.Product })
$found | ForEach-Object { $prodColl.Add($_) | Out-Null }
$clsColl = [Microsoft.UpdateServices.Administration.UpdateClassificationCollection]::new()
$wsus.GetUpdateClassifications() | Where-Object { "$($_.Id)" -in $Classifications } | ForEach-Object { $clsColl.Add($_) | Out-Null }
$foundTitles = @($found | ForEach-Object Title | Sort-Object -Unique)
if ($foundTitles.Count -ne $Products.Count) {
  $known = Get-WsusProduct | ForEach-Object { $_.Product.Title } | Where-Object { $_ -match 'Windows|Server' }
  throw "Products not found in WSUS: $(($Products | Where-Object { $_ -notin $foundTitles }) -join ', '). Known Windows products: $(($known | Sort-Object -Unique) -join '; ')"
}
if ($clsColl.Count -ne $Classifications.Count) { throw "Classifications not found in WSUS: $($Classifications -join ', ')" }
$subChanged = $false
if ((& $key ($sub.GetUpdateCategories() | ForEach-Object Title)) -ne (& $key $Products)) {
  $sub.SetUpdateCategories($prodColl); $subChanged = $true; $changes += 'Products'
}
if ((& $key ($sub.GetUpdateClassifications() | ForEach-Object { "$($_.Id)" })) -ne (& $key $Classifications)) {
  $sub.SetUpdateClassifications($clsColl); $subChanged = $true; $changes += 'Classifications'
}
if ($subChanged -and $PSCmdlet.ShouldProcess('WSUS', 'Save products and classifications')) { $sub.Save() }

# Sync every night
if (-not $sub.SynchronizeAutomatically -or $sub.NumberOfSynchronizationsPerDay -ne 1) {
  if ($PSCmdlet.ShouldProcess('WSUS', 'Sync schedule')) {
    $sub.SynchronizeAutomatically = $true
    $sub.SynchronizeAutomaticallyTimeOfDay = [TimeSpan]'03:00:00'
    $sub.NumberOfSynchronizationsPerDay = 1
    $sub.Save()
  }
  $changes += 'Sync schedule'
}

# Ring groups
$existing = @($wsus.GetComputerTargetGroups() | ForEach-Object Name)
foreach ($g in $Groups | Where-Object { $_ -notin $existing }) {
  if ($PSCmdlet.ShouldProcess($g, 'Create group')) { $wsus.CreateComputerTargetGroup($g) | Out-Null }
  $changes += "Group $g"
}

# Approval rules: Ring 1 gets everything at once; virus definitions go to every
# ring at once (they are released several times a day, a 7-day delay is useless)
function Set-ApprovalRule([string]$Name, [string[]]$ClassIds, [string[]]$GroupNames) {
  $rule = $wsus.GetInstallApprovalRules() | Where-Object Name -eq $Name
  $groups = @($wsus.GetComputerTargetGroups() | Where-Object Name -in $GroupNames)
  $ok = $rule -and $rule.Enabled -and
        ((& $key ($rule.GetUpdateClassifications() | ForEach-Object { "$($_.Id)" })) -eq (& $key $ClassIds)) -and
        ((& $key ($rule.GetComputerTargetGroups() | ForEach-Object Name)) -eq (& $key $GroupNames))
  if ($ok) { return }
  if ($PSCmdlet.ShouldProcess($Name, 'Create or fix approval rule')) {
    if (-not $rule) { $rule = $wsus.CreateInstallApprovalRule($Name) }
    $cls = [Microsoft.UpdateServices.Administration.UpdateClassificationCollection]::new()
    $wsus.GetUpdateClassifications() | Where-Object { "$($_.Id)" -in $ClassIds } | ForEach-Object { $cls.Add($_) | Out-Null }
    $rule.SetUpdateClassifications($cls)
    $grp = [Microsoft.UpdateServices.Administration.ComputerTargetGroupCollection]::new()
    $groups | ForEach-Object { $grp.Add($_) | Out-Null }
    $rule.SetComputerTargetGroups($grp)
    $rule.Enabled = $true
    $rule.Save()
    $rule.ApplyRule()            # also to updates that are already synced
  }
  $script:changes += "Rule $Name"
}
Set-ApprovalRule "Auto-approve $TestRing" $Classifications @($TestRing)
Set-ApprovalRule 'Auto-approve definitions - all rings' @($DefinitionId) @($TestRing, $ProdRing)
$Ansible.Changed = [bool]$changes
$changes
