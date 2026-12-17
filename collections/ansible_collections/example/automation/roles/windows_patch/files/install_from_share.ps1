# Install the .msu files on the share that are not installed yet. Runs as SYSTEM, so
# the computer account reads the share (no double hop). Check mode lists them only.
[CmdletBinding(SupportsShouldProcess)]
param([string]$Share, [string[]]$Reject)
$Ansible.Changed = $false
$installed = @(Get-HotFix | ForEach-Object HotFixID)
$result = foreach ($f in Get-ChildItem -Path $Share -Filter *.msu) {
  $kb = [regex]::Match($f.Name, 'kb\d+', 'IgnoreCase').Value.ToUpper()
  if (-not $kb -or $kb -in $installed -or $kb -in $Reject) { continue }
  if (-not $PSCmdlet.ShouldProcess($kb, 'Install')) { [PSCustomObject]@{ KB = $kb; Status = 'would install' }; continue }
  $local = Join-Path $env:windir "Temp\$($f.Name)"
  Copy-Item $f.FullName $local
  try {
    $r = Add-WindowsPackage -Online -PackagePath $local -NoRestart -ErrorAction Stop
    $Ansible.Changed = $true
    [PSCustomObject]@{ KB = $kb; Status = 'installed'; RestartNeeded = [bool]$r.RestartNeeded }
  } catch {
    [PSCustomObject]@{ KB = $kb; Status = "failed: $($_.Exception.Message)" }
  } finally { Remove-Item $local -Force -ErrorAction SilentlyContinue }
}
@($result)
