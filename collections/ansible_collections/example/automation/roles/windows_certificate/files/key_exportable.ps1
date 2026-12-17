# Is the private key of the certificate exportable? Read-only; runs as SYSTEM.
[CmdletBinding()]
param([string]$Thumbprint)
$ErrorActionPreference = 'Stop'
$Ansible.Changed = $false
$cert = Get-Item "Cert:\LocalMachine\My\$Thumbprint"
$key = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
if ($key -is [Security.Cryptography.RSACng]) {
  ($key.Key.ExportPolicy -band [Security.Cryptography.CngExportPolicies]::AllowExport) -ne 0
} else {
  $key.CspKeyContainerInfo.Exportable
}
