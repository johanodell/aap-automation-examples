# WSUS post-install with the content folder, once (WSUS only answers after it).
[CmdletBinding(SupportsShouldProcess)]
param([string]$ContentDir)
$Ansible.Changed = $false
$ErrorActionPreference = 'Stop'
# the role sets a default ContentDir already; WSUS only answers after postinstall
try { Get-WsusServer -ErrorAction Stop | Out-Null; return } catch { }
if ($PSCmdlet.ShouldProcess($ContentDir, 'wsusutil postinstall')) {
  New-Item -ItemType Directory -Force -Path $ContentDir | Out-Null
  $out = & "$env:ProgramFiles\Update Services\Tools\wsusutil.exe" postinstall "CONTENT_DIR=$ContentDir" 2>&1
  if ($LASTEXITCODE -ne 0) { throw ($out -join "`n") }
}
$Ansible.Changed = $true
