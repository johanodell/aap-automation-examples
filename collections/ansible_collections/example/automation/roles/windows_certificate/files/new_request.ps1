# Make a key and a certificate request (CSR) in the machine store. The key stays with
# the pending request until the issued certificate is accepted (install.ps1).
[CmdletBinding(SupportsShouldProcess)]
param([string]$CommonName, [string[]]$DnsNames, [int]$KeyLength)
$ErrorActionPreference = 'Stop'
if (-not $PSCmdlet.ShouldProcess($CommonName, 'Create key and certificate request')) { return }
$dir = Join-Path $env:SystemRoot 'Temp\ansible-cert'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
# keys of earlier requests that were never completed (e.g. interrupted run);
# the REQUEST store only exists after the first request on the server
if (Test-Path Cert:\LocalMachine\REQUEST) {
  Get-ChildItem Cert:\LocalMachine\REQUEST |
    Where-Object Subject -eq "CN=$CommonName" |
    ForEach-Object { Remove-Item -LiteralPath $_.PSPath -DeleteKey }
}
$san = ($DnsNames | ForEach-Object { "_continue_ = `"dns=$_&`"" }) -join "`r`n"
$inf = @"
[Version]
Signature = "`$Windows NT`$"
[NewRequest]
Subject = "CN=$CommonName"
KeyAlgorithm = RSA
KeyLength = $KeyLength
MachineKeySet = TRUE
Exportable = TRUE
ProviderName = "Microsoft RSA SChannel Cryptographic Provider"
ProviderType = 12
RequestType = PKCS10
HashAlgorithm = SHA256
KeyUsage = 0xa0
[EnhancedKeyUsageExtension]
OID = 1.3.6.1.5.5.7.3.1
[Extensions]
2.5.29.17 = "{text}"
$san
"@
Set-Content -Path "$dir\request.inf" -Value $inf -Encoding ASCII
$out = & certreq.exe -q -machine -f -new "$dir\request.inf" "$dir\request.csr" 2>&1
if ($LASTEXITCODE -ne 0) { throw "certreq -new failed: $out" }
$Ansible.Changed = $true
[PSCustomObject]@{ Csr = (Get-Content "$dir\request.csr" -Raw) }
