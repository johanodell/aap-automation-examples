# Submit the request to the enterprise CA that publishes the template. Runs as SYSTEM,
# so the computer account enrolls - no passwords involved.
[CmdletBinding(SupportsShouldProcess)]
param([string]$Template)
$ErrorActionPreference = 'Stop'
if (-not $PSCmdlet.ShouldProcess($Template, 'Submit request to the enterprise CA')) { return }
gpupdate /target:computer /force | Out-Null      # fetch the CA root from AD
$dir = Join-Path $env:SystemRoot 'Temp\ansible-cert'
Remove-Item "$dir\issued.cer" -Force -ErrorAction SilentlyContinue
# the CA that publishes the template, from AD
$cfg = ([ADSI]'LDAP://RootDSE').configurationNamingContext
$ca = ([ADSI]"LDAP://CN=Enrollment Services,CN=Public Key Services,CN=Services,$cfg").Children |
      Where-Object { $_.certificateTemplates -contains $Template } | Select-Object -First 1
if (-not $ca) { throw "No enterprise CA publishes the template $Template" }
$config = "$($ca.dNSHostName)\$($ca.cn)"
$out = & certreq.exe -q -submit -config $config -attrib "CertificateTemplate:$Template" `
         "$dir\request.csr" "$dir\issued.cer" 2>&1
if ($LASTEXITCODE -ne 0 -or -not (Test-Path "$dir\issued.cer")) { throw "Request to $config not issued: $out" }
$Ansible.Changed = $true
[PSCustomObject]@{ Pem = (Get-Content "$dir\issued.cer" -Raw); Ca = $config }
