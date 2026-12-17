# Install an app package for all users from the share (e.g. Teams: bootstrapper +
# offline package), so no internet is needed. Runs as SYSTEM.
param($Bootstrapper, $Package, $Appx)
$Ansible.Changed = $false
# Windows 11 ships an MSTeams 1.0.0.0 placeholder - only a real version counts
if (Get-AppxProvisionedPackage -Online |
    Where-Object { $_.DisplayName -eq $Appx -and [version]$_.Version -gt [version]'1.0.0.0' }) { return }
$tmp = Join-Path $env:windir "Temp\$Appx"
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
Copy-Item $Bootstrapper, $Package -Destination $tmp
$exe = Join-Path $tmp (Split-Path $Bootstrapper -Leaf)
$pkg = Join-Path $tmp (Split-Path $Package -Leaf)
$out = & $exe -p -o $pkg | Out-String
Remove-Item $tmp -Recurse -Force
if ($LASTEXITCODE -ne 0) { throw "bootstrapper exit $LASTEXITCODE`n$out" }
$Ansible.Changed = $true
