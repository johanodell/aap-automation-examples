# Remove consumer apps, installed and provisioned for new users.
param([string[]]$Names)
$Ansible.Changed = $false
$removed = @()
foreach ($n in $Names) {
  Get-AppxProvisionedPackage -Online | Where-Object DisplayName -eq $n | ForEach-Object {
    Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName | Out-Null
    $removed += $n; $Ansible.Changed = $true
  }
  Get-AppxPackage -AllUsers -Name $n | ForEach-Object {
    Remove-AppxPackage -Package $_.PackageFullName -AllUsers -ErrorAction SilentlyContinue
    $removed += $n; $Ansible.Changed = $true
  }
}
$removed | Sort-Object -Unique
