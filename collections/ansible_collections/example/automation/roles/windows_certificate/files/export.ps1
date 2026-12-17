# Export the certificate to a share: PFX (key + intermediates), PEM chain and JSON
# info. Runs as SYSTEM, so the share sees the computer account (no double hop).
[CmdletBinding(SupportsShouldProcess)]
param([string]$Thumbprint, [string]$Folder, [string]$Name, [string[]]$Formats, [string]$Password, [string]$Source)
$ErrorActionPreference = 'Stop'
$x509 = 'Security.Cryptography.X509Certificates'
$json = Join-Path $Folder "$Name.json"
$files = @($Formats | ForEach-Object { Join-Path $Folder "$Name.$_" })
# up to date: the JSON names this certificate, every file is there, and the
# PFX opens with the current password (a changed password re-exports).
# EphemeralKeySet: the key is not stored anywhere while checking.
$current = $false
if (Test-Path -LiteralPath $json) {
  try { $current = (Get-Content -LiteralPath $json -Raw | ConvertFrom-Json).thumbprint -eq $Thumbprint } catch { }
}
$pfx = Join-Path $Folder "$Name.pfx"
if ($current -and 'pfx' -in $Formats -and (Test-Path -LiteralPath $pfx)) {
  try { (New-Object "$x509.X509Certificate2Collection").Import($pfx, $Password, 'EphemeralKeySet') }
  catch { $current = $false }
}
if ($current -and -not ($files | Where-Object { -not (Test-Path -LiteralPath $_) })) {
  $Ansible.Changed = $false
  return
}
$Ansible.Changed = $true
if (-not $PSCmdlet.ShouldProcess($Folder, "Export $Name")) { return }
$cert = Get-Item "Cert:\LocalMachine\My\$Thumbprint"
$chain = New-Object "$x509.X509Chain"
$chain.ChainPolicy.RevocationMode = 'NoCheck'
[void]$chain.Build($cert)
# intermediates only - consumers trust the root themselves
$inter = @($chain.ChainElements | ForEach-Object Certificate |
           Where-Object { $_.Thumbprint -ne $Thumbprint -and $_.Subject -ne $_.Issuer })
New-Item -ItemType Directory -Path $Folder -Force | Out-Null
if ('pem' -in $Formats) {
  $text = (@($cert) + $inter | ForEach-Object {
      "-----BEGIN CERTIFICATE-----`r`n" + [Convert]::ToBase64String($_.RawData, 'InsertLineBreaks') +
      "`r`n-----END CERTIFICATE-----`r`n" }) -join ''
  [IO.File]::WriteAllText((Join-Path $Folder "$Name.pem"), $text, [Text.Encoding]::ASCII)
}
if ('pfx' -in $Formats) {
  $coll = New-Object "$x509.X509Certificate2Collection"
  [void]$coll.Add($cert)
  $inter | ForEach-Object { [void]$coll.Add($_) }
  [IO.File]::WriteAllBytes((Join-Path $Folder "$Name.pfx"), $coll.Export('Pkcs12', $Password))
}
# last: a consumer that sees the new thumbprint here finds the new files
[ordered]@{
  thumbprint = $Thumbprint
  subject    = $cert.Subject
  dns_names  = @($cert.DnsNameList | ForEach-Object Unicode)
  issuer     = $cert.Issuer
  not_after  = $cert.NotAfter.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  source     = $Source
  server     = "$env:COMPUTERNAME"
  exported   = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  files      = @($files | Split-Path -Leaf)
} | ConvertTo-Json | Set-Content -LiteralPath $json -Encoding ASCII
