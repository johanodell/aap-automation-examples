# Accept the issued certificate (it meets its key); intermediates go to the CA store so
# the chain builds for IIS and for the export.
[CmdletBinding(SupportsShouldProcess)]
param([string]$Pem, [string]$CommonName)
$ErrorActionPreference = 'Stop'
if (-not $PSCmdlet.ShouldProcess($CommonName, 'Install issued certificate')) { return }
$x509 = 'Security.Cryptography.X509Certificates'
$certs = [regex]::Matches($Pem, '-----BEGIN CERTIFICATE-----([A-Za-z0-9+/=\s]+)-----END CERTIFICATE-----') |
  ForEach-Object { New-Object "$x509.X509Certificate2" (, [Convert]::FromBase64String(($_.Groups[1].Value -replace '\s', ''))) }
function Test-CA($c) {
  $bc = $c.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.19' }
  $bc -and (New-Object "$x509.X509BasicConstraintsExtension" $bc, $bc.Critical).CertificateAuthority
}
$leaf = @($certs | Where-Object { -not (Test-CA $_) })
if ($leaf.Count -ne 1) { throw "Expected one end-entity certificate, got $($leaf.Count)" }
$ca = New-Object "$x509.X509Store" 'CA', 'LocalMachine'
$ca.Open('ReadWrite')
$certs | Where-Object { (Test-CA $_) -and $_.Subject -ne $_.Issuer } | ForEach-Object { $ca.Add($_) }
$ca.Close()
$dir = Join-Path $env:SystemRoot 'Temp\ansible-cert'
[IO.File]::WriteAllBytes("$dir\leaf.cer", $leaf[0].RawData)
$out = & certreq.exe -q -machine -accept "$dir\leaf.cer" 2>&1
if ($LASTEXITCODE -ne 0) { throw "certreq -accept failed: $out" }
Remove-Item $dir -Recurse -Force
$Ansible.Changed = $true
[PSCustomObject]@{ Thumbprint = $leaf[0].Thumbprint; NotAfter = $leaf[0].NotAfter.ToString('yyyy-MM-dd') }
